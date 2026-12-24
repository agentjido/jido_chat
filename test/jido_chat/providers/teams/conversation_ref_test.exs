defmodule Jido.Chat.Teams.ConversationRefTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Teams.ConversationRef

  test "encodes and decodes all route data" do
    reference =
      ConversationRef.new(%{
        conversation_id: "19:thread@thread.tacv2",
        service_url: "https://smba.trafficmanager.net/amer/",
        tenant_id: "tenant-1",
        scope: :channel,
        team_id: "team-1",
        channel_id: "channel-1",
        bot_id: "28:bot",
        user_id: "user-1"
      })

    encoded = ConversationRef.encode(reference)

    assert String.starts_with?(encoded, "teamsref:v1:")
    assert {:ok, ^reference} = ConversationRef.decode(encoded)
    refute encoded =~ "app-password"
  end

  test "casts a plain conversation ID only when a service URL is present" do
    assert {:error, :missing_conversation_reference} = ConversationRef.cast("conversation-1")

    assert {:ok, reference} =
             ConversationRef.cast("conversation-1",
               service_url: "https://smba.trafficmanager.net/amer/",
               scope: :personal
             )

    assert reference.conversation_id == "conversation-1"
    assert reference.service_url == "https://smba.trafficmanager.net/amer"
    assert reference.scope == :personal
  end

  test "rejects invalid encoded data" do
    assert {:error, :invalid_conversation_reference} =
             ConversationRef.decode("teamsref:v1:not-base64")

    for json <- [~s(["list"]), ~s({"conversation_id":"c1"}), "not json"] do
      encoded = "teamsref:v1:" <> Base.url_encode64(json, padding: false)
      assert {:error, :invalid_conversation_reference} = ConversationRef.decode(encoded)
    end

    assert {:error, :invalid_conversation_reference} = ConversationRef.decode("other:v1:x")

    nested_id = ~s({"conversation_id":{},"service_url":"https://x"})

    assert {:error, :invalid_conversation_reference} =
             ConversationRef.decode("teamsref:v1:" <> Base.url_encode64(nested_id, padding: false))
  end

  test "builds from keywords and requires the conversation ID and service URL" do
    assert %ConversationRef{conversation_id: "42", scope: :group_chat, user_id: "7"} =
             ConversationRef.new(
               conversation_id: 42,
               service_url: " https://smba.trafficmanager.net/amer/ ",
               scope: "groupChat",
               user_id: 7
             )

    assert_raise ArgumentError, fn ->
      ConversationRef.new(conversation_id: "c1", service_url: "")
    end
  end

  test "casts structs, encoded references, maps and nested reference options" do
    reference = ConversationRef.new(conversation_id: "c1", service_url: "https://s.test")

    assert {:ok, ^reference} = ConversationRef.cast(reference)
    assert {:ok, ^reference} = ConversationRef.cast(ConversationRef.encode(reference))

    assert {:ok, ^reference} =
             ConversationRef.cast(%{"conversation_id" => "c1", "service_url" => "https://s.test"})

    assert {:error, :invalid_conversation_reference} =
             ConversationRef.cast(%{"conversation_id" => "c1"})

    assert {:error, :invalid_conversation_reference} = ConversationRef.cast(42)

    assert {:error, :invalid_conversation_reference} =
             ConversationRef.cast(%{
               conversation_id: "c1",
               service_url: "https://s.test",
               bot_id: %{}
             })

    assert {:ok, %ConversationRef{tenant_id: "t1", scope: :channel}} =
             ConversationRef.cast("c1",
               conversation_ref: %{"service_url" => "https://s.test", "tenant_id" => "t1"},
               scope: "channel"
             )
  end

  test "omits unknown scopes and empty fields from the map form" do
    reference =
      ConversationRef.new(conversation_id: "c1", service_url: "https://s.test", scope: "meeting")

    assert reference.scope == nil

    assert ConversationRef.to_map(reference) == %{
             "conversation_id" => "c1",
             "service_url" => "https://s.test"
           }
  end

  test "maps each scope to its Jido Chat conversation kind" do
    kinds =
      for scope <- [:personal, :group_chat, :channel, nil] do
        ConversationRef.kind(ConversationRef.new(conversation_id: "c", service_url: "https://s", scope: scope))
      end

    assert kinds == ["direct", "group", "channel", "unknown"]
  end
end
