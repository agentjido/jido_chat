defmodule Jido.Chat.WhatsApp.NormalizerCoverageTest do
  use ExUnit.Case, async: true

  alias Amarula.Address
  alias Jido.Chat
  alias Jido.Chat.Client
  alias Jido.Chat.Errors.Contract
  alias Jido.Chat.Signal.{Identity, MessageDeleted, MessageUpdated, NormalizationFailed, ReactionRemoved}
  alias Jido.Chat.WhatsApp.{Adapter, Message, TestTransport}

  @room "15551234567@s.whatsapp.net"
  @group "120363@g.us"
  @sender "15550002222@s.whatsapp.net"
  @key :binary.copy(<<1>>, 32)

  defmodule RaisingTransport do
    @moduledoc false
    def resolve_conn(_opts), do: {:ok, self()}
    def media_reference(_conn, _media), do: raise("media reference exploded")
  end

  defmodule ThrowingTransport do
    @moduledoc false
    def resolve_conn(_opts), do: {:ok, self()}
    def media_reference(_conn, _media), do: throw(:media_reference_thrown)
  end

  defp client do
    Client.new!(Adapter,
      id: "whatsapp-cov-#{System.unique_integer([:positive])}",
      config: [profile: "p"],
      transport: TestTransport
    )
  end

  defp media_payload(id, content) do
    %{id: id, channel_jid: @room, from_jid: @sender, type: :media, content: content}
  end

  defp media_content(kind, extra \\ %{}) do
    Map.merge(%{kind: kind, media_key: @key, direct_path: "/media/#{kind}"}, extra)
  end

  defp assert_failure(signal, delivery, code, kind, index) do
    assert signal.type == NormalizationFailed.type()
    assert signal.data["code"] == code
    assert signal.data["provider_kind"] == kind
    assert signal.data["item_index"] == index
    assert signal.data["delivery_id"] == delivery.id
    assert "whatsapp:failure:" <> _ = signal.data["item_id"]
  end

  describe "edits" do
    test "an edit payload becomes a message.updated fact for the edited message" do
      value = client()

      payload = %{
        id: "edit-wire",
        channel_jid: @room,
        from_jid: @sender,
        pushname: "Alice",
        type: "edit",
        text: "fixed text",
        content: %{"key" => %{"jid" => @room, "id" => "m-1"}},
        timestamp: 1_700_000_000_123
      }

      assert {:ok, delivery} = Chat.normalize(value, payload)
      assert "whatsapp:" <> _ = delivery.id
      assert [signal] = delivery.signals
      assert signal.type == MessageUpdated.type()
      assert signal.subject == Identity.conversation_subject(value.id, @room)
      assert signal.source == value.source

      assert "whatsapp:item:" <> _ = signal.data["item_id"]

      assert Map.delete(signal.data, "item_id") == %{
               "delivery_id" => delivery.id,
               "room_id" => @room,
               "message_id" => "m-1",
               "text" => "fixed text",
               "sender" => %{
                 "id" => @sender,
                 "username" => @sender,
                 "display_name" => "Alice",
                 "is_self" => false
               },
               "timestamp" => "2023-11-14T22:13:20.123Z"
             }
    end

    test "an edit without an author or a representable timestamp omits sender and timestamp" do
      payload = %{
        id: "edit-2",
        channel_jid: @group,
        type: :edit,
        text: "anonymous",
        content: %{id: "m-2"},
        timestamp: 100_000_000_000_000_000_000
      }

      assert {:ok, %{signals: [signal]}} = Chat.normalize(client(), payload)
      assert signal.type == MessageUpdated.type()
      assert signal.data["message_id"] == "m-2"
      assert signal.data["room_id"] == @group
      refute Map.has_key?(signal.data, "sender")
      refute Map.has_key?(signal.data, "timestamp")
      refute Map.has_key?(signal.data, "media")
    end

    test "an edit without any target id is reported as an invalid edit item" do
      payload = %{channel_jid: @room, from_jid: @sender, type: :edit, text: "lost"}

      assert {:ok, delivery} = Chat.normalize(client(), payload)
      assert [failure] = delivery.signals
      assert_failure(failure, delivery, "invalid_item", "edit", 0)
      assert failure.data["room_id"] == @room
    end
  end

  describe "revokes" do
    test "an Amarula revoke message becomes a message.deleted fact for the revoked message" do
      value = client()

      msg = %Amarula.Msg{
        id: "revoke-wire",
        channel: Address.group("120363"),
        from: Address.pn("15550002222"),
        type: :revoke,
        content: %Amarula.Content.Revoke{key: {Address.group("120363"), "orig-1", false, Address.pn("15550002222")}},
        timestamp: 1_700_000_000,
        raw: nil
      }

      assert {:ok, delivery} = Chat.normalize(value, msg)
      assert [signal] = delivery.signals
      assert signal.type == MessageDeleted.type()
      assert signal.subject == Identity.conversation_subject(value.id, @group)
      assert "whatsapp:item:" <> _ = signal.data["item_id"]

      assert Map.delete(signal.data, "item_id") == %{
               "delivery_id" => delivery.id,
               "room_id" => @group,
               "message_id" => "orig-1",
               "actor_id" => @sender,
               "timestamp" => "2023-11-14T22:13:20Z"
             }
    end

    test "wrapped Amarula messages normalize to the same delivery as the bare message" do
      value = client()

      msg = %Amarula.Msg{
        id: "revoke-wire",
        channel: Address.pn("15551234567"),
        type: :revoke,
        content: %Amarula.Content.Revoke{key: {Address.pn("15551234567"), "orig-2", true}},
        raw: nil
      }

      assert {:ok, bare} = Chat.normalize(value, msg)
      assert {:ok, atom_wrapped} = Chat.normalize(value, %{message: msg})
      assert {:ok, string_wrapped} = Chat.normalize(value, %{"message" => msg})

      assert atom_wrapped.id == bare.id
      assert string_wrapped.id == bare.id
      assert [signal] = string_wrapped.signals
      assert signal.type == MessageDeleted.type()
      assert signal.data["message_id"] == "orig-2"
      assert signal.data["room_id"] == @room
      refute Map.has_key?(signal.data, "actor_id")
      refute Map.has_key?(signal.data, "timestamp")
    end

    test "a revoke without a room is reported as an invalid revoke item" do
      assert {:ok, delivery} = Chat.normalize(client(), %{"type" => "revoke", "id" => "r-1"})
      assert [failure] = delivery.signals
      assert_failure(failure, delivery, "invalid_item", "revoke", 0)
      refute Map.has_key?(failure.data, "room_id")
    end

    test "a revoke without any target id is reported as an invalid revoke item" do
      assert {:ok, delivery} = Chat.normalize(client(), %{type: :revoke, channel_jid: @room})
      assert [failure] = delivery.signals
      assert_failure(failure, delivery, "invalid_item", "revoke", 0)
      assert failure.data["room_id"] == @room
    end
  end

  describe "reactions from Amarula messages" do
    test "an empty-emoji Amarula reaction becomes reaction.removed" do
      msg = %Amarula.Msg{
        id: "reaction-wire",
        channel: Address.pn("15551234567"),
        from: Address.pn("15550002222"),
        type: :reaction,
        content: %Amarula.Content.Reaction{key: {Address.pn("15551234567"), "m-9", true}, emoji: ""},
        raw: nil
      }

      assert {:ok, %{signals: [signal]}} = Chat.normalize(client(), msg)
      assert signal.type == ReactionRemoved.type()
      assert signal.data["message_id"] == "m-9"
      assert signal.data["actor_id"] == @sender
      assert signal.data["room_id"] == @room
      assert signal.data["reaction"] == nil
    end
  end

  describe "media" do
    test "a voice note and an audio file with one media type carry distinct audio roles" do
      items = [
        media_payload("voice", media_content("audio", %{mimetype: "audio/ogg", ptt: true})),
        media_payload("song", media_content("audio", %{mimetype: "audio/ogg", ptt: false})),
        media_payload("plain", media_content("audio", %{mimetype: "audio/ogg"})),
        media_payload("pic", media_content("image", %{mimetype: "image/png", ptt: true}))
      ]

      assert {:ok, delivery} = Chat.normalize(client(), items, conn: self())
      media = Enum.map(delivery.signals, fn signal -> hd(signal.data["media"]) end)

      assert Enum.map(media, & &1["audio_role"]) == ["voice_note", "audio_file", nil, nil]
      assert Enum.map(media, & &1["media_type"]) == ["audio/ogg", "audio/ogg", "audio/ogg", "image/png"]
    end

    test "each media kind maps to its public kind with descriptive fields" do
      items = [
        media_payload("img", media_content("image", %{mimetype: "image/png"})),
        media_payload("aud", media_content("audio", %{seconds: 7})),
        media_payload(
          "vid",
          media_content("video", %{mimetype: "video/mp4", width: 640, height: 480, seconds: 12})
        ),
        media_payload("doc-str", media_content("file", %{file_name: "report.pdf"})),
        media_payload("stk", media_content("sticker")),
        media_payload("doc-atom", media_content(:document, %{width: -1}))
      ]

      value = client()
      assert {:ok, delivery} = Chat.normalize(value, items, conn: self())
      assert length(delivery.signals) == 6
      assert Enum.all?(delivery.signals, &(&1.type == "jido.chat.message.received"))

      media = Enum.map(delivery.signals, fn signal -> hd(signal.data["media"]) end)
      assert Enum.map(media, & &1["kind"]) == ["image", "audio", "video", "file", "image", "file"]

      ref = %{"client_id" => value.id, "kind" => "media", "id" => "whatsapp://media/v1/test-reference"}
      assert Enum.all?(media, &(&1["resource_ref"] == ref))

      [image, audio, video, document, _sticker, atom_document] = media
      assert image["media_type"] == "image/png"
      assert audio["duration"] == 7

      assert Map.take(video, ["media_type", "width", "height", "duration"]) == %{
               "media_type" => "video/mp4",
               "width" => 640,
               "height" => 480,
               "duration" => 12
             }

      assert document["name"] == "report.pdf"
      refute Map.has_key?(atom_document, "width")
    end

    test "media without a usable kind or location is reported as an invalid media item" do
      items = [
        media_payload("gif", media_content(:gif)),
        media_payload("http", %{kind: :image, media_key: @key, url: "http://mmg.whatsapp.net/x"}),
        media_payload("nowhere", %{kind: :image, media_key: @key})
      ]

      assert {:ok, delivery} = Chat.normalize(client(), items, conn: self())
      assert [gif, http, nowhere] = delivery.signals
      assert_failure(gif, delivery, "invalid_item", "media", 0)
      assert_failure(http, delivery, "invalid_item", "media", 1)
      assert_failure(nowhere, delivery, "invalid_item", "media", 2)
      assert Enum.all?(delivery.signals, &(&1.data["room_id"] == @room))
    end

    test "a transport that raises or throws while referencing media yields an invalid media item" do
      payload = media_payload("img", media_content(:image))

      for transport <- [RaisingTransport, ThrowingTransport] do
        assert {:ok, delivery} = Chat.normalize(client(), payload, transport: transport)
        assert [failure] = delivery.signals
        assert_failure(failure, delivery, "invalid_item", "media", 0)
      end
    end
  end

  describe "limits and odd input shapes" do
    test "a fact that exceeds the signal size limit fails the whole delivery" do
      big = %{id: "big", channel_jid: @room, from_jid: @sender, type: :text, text: String.duplicate("a", 300_000)}

      assert {:error, %Contract{code: :signal_too_large}} =
               Chat.normalize(client(), [big, %{type: :unknown}])
    end

    test "non-map items are unsupported failures without a room" do
      assert {:ok, delivery} =
               Chat.normalize(client(), [
                 %{id: "m-1", channel_jid: @room, from_jid: @sender, type: :text, text: "hi"},
                 42
               ])

      assert [message, failure] = delivery.signals
      assert message.type == "jido.chat.message.received"
      assert_failure(failure, delivery, "unsupported_item", "unknown", 1)
      refute Map.has_key?(failure.data, "room_id")
      assert failure.subject == nil
    end

    test "structured provider ids still produce stable, distinct failure identities" do
      value = client()
      date_item = %{id: ~D[2024-01-01], type: :poll, channel_jid: @room}
      string_item = %{id: "2024-01-01", type: :poll, channel_jid: @room}

      assert {:ok, first} = Chat.normalize(value, date_item)
      assert {:ok, second} = Chat.normalize(value, date_item)
      assert {:ok, other} = Chat.normalize(value, string_item)

      assert first.id == second.id
      refute first.id == other.id
      assert [failure] = first.signals
      assert_failure(failure, first, "unsupported_item", "unknown", 0)
      assert failure.data["room_id"] == @room
      assert failure.data["item_id"] == hd(second.signals).data["item_id"]
    end

    test "an id that cannot be rendered as text fails the delivery as invalid" do
      item = %{id: %{"nested" => 1}, type: :text, channel_jid: @room}

      assert {:error, %Contract{code: :invalid_delivery}} = Chat.normalize(client(), item)
    end

    test "the adapter rejects a non-client or non-list options" do
      assert {:error, %Contract{code: :invalid_delivery}} = Adapter.normalize(:not_a_client, %{}, [])
      assert {:error, %Contract{code: :invalid_delivery}} = Adapter.normalize(client(), %{}, :bad)
    end
  end

  describe "Message helpers" do
    test "incoming_attrs/1 accepts an Amarula message directly" do
      msg = %Amarula.Msg{
        id: "m-1",
        channel: Address.pn("15551234567"),
        from: Address.pn("15550002222"),
        type: :text,
        content: "hello",
        raw: nil
      }

      assert {:ok, attrs} = Message.incoming_attrs(msg)
      assert attrs.external_room_id == @room
      assert attrs.external_user_id == @sender
      assert attrs.text == "hello"
      assert attrs.chat_type == :dm
      assert attrs.metadata.message_type == :text
    end

    test "incoming_attrs/1 rejects unsupported chats and cleans placeholder names and timestamps" do
      assert {:error, :unsupported_chat_type} =
               Message.incoming_attrs(%{channel_jid: "status@broadcast", type: :text})

      assert {:ok, tilde} = Message.incoming_attrs(%{channel_jid: @room, from_jid: @sender, pushname: " ~ "})
      assert tilde.display_name == nil
      assert tilde.author.full_name == nil

      assert {:ok, float} = Message.incoming_attrs(%{channel_jid: @room, timestamp: 1.5})
      assert float.timestamp == 1.5
    end

    test "thread_id/1 and thread_id/2 build chat-scoped routing keys" do
      assert Message.thread_id(nil) == nil
      assert Message.thread_id(@room, nil) == "whatsapp:" <> @room
      assert Message.thread_id(@room, "m-1") == "whatsapp:" <> @room <> ":m-1"
    end

    test "address_to_jid/1 returns nil for an address with no jid" do
      assert Message.address_to_jid(%Address{user: "", kind: :none}) == nil
    end

    test "reaction_event/1 rejects reactions whose content is not a map" do
      assert {:error, :missing_reaction_target} =
               Message.reaction_event(%{channel_jid: @room, type: :reaction, content: "oops"})
    end

    test "to_payload/1 normalizes string text types and empty other messages" do
      text = %Amarula.Msg{channel: Address.pn("15551234567"), type: "text", content: "hi", raw: nil}
      assert %{type: :text, content: "hi", text: "hi"} = Message.to_payload(text)

      other = %Amarula.Msg{channel: Address.pn("15551234567"), type: :pin, content: nil, raw: nil}
      assert %{type: :other, content: nil, text: nil} = Message.to_payload(other)
    end

    test "to_payload/1 flattens content structs, references, and nested values" do
      edit = %Amarula.Msg{
        channel: Address.pn("15551234567"),
        type: :edit,
        content: %Amarula.Content.Edit{key: {Address.pn("15551234567"), "m-1", true}, text: "new"},
        raw: nil
      }

      assert %{type: :edit, content: %{key: %{jid: @room, id: "m-1", from_me: true}, text: "new"}} =
               Message.to_payload(edit)

      revoke = %Amarula.Msg{
        channel: Address.group("120363"),
        type: :revoke,
        content: %Amarula.Content.Revoke{key: {Address.group("120363"), "m-2", false, Address.pn("15550002222")}},
        raw: nil
      }

      assert %{type: :revoke, content: %{key: %{jid: @group, id: "m-2", from_me: false, participant: @sender}}} =
               Message.to_payload(revoke)

      reaction = %Amarula.Msg{
        channel: Address.pn("15551234567"),
        type: :reaction,
        content: %Amarula.Content.Reaction{key: {Address.pn("15551234567"), "m-3"}, emoji: "👍"},
        raw: nil
      }

      assert %{type: :reaction, content: %{key: %{jid: @room, id: "m-3"}, emoji: "👍"}} =
               Message.to_payload(reaction)

      poll = %Amarula.Msg{
        channel: Address.pn("15551234567"),
        type: :poll,
        content: %{
          author: Address.pn("15550002222"),
          voters: [Address.pn("15550002222"), "raw"],
          target: {Address.pn("15551234567"), "m-4"},
          nested: %{who: Address.group("120363")}
        },
        raw: nil
      }

      assert Message.to_payload(poll).content == %{
               author: @sender,
               voters: [@sender, "raw"],
               target: %{jid: @room, id: "m-4"},
               nested: %{who: @group}
             }

      assert Message.to_payload(poll).type == :other
    end
  end
end
