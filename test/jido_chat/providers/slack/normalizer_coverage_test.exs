defmodule Jido.Chat.Slack.NormalizerCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Slack.{Adapter, Normalizer}

  defp client do
    Jido.Chat.Client.new!(Adapter,
      id: "slack-normalizer-coverage",
      credentials: %{bot_token: "xoxb-private"},
      config: [bot_user_id: "UBOT"]
    )
  end

  defp event(type, fields) do
    %{"type" => "event_callback", "event" => Map.merge(%{"type" => type, "user" => "U1"}, fields)}
  end

  defp single!(input) do
    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client(), input)
    signal
  end

  test "file MIME types map to image, audio, video, and generic file media" do
    files =
      for {name, type} <- [
            {"a.png", "image/png"},
            {"a.mp3", "audio/mpeg"},
            {"a.mp4", "video/mp4"},
            {"a.pdf", "application/pdf"},
            {"a.bin", nil}
          ] do
        %{"name" => name, "mimetype" => type, "url_private_download" => "https://files.slack.com/" <> name}
        |> Map.reject(fn {_, value} -> is_nil(value) end)
      end

    signal = single!(event("message", %{"channel" => "C1", "ts" => "1700000000.000001", "files" => files}))

    assert Enum.map(signal.data["media"], &{&1["name"], &1["kind"]}) == [
             {"a.png", "image"},
             {"a.mp3", "audio"},
             {"a.mp4", "video"},
             {"a.pdf", "file"},
             {"a.bin", "file"}
           ]

    assert hd(signal.data["media"])["resource_ref"] == %{
             "client_id" => "slack-normalizer-coverage",
             "kind" => "media",
             "id" => "https://files.slack.com/a.png"
           }
  end

  test "conversation kind follows Slack's D and G channel prefixes and thread replies" do
    kind = fn fields ->
      single!(event("message", Map.merge(%{"ts" => "1700000000.000002", "text" => "hi"}, fields))).data[
        "conversation_kind"
      ]
    end

    assert kind.(%{"channel" => "D123"}) == "direct"
    assert kind.(%{"channel" => "G123"}) == "group"
    assert kind.(%{"channel" => "C123", "thread_ts" => "1700000000.000001"}) == "thread"
    assert kind.(%{"channel" => "C123", "thread_ts" => "1700000000.000002"}) == "channel"
  end

  test "timestamps that are not Slack epoch seconds are omitted" do
    unparseable = single!(event("message", %{"channel" => "C1", "ts" => "not-a-ts", "text" => "x"}))
    assert unparseable.data["message_id"] == "not-a-ts"
    refute Map.has_key?(unparseable.data, "timestamp")

    out_of_range = single!(event("message", %{"channel" => "C1", "ts" => "1e20", "text" => "x"}))
    refute Map.has_key?(out_of_range.data, "timestamp")

    valid = single!(event("message", %{"channel" => "C1", "ts" => "1700000000.25", "text" => "x"}))
    assert valid.data["timestamp"] == "2023-11-14T22:13:20.250000Z"
  end

  test "atom-key Slack payloads normalize like string-key payloads" do
    atoms = %{
      type: "event_callback",
      event: %{type: "message", channel: "C1", user: "U1", ts: "1700000000.5", text: "hi"}
    }

    strings = %{
      "type" => "event_callback",
      "event" => %{"type" => "message", "channel" => "C1", "user" => "U1", "ts" => "1700000000.5", "text" => "hi"}
    }

    atom_signal = single!(atoms)
    string_signal = single!(strings)

    assert Map.drop(atom_signal.data, ["item_id", "delivery_id"]) ==
             Map.drop(string_signal.data, ["item_id", "delivery_id"])

    assert atom_signal.data["text"] == "hi"
    assert atom_signal.data["sender"]["id"] == "U1"
  end

  test "an edited message without an author has no sender" do
    payload =
      event("message", %{
        "channel" => "C1",
        "subtype" => "message_changed",
        "message" => %{"ts" => "1700000000.000003", "text" => "edited by integration"}
      })

    signal = single!(payload)
    assert signal.type == "jido.chat.message.updated"
    assert signal.data["text"] == "edited by integration"
    refute Map.has_key?(signal.data, "sender")
  end

  test "a plain private_metadata value is the modal's room" do
    payload = %{
      "type" => "view_closed",
      "user" => %{"id" => "U1"},
      "view" => %{"id" => "V1", "private_metadata" => "C77"}
    }

    signal = single!(payload)
    assert signal.type == "jido.chat.modal.closed"
    assert signal.data["room_id"] == "C77"
  end

  test "malformed block actions become invalid-item failure facts" do
    base = %{"type" => "block_actions", "channel" => %{"id" => "C1"}, "user" => %{"id" => "U1"}}

    for actions <- ["not-a-list", [%{"value" => "no action id"}]] do
      failure = single!(Map.put(base, "actions", actions))
      assert failure.type == "jido.chat.normalization.failed"
      assert failure.data["code"] == "invalid_item"
      assert failure.data["provider_kind"] == "block_actions"
      assert failure.data["room_id"] == "C1"
    end
  end

  test "a room ID that cannot be represented rejects the delivery" do
    payload = event("message", %{"channel" => String.duplicate("C", 5_000), "user" => nil, "ts" => "1"})
    assert {:error, %Jido.Chat.Errors.Contract{code: :invalid_delivery}} = Jido.Chat.normalize(client(), payload)
  end

  describe "message/4" do
    test "projects a Slack message into the canonical message result" do
      payload = %{
        "ts" => "1700000000.000004",
        "thread_ts" => "1700000000.000001",
        "user" => "UBOT",
        "text" => "hello",
        "files" => [%{"name" => "a.png", "mimetype" => "image/png", "url_private" => "https://files.slack.com/a"}]
      }

      assert {:ok, result} = Normalizer.message(client(), payload, "C1", "received")
      assert result["id"] == "1700000000.000004"
      assert result["room_id"] == "C1"
      assert result["thread_id"] == "1700000000.000001"
      assert result["status"] == "received"
      assert result["sender"]["id"] == "UBOT"
      assert result["sender"]["is_self"] == true
      assert result["timestamp"] == "2023-11-14T22:13:20.000004Z"
      assert [%{"kind" => "image", "name" => "a.png"}] = result["media"]
    end

    test "the message channel wins over the fallback room and non-maps are rejected" do
      assert {:ok, %{"room_id" => "C2"}} =
               Normalizer.message(client(), %{"message_ts" => "1", "channel" => "C2"}, "C1", "sent")

      assert {:error, :invalid_provider_result} = Normalizer.message(client(), "raw", "C1", "sent")
    end
  end
end
