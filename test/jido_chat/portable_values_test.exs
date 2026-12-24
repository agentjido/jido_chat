defmodule Jido.Chat.PortableValuesTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.{
    Actor,
    AI,
    Card,
    Content,
    FileSource,
    IdentitySource,
    Markdown,
    Media,
    Message,
    Modal,
    Post,
    Principal,
    ResourceRef,
    StreamChunk
  }

  alias Jido.Chat.Errors.Validation

  test "actor and resource values accept wire maps and round trip" do
    actor =
      Actor.new(%{
        "id" => "user-1",
        "display_name" => "Ada",
        "is_bot" => true
      })

    assert actor.kind == :bot
    assert actor.display_name == "Ada"
    assert Actor.from_map(Actor.to_map(actor)) == actor

    reference = ResourceRef.new(%{"id" => "file-1", "client_id" => "support", "kind" => "file"})
    assert ResourceRef.from_map(ResourceRef.to_map(reference)) == reference
    assert is_map(Actor.schema())
    assert Actor.new(%{id: "bot-1", kind: :unknown, is_bot: true}).kind == :bot
    assert Actor.new(%{id: "human-1", kind: :human, is_bot: true}).kind == :human
  end

  test "file sources require exactly one portable source" do
    reference = ResourceRef.new(%{id: "file-1", client_id: "support", kind: :file})
    source = FileSource.reference(reference, filename: "report.txt")

    assert FileSource.from_map(FileSource.to_map(source)) == source

    assert_raise Jido.Chat.Errors.Validation, fn ->
      FileSource.new(%{kind: :url, url: "https://example.test/file", content_base64: "YQ=="})
    end

    assert is_map(FileSource.schema())
    assert FileSource.base64("YQ==", "a.txt").content_base64 == "YQ=="

    assert_raise Jido.Chat.Errors.Validation, fn ->
      FileSource.base64("not-base64", "a.txt")
    end
  end

  test "media keeps a known audio role only on audio and round trips it" do
    source = FileSource.url("https://example.test/a.ogg")

    voice =
      Media.new(%{"kind" => "audio", "source" => source, "media_type" => "audio/ogg", "audio_role" => "voice_note"})

    file = Media.new(%{kind: :audio, source: source, media_type: "audio/ogg", audio_role: :audio_file})

    assert voice.audio_role == :voice_note
    assert file.audio_role == :audio_file
    assert voice.media_type == file.media_type
    assert Media.from_map(Media.to_map(voice)) == voice
    assert Media.new(%{kind: :audio, source: source, audio_role: "podcast"}).audio_role == nil
    assert Media.new(%{kind: :audio, source: source}).audio_role == nil
    assert Media.new(%{kind: :video, source: source, audio_role: :voice_note}).audio_role == nil
  end

  test "a received message carries the quoted message's media apart from its own" do
    quoted = %{
      "kind" => "audio",
      "resource_ref" => %{"id" => "voice-42", "client_id" => "support", "kind" => "media"},
      "media_type" => "audio/ogg",
      "audio_role" => "voice_note"
    }

    data = %{
      "item_id" => "item-43",
      "delivery_id" => "delivery-43",
      "room_id" => "room-1",
      "message_id" => "43",
      "sender" => %{"id" => "user-1"},
      "text" => "And in 2018?",
      "reply_to_id" => "42",
      "media" => [],
      "reply_context" => %{"message_id" => "42", "media" => [quoted]}
    }

    assert {:ok, signal} = Jido.Chat.Signal.Policy.new(Jido.Chat.Signal.MessageReceived, data)
    assert signal.data["media"] == []
    assert [%{"audio_role" => "voice_note"}] = signal.data["reply_context"]["media"]

    assert {:error, _} =
             Jido.Chat.Signal.Policy.new(
               Jido.Chat.Signal.MessageReceived,
               put_in(data, ["reply_context", "media"], [Map.put(quoted, "audio_role", "podcast")])
             )
  end

  test "all content variants keep portable values and accessible fallbacks" do
    reference = ResourceRef.new(%{id: "file-1", client_id: "support", kind: :file})
    source = FileSource.reference(reference, filename: "report.txt")
    media = Media.new(%{kind: :file, source: source, name: "Report"})

    values = [
      {Content.new("Plain"), "Plain"},
      {Content.markdown("**Ready**"), "**Ready**"},
      {Content.card(Card.new(%{title: "Status"})), "Status"},
      {Content.media(media), "Report"},
      {Content.file(source), "report.txt"},
      {Content.tool_use("call-1", "lookup", %{"id" => 1}), "lookup"},
      {Content.tool_result("call-1", "Done"), "Done"},
      {Content.tool_result("call-2", %{"count" => 1}), ~s(%{"count" => 1})}
    ]

    assert is_map(Content.schema())

    Enum.each(values, fn {content, fallback} ->
      assert Content.fallback_text(content) == fallback
      assert Content.from_map(Content.to_map(content)) == content
    end)

    assert {:error, _errors} = Jido.Joi.parse(Content.schema(), %{kind: :card, card: %{bad: true}})
    assert {:error, _errors} = Jido.Joi.parse(Content.schema(), %{kind: :markdown, markdown: %{bad: true}})

    for attrs <- [
          %{kind: :text, text: ""},
          %{kind: :card},
          %{kind: :file},
          %{kind: :tool_use, tool_call_id: "call-1", tool_name: "lookup"},
          %{kind: :tool_result, tool_call_id: "call-1"}
        ] do
      assert_raise Validation, fn -> Content.new(attrs) end
    end
  end

  test "posts preserve rich content through portable maps" do
    reference = ResourceRef.new(%{id: "image-1", client_id: "support", kind: :media})

    media =
      Media.new(%{
        kind: :image,
        source: FileSource.reference(reference),
        alt_text: "Status chart"
      })

    post =
      Post.new(%{
        content: [
          Content.text("Ready"),
          Content.markdown("**Ship it**"),
          Content.media(media)
        ],
        mentions: ["operator"],
        reply_to_id: "message-1"
      })

    assert Post.from_map(Post.to_map(post)) == post
    assert Post.fallback_text(post) == "Ready\n**Ship it**\nStatus chart"
  end

  test "messages convert to portable AI history" do
    message =
      Message.new(%{
        id: "message-2",
        room_id: "room-1",
        actor: Actor.new(%{id: "assistant", kind: :agent}),
        role: :assistant,
        content: [Content.text("Done")]
      })

    assert Message.from_map(Message.to_map(message)) == message
    assert AI.to_messages([message]) == [%{"role" => "assistant", "content" => "Done"}]
  end

  test "portable values reject process-local terms before serialization" do
    source = FileSource.url("https://example.test/file")
    actor = Actor.new(%{id: "actor-1"})

    builders = [
      fn -> Actor.new(%{id: "actor-1", metadata: %{owner: self()}}) end,
      fn -> ResourceRef.new(%{id: "file-1", client_id: "client-1", kind: :file, metadata: %{owner: self()}}) end,
      fn -> FileSource.new(%{kind: :url, url: "https://example.test/file", metadata: %{owner: self()}}) end,
      fn -> Media.new(%{kind: :file, source: source, metadata: %{owner: self()}}) end,
      fn -> Content.new(%{kind: :text, text: "Hello", metadata: %{owner: self()}}) end,
      fn -> Post.text("Hello", metadata: %{owner: self()}) end,
      fn ->
        Message.new(%{
          id: "message-1",
          room_id: "room-1",
          actor: actor,
          content: [Content.text("Hello")],
          metadata: %{owner: self()}
        })
      end,
      fn -> Principal.new(%{id: "principal-1", kind: :human, attributes: %{owner: self()}}) end,
      fn ->
        IdentitySource.new(%{
          provider: "test",
          account_id: "account-1",
          external_id: "external-1",
          metadata: %{owner: self()}
        })
      end,
      fn -> Card.new(%{title: "Status", metadata: %{owner: self()}}) end,
      fn -> Card.ChartData.new(%{label: "Ready", value: 1, metadata: %{owner: self()}}) end,
      fn -> Card.ChartSeries.new(%{name: "Ready", values: [1], metadata: %{owner: self()}}) end,
      fn -> Card.Component.new(%{kind: :text, text: "Ready", metadata: %{owner: self()}}) end,
      fn -> Markdown.root([], metadata: %{owner: self()}) end,
      fn -> Markdown.Node.new(%{type: :text, text: "Ready", metadata: %{owner: self()}}) end,
      fn -> Modal.new(%{title: "Status", metadata: %{owner: self()}}) end,
      fn -> Modal.Element.new(%{kind: :text_input, id: "status", metadata: %{owner: self()}}) end,
      fn -> StreamChunk.new(%{kind: :data, payload: %{owner: self()}}) end
    ]

    Enum.each(builders, fn builder ->
      assert_raise Validation, builder
    end)

    assert_raise Validation, fn -> Content.tool_result("call-1", fn -> :local end) end
  end

  test "portable values preserve supported conversions and reject key collisions" do
    actor =
      Actor.new(%{
        id: "actor-1",
        metadata: %{
          datetime: ~U[2026-01-01 00:00:00Z],
          naive: ~N[2026-01-01 00:00:00],
          set: MapSet.new(["one"]),
          tuple: {"one", "two"},
          matcher: ~r/hello/i
        }
      })

    assert Actor.to_map(actor)["metadata"] == %{
             "datetime" => "2026-01-01T00:00:00Z",
             "naive" => "2026-01-01T00:00:00",
             "set" => ["one"],
             "tuple" => ["one", "two"],
             "matcher" => %{"source" => "hello", "opts" => Regex.opts(~r/hello/i)}
           }

    collision = Map.put(%{:trace => "atom"}, "trace", "string")

    assert_raise Validation, fn ->
      Actor.new(%{id: "actor-1", metadata: collision})
    end

    assert_raise Validation, fn ->
      Actor.new(%{:id => "atom", "id" => "string"})
    end

    for invalid_key <- [1, 1.0] do
      assert_raise Validation, fn ->
        Actor.new(%{id: "actor-1", metadata: %{invalid_key => "value"}})
      end

      collision = %{invalid_key => "number", to_string(invalid_key) => "string"}

      assert_raise Validation, fn ->
        Actor.new(%{id: "actor-1", metadata: collision})
      end
    end
  end

  test "rendering revival rejects type marker collisions before removal" do
    values = [
      {Card, Card.new(%{title: "Card"})},
      {Card.ChartData, Card.ChartData.new(%{label: "Ready", value: 1})},
      {Card.ChartSeries, Card.ChartSeries.new(%{name: "Ready", values: [1]})},
      {Card.Component, Card.Component.new(%{kind: :text, text: "Ready"})},
      {Markdown, Markdown.root([])},
      {Markdown.Node, Markdown.Node.new(%{type: :text, text: "Ready"})},
      {Modal, Modal.new(%{title: "Modal"})},
      {Modal.Element, Modal.Element.new(%{kind: :text_input, id: "input"})},
      {StreamChunk, StreamChunk.text("Ready")}
    ]

    Enum.each(values, fn {module, value} ->
      map = module.to_map(value) |> Map.put(:__type__, "conflict")

      assert_raise Validation, fn -> module.from_map(map) end
    end)
  end

  test "rendering helpers reject option key collisions before selection" do
    opts = %{"metadata" => %{"source" => "string"}, metadata: %{"source" => "atom"}}

    builders = [
      fn -> Card.text("Ready", opts) end,
      fn -> Markdown.root([], opts) end,
      fn -> Modal.text_input("input", "Input", opts) end,
      fn -> StreamChunk.text("Ready", opts) end
    ]

    Enum.each(builders, fn builder ->
      assert_raise Validation, builder
    end)
  end

  test "content accepts only the fields for its selected kind" do
    invalid_values = [
      %{kind: :text, text: "plain", markdown: "**hidden**"},
      %{kind: :tool_use, tool_call_id: "call-1", tool_name: "lookup", tool_input: %{}, tool_result: "hidden"},
      %{kind: :text, text: "plain", tool_error: true}
    ]

    Enum.each(invalid_values, fn attrs ->
      assert_raise Validation, fn -> Content.new(attrs) end
    end)

    assert Content.tool_result("call-1", "failed", true).tool_error
  end

  test "Runtime room schemas reject unsafe portable terms" do
    safe_post = Post.to_map(Post.text("Hello"))
    unsafe_post = put_in(safe_post["metadata"]["owner"], self())

    safe_message =
      Message.new(%{
        id: "message-1",
        room_id: "room-1",
        actor: Actor.new(%{id: "actor-1"}),
        content: [Content.text("Hello")]
      })
      |> Message.to_map()

    unsafe_message = put_in(safe_message["metadata"]["owner"], self())

    assert {:ok, _post} = Jido.Joi.parse(Jido.Chat.Runtime.Signal.Room.post_schema(), safe_post)
    assert {:error, _errors} = Jido.Joi.parse(Jido.Chat.Runtime.Signal.Room.post_schema(), unsafe_post)
    assert {:ok, _message} = Jido.Joi.parse(Jido.Chat.Runtime.Signal.Room.message_schema(), safe_message)
    assert {:error, _errors} = Jido.Joi.parse(Jido.Chat.Runtime.Signal.Room.message_schema(), unsafe_message)
  end

  test "portable public values expose Joi schemas" do
    for module <- [
          IdentitySource,
          Media,
          Message,
          Post,
          ResourceRef,
          Card.Component,
          Modal.Element
        ] do
      assert is_map(module.schema())
    end
  end
end
