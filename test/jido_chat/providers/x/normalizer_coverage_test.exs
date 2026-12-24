defmodule Jido.Chat.X.NormalizerCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.Errors.Contract

  setup do
    %{client: Client.new!(Jido.Chat.X.Adapter, id: "x-coverage")}
  end

  test "a direct message without a provider timestamp has no timestamp", %{client: client} do
    event = %{"id" => "m1", "sender_id" => "u1", "text" => "hello", "dm_conversation_id" => "c1"}

    assert {:ok, delivery} = Jido.Chat.normalize(client, event)
    assert [signal] = delivery.signals
    assert signal.type == "jido.chat.message.received"
    assert signal.data["room_id"] == "conversation:c1"
    assert signal.data["thread_id"] == "c1"
    refute Map.has_key?(signal.data, "timestamp")
  end

  test "a legacy message_create without a conversation uses the sender as the room", %{client: client} do
    event = %{
      "type" => "message_create",
      "id" => "m2",
      "created_timestamp" => "1776000000000",
      "message_create" => %{"sender_id" => "u2", "message_data" => %{"text" => "legacy"}}
    }

    assert {:ok, delivery} = Jido.Chat.normalize(client, %{"direct_message_events" => [event]})
    assert [signal] = delivery.signals
    assert signal.data["room_id"] == "u2"
    assert signal.data["text"] == "legacy"
    assert signal.data["timestamp"] == "1776000000000"
    refute Map.has_key?(signal.data, "thread_id")
  end

  test "a message_create field that is not an object makes the delivery invalid", %{client: client} do
    event = %{"id" => "m3", "sender_id" => "u1", "message_create" => "not-an-object"}
    assert {:error, %Contract{code: :invalid_delivery}} = Jido.Chat.normalize(client, event)
  end
end
