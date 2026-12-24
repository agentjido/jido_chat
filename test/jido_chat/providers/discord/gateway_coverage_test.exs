defmodule Jido.Chat.Discord.GatewayCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Discord.Gateway

  test "closing a Gateway that already stopped is a no-op" do
    pid = spawn(fn -> :ok end)
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}
    assert :ok = Gateway.close(pid)
  end

  test "an upgrade request on a closed transport is reported to the owner" do
    {state, _peer} = connection("wss://localhost")
    {:ok, closed} = Mint.HTTP.close(state.conn)
    state = %{state | conn: closed}

    assert {:reply, {:error, reason}, rejected} = Gateway.handle_call(:upgrade, nil, state)
    assert_receive {:gateway_error, _, ^reason}
    assert rejected.request_ref == nil
  end

  test "a control frame larger than RFC 6455 allows is rejected before it is written" do
    {state, peer} = upgraded_connection()
    oversized = String.duplicate("x", 126)

    assert {:reply, {:error, %Mint.WebSocketError{reason: :payload_too_large}}, _state} =
             Gateway.handle_call({:send_frame, state.request_ref, {:ping, oversized}}, nil, state)

    assert_receive {:gateway_error, _, %Mint.WebSocketError{reason: :payload_too_large}}
    assert {:error, :timeout} = :gen_tcp.recv(peer, 0, 100)
  end

  test "a heartbeat ping whose pong cannot be written is reported to the owner" do
    {state, peer} = upgraded_connection()
    message = socket_message(state, peer, <<0x89, 1, 42>>)
    :ok = :gen_tcp.close(Mint.HTTP.get_socket(state.conn))

    assert {:stop, :normal, _state} = Gateway.handle_info(message, state)
    assert_receive {:gateway_error, _, %Mint.TransportError{}}
    refute_received {:gateway_ws, _, _, _}
  end

  test "a frame that cannot be written is rejected with the provider reason" do
    {state, _peer} = upgraded_connection()
    :ok = :gen_tcp.close(Mint.HTTP.get_socket(state.conn))

    assert {:reply, {:error, %Mint.TransportError{} = reason}, _state} =
             Gateway.handle_call({:send_frame, state.request_ref, {:text, "identify"}}, nil, state)

    assert_receive {:gateway_error, _, ^reason}
  end

  defp connection(url) do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
    {:ok, {_address, port}} = :inet.sockname(listener)
    owner = self()

    spawn_link(fn ->
      {:ok, peer} = :gen_tcp.accept(listener)
      :ok = :gen_tcp.controlling_process(peer, owner)
      send(owner, {:peer, peer})
    end)

    {:ok, conn} = Mint.HTTP1.connect(:http, "127.0.0.1", port, mode: :active)
    assert_receive {:peer, peer}

    on_exit(fn ->
      :gen_tcp.close(listener)
      :gen_tcp.close(peer)
    end)

    {%Gateway{owner: self(), uri: URI.parse(url), conn: conn, websocket_module: Mint.WebSocket}, peer}
  end

  defp upgraded_connection do
    {state, peer} = connection("wss://localhost")
    assert {:reply, ref, state} = Gateway.handle_call(:upgrade, nil, state)
    assert is_reference(ref)
    assert {:ok, request} = :gen_tcp.recv(peer, 0, 1_000)
    [_, key] = Regex.run(~r/sec-websocket-key: ([^\r]+)/i, request)
    # The local peer uses plain TCP. Production open/2 always uses verified TLS.
    state = %{state | conn: Mint.HTTP.put_private(state.conn, :scheme, :ws)}
    accept = :crypto.hash(:sha, key <> "258EAFA5-E914-47DA-95CA-C5AB0DC85B11") |> Base.encode64()

    response =
      "HTTP/1.1 101 Switching Protocols\r\nconnection: Upgrade\r\nupgrade: websocket\r\nsec-websocket-accept: #{accept}\r\n\r\n"

    assert {:noreply, state} = Gateway.handle_info(socket_message(state, peer, response), state)
    assert_receive {:gateway_upgrade, _, ^ref}
    {state, peer}
  end

  defp socket_message(state, peer, data) do
    socket = Mint.HTTP.get_socket(state.conn)
    :ok = :gen_tcp.send(peer, data)
    assert_receive {:tcp, ^socket, _data} = message, 1_000
    message
  end
end
