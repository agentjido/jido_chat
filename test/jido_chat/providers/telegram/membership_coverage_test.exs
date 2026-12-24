defmodule Jido.Chat.Telegram.MembershipCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Telegram.Adapter

  setup do
    {:ok, client} = Jido.Chat.Client.new(Adapter, id: "membership", credentials: %{token: "t"}, config: [bot_id: 99])
    %{client: client}
  end

  defp signals(client, kind, payload) do
    assert {:ok, delivery} = Jido.Chat.normalize(client, %{"update_id" => 10, kind => payload})
    delivery.signals
  end

  test "string provider user ids identify the participant", %{client: client} do
    payload = %{
      "chat" => %{"id" => "-123"},
      "from" => %{"id" => "7"},
      "old_chat_member" => %{"status" => "left", "user" => %{"id" => "42"}},
      "new_chat_member" => %{"status" => "member", "user" => %{"id" => "42"}}
    }

    [fact] = signals(client, "chat_member", payload)
    assert fact.type == "jido.chat.membership.changed"
    assert fact.data["participant_id"] == "42"
    assert fact.data["actor_id"] == "7"
    assert fact.data["transition"] == "joined"
  end

  test "ExGram membership structs are read like provider maps", %{client: client} do
    user = %ExGram.Model.User{id: 99, is_bot: true, first_name: "Bot"}

    payload = %ExGram.Model.ChatMemberUpdated{
      chat: %ExGram.Model.Chat{id: -123, type: "supergroup"},
      from: %ExGram.Model.User{id: 7, is_bot: false, first_name: "Admin"},
      date: 100,
      old_chat_member: %ExGram.Model.ChatMemberMember{status: "member", user: user},
      new_chat_member: %ExGram.Model.ChatMemberAdministrator{status: "administrator", user: user}
    }

    [fact] = signals(client, "my_chat_member", payload)
    assert fact.data["participant_id"] == "99"
    assert fact.data["bot_self"]
    assert fact.data["transition"] == "role_changed"
    assert fact.data["current"]["role"] == "administrator"
  end

  test "malformed membership items become registered failures", %{client: client} do
    member = %{"status" => "member", "user" => %{"id" => 42}}

    for payload <- [
          "not-an-update",
          %{"chat" => %{"id" => -123}, "old_chat_member" => "member", "new_chat_member" => member}
        ] do
      [fact] = signals(client, "chat_member", payload)
      assert fact.type == "jido.chat.normalization.failed"
      assert fact.data["provider_kind"] == "chat_member"
      assert fact.data["code"] == "invalid_item"
    end
  end
end
