defmodule Jido.Chat.RuntimeCoverageBridgeWorkerTest do
  use ExUnit.Case, async: true
  @moduletag capture_log: true

  alias Jido.Chat.Runtime.Bridge.Worker
  alias Jido.Chat.Runtime.Storage.Memory

  @jido Jido.Chat.RuntimeCoverageBridgeWorkerTest.Jido
  @storage Jido.Chat.RuntimeCoverageBridgeWorkerTest.Storage

  defmodule GateStorage do
    @moduledoc false
    # Delegates to Memory. Operations listed in `fail` return an error. When `gate`
    # is true, the submitted transition of each task waits for a `:release`
    # message, before the write for ids starting with "before-" and after the
    # write otherwise.
    use Jido.Chat.Runtime.Storage.Adapter,
      capabilities: [
        Jido.Chat.Runtime.Storage.Links,
        Jido.Chat.Runtime.Storage.Outbox,
        Jido.Chat.Runtime.Storage.Commit
      ]

    def put_link(resource, link), do: Memory.put_link(resource.storage, link)

    def link_for_local(resource, account_id, local_id),
      do: Memory.link_for_local(resource.storage, account_id, local_id)

    def links_for_local(resource, account_id, local_id),
      do: Memory.links_for_local(resource.storage, account_id, local_id)

    def link_for_external(resource, account_id, room_id, message_id),
      do: Memory.link_for_external(resource.storage, account_id, room_id, message_id)

    def put_work(resource, work), do: Memory.put_work(resource.storage, work)

    def get_work(resource, id) do
      if :get_work in resource.fail,
        do: {:error, :storage_unavailable},
        else: Memory.get_work(resource.storage, id)
    end

    def list_work(resource, account_id, opts) do
      if {:list_work, opts[:status]} in resource.fail,
        do: {:error, :storage_unavailable},
        else: Memory.list_work(resource.storage, account_id, opts)
    end

    def update_work(resource, id, :claimed, %{status: :submitted} = changes) when resource.gate do
      if String.starts_with?(id, "before-") do
        wait(resource, id)
        Memory.update_work(resource.storage, id, :claimed, changes)
      else
        result = Memory.update_work(resource.storage, id, :claimed, changes)
        wait(resource, id)
        result
      end
    end

    def update_work(resource, id, status, changes) do
      if :update_work in resource.fail,
        do: {:error, :storage_unavailable},
        else: Memory.update_work(resource.storage, id, status, changes)
    end

    def commit(resource, commands), do: Memory.commit(resource.storage, commands)

    defp wait(resource, id) do
      send(resource.test, {:blocked, self(), id})

      receive do
        :release -> :ok
      end
    end
  end

  defmodule LinksOnlyStorage do
    @moduledoc false
    use Jido.Chat.Runtime.Storage.Adapter, capabilities: [Jido.Chat.Runtime.Storage.Links]

    defdelegate put_link(resource, link), to: Memory
    defdelegate link_for_local(resource, account_id, local_id), to: Memory
    defdelegate links_for_local(resource, account_id, local_id), to: Memory
    defdelegate link_for_external(resource, account_id, room_id, message_id), to: Memory
  end

  setup do
    {:ok, _} = Application.ensure_all_started(:jido)

    start_supervised!({Jido, name: @jido, namespace: "chat-coverage-worker-#{System.unique_integer([:positive])}"})

    start_supervised!({Memory, name: @storage})
    {:ok, room} = Jido.agent_address(@jido, "coverage-missing-room")
    %{room: room}
  end

  test "startup requires Outbox, Links, and Commit storage" do
    Process.flag(:trap_exit, true)

    assert {:error, :unsupported_storage_capability} =
             Worker.start_link(worker_data(storage: {LinksOnlyStorage, @storage}))
  end

  test "admission validates every item before storing any of them", context do
    worker = start_worker()
    first = inbound(context, "admit-1")

    assert {:error, :invalid_provider_work} = Worker.admit_many(worker, :not_a_list)
    assert {:error, :invalid_provider_work} = Worker.admit_many(worker, [first, "not-a-map"])
    assert {:error, :invalid_provider_work} = Worker.admit(worker, %{first | account_id: "other"})
    assert {:ok, nil} = Worker.get_work(worker, "admit-1")

    assert :ok = Worker.admit_many(worker, [])
    assert :ok = Worker.admit(worker, %{first | status: :completed})
    assert {:ok, %{status: :pending}} = Worker.get_work(worker, "admit-1")
    assert :ok = Worker.admit(worker, first)

    assert {:error, :storage_conflict} =
             Worker.admit(worker, %{first | signal: signal("different")})
  end

  test "admission reports a storage read failure", context do
    worker = start_worker(fail: [:get_work])

    assert {:error, :storage_unavailable} = Worker.admit(worker, inbound(context, "admit-read"))
    assert {:ok, nil} = Memory.get_work(@storage, "admit-read")
  end

  test "work beyond the queue limit stays durable and drains after capacity returns", context do
    worker = start_worker(gate: true, limit: 1, queue_limit: 1)

    assert :ok = Worker.enqueue(worker, inbound(context, "before-a"))
    assert_receive {:blocked, task_a, "before-a"}, 1_000

    assert :ok = Worker.enqueue(worker, inbound(context, "before-b"))
    assert :ok = Worker.enqueue(worker, inbound(context, "before-c"))
    assert {:ok, %{status: :pending}} = Memory.get_work(@storage, "before-b")
    assert {:ok, %{status: :pending}} = Memory.get_work(@storage, "before-c")

    send(worker, {make_ref(), :stale_task_result})
    send(worker, {:DOWN, make_ref(), :process, self(), :normal})
    assert {:ok, %{status: :claimed}} = Worker.get_work(worker, "before-a")

    send(task_a, :release)
    assert_receive {:blocked, task_b, "before-b"}, 1_000
    send(task_b, :release)
    assert_receive {:blocked, task_c, "before-c"}, 1_000
    send(task_c, :release)

    for id <- ["before-a", "before-b", "before-c"] do
      Jido.Chat.Await.until(@storage, fn -> match?({:ok, %{status: :unknown}}, Memory.get_work(@storage, id)) end)
      assert {:ok, %{status: :unknown, last_error: :operation_failed}} = Memory.get_work(@storage, id)
    end
  end

  test "an interrupted claim returns to pending and is retried", context do
    # The test triggers the retry itself after observing the pending state.
    worker = start_worker(gate: true, limit: 1, recovery_retry_ms: 60_000)

    assert :ok = Worker.enqueue(worker, inbound(context, "before-interrupted"))
    assert_receive {:blocked, first_task, "before-interrupted"}, 1_000
    Process.exit(first_task, :kill)

    Jido.Chat.Await.until(@storage, fn ->
      match?({:ok, %{status: :pending}}, Memory.get_work(@storage, "before-interrupted"))
    end)

    assert {:ok, %{status: :pending, last_error: :worker_exit, lease_owner: nil}} =
             Memory.get_work(@storage, "before-interrupted")

    send(worker, :recover_expired_claims)
    assert_receive {:blocked, second_task, "before-interrupted"}
    refute second_task == first_task
    send(second_task, :release)

    Jido.Chat.Await.until(@storage, fn ->
      match?({:ok, %{status: :unknown}}, Memory.get_work(@storage, "before-interrupted"))
    end)

    assert Process.alive?(worker)
  end

  test "an interrupted submission becomes unknown and is not retried", context do
    worker = start_worker(gate: true, limit: 1)

    assert :ok = Worker.enqueue(worker, inbound(context, "after-interrupted"))
    assert_receive {:blocked, task, "after-interrupted"}, 1_000
    assert {:ok, %{status: :submitted}} = Memory.get_work(@storage, "after-interrupted")
    Process.exit(task, :kill)

    Jido.Chat.Await.until(@storage, fn ->
      match?({:ok, %{status: :unknown}}, Memory.get_work(@storage, "after-interrupted"))
    end)

    assert {:ok, %{status: :unknown, last_error: :worker_exit}} = Memory.get_work(@storage, "after-interrupted")
    assert :ok = Worker.recover(worker)
    assert_idle(worker)
    refute_received {:blocked, _task, "after-interrupted"}
  end

  test "queued work claimed elsewhere before dispatch is skipped", context do
    worker = start_worker(gate: true, limit: 1, queue_limit: 5)

    assert :ok = Worker.enqueue(worker, inbound(context, "before-owner"))
    assert_receive {:blocked, task, "before-owner"}, 1_000
    assert :ok = Worker.enqueue(worker, inbound(context, "before-elsewhere"))

    lease = System.system_time(:millisecond) + 60_000

    assert {:ok, _claimed} =
             Memory.update_work(@storage, "before-elsewhere", :pending, %{
               status: :claimed,
               lease_owner: "other-node",
               lease_expires_at: lease
             })

    send(task, :release)

    Jido.Chat.Await.until(@storage, fn ->
      match?({:ok, %{status: :unknown}}, Memory.get_work(@storage, "before-owner"))
    end)

    assert_idle(worker)
    refute_received {:blocked, _task, "before-elsewhere"}

    assert {:ok, %{status: :claimed, lease_owner: "other-node", lease_expires_at: ^lease}} =
             Memory.get_work(@storage, "before-elsewhere")
  end

  test "unexpired claims from another owner are reclaimed in lease order", context do
    now = System.system_time(:millisecond)

    for {id, expires_at} <- [{"before-late", now + 200}, {"before-early", now + 100}] do
      work =
        context
        |> inbound(id)
        |> Map.merge(%{status: :claimed, lease_owner: "dead-node", lease_expires_at: expires_at})

      assert {:ok, ^work} = Memory.put_work(@storage, work)
    end

    worker = start_worker(gate: true, limit: 2)
    assert_idle(worker)
    refute_received {:blocked, _task, _id}
    assert_receive {:blocked, early, "before-early"}, 1_000
    refute_received {:blocked, _task, "before-late"}
    assert {:ok, %{status: :claimed, lease_owner: "dead-node"}} = Memory.get_work(@storage, "before-late")
    assert_receive {:blocked, late, "before-late"}, 1_000

    for task <- [early, late], do: send(task, :release)

    for id <- ["before-early", "before-late"] do
      Jido.Chat.Await.until(@storage, fn -> match?({:ok, %{status: :unknown}}, Memory.get_work(@storage, id)) end)
    end
  end

  test "provider completions are validated against submitted outbound work" do
    worker = start_worker()

    for id <- ["outbound-1", "outbound-2", "outbound-3"] do
      assert {:ok, _work} = Memory.put_work(@storage, outbound(id, :submitted))
    end

    assert {:ok, _work} = Memory.put_work(@storage, outbound("outbound-done", :completed))

    assert {:error, :invalid_provider_completion} =
             Worker.finish(worker, "outbound-1", :completed, %{"result" => %{}})

    assert {:error, :invalid_provider_completion} = Worker.finish(worker, "outbound-1", :completed, nil)
    assert {:error, :invalid_provider_completion} = Worker.finish(worker, "outbound-1", :cancelled, %{})

    assert {:error, :invalid_provider_completion} =
             Worker.finish(worker, "outbound-done", :failed, %{"code" => "timeout", "outcome" => "failed"})

    assert {:ok, %{status: :submitted}} = Memory.get_work(@storage, "outbound-1")
    assert {:ok, %{status: :completed}} = Memory.get_work(@storage, "outbound-done")

    assert :ok = Worker.finish(worker, "outbound-1", :completed, %{"result" => %{"id" => "external-1"}})
    assert {:ok, %{status: :completed}} = Memory.get_work(@storage, "outbound-1")

    assert {:ok, %{external_message_id: "external-1", external_room_id: "provider-room", direction: :outbound}} =
             Memory.link_for_local(@storage, "support", "local-outbound-1")

    assert :ok = Worker.finish(worker, "outbound-2", :failed, %{"code" => "rate_limited", "outcome" => "failed"})

    assert {:ok, %{status: :failed, last_error: %{"code" => "rate_limited", "outcome" => "failed"}}} =
             Memory.get_work(@storage, "outbound-2")

    assert :ok = Worker.finish(worker, "outbound-3", :failed, %{"code" => "timeout", "outcome" => "unknown"})
    assert {:ok, %{status: :unknown}} = Memory.get_work(@storage, "outbound-3")
  end

  test "recovery reports a claim that cannot be returned to pending", context do
    expired =
      context
      |> inbound("expired-claim")
      |> Map.merge(%{status: :claimed, lease_owner: "dead-node", lease_expires_at: 0})

    assert {:ok, ^expired} = Memory.put_work(@storage, expired)
    worker = start_worker(fail: [:update_work])

    assert {:error, :storage_unavailable} = Worker.recover(worker)
    assert {:ok, %{status: :claimed, lease_owner: "dead-node"}} = Memory.get_work(@storage, "expired-claim")
  end

  test "enqueued work is dispatched when the pending backlog cannot be listed", context do
    worker = start_worker(gate: true, fail: [{:list_work, :pending}])

    assert :ok = Worker.enqueue(worker, inbound(context, "before-unlisted"))
    assert_receive {:blocked, task, "before-unlisted"}, 1_000
    send(task, :release)

    Jido.Chat.Await.until(@storage, fn ->
      match?({:ok, %{status: :unknown}}, Memory.get_work(@storage, "before-unlisted"))
    end)
  end

  defp start_worker(opts \\ []) do
    resource = %{
      storage: @storage,
      test: self(),
      gate: Keyword.get(opts, :gate, false),
      fail: Keyword.get(opts, :fail, [])
    }

    data =
      worker_data(
        storage: {GateStorage, resource},
        limit: Keyword.get(opts, :limit, 2),
        queue_limit: Keyword.get(opts, :queue_limit, 10),
        recovery_retry_ms: Keyword.get(opts, :recovery_retry_ms, 10)
      )

    start_supervised!(Supervisor.child_spec({Worker, data}, id: :coverage_worker))
  end

  defp worker_data(overrides) do
    Map.merge(
      %{
        runtime: __MODULE__,
        storage: {GateStorage, %{storage: @storage, test: self(), gate: false, fail: []}},
        account_id: "support",
        account_ref: "operator",
        client_id: "coverage/client",
        client_source: "urn:jido:chat:client:coverage",
        jido: @jido,
        mappings: [],
        limit: 2,
        queue_limit: 10,
        lease_ms: 60_000,
        recovery_retry_ms: 10
      },
      Map.new(overrides)
    )
  end

  defp inbound(context, id) do
    %{
      id: id,
      kind: :inbound,
      account_id: "support",
      room: context.room,
      signal: signal(id),
      link: %{
        account_id: "support",
        mapping: :coverage,
        local_message_id: id,
        external_room_id: "provider-room",
        external_message_id: "external-" <> id,
        direction: :inbound
      },
      status: :pending
    }
  end

  defp outbound(id, status) do
    %{
      id: id,
      kind: :outbound,
      account_id: "support",
      mapping: :coverage,
      local_message_id: "local-" <> id,
      external_room_id: "provider-room",
      signal: signal(id),
      status: status
    }
  end

  defp signal(id), do: Jido.Signal.new!("test.chat.coverage", %{"id" => id}, source: "urn:test:chat")

  # A started task registers in the worker before the worker handles anything else.
  defp assert_idle(worker), do: assert(:sys.get_state(worker).active == %{})
end
