defmodule Jido.Chat.Slack.SourceContractTest do
  use Covenant.Case, component: "jido_chat_slack.source", async: false
  @moduletag capture_log: true

  import ExUnit.CaptureLog
  import Jido.Chat.Slack.ContractFixtures
  alias Jido.Chat.Slack.{AgentFixture, InteractionResponse, SocketModeWorker, Source, Webhook}
  alias Jido.Chat.Slack.ContractFixtures.{OpenClient, SocketClient}

  defp sensor(c, opts \\ []) do
    options = [
      open_client: OpenClient,
      open_client_opts: [test_pid: self()],
      socket_client: SocketClient,
      socket_client_opts: [test_pid: self()],
      reconnect_interval_ms: Keyword.get(opts, :reconnect_interval_ms, 250)
    ]

    sensor =
      start_supervised!(
        {Jido.Chat.Sensor,
         client: c,
         source: Source,
         emit: "jido.chat.**",
         rooms: ["C1"],
         dispatch: {:pid, target: self()},
         options: Keyword.merge(options, Keyword.get(opts, :options, []))}
      )

    assert_receive {:opened, _}, 1_000
    assert_receive {:socket, socket, worker}, 1_000
    {sensor, socket, worker}
  end

  defp frame(worker, socket, envelope), do: send(worker, {:socket_mode, socket, {:text, Jason.encode!(envelope)}})

  def reject(_payload, _opts), do: {:error, :rejected}
  def crash(_payload, _opts), do: raise("private-response sink failure")

  @tag obligation: "jido_chat_slack.source.I1"
  test "the Source is push mode, declares only admitted facts and is keyed by a hashed app token" do
    c = client()
    assert Source.mode() == :push
    assert Source.signal_types() == Enum.map(Jido.Chat.Slack.event_definitions(), & &1.type())
    assert length(Source.signal_types()) == 14
    assert Source.key(c, []) == :crypto.hash(:sha256, c.credentials.app_token)
    refute Source.key(c, []) == Source.key(%{c | credentials: %{app_token: "xapp-other"}}, [])
    refute inspect(Source.key(c, [])) =~ c.credentials.app_token
    assert Source.key(%{c | credentials: %{bot_token: "xoxb"}}, []) == nil
    assert {:error, :missing_app_token} = Source.start_link(%{c | credentials: %{}}, self(), [])

    {_sensor, socket, worker} = sensor(c)
    frame(worker, socket, envelope("E1"))
    assert_receive {:signal, %{type: "jido.chat.message.received"}}
    assert_receive {:ack, ^socket, _}
    refute_received {:send_message, _, _, _, _}
  end

  @tag obligation: "jido_chat_slack.source.I2"
  test "the envelope is acknowledged after admission, duplicates are suppressed and filtered rooms are acked" do
    {_sensor, socket, worker} = sensor(client())

    frame(worker, socket, envelope("E1"))
    assert_receive first
    assert {:signal, %{type: "jido.chat.message.received", data: %{"room_id" => "C1"}}} = first
    assert_receive {:ack, ^socket, ack}
    assert ack == %{"envelope_id" => "E1"}

    frame(worker, socket, %{envelope("E1") | "envelope_id" => "E1-retry"})
    assert_receive {:ack, ^socket, %{"envelope_id" => "E1-retry"}}
    refute_received {:signal, _}

    other_room = Map.put(envelope("E2", %{"channel" => "C9"}), "accepts_response_payload", true)
    frame(worker, socket, other_room)
    assert_receive {:ack, ^socket, ack}
    assert ack == %{"envelope_id" => "E2"}
    refute_received {:signal, _}
  end

  @tag obligation: "jido_chat_slack.source.I3"
  test "rejected input is not acknowledged and sessions recover with a fresh connection" do
    for sink <- [:reject, :crash] do
      {:ok, worker} =
        SocketModeWorker.start_link(
          app_token: "xapp-test",
          sink_mfa: {__MODULE__, sink, []},
          open_client: OpenClient,
          open_client_opts: [test_pid: self()],
          socket_client: SocketClient,
          socket_client_opts: [test_pid: self()],
          reconnect_interval_ms: 10
        )

      assert_receive {:opened, "xapp-test"}
      assert_receive {:socket, socket, ^worker}

      frame(worker, socket, envelope("E-#{sink}"))
      refute_receive {:ack, _, _}, 50
      assert Process.alive?(worker)

      send(worker, {:socket_mode, socket, {:disconnected, :closed}})
      assert_receive {:opened, "xapp-test"}, 1_000
      assert_receive {:socket, fresh, ^worker}, 1_000
      refute fresh == socket

      frame(worker, socket, %{"envelope_id" => "stale", "type" => "events_api"})
      frame(worker, fresh, %{"envelope_id" => "fresh", "type" => "events_api"})
      assert_receive {:ack, ^fresh, %{"envelope_id" => "fresh"}}
      refute_received {:ack, _, %{"envelope_id" => "stale"}}

      Process.exit(fresh, :kill)
      assert_receive {:socket, newest, ^worker}, 1_000
      GenServer.stop(worker)
      refute Process.alive?(worker)
      refute_received {:ack, ^newest, _}
    end

    # The default WebSockex socket closes itself when its worker stops.
    {:ok, listener} = :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])
    {:ok, {_, port}} = :inet.sockname(listener)

    peer =
      Task.async(fn ->
        {:ok, tcp} = :gen_tcp.accept(listener, 2_000)
        key = upgrade_key(tcp)
        accept = :crypto.hash(:sha, key <> "258EAFA5-E914-47DA-95CA-C5AB0DC85B11") |> Base.encode64()
        :ok = :inet.setopts(tcp, packet: :raw)

        :ok =
          :gen_tcp.send(
            tcp,
            "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: #{accept}\r\n\r\n"
          )

        {:ok, <<_::4, opcode::4, _::binary>>} = :gen_tcp.recv(tcp, 0, 3_000)
        opcode
      end)

    {:ok, worker} =
      SocketModeWorker.start_link(
        app_token: "xapp-test",
        sink_mfa: {__MODULE__, :accept, []},
        open_client: OpenClient,
        open_client_opts: [test_pid: self(), url: "ws://127.0.0.1:#{port}/socket"],
        socket_client: Jido.Chat.Slack.SocketMode.WebSockexClient,
        socket_client_opts: []
      )

    assert_receive {:opened, "xapp-test"}
    GenServer.stop(worker)
    assert Task.await(peer, 5_000) == 8
    :gen_tcp.close(listener)
  end

  defp upgrade_key(tcp, key \\ nil) do
    case :gen_tcp.recv(tcp, 0, 2_000) do
      {:ok, {:http_header, _, _, name, value}} ->
        key = if String.downcase(to_string(name)) == "sec-websocket-key", do: value, else: key
        upgrade_key(tcp, key)

      {:ok, {:http_request, _, _, _}} ->
        upgrade_key(tcp, key)

      {:ok, :http_eoh} ->
        key
    end
  end

  @tag obligation: "jido_chat_slack.source.I4"
  test "responses, signatures and url_verification go through explicit host helpers" do
    options = [%{"text" => %{"type" => "plain_text", "text" => "One"}, "value" => "1"}]
    builder = fn %{mode: :socket_mode} -> %{"options" => options} end
    suggestion = %{"type" => "block_suggestion", "action_id" => "pick", "value" => ""}

    allowed = %{"envelope_id" => "E1", "accepts_response_payload" => true, "payload" => suggestion}

    assert InteractionResponse.socket_ack_payload(allowed, :ok, response_builder: builder) ==
             %{"envelope_id" => "E1", "payload" => %{"options" => options}}

    plain = %{allowed | "accepts_response_payload" => false}
    assert InteractionResponse.socket_ack_payload(plain, :ok, response_builder: builder) == %{"envelope_id" => "E1"}
    assert InteractionResponse.socket_ack_payload(allowed, :ok) == %{"envelope_id" => "E1"}

    c = client()
    body = ~s({"type":"event_callback"})

    signature =
      "v0=" <> Base.encode16(:crypto.mac(:hmac, :sha256, c.credentials.signing_secret, "v0:100:#{body}"), case: :lower)

    headers = %{"x-slack-request-timestamp" => "100", "x-slack-signature" => signature}
    assert :ok = Webhook.verify(c, body, headers, now: 100)
    assert {:error, :invalid_signature} = Webhook.verify(c, body <> " ", headers, now: 100)
    assert {:error, :invalid_signature} = Webhook.verify(c, body, headers, now: 401)

    challenge = %{"type" => "url_verification", "challenge" => "abc123"}
    assert Webhook.challenge(challenge) == {:ok, %{status: 200, body: "abc123"}}
    assert {:ok, %{signals: []}} = Jido.Chat.normalize(c, challenge)

    {_sensor, socket, worker} = sensor(c, options: [response_builder: builder])
    frame(worker, socket, Map.put(envelope("E2"), "accepts_response_payload", false))
    assert_receive {:ack, ^socket, ack}
    assert ack == %{"envelope_id" => "E2"}
  end

  @tag obligation: "jido_chat_slack.source.I5"
  test "a Socket Mode message reaches the Agent route and its reply Action sends one Slack reply" do
    {:ok, _} = Application.ensure_all_started(:jido)
    Process.register(self(), AgentFixture.observer())
    start_supervised!({Jido, name: __MODULE__.Jido})

    {:ok, server} = Jido.start_agent(__MODULE__.Jido, AgentFixture.Agent, id: "slack-contract-agent")
    assert :ok = Jido.AgentServer.await_ready(server)
    assert_receive {:socket, socket, worker}, 2_000

    send(worker, {:socket_mode, socket, {:text, Jason.encode!(envelope("E1"))}})

    assert_receive {:ack, ^socket, %{"envelope_id" => "E1"}}, 2_000
    assert_receive {:send_message, "xoxb-agent", "C1", "Received", opts}, 3_000
    assert opts[:thread_ts] == "1700000000.000001"
    assert_receive {:result, completed}, 3_000
    assert completed.type == "jido.chat.command.send_message.completed"
    assert completed.data["client_id"] == "slack/support"
    assert completed.data["result"]["room_id"] == "C1"
    refute Jason.encode!(Jido.Signal.Codec.to_map(completed)) =~ "xoxb-agent"

    duplicate = %{envelope("E1") | "envelope_id" => "E-duplicate"}
    send(worker, {:socket_mode, socket, {:text, Jason.encode!(duplicate)}})
    assert_receive {:ack, ^socket, %{"envelope_id" => "E-duplicate"}}, 2_000
    refute_receive {:send_message, _, _, _, _}, 100
  end

  @tag obligation: "jido_chat_slack.source.I6"
  test "OTP reports omit the private frame, state and exception values" do
    Process.flag(:trap_exit, true)

    {:ok, worker} =
      SocketModeWorker.start_link(
        app_token: "xapp-private",
        sink_mfa: {Jido.Chat.Slack.SourceContractTest, :accept, []},
        open_client: OpenClient,
        open_client_opts: [test_pid: self()],
        socket_client: SocketClient,
        socket_client_opts: [test_pid: self()]
      )

    assert_receive {:socket, socket, ^worker}
    status = inspect(:sys.get_status(worker), limit: :infinity)
    assert status =~ ":redacted"
    refute status =~ "xapp-private"

    log =
      capture_log(fn ->
        frame(worker, socket, %{
          "envelope_id" => "private-crash",
          "type" => "events_api",
          "payload" => %{"trigger_id" => "private-trigger"}
        })

        assert_receive {:EXIT, ^worker, reason}, 5_000
        assert {%RuntimeError{}, _} = reason
      end)

    refute log =~ "private-trigger"
    refute log =~ "xapp-private"
    assert log =~ ":redacted"

    assert Jido.Chat.Slack.SocketMode.WebSockexClient.format_status(:normal, [[], %{owner: self()}]) ==
             [data: [{"State", :redacted}]]
  end

  def accept(_payload, _opts), do: :ok
end
