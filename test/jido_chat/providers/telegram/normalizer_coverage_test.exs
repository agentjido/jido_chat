defmodule Jido.Chat.Telegram.NormalizerCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Delivery
  alias Jido.Chat.Errors.Contract
  alias Jido.Chat.Telegram.Adapter

  setup do
    {:ok, binding} =
      Jido.Chat.Client.new(Adapter,
        id: "normalizer",
        credentials: %{token: "fixture-token"},
        config: [bot_id: 99, bot_username: "bot"]
      )

    %{binding: binding}
  end

  defp message(extra \\ %{}) do
    Map.merge(
      %{
        "message_id" => 7,
        "chat" => %{"id" => -123, "type" => "supergroup", "title" => "Group"},
        "from" => %{"id" => 42, "first_name" => "Peer"},
        "text" => "hello",
        "date" => 100
      },
      extra
    )
  end

  defp update(extra), do: %{"update_id" => 10, "message" => message(extra)}

  defp signals(binding, input) do
    assert {:ok, %Delivery{signals: signals}} = Jido.Chat.normalize(binding, input)
    signals
  end

  defp reaction_update(fields) do
    %{
      "update_id" => 10,
      "message_reaction" =>
        Map.merge(%{"chat" => %{"id" => -123}, "message_id" => 7, "old_reaction" => [], "new_reaction" => []}, fields)
    }
  end

  test "documents with an image, audio or video MIME type are classified by that MIME type", %{binding: binding} do
    for {mime, kind} <- [
          {"image/png", "image"},
          {"audio/mpeg", "audio"},
          {"video/quicktime", "video"},
          {"application/pdf", "file"}
        ] do
      document = %{"file_id" => "doc", "file_name" => "upload", "mime_type" => mime}
      [fact] = signals(binding, update(%{"document" => document, "caption" => "see"}))

      assert [media] = fact.data["media"]
      assert media["kind"] == kind
      assert media["media_type"] == mime
      assert media["name"] == "upload"
      assert media["caption"] == "see"
      assert media["resource_ref"]["id"] == "telegram://file/doc"
    end
  end

  test "video and animated stickers use the matching kind and provider MIME type", %{binding: binding} do
    video = %{"file_id" => "sv", "is_video" => true, "is_animated" => false, "width" => 512, "height" => 512}
    [fact] = signals(binding, update(%{"sticker" => video}))
    assert [%{"kind" => "video", "media_type" => "video/webm"} = media] = fact.data["media"]
    assert media["metadata"] == %{"telegram" => %{"is_animated" => false, "is_video" => true}}

    animated = %{"file_id" => "sa", "is_animated" => true, "is_video" => false}
    [fact] = signals(binding, update(%{"sticker" => animated}))
    assert [%{"kind" => "file", "media_type" => "application/x-tgsticker"}] = fact.data["media"]
  end

  test "media with an empty or missing provider file id makes the item a registered failure", %{binding: binding} do
    for document <- [%{"file_id" => "", "file_name" => "missing-id.pdf"}, %{"file_name" => "missing-id.pdf"}] do
      [fact] = signals(binding, update(%{"document" => document}))
      assert fact.type == "jido.chat.normalization.failed"
      assert fact.data["code"] == "invalid_item"
      assert fact.data["provider_kind"] == "message"
      assert fact.data["room_id"] == "-123"
    end
  end

  test "text mentions name the user and other entities are not mentions", %{binding: binding} do
    entities = [
      %{"type" => "bold", "offset" => 0, "length" => 2},
      %{"type" => "text_mention", "offset" => 3, "length" => 3, "user" => %{"id" => 99, "username" => "bot"}}
    ]

    [fact] = signals(binding, update(%{"text" => "hi Bot", "entities" => entities}))
    assert fact.data["mentions"] == ["99"]
    assert fact.data["mention_details"] == [%{"id" => "99", "username" => "bot", "offset" => 3, "length" => 3}]
    assert fact.data["mentioned"]

    [fact] =
      signals(binding, update(%{"text" => "hi Peer", "entities" => [%{"type" => "url", "offset" => 0, "length" => 2}]}))

    assert fact.data["mentions"] == []
    refute fact.data["mentioned"]
  end

  test "an unknown chat type and an unrepresentable date keep the message without guessing", %{binding: binding} do
    [fact] =
      signals(binding, update(%{"chat" => %{"id" => -123, "type" => "future_kind"}, "date" => 999_999_999_999_999}))

    assert fact.type == "jido.chat.message.received"
    assert fact.data["conversation_kind"] == "unknown"
    refute Map.has_key?(fact.data, "timestamp")
  end

  test "custom emoji reactions and chat actors use their provider identifiers", %{binding: binding} do
    custom = %{"type" => "custom_emoji", "custom_emoji_id" => "5368324170671202286"}

    [fact] =
      signals(binding, reaction_update(%{"actor_chat" => %{"id" => -100_555}, "new_reaction" => [custom]}))

    assert fact.type == "jido.chat.reaction.added"
    assert fact.data["reaction"] == "custom_emoji:5368324170671202286"
    assert fact.data["actor_id"] == "chat:-100555"
  end

  test "a removed reaction of an unrepresentable type is retained without a value", %{binding: binding} do
    [fact] = signals(binding, reaction_update(%{"user" => %{"id" => 42}, "old_reaction" => [%{"type" => "paid"}]}))
    assert fact.type == "jido.chat.reaction.removed"
    assert fact.data["reaction"] == nil
    assert fact.data["actor_id"] == "42"
  end

  test "reactions without a valid actor or value become registered failures", %{binding: binding} do
    emoji = %{"type" => "emoji", "emoji" => "👍"}

    for fields <- [
          %{"new_reaction" => [emoji]},
          %{"user" => %{"id" => 42}, "new_reaction" => [%{"type" => "paid"}]}
        ] do
      [fact] = signals(binding, reaction_update(fields))
      assert fact.type == "jido.chat.normalization.failed"
      assert fact.data["provider_kind"] == "message_reaction"
      assert fact.data["room_id"] == "-123"
    end
  end

  test "non-map provider items become failures with their provider kind", %{binding: binding} do
    [fact] = signals(binding, %{"update_id" => 10, "message_reaction" => "not-a-reaction"})
    assert fact.type == "jido.chat.normalization.failed"
    assert fact.data["provider_kind"] == "message_reaction"
    assert fact.data["code"] == "invalid_item"

    [received, invalid] = signals(binding, [%{"update_id" => 1, "message" => message()}, 5])
    assert received.type == "jido.chat.message.received"
    assert invalid.type == "jido.chat.normalization.failed"
    assert invalid.data["provider_kind"] == "invalid"
    assert invalid.data["item_index"] == 1
  end

  test "a joined member without a provider id becomes a registered failure", %{binding: binding} do
    [fact] = signals(binding, update(%{"new_chat_members" => [%{"first_name" => "Anonymous"}]}))
    assert fact.type == "jido.chat.normalization.failed"
    assert fact.data["provider_kind"] == "message"
  end

  test "an ExGram update with only an unsupported kind is an unsupported failure", %{binding: binding} do
    poll = %ExGram.Model.Poll{id: "poll", question: "Q?", options: [], total_voter_count: 0}
    [fact] = signals(binding, %ExGram.Model.Update{update_id: 10, poll: poll})
    assert fact.type == "jido.chat.normalization.failed"
    assert fact.data["code"] == "unsupported_item"
    assert fact.data["provider_kind"] == "unsupported"
  end

  test "updates without provider IDs use a stable digest of structs and lists", %{binding: binding} do
    raw = %ExGram.Model.Message{
      message_id: 7,
      chat: %ExGram.Model.Chat{id: -123, type: "supergroup"},
      from: %ExGram.Model.User{id: 42, is_bot: false, first_name: "Peer"},
      photo: [%ExGram.Model.PhotoSize{file_id: "small", file_unique_id: "s", width: 1, height: 1}]
    }

    assert {:ok, first} = Jido.Chat.normalize(binding, %{"message" => raw})
    assert {:ok, second} = Jido.Chat.normalize(binding, %{"message" => raw})
    assert first.id == second.id
    assert "telegram:digest:" <> _ = first.id

    assert {:ok, other} = Jido.Chat.normalize(binding, %{"message" => %{raw | message_id: 8}})
    refute other.id == first.id
  end

  test "an update without a provider ID and with non-portable values is an invalid delivery", %{binding: binding} do
    assert {:error, %Contract{code: :invalid_delivery}} =
             Jido.Chat.normalize(binding, %{"message" => message(%{"reply_markup" => {:tuple, self()}})})
  end
end
