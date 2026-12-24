defmodule Jido.Chat.RuntimeCoverageManagerTest do
  use ExUnit.Case, async: false
  @moduletag capture_log: true

  alias Jido.Chat.Runtime.Connection.Declaration, as: ConnectionDeclaration
  alias Jido.Chat.Runtime.Room
  alias Jido.Chat.Runtime.Room.Declaration, as: RoomDeclaration
  alias Jido.Chat.Runtime.Storage.Memory
  alias Jido.Chat.Runtime.Supervisor, as: RuntimeSupervisor

  @jido Jido.Chat.RuntimeCoverageManagerTest.Jido
  @storage Jido.Chat.RuntimeCoverageManagerTest.Storage
  @control Jido.Chat.RuntimeCoverageManagerTest.Control

  defmodule Adapter do
    use Jido.Chat.Adapter

    @impl true
    def channel_type, do: :test

    @impl true
    def capabilities, do: %{send_message: :native}

    @impl true
    def normalize(_client, _payload, _opts), do: {:error, :unused}

    @impl true
    def invoke(_client, _request, _opts), do: {:error, :unused}
  end

  defmodule Team do
    use Jido.Chat.Runtime.Room, name: "coverage_managed_team"

    room do
      admin("operator")
      history_limit(10)
      member_limit(10)
    end
  end

  defmodule OtherTeam do
    use Jido.Chat.Runtime.Room, name: "coverage_other_team"

    room do
      admin("operator")
      history_limit(10)
      member_limit(10)
    end
  end

  defmodule PlainAgent do
    use Jido.Agent, name: "coverage_plain_agent"
  end

  defmodule Account do
    use Jido.Agent,
      name: "coverage_managed_account",
      plugins: [Jido.Chat.Plugin]

    chat do
      connection :provider do
        client(Adapter, id: "coverage/client", credentials: %{}, config: [poll_interval: 100])
        rooms([])
        commands([Jido.Chat.SendMessage])
      end
    end
  end

  defmodule OtherAccount do
    use Jido.Agent,
      name: "coverage_other_account",
      plugins: [Jido.Chat.Plugin]

    chat do
      connection :provider do
        client(Adapter, id: "coverage/other", credentials: %{})
        rooms([])
        commands([Jido.Chat.SendMessage])
      end
    end
  end

  defmodule Runtime do
    use Jido.Chat.Runtime, jido: Jido.Chat.RuntimeCoverageManagerTest.Jido
  end

  defmodule DurableRuntime do
    use Jido.Chat.Runtime,
      jido: Jido.Chat.RuntimeCoverageManagerTest.Jido,
      storage: {Memory, Jido.Chat.RuntimeCoverageManagerTest.Storage},
      room_definitions: %{"team" => Jido.Chat.RuntimeCoverageManagerTest.Team},
      connection_definitions: %{"provider" => Jido.Chat.RuntimeCoverageManagerTest.Account}
  end

  defmodule ControlledStorage do
    @moduledoc false
    use Jido.Chat.Runtime.Storage.Adapter,
      capabilities: [
        Jido.Chat.Runtime.Storage.RoomDeclarations,
        Jido.Chat.Runtime.Storage.Connections,
        Jido.Chat.Runtime.Storage.Bindings
      ]

    @control Jido.Chat.RuntimeCoverageManagerTest.Control

    def insert_room_declaration(resource, value), do: Memory.insert_room_declaration(resource, value)
    def get_room_declaration(resource, id), do: Memory.get_room_declaration(resource, id)

    def list_room_declarations(resource),
      do: failing(:list_room_declarations, fn -> Memory.list_room_declarations(resource) end)

    def update_room_declaration(resource, id, revision, value),
      do: Memory.update_room_declaration(resource, id, revision, value)

    def delete_room_declaration(resource, id, revision), do: Memory.delete_room_declaration(resource, id, revision)

    def insert_connection(resource, value), do: Memory.insert_connection(resource, value)
    def get_connection(resource, id), do: Memory.get_connection(resource, id)
    def list_connections(resource), do: failing(:list_connections, fn -> Memory.list_connections(resource) end)

    def update_connection(resource, id, revision, value),
      do: Memory.update_connection(resource, id, revision, value)

    def insert_binding(resource, value), do: Memory.insert_binding(resource, value)
    def get_binding(resource, account_id, room_id), do: Memory.get_binding(resource, account_id, room_id)

    def list_bindings(resource, account_id, opts),
      do: failing(:list_bindings, fn -> Memory.list_bindings(resource, account_id, opts) end)

    def update_binding(resource, account_id, room_id, revision, value),
      do: Memory.update_binding(resource, account_id, room_id, revision, value)

    defp failing(operation, fun) do
      if operation in Agent.get(@control, & &1), do: {:error, :storage_down}, else: fun.()
    end
  end

  defmodule ControlledRuntime do
    use Jido.Chat.Runtime,
      jido: Jido.Chat.RuntimeCoverageManagerTest.Jido,
      storage: {Jido.Chat.RuntimeCoverageManagerTest.ControlledStorage, Jido.Chat.RuntimeCoverageManagerTest.Storage},
      room_definitions: %{"team" => Jido.Chat.RuntimeCoverageManagerTest.Team},
      connection_definitions: %{"provider" => Jido.Chat.RuntimeCoverageManagerTest.Account}
  end

  defmodule LinksOnlyStorage do
    @moduledoc false
    use Jido.Chat.Runtime.Storage.Adapter, capabilities: [Jido.Chat.Runtime.Storage.Links]

    defdelegate put_link(resource, link), to: Memory
    defdelegate link_for_local(resource, account_id, local_id), to: Memory
    defdelegate links_for_local(resource, account_id, local_id), to: Memory
    defdelegate link_for_external(resource, account_id, room_id, message_id), to: Memory
  end

  defmodule LinksOnlyRuntime do
    use Jido.Chat.Runtime,
      jido: Jido.Chat.RuntimeCoverageManagerTest.Jido,
      storage: {Jido.Chat.RuntimeCoverageManagerTest.LinksOnlyStorage, Jido.Chat.RuntimeCoverageManagerTest.Storage},
      connection_definitions: %{"provider" => Jido.Chat.RuntimeCoverageManagerTest.Account}
  end

  setup do
    {:ok, _} = Application.ensure_all_started(:jido)

    start_supervised!(
      {Jido, name: @jido, namespace: "chat-runtime-coverage-manager-#{System.unique_integer([:positive])}"}
    )

    start_supervised!({Memory, name: @storage})
    start_supervised!(%{id: @control, start: {Agent, :start_link, [fn -> [] end, [name: @control]]}})
    :ok
  end

  test "invalid startup declarations and intervals prevent the manager from starting" do
    Process.flag(:trap_exit, true)

    for {opts, reason} <- [
          {[rooms: [{"", Team}]], {:invalid_declaration_id, :room, ""}},
          {[rooms: [{"team", Team}, {"team", OtherTeam}]], {:duplicate_declaration, :room, "team"}},
          {[rooms: [:team]], {:invalid_declaration, :room, :team}},
          {[connections: :support], {:invalid_declarations, :connection, :support}},
          {[reconcile_interval: 0], {:invalid_reconcile_interval, 0}},
          {[reconcile_interval: :soon], {:invalid_reconcile_interval, :soon}}
        ] do
      assert {:error, {:shutdown, {:failed_to_start_child, Jido.Chat.Runtime.Manager, ^reason}}} =
               Runtime.start_link(opts)

      assert {:error, :runtime_not_started} = Runtime.runtime_status()
    end
  end

  test "map declarations accept Agent definitions and isolate definitions that cannot run" do
    team = Team.definition()
    assert Jido.Agent.definition?(team)

    start_runtime(Runtime,
      rooms: %{"team" => team, "plain" => PlainAgent, "broken" => "not-an-agent"}
    )

    assert {:ok, %{healthy: false, error_count: 2, rooms: rooms}} = Runtime.runtime_status()
    assert [broken, plain, running] = rooms

    assert %{id: "team", definition: Team, state: :running, pid: pid} = running
    assert Process.alive?(pid)
    assert %{id: "plain", definition: PlainAgent, state: :error, error: :one_room_plugin_required} = plain

    assert %{id: "broken", definition: :invalid_definition, state: :error, error: {:runtime_error, module}} =
             broken

    assert is_atom(module)

    assert {:ok, %{state: :stopped, pid: nil, error: nil}} = Runtime.stop_managed_room("plain")

    assert {:error, {:lifecycle_failed, %{state: :error, desired: :stopped}}} =
             Runtime.stop_managed_room("broken")
  end

  test "restart reports unmanaged declarations and a stop that cannot complete" do
    {:ok, ref} = Runtime.room_address("team")
    {:ok, foreign} = Room.start_agent(@jido, ref, OtherTeam)
    :ok = Jido.AgentServer.await_ready(foreign)

    start_runtime(Runtime, rooms: [{"team", Team}])

    assert {:error, :not_managed} = Runtime.restart_managed_room("missing")
    assert {:error, :not_managed} = Runtime.restart_managed_connection("missing")

    assert {:error, {:lifecycle_failed, %{state: :error, error: :address_in_use}}} =
             Runtime.restart_managed_room("team")

    assert {:ok, ^foreign} = Jido.resolve_agent(@jido, ref)
  end

  test "a shutdown stop of the manager stops managed Agents and an abnormal stop leaves them running" do
    start_runtime(Runtime, rooms: [{"team", Team}])
    assert {:ok, %{pid: first, ref: ref}} = Runtime.room_runtime_status("team")
    monitor = Process.monitor(first)

    manager = Process.whereis(RuntimeSupervisor.manager_name(Runtime))
    assert :ok = GenServer.stop(manager, {:shutdown, :test})
    assert_receive {:DOWN, ^monitor, :process, ^first, _reason}, 1_000

    second_manager = await_manager(Runtime, manager)
    assert {:ok, %{state: :running, pid: second}} = Runtime.room_runtime_status("team")
    refute second == first

    assert :ok = GenServer.stop(second_manager, :crash)
    _third_manager = await_manager(Runtime, second_manager)

    assert Process.alive?(second)
    assert {:ok, ^second} = Jido.resolve_agent(@jido, ref)
    assert {:ok, %{state: :running, pid: ^second}} = Runtime.room_runtime_status("team")
  end

  test "an explicit reconcile replaces the pending periodic reconcile timer" do
    start_supervised!({Runtime, rooms: [{"team", Team}], reconcile_interval: 60_000})
    manager = Process.whereis(RuntimeSupervisor.manager_name(Runtime))
    %{reconcile_timer: {old_timer, old_token}} = :sys.get_state(manager)

    assert {:ok, %{healthy: true, rooms: [%{state: :running}]}} = Runtime.reconcile_runtime()

    %{reconcile_timer: {new_timer, new_token}} = :sys.get_state(manager)
    refute new_token == old_token
    assert Process.read_timer(old_timer) == false
    assert is_integer(Process.read_timer(new_timer))
  end

  test "an unavailable Jido instance marks managed Agents as errors until Jido returns" do
    start_runtime(Runtime, rooms: [{"team", Team}])
    manager = Process.whereis(RuntimeSupervisor.manager_name(Runtime))

    assert :ok = stop_supervised(@jido)

    assert {:error, {:reconcile_failed, 1, %{rooms: [%{id: "team", state: :error, pid: nil, error: error}]}}} =
             Runtime.reconcile_runtime()

    refute is_nil(error)
    assert Process.whereis(RuntimeSupervisor.manager_name(Runtime)) == manager

    start_supervised!({Jido, name: @jido, namespace: "chat-runtime-coverage-manager-restarted"})
    assert {:ok, %{healthy: true, rooms: [%{id: "team", state: :running, error: nil}]}} = Runtime.reconcile_runtime()
  end

  test "a durable Room declaration that repeats a startup declaration fails startup" do
    Process.flag(:trap_exit, true)
    declaration = RoomDeclaration.new!(%{room_id: "team", definition_key: "team"})
    assert {:ok, ^declaration} = Memory.insert_room_declaration(@storage, declaration)

    assert {:error,
            {:shutdown, {:failed_to_start_child, Jido.Chat.Runtime.Manager, {:duplicate_declaration, :room, "team"}}}} =
             DurableRuntime.start_link(rooms: [{"team", Team}], reconcile_interval: :infinity)
  end

  test "a duplicate durable Room declaration added later is reported without replacing the startup Room" do
    start_runtime(DurableRuntime, rooms: [{"team", Team}])
    assert {:ok, %{pid: room, source: :startup}} = DurableRuntime.room_runtime_status("team")

    declaration = RoomDeclaration.new!(%{room_id: "team", definition_key: "team"})
    assert {:ok, ^declaration} = Memory.insert_room_declaration(@storage, declaration)

    assert {:error,
            {:reconcile_failed, 1,
             %{
               declaration_errors: %{room: {:duplicate_declaration, :room, "team"}},
               rooms: [%{id: "team", source: :startup, state: :running, pid: ^room}]
             }}} = DurableRuntime.reconcile_runtime()
  end

  test "storage failures while refreshing declarations are reported per kind" do
    connection = ConnectionDeclaration.new!(%{account_id: "support", definition_key: "provider"})
    assert {:ok, ^connection} = Memory.insert_connection(@storage, connection)

    start_runtime(ControlledRuntime, [])

    assert {:ok, %{healthy: true, connections: [%{id: "support", state: :running}]}} =
             ControlledRuntime.runtime_status()

    Agent.update(@control, fn _ -> [:list_room_declarations, :list_connections] end)

    assert {:error,
            {:reconcile_failed, 2,
             %{
               declaration_errors: %{room: :storage_down, connection: :storage_down},
               connections: [%{id: "support", state: :running}]
             }}} = ControlledRuntime.reconcile_runtime()

    Agent.update(@control, fn _ -> [] end)
    assert {:ok, %{healthy: true, declaration_errors: errors}} = ControlledRuntime.reconcile_runtime()
    assert errors == %{}
  end

  test "storage failures while loading declarations fail startup" do
    Process.flag(:trap_exit, true)
    Agent.update(@control, fn _ -> [:list_connections] end)

    assert {:error, {:shutdown, {:failed_to_start_child, Jido.Chat.Runtime.Manager, :storage_down}}} =
             ControlledRuntime.start_link(reconcile_interval: :infinity)
  end

  test "a binding lookup failure marks only that durable account as an error" do
    connection = ConnectionDeclaration.new!(%{account_id: "support", definition_key: "provider"})
    assert {:ok, ^connection} = Memory.insert_connection(@storage, connection)
    Agent.update(@control, fn _ -> [:list_bindings] end)

    start_runtime(ControlledRuntime, rooms: [{"team", Team}])

    assert {:ok, %{state: :error, error: :storage_down, pid: nil}} =
             ControlledRuntime.managed_connection_status("support")

    assert {:ok, %{state: :running}} = ControlledRuntime.room_runtime_status("team")
  end

  test "storage without durable connection support runs with startup declarations only" do
    start_runtime(LinksOnlyRuntime, connections: [{"support", Account}])

    assert {:ok, %{healthy: true, connections: [%{id: "support", source: :startup, state: :running}]}} =
             LinksOnlyRuntime.runtime_status()
  end

  test "a different Agent at a declared account Address is not adopted" do
    assert {:ok, _ref, foreign} = Runtime.start_connection("support", OtherAccount)

    start_runtime(Runtime, connections: [{"support", Account}])

    assert {:ok, %{state: :error, error: :address_in_use, pid: nil}} =
             Runtime.managed_connection_status("support")

    assert Process.alive?(foreign)
  end

  test "a live account with outdated durable configuration is replaced" do
    assert {:ok, ref, stale} = DurableRuntime.start_connection("support", Account)
    monitor = Process.monitor(stale)

    connection =
      ConnectionDeclaration.new!(%{
        account_id: "support",
        definition_key: "provider",
        settings: %{"poll_interval" => 250}
      })

    assert {:ok, ^connection} = Memory.insert_connection(@storage, connection)

    start_runtime(DurableRuntime, [])

    assert_receive {:DOWN, ^monitor, :process, ^stale, _reason}, 1_000

    assert {:ok, %{state: :running, pid: replacement, ref: ^ref}} =
             DurableRuntime.managed_connection_status("support")

    refute replacement == stale
    %Jido.AgentServer.Snapshot{agent: agent} = Jido.AgentServer.snapshot(replacement)
    [plugin] = Enum.filter(agent.plugins, &(&1.provider == Jido.Chat.Plugin))
    [chat_connection] = plugin.data.connections
    assert chat_connection.client.config[:poll_interval] == 250
  end

  defp start_runtime(runtime, opts) do
    start_supervised!({runtime, Keyword.put_new(opts, :reconcile_interval, :infinity)})
  end

  defp await_manager(runtime, previous, attempts \\ 100)
  defp await_manager(_runtime, _previous, 0), do: flunk("manager did not restart")

  defp await_manager(runtime, previous, attempts) do
    case Process.whereis(RuntimeSupervisor.manager_name(runtime)) do
      pid when is_pid(pid) and pid != previous ->
        pid

      _other ->
        Process.sleep(10)
        await_manager(runtime, previous, attempts - 1)
    end
  end
end
