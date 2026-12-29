defmodule Jido.Chat.WhatsApp.ManagedStorageTest do
  use ExUnit.Case, async: false

  alias Jido.Chat.WhatsApp.ConnectionWorker
  alias Jido.Chat.WhatsApp.Storage.Mnesia

  defmodule FailingTransport do
    def connect(config, _) do
      send(config.observer, {:connect_attempt, config.profile})
      {:error, :connection_failed}
    end
  end

  setup do
    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    %{store: Mnesia.new(scope: make_ref()), other: Mnesia.new(scope: make_ref())}
  end

  test "isolates profiles and host scopes and preserves state after client exit", ctx do
    assert :ok = Mnesia.put(ctx.store, "one", :session, "key", "value")
    assert {:ok, "value"} = Mnesia.get(ctx.store, "one", :session, "key")
    assert :error = Mnesia.get(ctx.store, "two", :session, "key")
    assert :error = Mnesia.get(ctx.other, "one", :session, "key")
    assert {:ok, ["key"]} = Mnesia.list_keys(ctx.store, "one", :session)
    assert {:ok, ["one"]} = Mnesia.list_profiles(ctx.store)
  end

  test "seeding is atomic and cannot resurrect cleared records", %{store: store} do
    snapshot = %{{:session, "key"} => "initial"}
    assert :ok = Mnesia.seed(store, "one", snapshot)
    assert :ok = Mnesia.put(store, "one", :session, "key", "advanced")
    assert :ok = Mnesia.seed(store, "one", snapshot)
    assert {:ok, "advanced"} = Mnesia.get(store, "one", :session, "key")
    assert :ok = Mnesia.clear(store, "one")
    assert :ok = Mnesia.seed(store, "one", snapshot)
    assert :error = Mnesia.get(store, "one", :session, "key")
  end

  test "bounds writes and rolls back oversized seeds", %{store: store} do
    assert {:error, :invalid_request} = Mnesia.put(store, "one", :session, "key", String.duplicate("v", 65))
    snapshot = Map.new(1..10, &{{:session, to_string(&1)}, String.duplicate("v", 60)})
    assert {:error, :storage_full} = Mnesia.seed(store, "one", snapshot)
    assert {:ok, []} = Mnesia.list_keys(store, "one", :session)
    assert :ok = Mnesia.seed(store, "one", %{{:session, "key"} => "ok"})
  end

  test "explicit owner replacement retains records but fences old handles", %{store: store} do
    assert :ok = Mnesia.put(store, "one", :session, "key", "value")
    assert {:ok, token} = Mnesia.watch()
    stop_supervised!(Mnesia)
    refute Mnesia.current?(token)
    assert {:error, :storage_unavailable} = Mnesia.get(store, "one", :session, "key")
    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    assert {:error, :storage_unavailable} = Mnesia.get(store, "one", :session, "key")
    fresh = Mnesia.new(scope: store.scope)
    assert {:ok, "value"} = Mnesia.get(fresh, "one", :session, "key")
  end

  test "backend loss pauses only managed connections and recovers without worker restart" do
    managed = worker(:managed, {Mnesia, scope: :managed})
    other = worker(:other, nil)
    assert_receive {:connected, "managed", old_connection}
    %{attempt_id: old_attempt} = ConnectionWorker.status(managed)
    stop_supervised!(Mnesia)
    assert_receive {:lifecycle, %{profile: "managed", status: :failed, qr: nil}}
    assert %{status: :failed} = ConnectionWorker.status(managed)
    assert Process.alive?(other)
    assert {:error, :storage_unavailable} = ConnectionWorker.logout(managed)
    retry_storage_now(managed)
    refute_received {:connected, "managed", _}
    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    retry_storage_now(managed)
    assert_receive {:connected, "managed", connection}
    refute connection == old_connection
    assert Process.alive?(managed)
    send(connection, {:amarula, :connection_update, %{qr: "fresh"}})
    assert_receive {:lifecycle, %{profile: "managed", status: :pairing, qr: "fresh"}}
    send(managed, {:transport_event, old_attempt, :connection_update, %{qr: "stale"}})
    assert %{qr: "fresh", attempt_id: attempt} = ConnectionWorker.status(managed)
    refute attempt == old_attempt
  end

  test "starting while storage is absent stays responsive and connects when ready" do
    stop_supervised!(Mnesia)
    managed = worker(:late, {Mnesia, scope: :late})
    assert %{status: :failed} = ConnectionWorker.status(managed)
    assert {:error, :storage_unavailable} = ConnectionWorker.reconnect(managed)
    retry_storage_now(managed)
    refute_received {:connected, "late", _}
    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    retry_storage_now(managed)
    assert_receive {:connected, "late", _}
    assert Process.alive?(managed)
  end

  test "logged-out listener stays logged out when a sibling recovers from storage replacement" do
    managed = worker(:logged_out, {Mnesia, scope: :logged_out})
    sibling = worker(:sibling, {Mnesia, scope: :sibling})
    assert_receive {:connected, "logged_out", _}
    assert_receive {:connected, "sibling", old_sibling_connection}

    assert :ok = ConnectionWorker.logout(managed)
    assert %{status: :logged_out} = ConnectionWorker.status(managed)
    {:monitors, monitors} = Process.info(Process.whereis(Mnesia), :monitors)
    refute {:process, managed} in monitors

    stop_supervised!(Mnesia)
    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    retry_storage_now(sibling)
    assert_receive {:connected, "sibling", new_sibling_connection}
    refute new_sibling_connection == old_sibling_connection
    assert Process.alive?(sibling)
    assert %{status: :logged_out} = ConnectionWorker.status(managed)
    refute_received {:connected, "logged_out", _}
    refute_retry_scheduled(managed)

    assert :ok = ConnectionWorker.reconnect(managed)
    assert_receive {:connected, "logged_out", _}
    {:monitors, monitors} = Process.info(Process.whereis(Mnesia), :monitors)
    assert {:process, managed} in monitors

    stop_supervised!(Mnesia)
    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    retry_storage_now(managed)
    assert_receive {:connected, "logged_out", _}
  end

  test "explicit reconnect after logout waits for unavailable storage" do
    managed = worker(:resume, {Mnesia, scope: :resume})
    assert_receive {:connected, "resume", _}
    assert :ok = ConnectionWorker.logout(managed)
    stop_supervised!(Mnesia)

    assert {:error, :storage_unavailable} = ConnectionWorker.reconnect(managed)
    retry_storage_now(managed)
    refute_received {:connected, "resume", _}

    start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    retry_storage_now(managed)
    assert_receive {:connected, "resume", _}
  end

  test "watch and unwatch are idempotent and permit resubscription" do
    owner = Process.whereis(Mnesia)
    assert {:ok, token} = Mnesia.watch()
    assert {:ok, ^token} = Mnesia.watch()
    {:monitors, monitors} = Process.info(owner, :monitors)
    assert Enum.count(monitors, &(&1 == {:process, self()})) == 1

    assert :ok = Mnesia.unwatch()
    assert :ok = Mnesia.unwatch()
    {:monitors, monitors} = Process.info(owner, :monitors)
    refute {:process, self()} in monitors

    assert {:ok, ^token} = Mnesia.watch()
    {:monitors, monitors} = Process.info(owner, :monitors)
    assert Enum.count(monitors, &(&1 == {:process, self()})) == 1
  end

  test "a failed connect after storage recovery stops retrying and keeps no subscription" do
    stop_supervised!(Mnesia)
    managed = worker(:failing, {Mnesia, scope: :failing}, FailingTransport)
    assert %{status: :failed} = ConnectionWorker.status(managed)
    assert_receive {:lifecycle, %{profile: "failing", event: :storage_unavailable}}

    storage = start_supervised!({Mnesia, max_value_bytes: 64, max_scope_bytes: 200})
    retry_storage_now(managed)

    assert_receive {:connect_attempt, "failing"}
    assert_receive {:lifecycle, %{profile: "failing", event: :error, status: :failed}}
    # Repeated linked-device connects risk an account ban, so there is no retry loop.
    assert %{status: :failed} = ConnectionWorker.status(managed)
    refute_received {:connect_attempt, "failing"}
    refute_retry_scheduled(managed)
    assert Process.alive?(managed)
    {:monitors, monitors} = Process.info(storage, :monitors)
    assert Enum.count(monitors, &(&1 == {:process, managed})) == 0
  end

  test "literal match-pattern atoms cannot clear another host scope" do
    first = Mnesia.new(scope: :_)
    other = Mnesia.new(scope: :other)
    assert :ok = Mnesia.put(first, "one", :session, "key", "one")
    assert :ok = Mnesia.put(other, "one", :session, "key", "other")
    assert :ok = Mnesia.clear(first, "one")
    assert {:ok, "other"} = Mnesia.get(other, "one", :session, "key")
  end

  test "configuration is explicit and duplicate or invalid starts cannot replace it" do
    assert {:error, :invalid_storage_configuration} = Mnesia.start_link(max_value_bytes: 0)
    assert {:error, :invalid_storage_configuration} = Mnesia.start_link(unknown: true)
    assert {:error, {:already_started, pid}} = Mnesia.start_link([])
    assert pid == Process.whereis(Mnesia)
    stop_supervised!(Mnesia)
    assert {:error, :storage_unavailable} = Mnesia.ready()
    assert {:error, :storage_unavailable} = Mnesia.put(Mnesia.new(scope: :absent), "one", :session, "key", "value")
    refute Process.whereis(Mnesia)
  end

  def connect(config, _) do
    send(config.observer, {:connected, config.profile, self()})
    {:ok, self()}
  end

  def lifecycle(observer, payload, _),
    do: send(observer, {:lifecycle, payload})

  def stop(_, _), do: :ok
  def logout(_, _), do: :ok
  def sink(_, _), do: :ok
  def discard(_, _, _), do: :ok

  # Runs the worker's pending readiness retry now instead of waiting for its
  # timer. Connects run inside the worker, so the status call delivers any connect.
  defp retry_storage_now(worker) do
    # When the worker's own timer already fired, its retry has already run.
    with %{storage_retry: token} when is_reference(token) <- :sys.get_state(worker),
         do: send(worker, {:retry_storage, token})

    ConnectionWorker.status(worker)
  end

  defp refute_retry_scheduled(worker), do: assert(%{storage_retry: nil} = :sys.get_state(worker))

  defp worker(id, storage, transport \\ __MODULE__) do
    client =
      Jido.Chat.Client.new!(Jido.Chat.WhatsApp.Adapter,
        id: "managed-#{System.unique_integer([:positive])}",
        config: [profile: to_string(id)],
        transport: transport
      )

    start_supervised!(
      {ConnectionWorker,
       client: client,
       transport: transport,
       admission_mfa: {__MODULE__, :discard, [self()]},
       lifecycle_mfa: {__MODULE__, :lifecycle, [self()]},
       config: %{profile: to_string(id), storage: storage, observer: self()}},
      id: id,
      restart: :temporary
    )
  end
end
