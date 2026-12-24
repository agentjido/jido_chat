defmodule Jido.Chat.Slack.SocketMode.WebSockexClientCoverageTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Jido.Chat.Slack.SocketMode.WebSockexClient

  setup do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])
    {:ok, {_, port}} = :inet.sockname(listener)
    on_exit(fn -> :gen_tcp.close(listener) end)
    %{listener: listener, url: "ws://127.0.0.1:#{port}/socket"}
  end

  test "connect/2 needs no options and keeps an idle connection alive across pings and pongs", ctx do
    peer =
      Task.async(fn ->
        {socket, _headers} = accept(ctx.listener)
        :ok = :gen_tcp.send(socket, <<0x89, 0>>)
        assert {10, ""} = read_client_frame(socket)
        :ok = :gen_tcp.send(socket, <<0x8A, 0>>)
        :ok = :gen_tcp.send(socket, <<0x81, 2, "hi">>)
        assert {1, "after pong"} = read_client_frame(socket)
        assert {8, _} = read_client_frame(socket)
        :gen_tcp.close(socket)
      end)

    assert {:ok, socket} = WebSockexClient.connect(ctx.url, self())
    assert_receive {:socket_mode, ^socket, :connected}
    assert_receive {:socket_mode, ^socket, {:text, "hi"}}
    assert :ok = WebSockexClient.send_text(socket, "after pong")
    assert :ok = WebSockexClient.close(socket)
    assert :ok = Task.await(peer)
  end

  test "list headers are sent and unknown messages and casts leave the socket open", ctx do
    peer =
      Task.async(fn ->
        {socket, headers} = accept(ctx.listener)
        assert headers["x-trace"] == "42"
        assert {1, "still open"} = read_client_frame(socket)
        assert {8, _} = read_client_frame(socket)
        :gen_tcp.close(socket)
      end)

    assert {:ok, socket} = WebSockexClient.connect(ctx.url, self(), headers: [{:"x-trace", 42}])
    assert_receive {:socket_mode, ^socket, :connected}

    log =
      capture_log(fn ->
        send(socket, :unexpected)
        WebSockex.cast(socket, :unknown_cast)
        assert :ok = WebSockexClient.send_text(socket, "still open")
        assert :ok = WebSockexClient.close(socket)
        assert :ok = Task.await(peer)
      end)

    assert log =~ "No handle_info/2 clause"
    assert log =~ ":unexpected"
  end

  test "a code change keeps the connection state", ctx do
    peer =
      Task.async(fn ->
        {socket, _headers} = accept(ctx.listener)
        assert {1, "upgraded"} = read_client_frame(socket)
        assert {8, _} = read_client_frame(socket)
        :gen_tcp.close(socket)
      end)

    assert {:ok, socket} = WebSockexClient.connect(ctx.url, self())
    assert_receive {:socket_mode, ^socket, :connected}

    :ok = :sys.suspend(socket)
    assert :ok = :sys.change_code(socket, WebSockexClient, "0", nil)
    :ok = :sys.resume(socket)

    assert :ok = WebSockexClient.send_text(socket, "upgraded")
    assert :ok = WebSockexClient.close(socket)
    assert :ok = Task.await(peer)
  end

  test "the child spec starts a supervised, linked connection", ctx do
    peer =
      Task.async(fn ->
        {socket, _headers} = accept(ctx.listener)
        :ok = :gen_tcp.send(socket, <<0x81, 2, "hi">>)
        assert {8, _} = read_client_frame(socket)
        :gen_tcp.close(socket)
      end)

    spec = WebSockexClient.child_spec(url: ctx.url, owner: self(), headers: %{"x-trace" => "1"})
    assert {:ok, supervisor} = Supervisor.start_link([spec], strategy: :one_for_one)
    assert [{WebSockexClient, socket, :worker, _}] = Supervisor.which_children(supervisor)
    assert {:links, links} = Process.info(socket, :links)
    assert supervisor in links
    assert_receive {:socket_mode, ^socket, :connected}
    assert_receive {:socket_mode, ^socket, {:text, "hi"}}
    assert :ok = WebSockexClient.close(socket)
    assert :ok = Task.await(peer)
    Supervisor.stop(supervisor)
  end

  test "the socket closes when its owner stops and keeps its state out of OTP reports", ctx do
    peer =
      Task.async(fn ->
        {socket, _headers} = accept(ctx.listener)
        assert {8, _} = read_client_frame(socket)
        :gen_tcp.close(socket)
      end)

    test_pid = self()

    owner =
      spawn(fn ->
        {:ok, socket} = WebSockexClient.connect(ctx.url, self())
        send(test_pid, {:socket, socket})

        receive do
          {:socket_mode, ^socket, :connected} -> send(test_pid, :connected)
        end

        receive do
          :stop -> :ok
        end
      end)

    assert_receive {:socket, socket}
    assert_receive :connected
    ref = Process.monitor(socket)
    assert {:status, ^socket, _, status} = :sys.get_status(socket)
    assert inspect(status) =~ ~s({"State", :redacted})
    refute inspect(status) =~ "owner_monitor"

    send(owner, :stop)
    assert :ok = Task.await(peer)
    assert_receive {:DOWN, ^ref, :process, ^socket, _}
  end

  test "a non-atom disconnect reason reaches the owner as a safe category", ctx do
    peer =
      Task.async(fn ->
        {socket, _headers} = accept(ctx.listener)
        :ok = :gen_tcp.send(socket, <<0x88, 2, 4000::16>>)
        :gen_tcp.close(socket)
      end)

    assert {:ok, socket} = WebSockexClient.connect(ctx.url, self())
    assert_receive {:socket_mode, ^socket, :connected}
    assert :ok = Task.await(peer)
    assert_receive {:socket_mode, ^socket, {:disconnected, :connection_failure}}
  end

  defp accept(listener) do
    {:ok, socket} = :gen_tcp.accept(listener, 2_000)
    {:ok, {:http_request, :GET, {:abs_path, "/socket"}, _}} = :gen_tcp.recv(socket, 0, 2_000)
    headers = read_headers(socket, %{})
    accept = :crypto.hash(:sha, headers["sec-websocket-key"] <> "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
    :ok = :inet.setopts(socket, packet: :raw)

    :ok =
      :gen_tcp.send(socket, [
        "HTTP/1.1 101 Switching Protocols\r\n",
        "Upgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ",
        Base.encode64(accept),
        "\r\n\r\n"
      ])

    {socket, headers}
  end

  defp read_headers(socket, headers) do
    case :gen_tcp.recv(socket, 0, 2_000) do
      {:ok, {:http_header, _, _, name, value}} ->
        read_headers(socket, Map.put(headers, name |> to_string() |> String.downcase(), value))

      {:ok, :http_eoh} ->
        headers
    end
  end

  defp read_client_frame(socket) do
    {:ok, <<1::1, 0::3, opcode::4, 1::1, length::7, mask::binary-size(4)>>} = :gen_tcp.recv(socket, 6, 2_000)

    payload =
      if length == 0 do
        ""
      else
        {:ok, encoded} = :gen_tcp.recv(socket, length, 2_000)
        repeated = :binary.copy(mask, div(length + 3, 4))
        :crypto.exor(encoded, binary_part(repeated, 0, length))
      end

    {opcode, payload}
  end
end
