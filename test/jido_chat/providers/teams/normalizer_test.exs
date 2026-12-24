defmodule Jido.Chat.Teams.NormalizerTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client

  alias Jido.Chat.Signal.{
    MembershipChanged,
    MessageDeleted,
    MessageReceived,
    MessageUpdated,
    NormalizationFailed,
    ReactionAdded,
    ReactionRemoved
  }

  alias Jido.Chat.Teams.{Adapter, ConversationRef}

  @service_url "https://smba.trafficmanager.net/amer"

  setup do
    %{client: Client.new!(Adapter, id: "teams-normalizer")}
  end

  describe "attachments" do
    test "reports files and inline images as media and skips cards", %{client: client} do
      activity =
        message(%{
          "attachments" => [
            %{
              "contentType" => "application/vnd.microsoft.teams.file.download.info",
              "contentUrl" => "https://contoso.sharepoint.com/personal/report.pdf",
              "name" => "report.pdf",
              "content" => %{"downloadUrl" => "https://contoso.sharepoint.com/download/report", "fileType" => "pdf"}
            },
            %{"contentType" => "image/png", "contentUrl" => "#{@service_url}/v3/attachments/a1/views/original"},
            %{"contentType" => "application/octet-stream", "contentUrl" => "https://contoso.sharepoint.com/clip.MP4"},
            %{"contentType" => "application/vnd.microsoft.card.adaptive", "content" => %{"type" => "AdaptiveCard"}},
            %{"contentType" => "text/html", "content" => "<p>hello</p>"},
            %{"contentType" => "image/png", "contentUrl" => "  "},
            "not an attachment"
          ]
        })

      assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, activity)
      assert signal.type == MessageReceived.type()

      assert signal.data["media"] == [
               %{
                 "kind" => "file",
                 "name" => "report.pdf",
                 "resource_ref" => %{
                   "client_id" => client.id,
                   "kind" => "media",
                   "id" => "https://contoso.sharepoint.com/download/report"
                 }
               },
               %{
                 "kind" => "image",
                 "media_type" => "image/png",
                 "resource_ref" => %{
                   "client_id" => client.id,
                   "kind" => "media",
                   "id" => "#{@service_url}/v3/attachments/a1/views/original"
                 }
               },
               %{
                 "kind" => "video",
                 "media_type" => "application/octet-stream",
                 "resource_ref" => %{
                   "client_id" => client.id,
                   "kind" => "media",
                   "id" => "https://contoso.sharepoint.com/clip.MP4"
                 }
               }
             ]
    end

    test "reports media on an edited message and omits an empty list", %{client: client} do
      edit =
        message(%{
          "type" => "messageUpdate",
          "attachments" => [%{"name" => "song.mp3", "contentUrl" => "https://contoso.sharepoint.com/f"}]
        })

      plain = message(%{"id" => "a2", "attachments" => []})

      assert {:ok, %{signals: [updated, received]}} = Jido.Chat.normalize(client, [edit, plain])
      assert updated.type == MessageUpdated.type()
      assert [%{"kind" => "audio", "name" => "song.mp3"}] = updated.data["media"]
      refute Map.has_key?(received.data, "media")
    end

    test "fails only the message whose attachments are not a list", %{client: client} do
      bad = message(%{"attachments" => %{"contentUrl" => "https://x"}})
      good = message(%{"id" => "a2"})

      assert {:ok, %{signals: [failed, received]}} = Jido.Chat.normalize(client, [bad, good])
      assert failed.data["code"] == "invalid_item"
      assert received.type == MessageReceived.type()
    end
  end

  describe "reactions" do
    test "reports each added and removed reaction on the reacted message", %{client: client} do
      activity =
        message(%{
          "type" => "messageReaction",
          "id" => "r1",
          "replyToId" => "m1",
          "reactionsAdded" => [%{"type" => "like"}, %{"type" => "heart"}],
          "reactionsRemoved" => [%{"type" => "laugh"}]
        })

      assert {:ok, %{signals: [like, heart, laugh] = signals}} = Jido.Chat.normalize(client, activity)
      assert Enum.map(signals, & &1.type) == [ReactionAdded.type(), ReactionAdded.type(), ReactionRemoved.type()]
      assert like.data["reaction"] == "like"
      assert heart.data["reaction"] == "heart"
      assert laugh.data["reaction"] == "laugh"
      assert Enum.all?(signals, &(&1.data["message_id"] == "m1" and &1.data["actor_id"] == "aad-1"))
      assert signals |> Enum.map(& &1.data["item_id"]) |> Enum.uniq() |> length() == 3
      assert like.data["room_id"] == received_room(client)
    end

    test "rejects a reaction without a target, actor or reaction type", %{client: client} do
      base = message(%{"type" => "messageReaction", "replyToId" => "m1", "reactionsAdded" => [%{"type" => "like"}]})

      items = [
        Map.delete(base, "replyToId"),
        Map.delete(base, "from"),
        Map.put(base, "reactionsAdded", [%{"type" => ""}]),
        Map.put(base, "reactionsAdded", "like"),
        Map.put(base, "reactionsAdded", [])
      ]

      assert {:ok, delivery} = Jido.Chat.normalize(client, items)
      assert Enum.map(delivery.signals, & &1.data["code"]) == List.duplicate("invalid_item", 5)
    end
  end

  describe "lifecycle" do
    test "reports a deleted message", %{client: client} do
      activity = message(%{"type" => "messageDelete", "id" => "m9", "timestamp" => "2026-12-24T10:00:00Z"})

      assert {:ok, %{signals: [deleted]}} = Jido.Chat.normalize(client, activity)
      assert deleted.type == MessageDeleted.type()

      assert Map.take(deleted.data, ["message_id", "actor_id", "timestamp"]) == %{
               "message_id" => "m9",
               "actor_id" => "aad-1",
               "timestamp" => "2026-12-24T10:00:00Z"
             }

      assert {:ok, %{signals: [failed]}} = Jido.Chat.normalize(client, Map.delete(activity, "id"))
      assert failed.data["code"] == "invalid_item"
    end

    test "reports members who join, leave or are removed", %{client: client} do
      activity =
        message(%{
          "type" => "conversationUpdate",
          "conversation" => %{"id" => "c1", "conversationType" => "groupChat"},
          "membersAdded" => [%{"id" => "b1"}, %{"id" => "29:u2", "aadObjectId" => "aad-2"}],
          "membersRemoved" => [%{"id" => "29:u1", "aadObjectId" => "aad-1"}, %{"id" => "29:u3"}]
        })

      assert {:ok, %{signals: [bot, joined, left, removed] = signals}} = Jido.Chat.normalize(client, activity)
      assert Enum.all?(signals, &(&1.type == MembershipChanged.type()))

      assert {bot.data["participant_id"], bot.data["bot_self"], bot.data["transition"]} == {"b1", true, "joined"}
      assert {joined.data["participant_id"], joined.data["bot_self"]} == {"aad-2", false}
      assert joined.data["current"] == %{"status" => "member", "is_member" => true}
      assert {left.data["transition"], left.data["evidence"]} == {"left", "explicit_leave"}
      assert {removed.data["participant_id"], removed.data["transition"]} == {"29:u3", "removed"}
      assert removed.data["current"] == %{"status" => "removed", "is_member" => false}
      assert Enum.all?(signals, &(&1.data["actor_id"] == "aad-1"))
    end

    test "keeps one room ID for every sender in a group conversation", %{client: client} do
      first = message(%{"conversation" => %{"id" => "c1", "conversationType" => "groupChat"}})
      second = put_in(first, ["from"], %{"id" => "29:u9", "aadObjectId" => "aad-9"}) |> Map.put("id", "a2")

      assert {:ok, %{signals: [one, two]}} = Jido.Chat.normalize(client, [first, second])
      assert one.data["room_id"] == two.data["room_id"]
      assert {:ok, %ConversationRef{user_id: nil}} = ConversationRef.decode(one.data["room_id"])
    end

    test "reports conversation updates without member changes as unsupported", %{client: client} do
      rename = message(%{"type" => "conversationUpdate", "channelData" => %{"eventType" => "channelRenamed"}})
      bad = message(%{"type" => "conversationUpdate", "membersAdded" => [%{"name" => "no id"}]})
      not_list = message(%{"type" => "conversationUpdate", "membersRemoved" => %{"id" => "u1"}})

      assert {:ok, delivery} = Jido.Chat.normalize(client, [rename, bad, not_list])

      assert Enum.map(delivery.signals, & &1.data["code"]) == ["unsupported_item", "invalid_item", "invalid_item"]
    end
  end

  describe "malformed input" do
    test "contains each malformed activity to its own failure", %{client: client} do
      items = [
        message(%{"from" => "not-a-map"}),
        message(%{"conversation" => "c1"}),
        message(%{"serviceUrl" => %{"url" => @service_url}}),
        message(%{"from" => %{"id" => "u1", "name" => %{"first" => "Ada"}}}),
        message(%{"timestamp" => 1}),
        message(%{"text" => String.duplicate("x", 300_000)}),
        message(%{"type" => %{"nested" => true}}),
        message(%{"conversation" => %{"id" => true}}),
        %{"type" => "message", "date" => Date.utc_today()},
        message(%{"id" => "ok"})
      ]

      assert {:ok, delivery} = Jido.Chat.normalize(client, items)

      assert Enum.map(delivery.signals, &{&1.type, &1.data["item_index"], &1.data["code"]}) == [
               {NormalizationFailed.type(), 0, "invalid_item"},
               {NormalizationFailed.type(), 1, "invalid_item"},
               {NormalizationFailed.type(), 2, "invalid_item"},
               {NormalizationFailed.type(), 3, "invalid_item"},
               {NormalizationFailed.type(), 4, "invalid_item"},
               {NormalizationFailed.type(), 5, "invalid_item"},
               {NormalizationFailed.type(), 6, "unsupported_item"},
               {NormalizationFailed.type(), 7, "invalid_item"},
               {NormalizationFailed.type(), 8, "invalid_item"},
               {MessageReceived.type(), nil, nil}
             ]
    end

    test "fails only the activity whose room cannot be a conversation subject", %{client: client} do
      long = message(%{"conversation" => %{"id" => String.duplicate("a", 2_000), "conversationType" => "personal"}})
      invalid_utf8 = message(%{"conversation" => %{"id" => <<0xFF>>, "conversationType" => "personal"}})

      for bad <- [long, invalid_utf8] do
        assert {:ok, delivery} = Jido.Chat.normalize(client, [message(%{}), bad])

        assert Enum.map(delivery.signals, &{&1.type, &1.data["item_index"], &1.data["code"]}) == [
                 {MessageReceived.type(), nil, nil},
                 {NormalizationFailed.type(), 1, "invalid_item"}
               ]
      end
    end

    test "rejects a delivery that is not an activity or a list", %{client: client} do
      assert {:error, _reason} = Jido.Chat.normalize(client, 42)
    end
  end

  defp received_room(client) do
    {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, message(%{}))
    signal.data["room_id"]
  end

  defp message(fields) do
    Map.merge(
      %{
        "type" => "message",
        "id" => "a1",
        "serviceUrl" => @service_url,
        "conversation" => %{"id" => "c1", "conversationType" => "personal"},
        "from" => %{"id" => "29:u1", "aadObjectId" => "aad-1", "name" => "Ada"},
        "recipient" => %{"id" => "b1"},
        "text" => "hello"
      },
      fields
    )
  end
end
