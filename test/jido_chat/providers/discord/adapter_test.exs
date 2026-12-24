defmodule Jido.Chat.Discord.AdapterTest do
  use ExUnit.Case, async: true
  import Jido.Chat.Discord.Fixtures
  alias Jido.Chat.Discord.Adapter

  @native ~w(send_message stream_text send_file edit_message delete_message start_typing fetch_metadata fetch_thread
             fetch_message download_file open_dm create_thread add_reaction remove_reaction fetch_messages
             list_threads post_ephemeral open_modal)a

  test "identifies the Discord channel, transport, and incoming facts" do
    assert Adapter.channel_type() == :discord
    assert Adapter.default_transport() == Jido.Chat.Discord.Transport.REST
    assert Adapter.event_definitions() == Jido.Chat.Discord.event_definitions()
  end

  test "declares exactly the native core operations" do
    assert :ok = Jido.Chat.Adapter.validate_capabilities(Adapter)
    capabilities = Adapter.capabilities()
    native = for {operation, :native} <- capabilities, do: operation

    assert Enum.sort(native) == Enum.sort(@native)
    assert capabilities == Jido.Chat.Adapter.native_capabilities(@native)
    assert capabilities.mark_as_read == :unsupported
    assert capabilities.get_user == :unsupported
  end

  test "dispatches a core request to its operation through the Client transport" do
    test = self()

    c =
      client(fn _, method, path, body ->
        send(test, {method, path, body})
        {:ok, message(%{"content" => "hello"})}
      end)

    request = request(Jido.Chat.Signal.SendMessage, %{"room_id" => "202", "text" => "hello"})
    assert {:ok, %{"id" => _, "room_id" => "202", "text" => "hello"}} = Adapter.invoke(c, request, [])
    assert_received {:post, "/channels/202/messages", %{"content" => "hello"}}
  end

  test "unsupported core requests and unknown types fail before I/O" do
    c = client(fn _, _, _, _ -> flunk("unexpected I/O") end)
    unsupported = request(Jido.Chat.Signal.MarkAsRead, %{"room_id" => "202", "message_id" => "1"})

    assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(c, unsupported, [])
    assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(c, %{unsupported | type: "unknown"}, [])

    assert {:error, %Jido.Chat.Error{code: :unsupported, signal: failed}} = Jido.Chat.execute(c, unsupported)
    assert failed.data["outcome"] == "not_attempted"
  end

  test "native extension requests are defined by the adapter, not core dispatch" do
    c = client(fn _, _, _, _ -> flunk("unexpected I/O") end)

    for definition <- Adapter.operation_definitions() do
      signal = struct(Jido.Signal, type: definition.request.type(), data: %{})
      assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(c, signal, [])
    end

    assert Enum.map(Adapter.operation_definitions(), & &1.action) == Jido.Chat.Discord.actions()
  end
end
