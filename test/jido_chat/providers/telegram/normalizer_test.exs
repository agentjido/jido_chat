defmodule Jido.Chat.Telegram.NormalizerTest do
  use ExUnit.Case, async: true
  alias Jido.Chat.Delivery
  alias Jido.Chat.Signal.Identity
  alias Jido.Chat.Telegram.Adapter

  setup do
    {:ok, binding} = new_client(Adapter, id: "normalizer", token: "fixture-token", bot_id: 99, bot_username: "bot")
    %{binding: binding}
  end

  defp message(extra \\ %{}) do
    Map.merge(
      %{
        "message_id" => 7,
        "chat" => %{"id" => -123, "type" => "supergroup", "title" => "Group"},
        "from" => %{"id" => 42, "username" => "peer", "first_name" => "Peer", "last_name" => "Name"},
        "text" => "hello",
        "date" => 100
      },
      extra
    )
  end

  defp update(id \\ 10, extra \\ %{}), do: Map.merge(%{"update_id" => id, "message" => message()}, extra)

  defp normalized(binding, input) do
    assert {:ok, %Delivery{} = delivery} = Jido.Chat.normalize(binding, input)
    catalog = Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions())

    for signal <- delivery.signals do
      assert signal.source == binding.source
      assert {:ok, json} = Jido.Signal.Codec.serialize(signal)
      assert {:ok, ^signal} = Jido.Signal.Catalog.decode(catalog, json)
      refute Map.has_key?(signal.data, "raw")
    end

    delivery
  end

  test "empty units remain valid and ordered batches retain every message", %{binding: binding} do
    assert normalized(binding, []).signals == []
    assert normalized(binding, %{"update_id" => 1}).signals == []
    unit = normalized(binding, [update(1), update(2), update(3)])
    assert Enum.map(unit.signals, & &1.data["item_id"]) == Enum.map(1..3, &"telegram:update:#{&1}:message")
    assert Enum.all?(unit.signals, &(&1.data["delivery_id"] == unit.id))
  end

  test "webhook and polling share item identity without sharing a batch identity", %{binding: binding} do
    single = normalized(binding, update())
    batch = normalized(binding, [update()])
    assert single.id != batch.id
    assert hd(single.signals).data["item_id"] == hd(batch.signals).data["item_id"]
    assert hd(single.signals).subject == Identity.conversation_subject(binding.id, "-123")
  end

  test "message projection retains sender, thread, full text, reply and conversation data", %{binding: binding} do
    payload =
      update(10, %{
        "message" =>
          message(%{
            "message_thread_id" => 8,
            "is_topic_message" => true,
            "reply_to_message" => %{"message_id" => 6, "text" => "prior", "from" => %{"id" => 11}},
            "token" => "private-token",
            "private" => self()
          })
      })

    [fact] = normalized(binding, payload).signals
    assert fact.type == "jido.chat.message.received"
    assert fact.data["text"] == "hello"
    assert fact.data["thread_id"] == "8"
    assert fact.data["reply_to_id"] == "6"
    assert fact.data["reply_context"]["sender"]["id"] == "11"
    assert fact.data["sender"]["display_name"] == "Peer Name"
    assert fact.data["conversation_kind"] == "group"
    assert fact.data["conversation_name"] == "Group"
    refute Jason.encode!(fact.data) =~ "private-token"
  end

  test "only a flagged topic message has a thread; an ordinary reply's message_thread_id is not one",
       %{binding: binding} do
    reply = %{"reply_to_message" => %{"message_id" => 42, "text" => "prior"}}
    topic = %{"message_thread_id" => 9, "is_topic_message" => true}

    cases = [
      {%{}, nil, nil},
      {Map.put(reply, "message_thread_id", 42), "42", nil},
      {Map.merge(reply, %{"message_thread_id" => 42, "is_topic_message" => false}), "42", nil},
      {Map.merge(reply, %{"message_thread_id" => 42, "is_topic_message" => "true"}), "42", nil},
      {topic, nil, "9"},
      {Map.merge(reply, topic), "42", "9"}
    ]

    for {fields, reply_to, thread} <- cases do
      [fact, command] =
        normalized(binding, update(10, %{"message" => message(Map.put(fields, "text", "/go now"))})).signals

      assert fact.data["reply_to_id"] == reply_to
      assert fact.data["thread_id"] == thread
      assert Map.has_key?(fact.data, "thread_id") == not is_nil(thread)
      assert command.type == "jido.chat.slash_command.received"
      assert command.data["thread_id"] == thread
    end

    callback = fn fields ->
      %{
        "update_id" => 12,
        "callback_query" => %{"id" => "cb", "data" => "ok", "from" => %{"id" => 42}, "message" => message(fields)}
      }
    end

    [fact] = normalized(binding, callback.(Map.put(reply, "message_thread_id", 42))).signals
    assert fact.data["thread_id"] == nil
    [fact] = normalized(binding, callback.(topic)).signals
    assert fact.data["thread_id"] == "9"
  end

  test "voice notes and audio files carry distinct audio roles", %{binding: binding} do
    voice = %{"file_id" => "voice", "duration" => 3}
    audio = %{"file_id" => "song", "duration" => 180, "mime_type" => "audio/ogg", "file_name" => "song.ogg"}

    [fact] = normalized(binding, update(10, %{"message" => message(%{"voice" => voice})})).signals
    assert [%{"kind" => "audio", "media_type" => "audio/ogg", "audio_role" => "voice_note"}] = fact.data["media"]

    [fact] = normalized(binding, update(11, %{"message" => message(%{"audio" => audio})})).signals
    assert [%{"kind" => "audio", "media_type" => "audio/ogg", "audio_role" => "audio_file"}] = fact.data["media"]

    document = %{"file_id" => "doc", "mime_type" => "audio/mpeg"}
    [fact] = normalized(binding, update(12, %{"message" => message(%{"document" => document})})).signals
    assert [media] = fact.data["media"]
    assert media["kind"] == "audio"
    refute Map.has_key?(media, "audio_role")

    raw = %ExGram.Model.Message{
      message_id: 7,
      chat: %ExGram.Model.Chat{id: -123, type: "supergroup"},
      from: %ExGram.Model.User{id: 42, is_bot: false, first_name: "Peer"},
      voice: %ExGram.Model.Voice{file_id: "voice", file_unique_id: "u", duration: 3}
    }

    [fact] = normalized(binding, %{"update_id" => 13, "message" => raw}).signals
    assert [%{"audio_role" => "voice_note"}] = fact.data["media"]
  end

  test "a text reply to a voice note keeps the quoted media in the reply context", %{binding: binding} do
    quoted = %{
      "message_id" => 42,
      "from" => %{"id" => 11, "first_name" => "Ann"},
      "caption" => "listen",
      "voice" => %{"file_id" => "quoted-voice", "duration" => 3}
    }

    [fact] =
      normalized(binding, update(10, %{"message" => message(%{"text" => "Got it", "reply_to_message" => quoted})})).signals

    assert fact.data["media"] in [nil, []]
    assert fact.data["reply_to_id"] == "42"

    assert %{"message_id" => "42", "text" => "listen", "media" => [media]} = fact.data["reply_context"]
    assert media["kind"] == "audio"
    assert media["audio_role"] == "voice_note"
    assert media["resource_ref"]["id"] == "telegram://file/quoted-voice"

    photo_reply =
      message(%{
        "photo" => [%{"file_id" => "own-photo"}],
        "caption" => "mine",
        "reply_to_message" => %{"message_id" => 41, "text" => "plain"}
      })

    [fact] = normalized(binding, update(11, %{"message" => photo_reply})).signals
    assert [%{"resource_ref" => %{"id" => "telegram://file/own-photo"}}] = fact.data["media"]
    refute Map.has_key?(fact.data["reply_context"], "media")
  end

  test "text mentions keep the user ID and formatting entities are not mentions", %{binding: binding} do
    entities = [
      %{"type" => "bold", "offset" => 0, "length" => 3},
      %{"type" => "text_mention", "offset" => 4, "length" => 3, "user" => %{"id" => 77, "username" => "ann"}}
    ]

    payload = update(10, %{"message" => message(%{"text" => "Hi, Ann", "entities" => entities})})

    [fact] = normalized(binding, payload).signals
    refute fact.data["mentioned"]
    assert fact.data["mention_details"] == [%{"id" => "77", "username" => "ann", "offset" => 4, "length" => 3}]
  end

  test "custom emoji reactions keep the custom emoji ID", %{binding: binding} do
    payload = %{
      "update_id" => 10,
      "message_reaction" => %{
        "chat" => %{"id" => -123},
        "message_id" => 7,
        "user" => %{"id" => 42},
        "old_reaction" => [],
        "new_reaction" => [%{"type" => "custom_emoji", "custom_emoji_id" => "5368324170671202286"}]
      }
    }

    assert [%{type: "jido.chat.reaction.added"} = fact] = normalized(binding, payload).signals
    assert fact.data["reaction"] == "custom_emoji:5368324170671202286"
  end

  test "channel chats are channel conversations", %{binding: binding} do
    chat = %{"id" => -100_123, "type" => "channel", "title" => "News"}
    [fact] = normalized(binding, update(10, %{"message" => message(%{"chat" => chat})})).signals
    assert fact.data["conversation_kind"] == "channel"
  end

  test "edited messages and edited channel posts are update facts", %{binding: binding} do
    for kind <- ~w(edited_message edited_channel_post) do
      [fact] = normalized(binding, %{"update_id" => 20, kind => message(%{"edit_date" => 200})}).signals
      assert fact.type == "jido.chat.message.updated"
      assert fact.data["text"] == "hello"
      assert fact.data["timestamp"] == "1970-01-01T00:03:20Z"
    end
  end

  test "slash commands preserve the complete message and a separate command fact", %{binding: binding} do
    [received, command] =
      normalized(binding, update(10, %{"message" => message(%{"text" => "/hello@bot some arguments"})})).signals

    assert received.data["text"] == "/hello@bot some arguments"
    assert command.type == "jido.chat.slash_command.received"
    assert command.data["command"] == "hello"
    assert command.data["text"] == "some arguments"
  end

  test "UTF-16 mention offsets retain the provider text and target", %{binding: binding} do
    payload =
      update(10, %{
        "message" =>
          message(%{"text" => "😀 @bot hello", "entities" => [%{"type" => "mention", "offset" => 3, "length" => 4}]})
      })

    [fact] = normalized(binding, payload).signals
    assert fact.data["mentioned"]
    assert fact.data["mentions"] == ["@bot"]
    assert fact.data["mention_details"] == [%{"id" => "@bot", "username" => "@bot", "offset" => 3, "length" => 4}]
  end

  test "membership keeps restricted is_member and item identity across both transports", %{binding: binding} do
    member = %{"status" => "restricted", "is_member" => false, "user" => %{"id" => 42}}

    payload = %{
      "update_id" => 10,
      "chat_member" => %{
        "chat" => %{"id" => -123},
        "old_chat_member" => %{"status" => "member", "user" => %{"id" => 42}},
        "new_chat_member" => member
      }
    }

    [fact] = normalized(binding, payload).signals
    [polled] = normalized(binding, [payload]).signals
    assert fact.type == "jido.chat.membership.changed"
    assert fact.data["transition"] == "left"
    assert fact.data["current"]["is_member"] == false
    assert fact.data["item_id"] == polled.data["item_id"]
  end

  test "a membership service message retains every joined member without a message fact", %{binding: binding} do
    payload =
      update(10, %{"message" => message(%{"new_chat_members" => [%{"id" => 41}, %{"id" => 42}, %{"id" => 99}]})})

    facts = normalized(binding, payload).signals
    assert Enum.map(facts, & &1.data["participant_id"]) == ["41", "42", "99"]
    assert Enum.all?(facts, &(&1.type == "jido.chat.membership.changed"))
    assert List.last(facts).data["bot_self"]
  end

  test "reaction changes retain every removal and addition in order", %{binding: binding} do
    reaction = fn emoji -> %{"type" => "emoji", "emoji" => emoji} end

    payload = %{
      "update_id" => 10,
      "message_reaction" => %{
        "chat" => %{"id" => -123},
        "message_id" => 7,
        "user" => %{"id" => 42},
        "old_reaction" => Enum.map(["A", "B"], reaction),
        "new_reaction" => Enum.map(["B", "C", "D"], reaction)
      }
    }

    facts = normalized(binding, payload).signals

    assert Enum.map(facts, &{&1.type, &1.data["reaction"]}) == [
             {"jido.chat.reaction.removed", "A"},
             {"jido.chat.reaction.added", "C"},
             {"jido.chat.reaction.added", "D"}
           ]
  end

  test "callback queries select portable interaction data", %{binding: binding} do
    payload = %{
      "update_id" => 10,
      "callback_query" => %{
        "id" => "callback",
        "data" => "confirm",
        "from" => %{"id" => 42},
        "message" => message(),
        "token" => "private-token"
      }
    }

    [fact] = normalized(binding, payload).signals
    assert fact.type == "jido.chat.action.received"
    assert fact.data["interaction_id"] == "callback"
    assert fact.data["value"] == "confirm"
    refute Jason.encode!(fact.data) =~ "private-token"
  end

  test "media facts preserve dimensions, duration, and false sticker flags from ExGram structs", %{binding: binding} do
    for kind <- ["message", "edited_message"] do
      note = %ExGram.Model.VideoNote{file_id: "note", length: 240, duration: 1}

      raw = %ExGram.Model.Message{
        message_id: 7,
        chat: %ExGram.Model.Chat{id: -123, type: "supergroup"},
        from: %ExGram.Model.User{id: 42, is_bot: false, first_name: "Peer"},
        video_note: note
      }

      [fact] = normalized(binding, %{"update_id" => 10, kind => raw}).signals
      assert fact.type == if(kind == "message", do: "jido.chat.message.received", else: "jido.chat.message.updated")
      assert [%{"width" => 240, "height" => 240, "duration" => 1, "media_type" => "video/mp4"}] = fact.data["media"]
    end

    sticker = %ExGram.Model.Sticker{file_id: "sticker", width: 512, height: 512, is_animated: false, is_video: false}
    [fact] = normalized(binding, update(10, %{"message" => message(%{"sticker" => sticker})})).signals
    assert [media] = fact.data["media"]
    assert media["metadata"] == %{"telegram" => %{"is_animated" => false, "is_video" => false}}

    for {flags, kind, media_type} <- [
          {%{is_video: true, is_animated: false}, "video", "video/webm"},
          {%{is_video: false, is_animated: true}, "file", "application/x-tgsticker"}
        ] do
      sticker = struct!(ExGram.Model.Sticker, Map.merge(%{file_id: "sticker", width: 512, height: 512}, flags))
      [fact] = normalized(binding, update(10, %{"message" => message(%{"sticker" => sticker})})).signals
      assert [%{"kind" => ^kind, "media_type" => ^media_type}] = fact.data["media"]
    end
  end

  test "malformed items produce registered failures between valid messages", %{binding: binding} do
    facts = normalized(binding, [update(1), %{"update_id" => 2, "message" => %{}}, update(3)]).signals

    assert Enum.map(facts, & &1.type) == [
             "jido.chat.message.received",
             "jido.chat.normalization.failed",
             "jido.chat.message.received"
           ]

    assert Enum.at(facts, 1).data["code"] == "invalid_item"
    assert Enum.at(facts, 1).data["item_index"] == 1
  end

  test "missing provider IDs use a stable canonical digest for atom or string keys", %{binding: binding} do
    string = normalized(binding, %{"message" => message()})
    atom = normalized(binding, %{message: message()})
    assert string.id == atom.id
    assert hd(string.signals).data["item_id"] == hd(atom.signals).data["item_id"]
  end

  test "size, count and failure limits reject the complete batch", %{binding: binding} do
    for {input, code} <- [
          {Enum.map(1..101, &update/1), :too_many_signals},
          {Enum.map(1..21, &%{"update_id" => &1, "message" => %{}}), :too_many_failures},
          {update(1, %{"message" => message(%{"text" => String.duplicate("x", 262_144)})}), :signal_too_large},
          {Enum.map(1..6, &update(&1, %{"message" => message(%{"text" => String.duplicate("x", 200_000)})})),
           :delivery_too_large}
        ] do
      assert {:error, %Jido.Chat.Errors.Contract{code: ^code}} = Jido.Chat.normalize(binding, input)
    end
  end

  test "blank or non-string photo MIME values retain the JPEG provider fallback", %{binding: binding} do
    for mime <- [nil, "", " \t\n", 123] do
      [fact] =
        normalized(
          binding,
          update(10, %{"message" => message(%{"photo" => [%{"file_id" => "photo", "mime_type" => mime}]})})
        ).signals

      assert hd(fact.data["media"])["media_type"] == "image/jpeg"
    end
  end

  test "a channel post without a user sender uses the provider channel identity", %{binding: binding} do
    channel = message(%{"chat" => %{"id" => -123, "type" => "channel", "title" => "Publisher"}}) |> Map.delete("from")
    [fact] = normalized(binding, %{"update_id" => 10, "channel_post" => channel}).signals
    assert fact.data["sender"]["id"] == "-123"
    assert fact.data["conversation_kind"] == "channel"
  end

  defp new_client(adapter, opts) do
    Jido.Chat.Client.new(adapter,
      id: opts[:id],
      credentials: opts |> Keyword.take([:token, :secret_token, :signing_secret]) |> Map.new(),
      transport: opts[:transport] || adapter_transport(adapter),
      config: Keyword.drop(opts, [:id, :token, :secret_token, :signing_secret, :transport])
    )
  end

  defp adapter_transport(adapter) do
    if function_exported?(adapter, :default_transport, 0), do: adapter.default_transport(), else: nil
  end
end
