defmodule Jido.Chat.GitHub.NormalizerTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.GitHub.{Adapter, FakeTransport}

  @comment %{
    "action" => "created",
    "repository" => %{"full_name" => "agentjido/chat"},
    "issue" => %{"number" => 1, "title" => "Example"},
    "comment" => %{
      "id" => 9,
      "body" => "hello",
      "created_at" => "2026-01-01T00:00:00Z",
      "user" => %{"id" => 2, "login" => "octocat"}
    }
  }

  setup do
    %{client: Client.new!(Adapter, id: "github-test", credentials: %{token: "test-secret"}, transport: FakeTransport)}
  end

  test "normalizes issue comment webhooks with stable identity", %{client: client} do
    assert {:ok, first} = Jido.Chat.normalize(client, @comment)
    assert {:ok, second} = Jido.Chat.normalize(client, @comment)
    assert first.id == second.id
    assert [signal] = first.signals
    assert signal.type == "jido.chat.message.received"
    assert signal.subject == Jido.Chat.Signal.Identity.conversation_subject(client.id, "agentjido/chat#1")

    assert %{
             "room_id" => "agentjido/chat#1",
             "message_id" => "9",
             "text" => "hello",
             "sender" => %{"id" => "2", "username" => "octocat"},
             "timestamp" => "2026-01-01T00:00:00Z",
             "conversation_kind" => "thread",
             "conversation_name" => "Example"
           } = signal.data
  end

  test "normalizes an edited comment with timestamps as an update", %{client: client} do
    edited = put_in(@comment["action"], "edited") |> put_in(["comment", "updated_at"], "2026-01-02T00:00:00Z")

    assert {:ok, %{signals: [updated]}} = Jido.Chat.normalize(client, edited)
    assert updated.type == "jido.chat.message.updated"

    assert updated.data |> Map.drop(["item_id", "delivery_id"]) == %{
             "room_id" => "agentjido/chat#1",
             "message_id" => "9",
             "sender" => %{"id" => "2", "username" => "octocat"},
             "text" => "hello"
           }
  end

  test "keeps normalized item order and reports unsupported items", %{client: client} do
    assert {:ok, delivery} = Jido.Chat.normalize(client, [@comment, :invalid, %{"action" => "created"}])
    assert [received, invalid, unknown] = delivery.signals
    assert received.data["text"] == "hello"
    assert invalid.type == "jido.chat.normalization.failed"
    assert invalid.data["code"] == "unsupported_item"
    assert invalid.data["item_index"] == 1
    assert unknown.data["item_index"] == 2
    refute Map.has_key?(unknown.data, "room_id")

    assert {:error, _} = Jido.Chat.normalize(client, :invalid)
  end

  # Issue #29: only the created, edited and deleted actions are comment facts.
  test "classifies comment items by action", %{client: client} do
    edited = put_in(@comment["action"], "edited")
    missing = Map.delete(@comment, "action")
    unknown = put_in(@comment["action"], "pinned")

    assert {:ok, delivery} = Jido.Chat.normalize(client, [@comment, edited, missing, unknown])
    assert [created, updated, no_action, other] = delivery.signals
    assert created.type == "jido.chat.message.received"
    assert updated.type == "jido.chat.message.updated"

    for {failed, index} <- [{no_action, 2}, {other, 3}] do
      assert failed.type == "jido.chat.normalization.failed"
      assert failed.data["code"] == "unsupported_item"
      assert failed.data["item_index"] == index
      assert failed.data["room_id"] == "agentjido/chat#1"
    end
  end

  # Issue #28: one comment without an ID must not fail the whole delivery.
  test "reports a comment without an ID and keeps the other items", %{client: client} do
    missing_id = put_in(@comment["comment"]["id"], nil)
    second = put_in(@comment["comment"]["id"], 10)

    assert {:ok, delivery} = Jido.Chat.normalize(client, [@comment, missing_id, second])
    assert [first, failed, last] = delivery.signals
    assert first.data["message_id"] == "9"
    assert last.data["message_id"] == "10"
    assert failed.type == "jido.chat.normalization.failed"
    assert failed.data["code"] == "invalid_item"
    assert failed.data["item_index"] == 1
    assert failed.data["room_id"] == "agentjido/chat#1"

    assert {:ok, %{signals: [%{type: "jido.chat.normalization.failed"}]}} = Jido.Chat.normalize(client, missing_id)
  end

  test "reports items with malformed field types on their own", %{client: client} do
    opened = %{"action" => "opened", "repository" => %{"full_name" => "a/b"}, "issue" => %{"number" => 2}}

    malformed = [
      Map.put(@comment, "issue", "x"),
      put_in(@comment["comment"]["id"], %{"x" => 1}),
      put_in(@comment["comment"]["user"], "nope"),
      put_in(@comment["comment"]["user"], %{"id" => %{"x" => 1}}),
      put_in(@comment["issue"]["number"], %{"x" => 1}),
      put_in(@comment["issue"]["title"], ["x"]),
      put_in(@comment["repository"]["full_name"], String.duplicate("a", 2_049)),
      put_in(@comment["repository"]["full_name"], <<0xFF>>),
      @comment |> put_in(["action"], "deleted") |> Map.put("sender", "nope"),
      @comment |> put_in(["action"], "deleted") |> Map.put("sender", %{"id" => [1]}),
      put_in(opened["issue"]["user"], "nope"),
      put_in(opened["issue"]["user"], %{"id" => %{"x" => 1}}),
      put_in(opened["repository"]["full_name"], ""),
      Map.put(opened, "sender", 1)
    ]

    for bad <- malformed do
      assert {:ok, delivery} = Jido.Chat.normalize(client, [@comment, bad]), inspect(bad)
      assert [received, failed] = delivery.signals
      assert received.type == "jido.chat.message.received"
      assert failed.type == "jido.chat.normalization.failed"
      assert failed.data["code"] == "invalid_item", inspect(bad)
      assert failed.data["item_index"] == 1
    end
  end

  test "normalizes deleted comments and opened issues", %{client: client} do
    deleted = @comment |> put_in(["action"], "deleted") |> Map.put("sender", %{"id" => 7, "login" => "admin"})

    opened = %{
      "action" => "opened",
      "repository" => %{"full_name" => "agentjido/chat"},
      "issue" => %{"number" => 5, "title" => "Bug", "user" => %{"id" => 3, "login" => "reporter"}}
    }

    reopened = put_in(opened["action"], "reopened")
    no_repository = Map.delete(opened, "repository")

    assert {:ok, delivery} = Jido.Chat.normalize(client, [deleted, opened, reopened, no_repository])
    assert [message_deleted, thread_started, unsupported, invalid] = delivery.signals

    assert message_deleted.type == "jido.chat.message.deleted"
    assert %{"room_id" => "agentjido/chat#1", "message_id" => "9", "actor_id" => "7"} = message_deleted.data

    assert thread_started.type == "jido.chat.thread.started"
    assert thread_started.subject == Jido.Chat.Signal.Identity.conversation_subject(client.id, "agentjido/chat")

    assert %{"room_id" => "agentjido/chat", "thread_id" => "agentjido/chat#5", "actor_id" => "3", "name" => "Bug"} =
             thread_started.data

    assert unsupported.data["code"] == "unsupported_item"
    assert unsupported.data["room_id"] == "agentjido/chat#5"
    assert invalid.data["code"] == "invalid_item"
  end
end
