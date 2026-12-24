defmodule Jido.Chat.Slack.SignalsContractTest do
  use Covenant.Case, component: "jido_chat_slack.signals", async: true
  @moduletag capture_log: true

  import Jido.Chat.Slack.ContractFixtures
  alias Jido.Chat
  alias Jido.Chat.Signal.{Identity, Policy}
  alias Jido.Chat.Slack.Signal.SendCard

  @private ["private-trigger", "https://hooks.slack.com/private-response", "xoxb-contract", "xapp-slack-contract"]

  defp event(type, fields, id) do
    %{
      "type" => "event_callback",
      "event_id" => id,
      "event" => Map.merge(%{"type" => type, "channel" => "C1", "user" => "U1", "ts" => "1700000000.000001"}, fields)
    }
  end

  defp interaction(type, fields) do
    Map.merge(
      %{
        "type" => type,
        "channel" => %{"id" => "C1"},
        "user" => %{"id" => "U1"},
        "trigger_id" => "private-trigger",
        "response_url" => "https://hooks.slack.com/private-response",
        "token" => "xoxb-contract"
      },
      fields
    )
  end

  defp facts do
    thread = %{
      "user_id" => "U1",
      "channel_id" => "C1",
      "thread_ts" => "1700000000.000009",
      "context" => %{"team_id" => "T1"}
    }

    view = %{"id" => "V1", "callback_id" => "survey", "state" => %{"values" => %{"b" => %{"a" => %{"value" => "yes"}}}}}

    [
      {"jido.chat.message.received", event("message", %{"text" => "hi <@UBOT>"}, "Ev1"),
       %{"message_id" => "1700000000.000001", "text" => "hi <@UBOT>", "mentioned" => true}},
      {"jido.chat.message.updated",
       event(
         "message",
         %{"subtype" => "message_changed", "message" => %{"ts" => "M1", "user" => "U1", "text" => "new"}},
         "Ev2"
       ), %{"message_id" => "M1", "text" => "new"}},
      {"jido.chat.message.deleted",
       event(
         "message",
         %{"subtype" => "message_deleted", "deleted_ts" => "M1", "previous_message" => %{"ts" => "M1"}},
         "Ev3"
       ), %{"message_id" => "M1"}},
      {"jido.chat.reaction.added",
       event("reaction_added", %{"reaction" => "eyes", "item" => %{"channel" => "C1", "ts" => "M1"}}, "Ev4"),
       %{"reaction" => "eyes", "message_id" => "M1", "actor_id" => "U1"}},
      {"jido.chat.reaction.removed",
       event("reaction_removed", %{"reaction" => "eyes", "item" => %{"channel" => "C1", "ts" => "M1"}}, "Ev5"),
       %{"reaction" => "eyes"}},
      {"jido.chat.action.received",
       interaction("block_actions", %{"action_ts" => "A1", "actions" => [%{"action_id" => "approve", "value" => "yes"}]}),
       %{"action_id" => "approve", "value" => "yes", "actor_id" => "U1"}},
      {"jido.chat.modal.submitted", interaction("view_submission", %{"view" => view}),
       %{"view_id" => "V1", "callback_id" => "survey", "values" => %{"b.a" => "yes"}}},
      {"jido.chat.modal.closed", interaction("view_closed", %{"view" => view}), %{"view_id" => "V1"}},
      {"jido.chat.options.requested",
       interaction("block_suggestion", %{"action_id" => "pick", "value" => "ad", "view" => %{"id" => "V2"}}),
       %{"action_id" => "pick", "query" => "ad"}},
      {"jido.chat.slash_command.received",
       %{
         "command" => "/ask",
         "text" => "hello",
         "channel_id" => "C1",
         "user_id" => "U1",
         "trigger_id" => "private-trigger",
         "response_url" => "https://hooks.slack.com/private-response"
       }, %{"command" => "/ask", "text" => "hello", "actor_id" => "U1"}},
      {"jido.chat.assistant.thread_started", event("assistant_thread_started", %{"assistant_thread" => thread}, "Ev6"),
       %{"thread_id" => "1700000000.000009", "context" => %{"team_id" => "T1"}}},
      {"jido.chat.assistant.context_changed",
       event("assistant_thread_context_changed", %{"assistant_thread" => thread}, "Ev7"),
       %{"thread_id" => "1700000000.000009", "actor_id" => "U1"}},
      {"jido.chat.membership.changed", event("member_joined_channel", %{"user" => "UBOT"}, "Ev8"),
       %{"participant_id" => "UBOT", "bot_self" => true, "transition" => "joined"}},
      {"jido.chat.normalization.failed", event("channel_archive", %{}, "Ev9"),
       %{"code" => "unsupported_item", "provider_kind" => "channel_archive"}}
    ]
  end

  @tag obligation: "jido_chat_slack.signals.I1"
  test "the card request, completion and failure identities and fields are fixed" do
    assert SendCard.type() == "jido.chat.slack.command.send_card"
    assert SendCard.dataschema() == "urn:jido:chat:slack:send_card:2"

    assert Enum.map(Jido.Chat.Slack.signal_definitions(), &{&1.type(), &1.dataschema()}) == [
             {"jido.chat.slack.command.send_card", "urn:jido:chat:slack:send_card:2"},
             {"jido.chat.slack.command.send_card.completed", "urn:jido:chat:slack:send_card:2:completed"},
             {"jido.chat.slack.command.send_card.failed", "urn:jido:chat:slack:send_card:2:failed"}
           ]

    schema = SendCard.schema() |> Zoi.to_json_schema() |> Jason.encode!() |> Jason.decode!()
    assert schema["properties"] |> Map.keys() |> Enum.sort() == ~w(card client_id request_id room_id thread_id)
    assert Enum.sort(schema["required"]) == ~w(card client_id request_id room_id)
    assert schema["additionalProperties"] == false

    base = %{"client_id" => "c", "request_id" => "r", "room_id" => "C1", "card" => card()}
    assert {:ok, _} = SendCard.new(base)
    assert {:error, _} = SendCard.new(Map.put(base, "blocks", []))
    assert {:error, _} = SendCard.new(Map.delete(base, "card"))
  end

  @tag obligation: "jido_chat_slack.signals.I2"
  test "Chat policy rejects private values and valid cards round trip through the Client catalog" do
    c = client()
    base = %{"client_id" => c.id, "request_id" => "r", "room_id" => "C1", "card" => card()}

    for opts <- [[unexpected: true], [extensions: %{"private" => "hidden"}], [source: "https://user:pass@example.com"]] do
      assert {:error, %Chat.Errors.Contract{}} = Policy.new(SendCard, base, opts)
    end

    for data <- [
          Map.put(base, "token", "blocked"),
          put_in(base, ["card", "metadata"], %{"credentials" => %{"token" => "x"}}),
          put_in(base, ["card", "metadata"], %{"handle" => self()})
        ] do
      assert {:error, _} = Policy.new(SendCard, data)
    end

    assert {:ok, request} = Policy.new(SendCard, base)
    assert {:ok, encoded} = Jido.Signal.Codec.serialize(request)
    assert {:ok, ^request} = Jido.Signal.Catalog.decode(Chat.catalog(c), encoded)
  end

  @tag obligation: "jido_chat_slack.signals.I3"
  test "all fourteen admitted fact families match fixed fixtures and omit private values" do
    c = client()
    cases = facts()
    assert cases |> Enum.map(&elem(&1, 0)) |> Enum.sort() == Enum.sort(Enum.map(Chat.event_definitions(c), & &1.type()))

    for {type, input, expected} <- cases do
      assert {:ok, delivery} = Chat.normalize(c, input)
      assert [fact | _] = delivery.signals
      assert fact.type == type
      assert fact.source == c.source
      assert fact.subject == Identity.conversation_subject(c.id, "C1")
      assert fact.data["room_id"] == "C1"
      assert fact.data["delivery_id"] == delivery.id
      assert fact.data["item_id"] == fact.id
      assert Map.take(fact.data, Map.keys(expected)) == expected
      assert {:ok, _} = Jido.Signal.Catalog.validate(Chat.catalog(c), fact)
      encoded = Jason.encode!(Jido.Signal.Codec.to_map(fact))
      for value <- @private, do: refute(encoded =~ value)
    end
  end

  @tag obligation: "jido_chat_slack.signals.I4"
  test "normalization is stable across input forms, scoped per Client and complete or rejected" do
    c = client()
    inner = envelope("E1")["payload"]

    assert {:ok, %{signals: [from_json]}} = Chat.normalize(c, inner)

    assert {:ok, decoded} =
             Jido.Chat.Slack.Webhook.decode(Jason.encode!(inner), %{"content-type" => "application/json"})

    assert {:ok, %{signals: [from_webhook]}} = Chat.normalize(c, decoded)
    assert from_webhook.id == from_json.id

    form =
      URI.encode_query(%{
        "payload" => Jason.encode!(interaction("block_actions", %{"actions" => [%{"action_id" => "a"}]}))
      })

    assert {:ok, form_payload} =
             Jido.Chat.Slack.Webhook.decode(form, %{"content-type" => "application/x-www-form-urlencoded"})

    assert {:ok, %{signals: [a1]}} = Chat.normalize(c, form_payload)
    assert {:ok, %{signals: [a2]}} = Chat.normalize(c, form_payload)
    assert a1.id == a2.id

    other = client("slack-other")
    assert {:ok, %{signals: [scoped]}} = Chat.normalize(other, inner)
    assert scoped.source == other.source
    assert scoped.subject == Identity.conversation_subject(other.id, "C1")
    refute scoped.subject == from_json.subject

    assert {:ok, %{signals: [ok, failed]}} = Chat.normalize(c, [inner, %{"type" => "unknown_kind"}])
    assert ok.type == "jido.chat.message.received"
    assert failed.type == "jido.chat.normalization.failed"
    assert failed.data["item_index"] == 1

    assert {:error, %Chat.Errors.Contract{}} = Chat.normalize(c, [inner | List.duplicate(nil, 21)])
  end
end
