defmodule Jido.Chat.Slack.SocketModeWorkerCoverageTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Jido.Chat.Slack.SocketModeWorker

  defmodule OpenClient do
    @moduledoc false
    @behaviour Jido.Chat.Slack.SocketMode.Client

    @impl true
    def open_socket(token, opts) do
      send(Keyword.fetch!(opts, :test_pid), {:open_socket, self(), token})

      if opts[:scripted] do
        receive do
          {:open_reply, reply} -> reply
        after
          2_000 -> {:error, :no_scripted_reply}
        end
      else
        {:ok, Keyword.get(opts, :url, "wss://slack.test/socket")}
      end
    end
  end

  defmodule SocketClient do
    @moduledoc false
    @behaviour Jido.Chat.Slack.SocketMode.SocketClient

    @impl true
    def connect(url, owner, opts) do
      test_pid = Keyword.fetch!(opts, :test_pid)

      reply =
        if opts[:scripted] do
          receive do
            {:connect_reply, reply} -> reply
          after
            2_000 -> {:error, :no_scripted_reply}
          end
        else
          :ok
        end

      case reply do
        :ok ->
          socket =
            if opts[:tuple_socket],
              do: {:socket, make_ref()},
              else: spawn(fn -> loop() end)

          send(test_pid, {:connected, url, owner, socket})
          {:ok, socket}

        error ->
          send(test_pid, {:connect_failed, url})
          error
      end
    end

    @impl true
    def send_text(socket, payload) do
      cond do
        payload =~ "crash-ack" -> raise "send failed"
        payload =~ "exit-ack" -> exit(:socket_exit)
        true -> send(owner_test_pid(), {:socket_sent, socket, payload})
      end

      :ok
    end

    @impl true
    def close(socket) do
      send(owner_test_pid(), {:socket_closed, socket})
      :ok
    end

    # The worker calls send_text/close from its own process, whose ancestor is the test.
    defp owner_test_pid, do: Process.get(:"$ancestors") |> List.first()

    defp loop do
      receive do
        :stop -> :ok
      end
    end
  end

  defmodule Sink do
    @moduledoc false
    def emit(test_pid, payload, opts) do
      send(test_pid, {:sink, payload, opts})

      case payload["reply"] do
        "nested" -> {:ok, {:reply, "Done"}}
        "reject" -> {:error, :rejected}
        "raise" -> raise "sink failed for #{payload["secret"]}"
        "exit" -> exit(:sink_exit)
        "throw" -> throw(:sink_throw)
        "invalid" -> :unexpected
        _ -> :ok
      end
    end
  end

  defmodule StubReq do
    @moduledoc false
    def request(_opts),
      do: {:ok, Req.Response.new(status: 200, body: %{"ok" => true, "url" => "wss://req-stub.test/socket"})}
  end

  defp start_worker(opts \\ []) do
    {open_opts, opts} = Keyword.pop(opts, :open_client_opts, [])
    {socket_opts, opts} = Keyword.pop(opts, :socket_client_opts, [])

    defaults = [
      app_token: "xapp-coverage-secret",
      sink_mfa: {Sink, :emit, [self()]},
      open_client: OpenClient,
      open_client_opts: [test_pid: self()] ++ open_opts,
      socket_client: SocketClient,
      socket_client_opts: [test_pid: self()] ++ socket_opts
    ]

    {:ok, worker} = SocketModeWorker.start_link(Keyword.merge(defaults, opts))
    on_exit(fn -> if Process.alive?(worker), do: GenServer.stop(worker) end)
    worker
  end

  defp connected!(worker) do
    assert_receive {:connected, _url, ^worker, socket}
    socket
  end

  defp frame(worker, socket, envelope),
    do: send(worker, {:socket_mode, socket, {:text, Jason.encode!(envelope)}})

  defp ack!(socket) do
    assert_receive {:socket_sent, ^socket, encoded}
    Jason.decode!(encoded)
  end

  describe "startup" do
    test "the default open client resolves the socket URL through the configured Req module" do
      worker = start_worker(open_client: Jido.Chat.Slack.SocketMode.ReqClient, open_client_opts: [req: StubReq])
      assert_receive {:connected, "wss://req-stub.test/socket", ^worker, _socket}
    end

    test "the default socket client opens a WebSocket to the URL from the open client" do
      {:ok, listener} = :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])
      {:ok, {_, port}} = :inet.sockname(listener)
      on_exit(fn -> :gen_tcp.close(listener) end)

      worker =
        start_worker(
          socket_client: Jido.Chat.Slack.SocketMode.WebSockexClient,
          socket_client_opts: [],
          open_client_opts: [url: "ws://127.0.0.1:#{port}/link"]
        )

      assert_receive {:open_socket, ^worker, "xapp-coverage-secret"}
      assert {:ok, socket} = :gen_tcp.accept(listener, 2_000)
      assert {:ok, {:http_request, :GET, {:abs_path, "/link"}, _}} = :gen_tcp.recv(socket, 0, 2_000)
      :gen_tcp.close(socket)
    end

    test "a missing app token stops the worker during init" do
      Process.flag(:trap_exit, true)

      assert {:error, {%ArgumentError{message: message}, _}} =
               SocketModeWorker.start_link(
                 sink_mfa: {Sink, :emit, [self()]},
                 open_client: OpenClient,
                 socket_client: SocketClient
               )

      assert message =~ "missing Slack app token"
    end

    test "numeric options accept positive integers and integer strings and fall back otherwise" do
      cases = [
        {[reconnect_interval_ms: 40, max_backoff_ms: "900"], {40, 900}},
        {[reconnect_interval_ms: "-5", max_backoff_ms: "soon"], {250, 5_000}},
        {[reconnect_interval_ms: 0, max_backoff_ms: 1.5], {250, 5_000}}
      ]

      for {opts, {interval, max_backoff}} <- cases do
        worker = start_worker(opts)
        connected!(worker)
        state = :sys.get_state(worker)
        assert {state.reconnect_interval_ms, state.max_backoff_ms} == {interval, max_backoff}
        assert state.backoff_ms == interval
      end
    end
  end

  describe "envelope routing" do
    test "sink paths use the normalized prefix and a sanitized envelope type" do
      cases = [
        {"  hooks  ", "Events API", "/hooks/events_api"},
        {"/", "block_actions", "/socket_mode/block_actions"},
        {"", "!!!", "/socket_mode/event"},
        {:invalid, nil, "/socket_mode/event"}
      ]

      for {prefix, type, path} <- cases do
        worker = start_worker(path_prefix: prefix, sink_opts: [tag: :host])
        socket = connected!(worker)
        envelope = %{"envelope_id" => "E-#{path}", "type" => type, "payload" => %{"n" => 1}}
        frame(worker, socket, Map.reject(envelope, fn {_, value} -> is_nil(value) end))

        assert_receive {:sink, %{"n" => 1}, opts}
        assert opts[:path] == path
        assert opts[:tag] == :host
        assert opts[:method] == "SOCKET"
        assert opts[:request_metadata].socket_envelope_id == "E-#{path}"
        assert ack!(socket) == %{"envelope_id" => "E-#{path}"}
      end
    end

    test "malformed frames, binary frames, and stale sockets are ignored" do
      worker = start_worker()
      socket = connected!(worker)

      send(worker, {:socket_mode, socket, {:text, "not json"}})
      send(worker, {:socket_mode, socket, {:text, "[1, 2]"}})
      send(worker, {:socket_mode, socket, {:binary, Jason.encode!(%{"envelope_id" => "B1", "payload" => %{}})}})
      frame(worker, :stale_socket, %{"envelope_id" => "S1", "type" => "events_api", "payload" => %{"n" => 1}})
      send(worker, :unrelated)
      frame(worker, socket, %{"type" => "hello"})

      refute_receive {:sink, _, _}, 50
      refute_received {:socket_sent, _, _}
      assert :sys.get_state(worker).socket == socket
    end

    test "an envelope without a payload is acknowledged without calling the sink" do
      worker = start_worker()
      socket = connected!(worker)

      frame(worker, socket, %{"envelope_id" => "E1", "type" => "events_api"})
      assert ack!(socket) == %{"envelope_id" => "E1"}
      refute_received {:sink, _, _}
    end

    test "an envelope without an ID reaches the sink but cannot be acknowledged" do
      worker = start_worker()
      socket = connected!(worker)

      frame(worker, socket, %{"type" => "events_api", "payload" => %{"n" => 2}})
      assert_receive {:sink, %{"n" => 2}, _}
      refute_receive {:socket_sent, _, _}, 50
    end

    test "a nested sink reply becomes the acknowledgement payload" do
      worker = start_worker()
      socket = connected!(worker)

      frame(worker, socket, %{
        "envelope_id" => "E2",
        "type" => "interactive",
        "accepts_response_payload" => true,
        "payload" => %{"reply" => "nested"}
      })

      assert_receive {:sink, _, opts}
      assert opts[:request_metadata].accepts_response_payload
      assert ack!(socket) == %{"envelope_id" => "E2", "payload" => %{"text" => "Done"}}
    end

    test "a configured response builder supplies the acknowledgement payload" do
      for key <- [:response_builder, :slack_response_builder] do
        builder = fn %{mode: :socket_mode, payload: payload} -> %{"text" => "built #{payload["n"]}"} end
        worker = start_worker([{key, builder}])
        socket = connected!(worker)

        frame(worker, socket, %{
          "envelope_id" => "E3",
          "type" => "interactive",
          "accepts_response_payload" => true,
          "payload" => %{"n" => 3}
        })

        assert ack!(socket) == %{"envelope_id" => "E3", "payload" => %{"text" => "built 3"}}
      end
    end

    test "an invalid sink is never acknowledged" do
      worker = start_worker(sink_mfa: :not_an_mfa)
      socket = connected!(worker)

      frame(worker, socket, %{"envelope_id" => "E4", "type" => "events_api", "payload" => %{"n" => 4}})
      frame(worker, socket, %{"envelope_id" => "E5", "type" => "events_api"})

      assert ack!(socket) == %{"envelope_id" => "E5"}
      refute_received {:socket_sent, _, _}
    end

    for response? <- [false, true] do
      test "a failing sink keeps the worker connected and unacknowledged with response #{response?}" do
        worker = start_worker()
        socket = connected!(worker)
        assert_received {:open_socket, ^worker, _}

        for reply <- ["reject", "raise", "throw", "exit", "invalid"] do
          frame(worker, socket, %{
            "envelope_id" => "F-#{reply}",
            "type" => "events_api",
            "accepts_response_payload" => unquote(response?),
            "payload" => %{"reply" => reply, "secret" => "payload-secret"}
          })

          assert_receive {:sink, %{"reply" => ^reply}, _}
        end

        frame(worker, socket, %{
          "envelope_id" => "after-failures",
          "type" => "events_api",
          "accepts_response_payload" => unquote(response?),
          "payload" => %{"n" => 8}
        })

        # The sink runs before the acknowledgement, and the failed envelopes were never acknowledged.
        assert_receive first
        assert {:sink, %{"n" => 8}, _} = first
        assert ack!(socket) == %{"envelope_id" => "after-failures"}
        refute_received {:socket_sent, _, _}
        assert Process.alive?(worker)
        assert :sys.get_state(worker).socket == socket
      end
    end
  end

  describe "connection lifecycle" do
    test "failed opens and connects retry with doubling backoff capped by max_backoff_ms" do
      worker =
        start_worker(
          reconnect_interval_ms: 10,
          max_backoff_ms: 15,
          open_client_opts: [scripted: true],
          socket_client_opts: [scripted: true]
        )

      assert_receive {:open_socket, ^worker, _}
      send(worker, {:open_reply, {:error, :rate_limited}})

      assert_receive {:open_socket, ^worker, _}
      send(worker, {:open_reply, {:ok, "wss://slack.test/retry"}})
      send(worker, {:connect_reply, {:error, :refused}})
      assert_receive {:connect_failed, "wss://slack.test/retry"}

      assert_receive {:open_socket, ^worker, _}
      send(worker, {:open_reply, {:ok, "wss://slack.test/retry"}})
      send(worker, {:connect_reply, :ok})
      socket = connected!(worker)

      assert :sys.get_state(worker).backoff_ms == 15
      send(worker, {:socket_mode, socket, :connected})
      assert :sys.get_state(worker).backoff_ms == 10
    end

    test "a connect request while connected does not open another socket" do
      worker = start_worker()
      socket = connected!(worker)
      assert_received {:open_socket, ^worker, _}

      send(worker, :connect)
      refute_receive {:open_socket, ^worker, _}, 50
      assert :sys.get_state(worker).socket == socket
    end

    test "a disconnected socket or a socket process exit triggers a reconnect" do
      worker = start_worker(reconnect_interval_ms: 5)
      socket = connected!(worker)

      send(worker, {:socket_mode, socket, {:disconnected, :closed}})
      next = connected!(worker)
      assert next != socket

      Process.exit(next, :kill)
      last = connected!(worker)
      assert last != next
    end

    test "a disconnect envelope on a non-process socket is acknowledged, closed, and replaced" do
      worker = start_worker(socket_client_opts: [tuple_socket: true])
      socket = connected!(worker)

      frame(worker, socket, %{"type" => "disconnect", "envelope_id" => "bye", "reason" => "refresh_requested"})
      assert ack!(socket) == %{"envelope_id" => "bye"}
      assert_receive {:socket_closed, ^socket}
      next = connected!(worker)
      assert next != socket
    end
  end

  describe "crash reports" do
    setup do
      Process.flag(:trap_exit, true)
      :ok
    end

    test "state, messages, and non-atom reasons are redacted" do
      worker = start_worker()
      socket = connected!(worker)

      log =
        capture_log(fn ->
          frame(worker, socket, %{
            "envelope_id" => "crash-ack",
            "type" => "events_api",
            "payload" => %{"secret" => "payload-secret"}
          })

          assert_receive {:EXIT, ^worker, {%RuntimeError{}, _}}, 5_000
        end)

      assert log =~ ":redacted"
      refute log =~ "payload-secret"
      refute log =~ "[REDACTED:slack-access-token]"
    end

    test "an atom exit reason is kept" do
      worker = start_worker()
      socket = connected!(worker)

      log =
        capture_log(fn ->
          frame(worker, socket, %{"envelope_id" => "exit-ack", "type" => "events_api", "payload" => %{"n" => 7}})
          assert_receive {:EXIT, ^worker, :socket_exit}, 5_000
        end)

      assert log =~ "socket_exit"
      refute log =~ "[REDACTED:slack-access-token]"
    end
  end
end
