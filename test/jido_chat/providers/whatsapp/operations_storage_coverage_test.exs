defmodule Jido.Chat.WhatsApp.OperationsCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat
  alias Jido.Chat.Client
  alias Jido.Chat.WhatsApp.{Adapter, MessageFormatter, TestTransport}
  alias Jido.Chat.WhatsApp.Storage.Temporary

  @room "15551234567@s.whatsapp.net"

  defmodule FaultyTransport do
    @moduledoc false
    # Deliberately omits user_phone/2 so get_user is unsupported.
    def resolve_conn(opts), do: {:ok, Keyword.get(opts, :conn, self())}

    def send_text(conn, _jid, "raise", _opts) do
      send(conn, :send_text_called)
      raise "transport crashed"
    end

    def send_text(conn, _jid, "throw", _opts) do
      send(conn, :send_text_called)
      throw(:transport_threw)
    end

    def send_text(conn, _jid, "nil id", _opts) do
      send(conn, :send_text_called)
      {:ok, nil}
    end
  end

  defp client(transport \\ TestTransport) do
    Client.new!(Adapter,
      id: "whatsapp-#{System.unique_integer([:positive])}",
      config: [profile: "p"],
      transport: transport
    )
  end

  defp private(extra \\ []), do: [options: [conn: self()] ++ extra]

  defp failure({:error, %Chat.Error{signal: signal}}), do: signal.data

  describe "provider failures after the transport was called" do
    test "a raising transport is reported as an unknown provider failure" do
      data = failure(Chat.send_text(client(FaultyTransport), @room, "raise", private()))

      assert_receive :send_text_called
      assert data["code"] == "provider_failure"
      assert data["outcome"] == "unknown"
      assert data["operation"] == "jido.chat.command.send_message"
    end

    test "a throwing transport is reported as an unknown provider failure" do
      data = failure(Chat.send_text(client(FaultyTransport), @room, "throw", private()))

      assert_receive :send_text_called
      assert data["code"] == "provider_failure"
      assert data["outcome"] == "unknown"
    end

    test "a send without a message id is an invalid provider result" do
      assert {:error, %Chat.Error{code: :invalid_provider_result, signal: signal}} =
               Chat.send_text(client(FaultyTransport), @room, "nil id", private())

      assert_receive :send_text_called
      assert signal.data["code"] == "invalid_provider_result"
      assert signal.data["outcome"] == "unknown"
    end
  end

  test "get_user is unsupported and not attempted when the transport cannot resolve phones" do
    value = client(FaultyTransport)

    request =
      Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.GetUser, %{
        "client_id" => value.id,
        "request_id" => "user-1",
        "user_id" => @room
      })

    assert {:error, %Chat.Error{code: :unsupported, signal: signal}} = Chat.execute(value, request, private())
    assert signal.data["code"] == "unsupported"
    assert signal.data["outcome"] == "not_attempted"
  end

  test "open_dm returns a direct conversation for a bare phone number" do
    value = client()

    request =
      Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.OpenDm, %{
        "client_id" => value.id,
        "request_id" => "dm-1",
        "user_id" => "15550009999"
      })

    assert {:ok, opened} = Chat.execute(value, request)
    assert opened.data["result"] == %{"id" => "15550009999@s.whatsapp.net", "kind" => "direct"}
  end

  test "typing states map recording, paused, and stop to WhatsApp chat states" do
    value = client()

    assert {:ok, _} = Chat.start_typing(value, @room, private(status: :recording))
    assert_receive {:send_chatstate, _, @room, :recording}

    assert {:ok, _} = Chat.start_typing(value, @room, private(status: "paused"))
    assert_receive {:send_chatstate, _, @room, :paused}

    assert {:ok, _} = Chat.start_typing(value, @room, private(action: "stop"))
    assert_receive {:send_chatstate, _, @room, :paused}

    assert {:ok, _} = Chat.start_typing(value, @room, private(action: "recording"))
    assert_receive {:send_chatstate, _, @room, :recording}
  end

  describe "requests rejected before provider I/O" do
    test "a stream without visible text sends nothing" do
      data = failure(Chat.stream_text(client(), @room, [" ", "\n"], private()))

      assert data["code"] == "provider_failure"
      assert data["operation"] == "jido.chat.command.stream_text"
      refute_receive {:send_text, _, _, _, _}
    end

    test "invalid private send options send nothing" do
      data = failure(Chat.send_text(client(), @room, "hi", private(seconds: "not-a-number")))

      assert data["code"] == "provider_failure"
      refute_receive {:send_text, _, _, _, _}
    end

    test "a file reference source is not uploaded" do
      value = client()
      source = %{"id" => "file-1", "client_id" => value.id, "kind" => "file"}
      data = failure(Chat.send_file(value, @room, source, private()))

      assert data["code"] == "provider_failure"
      assert data["operation"] == "jido.chat.command.send_file"
      refute_receive {:send_media, _, _, _, _, _}
    end

    test "an unresolvable media token is not downloaded" do
      value = client()
      reference = %{"client_id" => value.id, "kind" => "media", "id" => "whatsapp://media/v1/unknown"}
      data = failure(Chat.download_file(value, reference, private()))

      assert data["code"] == "provider_failure"
      assert data["operation"] == "jido.chat.query.download_file"
      refute_receive {:download_media, _}
    end

    test "a non-media resource reference is not downloaded" do
      value = client()
      reference = %{"client_id" => value.id, "kind" => "file", "id" => "whatsapp://media/v1/test-reference"}
      data = failure(Chat.download_file(value, reference, private()))

      assert data["code"] == "provider_failure"
      refute_receive {:download_media, _}
    end
  end

  describe "markdown formatting" do
    test "hard line breaks become newlines" do
      assert MessageFormatter.render("first  \nsecond", :markdown) == "first\nsecond"
    end

    test "links and images without a destination keep only their label" do
      assert MessageFormatter.render("[label]()", :markdown) == "label"
      assert MessageFormatter.render("![alt text]()", :markdown) == "alt text"
    end

    test "tables become labeled rows, and header-only tables a single line" do
      assert MessageFormatter.render("| a | b |\n|---|---|\n| 1 | 2 |", "markdown") == "- a: 1; b: 2"
      assert MessageFormatter.render("| a | b |\n|---|---|", :markdown) == "a | b"
    end
  end

  describe "temporary storage" do
    test "lists, deletes, and clears keys within its single profile" do
      pid = start_supervised!({Temporary, profile: "one"})

      assert :ok = Temporary.put(pid, "one", :session, "b", "2")
      assert :ok = Temporary.put(pid, "one", :session, "a", "1")
      assert :ok = Temporary.put(pid, "one", :creds, :self, "creds")
      assert {:ok, ["one"]} = Temporary.list_profiles(pid)

      assert {:ok, keys} = Temporary.list_keys(pid, "one", :session)
      assert Enum.sort(keys) == ["a", "b"]
      assert {:ok, [:self]} = Temporary.list_keys(pid, "one", "creds")

      assert :ok = Temporary.delete(pid, "one", :session, "a")
      assert :error = Temporary.get(pid, "one", :session, "a")
      assert {:ok, ["b"]} = Temporary.list_keys(pid, "one", :session)

      assert :ok = Temporary.clear(pid, "one")
      assert {:ok, []} = Temporary.list_keys(pid, "one", :session)
      assert :error = Temporary.get(pid, "one", :creds, :self)
      assert %{} == Temporary.freeze(pid)
    end
  end
end

defmodule Jido.Chat.WhatsApp.StorageCoverageTest do
  use ExUnit.Case, async: false

  alias Jido.Chat.WhatsApp.Storage.{Mnesia, Request, Split}

  @table :jido_chat_whatsapp_sessions

  setup do
    start_supervised!(Mnesia)
    host = :ets.new(:storage_coverage_host, [:set, :public])
    %{host: host}
  end

  defp encode(term), do: term |> :erlang.term_to_binary() |> Base.encode64()

  defp split(binding, host, opts \\ []),
    do: Split.new(Split.binding_options(binding, Keyword.put(opts, :sink_mfa, {__MODULE__, :host, [host]})))

  # A trusted host sink backed by ETS: {binding, namespace, key} => value.
  def host(host, %Request{binding: binding, request: request}, _opts) do
    send_log(host, request)

    cond do
      :ets.member(host, {:deny, binding}) ->
        {:error, :unauthorized}

      request[:namespace] == "__binding_check__" ->
        {:ok, []}

      true ->
        durable(host, binding, request)
    end
  end

  defp durable(host, binding, %{op: :get, namespace: ns, key: key}) do
    case :ets.lookup(host, {binding, ns, key}) do
      [{_, value}] -> {:ok, value}
      [] -> :error
    end
  end

  defp durable(host, binding, %{op: :put, namespace: ns, key: key, value: value}),
    do: :ets.insert(host, {{binding, ns, key}, value}) && :ok

  defp durable(host, binding, %{op: :delete, namespace: ns, key: key}),
    do: :ets.delete(host, {binding, ns, key}) && :ok

  defp durable(host, binding, %{op: :list_keys, namespace: ns}),
    do: {:ok, :ets.select(host, [{{{binding, ns, :"$1"}, :_}, [], [:"$1"]}])}

  defp durable(host, binding, %{op: :delete_namespace, namespace: ns}) do
    if :ets.member(host, {:fail_namespace, ns}) do
      {:error, :namespace_failed}
    else
      :ets.match_delete(host, {{binding, ns, :_}, :_})
      :ok
    end
  end

  defp send_log(host, request), do: :ets.insert(host, {{:log, System.unique_integer([:monotonic])}, request})

  defp logged(host, op) do
    host
    |> :ets.match_object({{:log, :_}, :_})
    |> Enum.sort()
    |> Enum.map(&elem(&1, 1))
    |> Enum.filter(&(&1.op == op))
  end

  describe "Split" do
    test "durable records round-trip through the host sink", %{host: host} do
      state = split(:durable, host)

      assert :ok = Split.put(state, state.profile, :creds, :self, %{noise: "key"})

      assert :ets.lookup(host, {:durable, "creds", encode(:self)}) == [
               {{:durable, "creds", encode(:self)}, encode(%{noise: "key"})}
             ]

      assert {:ok, %{noise: "key"}} = Split.get(state, state.profile, :creds, :self)
      assert {:ok, [:self]} = Split.list_keys(state, state.profile, :creds)
      assert {:ok, [state.profile]} == Split.list_profiles(state)

      assert :ok = Split.delete(state, state.profile, :creds, :self)
      assert :error = Split.get(state, state.profile, :creds, :self)
      assert {:ok, []} = Split.list_keys(state, state.profile, :creds)
    end

    test "volatile namespaces stay in RAM and never reach host records", %{host: host} do
      state = split(:volatile, host)

      assert :ok = Split.put(state, state.profile, :session, {"peer", 1}, "ratchet")
      assert {:ok, encode("ratchet")} == Mnesia.get(state.volatile, state.profile, "session", encode({"peer", 1}))
      assert :ets.match_object(host, {{:volatile, :_, :_}, :_}) == []
      assert {:ok, [{"peer", 1}]} = Split.list_keys(state, state.profile, :session)

      assert :ok = Split.delete(state, state.profile, :session, {"peer", 1})
      assert :error = Split.get(state, state.profile, :session, {"peer", 1})
      assert {:ok, []} = Split.list_keys(state, state.profile, :session)
    end

    test "another profile is rejected without host access", %{host: host} do
      state = split(:owner, host)

      assert {:error, :invalid_profile} = Split.get(state, "someone-else", :creds, :self)
      assert {:error, :invalid_profile} = Split.delete(state, "someone-else", :session, "peer")
      assert logged(host, :get) == []
    end

    test "undecodable host keys and values are invalid state", %{host: host} do
      state = split(:corrupt, host)
      corrupt = Base.encode64(<<131, 255, 0>>)
      :ets.insert(host, {{:corrupt, "creds", corrupt}, corrupt})

      assert {:error, :invalid_state} = Split.list_keys(state, state.profile, :creds)

      :ets.insert(host, {{:corrupt, "creds", encode(:self)}, corrupt})
      assert {:error, :invalid_state} = Split.get(state, state.profile, :creds, :self)
    end

    test "a non-list volatile namespace configuration fails reads as invalid state", %{host: host} do
      state = split(:misconfigured, host, volatile_namespaces: :invalid)
      assert {:error, :invalid_state} = Split.get(state, state.profile, :creds, :self)
    end

    test "prepare removes durable copies of volatile namespaces only", %{host: host} do
      state = split(:prepare, host)

      for {ns, key} <- [{"session", "a"}, {"sender_key", "b"}, {"creds", "c"}],
          do: :ets.insert(host, {{:prepare, ns, key}, "value"})

      assert :ok = Split.prepare(state)
      assert Enum.map(logged(host, :delete_namespace), & &1.namespace) == ["session", "sender_key"]
      assert :ets.match_object(host, {{:prepare, :_, :_}, :_}) == [{{:prepare, "creds", "c"}, "value"}]
    end

    test "prepare stops at the first failed namespace deletion", %{host: host} do
      state = split(:halt, host)
      :ets.insert(host, {{:halt, "sender_key", "b"}, "value"})
      :ets.insert(host, {{:fail_namespace, "session"}, true})

      assert {:error, :namespace_failed} = Split.prepare(state)
      assert Enum.map(logged(host, :delete_namespace), & &1.namespace) == ["session"]
      assert :ets.lookup(host, {:halt, "sender_key", "b"}) == [{{:halt, "sender_key", "b"}, "value"}]
    end

    test "an unauthorized binding cannot prepare or touch RAM records", %{host: host} do
      state = split(:denied, host)
      :ets.insert(host, {{:deny, :denied}, true})

      assert {:error, :unauthorized} = Split.prepare(state)
      assert logged(host, :delete_namespace) == []
      assert {:error, :unauthorized} = Split.put(state, state.profile, :session, "peer", "ratchet")
      assert :error = Mnesia.get(state.volatile, state.profile, "session", encode("peer"))
      assert {:error, :unauthorized} = Split.list_profiles(state)
    end

    test "durable_records drops the default volatile namespaces" do
      records = %{{:session, "a"} => 1, {"sender_key", "b"} => 2, {:creds, :self} => 3}
      assert Split.durable_records(records) == %{{:creds, :self} => 3}
    end
  end

  describe "Mnesia" do
    setup do
      %{store: Mnesia.new(scope: make_ref())}
    end

    test "non-binary values are stored and sized as terms", %{store: store} do
      assert :ok = Mnesia.put(store, "p", :session, "key", %{nested: [1, 2, 3]})
      assert {:ok, %{nested: [1, 2, 3]}} = Mnesia.get(store, "p", :session, "key")
    end

    test "malformed seeds are rejected without writing or marking the scope", %{store: store} do
      assert {:error, :invalid_request} = Mnesia.seed(store, "p", %{:not_an_address => "value"})
      assert {:error, :invalid_request} = Mnesia.seed(store, "p", [{{:session, "key"}, "value"}])
      assert {:ok, []} = Mnesia.list_keys(store, "p", :session)
      assert {:ok, []} = Mnesia.list_profiles(store)

      assert :ok = Mnesia.seed(store, "p", %{{:session, "key"} => "value"})
      assert {:ok, "value"} = Mnesia.get(store, "p", :session, "key")
    end

    test "process status redacts the owner state" do
      owner = Process.whereis(Mnesia)
      {:ok, token} = Mnesia.watch()
      status = inspect(:sys.get_status(owner))

      assert status =~ ":redacted"
      refute status =~ "watchers"
      refute status =~ inspect(elem(token, 1))
      assert :ok = Mnesia.unwatch()
    end

    test "a dead watcher's subscription is dropped" do
      owner = Process.whereis(Mnesia)
      parent = self()

      watcher =
        spawn(fn ->
          send(parent, {:watched, Mnesia.watch()})
          receive do: (:stop -> :ok)
        end)

      assert_receive {:watched, {:ok, _}}
      assert Map.values(:sys.get_state(owner).watchers) == [watcher]

      ref = Process.monitor(watcher)
      send(watcher, :stop)
      assert_receive {:DOWN, ^ref, :process, ^watcher, _}

      assert :sys.get_state(owner).watchers == %{}
      {:monitors, monitors} = Process.info(owner, :monitors)
      refute {:process, watcher} in monitors
    end

    test "table loss notifies watchers, refuses subscriptions, and recovers empty", %{store: store} do
      assert :ok = Mnesia.put(store, "p", :session, "key", "value")
      assert {:ok, token} = Mnesia.watch()

      assert {:atomic, :ok} = :mnesia.delete_table(@table)
      assert_receive {:whatsapp_storage_down, ^token}, 1_000
      recovered = await_new_generation(token)

      # Reconcile just ran, so the next periodic reconcile is ~100ms away.
      assert {:atomic, :ok} = :mnesia.delete_table(@table)
      assert {:error, :storage_unavailable} = Mnesia.watch()
      assert {:error, :storage_unavailable} = Mnesia.ready()

      await_new_generation(recovered)
      fresh = Mnesia.new(scope: store.scope)
      refute Mnesia.current?(token)
      assert {:error, :storage_unavailable} = Mnesia.get(store, "p", :session, "key")
      assert :error = Mnesia.get(fresh, "p", :session, "key")
    end
  end

  # The owner rebuilds the table on its periodic reconcile.
  defp await_new_generation(old) do
    Jido.Chat.Await.until(Mnesia, fn ->
      case Mnesia.ready() do
        {:ok, token} when token != old -> token
        _ -> false
      end
    end)
  end
end
