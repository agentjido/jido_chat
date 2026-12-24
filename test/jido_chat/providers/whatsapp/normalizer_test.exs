defmodule Jido.Chat.WhatsApp.NormalizerTest do
  use ExUnit.Case, async: true

  alias Jido.Chat
  alias Jido.Chat.Client
  alias Jido.Chat.WhatsApp.{Adapter, TestTransport}

  @room "15551234567@s.whatsapp.net"
  @sender "15550002222@s.whatsapp.net"

  defp client do
    Client.new!(Adapter, id: "whatsapp-normalizer-#{System.unique_integer([:positive])}", transport: TestTransport)
  end

  defp item(type, extra \\ %{}) do
    Map.merge(
      %{id: "x", type: type, channel_jid: @room, from_jid: @sender, text: "a", quoted: %{id: "m-1"}},
      extra
    )
  end

  # jido_chat_whatsapp#48: edits and deletes of a reply carried the raw quoted
  # message ID while the received message carried the chat-scoped thread ID.
  test "received, edited and deleted replies share one thread_id" do
    value = client()
    expected = "whatsapp:" <> @room <> ":m-1"

    items = [
      item(:text),
      item(:edit, %{content: %{key: %{id: "x"}, text: "b"}}),
      item(:revoke, %{content: %{key: %{id: "x"}}})
    ]

    assert {:ok, delivery} = Chat.normalize(value, items)

    assert Enum.map(delivery.signals, & &1.type) == [
             "jido.chat.message.received",
             "jido.chat.message.updated",
             "jido.chat.message.deleted"
           ]

    assert Enum.map(delivery.signals, & &1.data["thread_id"]) == [expected, expected, expected]
  end

  test "messages that do not reply carry no thread_id" do
    assert {:ok, delivery} =
             Chat.normalize(client(), [
               item(:text, %{quoted: nil}),
               item(:edit, %{quoted: nil, content: %{key: %{id: "x"}, text: "b"}})
             ])

    assert Enum.all?(delivery.signals, &(not Map.has_key?(&1.data, "thread_id")))
  end
end
