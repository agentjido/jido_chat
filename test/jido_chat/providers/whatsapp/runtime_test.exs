defmodule Jido.Chat.WhatsApp.RuntimeTest do
  use Jido.Chat.WhatsApp.RuntimeCase, async: false
  import Jido.Chat.WhatsApp.TestHelpers

  alias Jido.Chat.WhatsApp.TestStorage, as: Store

  alias Jido.Chat.WhatsApp.ConnectionWorker
  alias Jido.Chat.WhatsApp.Transport.{AmarulaClient, AmarulaRuntime, RuntimeHealth}

  @moduletag capture_log: true

  setup do
    table = :ets.new(:runtime_storage, [:public, :set])
    config = %{storage: {Store, table: table}, offline: true, connection_state: :connected}
    %{config: config, table: table}
  end

  test "the host-supervised tree owns idle infrastructure and caller exit cannot stop it" do
    runtime = Process.whereis(AmarulaRuntime)
    infrastructure = Process.whereis(Amarula.Supervisor)
    assert is_pid(runtime)

    assert {AmarulaRuntime, ^runtime, :supervisor, _} =
             List.keyfind(Supervisor.which_children(Jido.Chat.WhatsApp.Supervisor), AmarulaRuntime, 0)

    assert {Amarula.Supervisor, ^infrastructure, :supervisor, _} =
             List.keyfind(Supervisor.which_children(runtime), Amarula.Supervisor, 0)

    assert DynamicSupervisor.which_children(Amarula.ConnectionsSupervisor) == []

    assert :ok == Task.async(fn -> AmarulaClient.ensure_started([]) end) |> Task.await()
    assert Process.whereis(Amarula.Supervisor) == infrastructure
    assert Process.alive?(infrastructure)
  end

  test "simultaneous profiles share infrastructure and stopping one retains the other", %{config: config} do
    runtime = Process.whereis(Amarula.Supervisor)

    results =
      ["first", "second"]
      |> Task.async_stream(fn profile -> AmarulaClient.connect(Map.put(config, :profile, profile), []) end)
      |> Enum.map(fn {:ok, {:ok, conn}} -> conn end)

    [first, second] = results
    assert Process.whereis(Amarula.Supervisor) == runtime
    assert :ok = AmarulaClient.stop(first, [])
    assert Process.alive?(GenServer.whereis(second))
    assert {:error, {:already_running, _}} = AmarulaClient.connect(Map.put(config, :profile, "second"), [])
  end

  for failed <- [
        AmarulaRuntime,
        Amarula.Supervisor,
        Amarula.ProfileRegistry,
        Amarula.InstanceRegistry,
        Amarula.ConnectionsSupervisor
      ] do
    test "listeners recover both profiles after #{inspect(failed)} loss", %{config: config, table: table} do
      first = start_listener("first", config)
      second = start_listener("second", config)
      first_state = :sys.get_state(first)
      second_state = :sys.get_state(second)
      generation = Process.whereis(RuntimeHealth)
      first_ref = Process.monitor(first)
      second_ref = Process.monitor(second)
      :ok = Store.put(table, "first", :test, :preserved, "value")

      Process.exit(Process.whereis(unquote(failed)), :kill)

      assert_receive {:DOWN, ^first_ref, :process, ^first, _}, 5_000
      assert_receive {:DOWN, ^second_ref, :process, ^second, _}, 5_000
      assert {:ok, replacement_generation} = AmarulaRuntime.ready()
      refute replacement_generation == generation
      replacement_first = await_listener("first", first)
      replacement_second = await_listener("second", second)
      next_first = :sys.get_state(replacement_first)
      next_second = :sys.get_state(replacement_second)
      refute next_first.attempt_id == first_state.attempt_id
      refute next_second.attempt_id == second_state.attempt_id
      assert next_first.config == first_state.config
      assert next_second.config == second_state.config
      assert Process.alive?(GenServer.whereis(next_first.conn))
      assert Process.alive?(GenServer.whereis(next_second.conn))
      assert {:ok, "value"} = Store.get(table, "first", :test, :preserved)
      assert :ok = AmarulaClient.stop(first_state.conn, [])
      assert Process.alive?(GenServer.whereis(next_first.conn))
      send(replacement_first, {:transport_event, first_state.attempt_id, :connection_update, %{connection: :open}})
      assert ConnectionWorker.status(replacement_first).status == :connecting
    end
  end

  test "host shutdown releases its connection without stopping shared infrastructure", %{config: config} do
    runtime = Process.whereis(Amarula.Supervisor)
    worker = start_listener("first", config)
    state = :sys.get_state(worker)
    ref = Process.monitor(GenServer.whereis(state.conn))
    assert :ok = stop_supervised({:whatsapp_connection_worker, "first"})
    assert_receive {:DOWN, ^ref, :process, _, _}
    eventually(fn -> Amarula.whereis("first") == nil end)
    assert Process.whereis(Amarula.Supervisor) == runtime
    assert is_pid(start_listener("first", config))
  end

  test "losing one connection owner restarts only that listener", %{config: config} do
    first = start_listener("first", config)
    second = start_listener("second", config)
    state = :sys.get_state(first)
    {:ok, [generation, instance]} = AmarulaClient.connection_processes(state.conn)
    ref = Process.monitor(first)
    Process.exit(instance, :kill)
    assert_receive {:DOWN, ^ref, :process, ^first, _}, 5_000
    replacement = await_listener("first", first)
    assert Process.alive?(GenServer.whereis(:sys.get_state(replacement).conn))
    assert Process.alive?(second)
    assert Process.whereis(RuntimeHealth) == generation
  end

  test "startup refuses a live host-owned Amarula runtime instead of adopting it" do
    :ok = stop_runtime()
    host_runtime = start_supervised!(Amarula.Supervisor)
    Process.flag(:trap_exit, true)
    assert {:error, _} = Jido.Chat.WhatsApp.start_link()
    assert Process.whereis(Amarula.Supervisor) == host_runtime
    assert Process.alive?(host_runtime)
    assert Process.whereis(Jido.Chat.WhatsApp.Supervisor) == nil
  end

  test "stopping the host-supervised tree removes its infrastructure and all profiles", %{config: config} do
    {:ok, conn} = AmarulaClient.connect(Map.put(config, :profile, "first"), [])
    ref = Process.monitor(GenServer.whereis(conn))
    assert :ok = stop_runtime()
    assert_receive {:DOWN, ^ref, :process, _, _}
    assert Process.whereis(Amarula.Supervisor) == nil
    assert Process.whereis(RuntimeHealth) == nil
    assert {:error, :runtime_unavailable} = AmarulaClient.connect(Map.put(config, :profile, "first"), [])
    assert Process.whereis(Jido.Chat.WhatsApp.Supervisor) == nil
    # Starting :jido_chat starts nothing; ensure_started only checks the host runtime.
    assert {:error, :runtime_unavailable} = AmarulaClient.ensure_started([])
    start_runtime()
    assert :ok = AmarulaClient.ensure_started([])
    assert DynamicSupervisor.which_children(Amarula.ConnectionsSupervisor) == []
  end

  defp start_listener(profile, config) do
    start_listener(profile, %{profile: profile, mode: :linked_device, config: config, storage: config.storage},
      sink_mfa: sink(:event)
    )
  end

  defp await_listener(profile, previous) do
    {:ok, supervisor} = ExUnit.fetch_test_supervisor()

    eventually(
      fn ->
        case List.keyfind(Supervisor.which_children(supervisor), {:whatsapp_connection_worker, profile}, 0) do
          {_, pid, _, _} when is_pid(pid) and pid != previous -> pid
          _ -> false
        end
      end,
      500,
      10
    )
  end
end
