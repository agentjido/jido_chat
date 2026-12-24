defmodule Jido.Chat.X.MediaTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.X.Adapter

  defmodule Transport do
    @behaviour Jido.Chat.X.Transport

    @impl true
    def send_dm(_id, text, _opts), do: {:ok, %{"data" => %{"dm_event_id" => "s1", "text" => text}}}
    @impl true
    def send_conversation_message(_id, text, _opts), do: {:ok, %{"data" => %{"dm_event_id" => "s2", "text" => text}}}
    @impl true
    def delete_dm_event(_id, _opts), do: :ok
    @impl true
    def fetch_dm_event(_id, opts), do: {:ok, opts[:response]}
    @impl true
    def fetch_conversation_messages(_id, opts), do: {:ok, opts[:response]}
    @impl true
    def fetch_participant_messages(_id, opts), do: {:ok, opts[:response]}
  end

  setup do
    %{client: Client.new!(Adapter, id: "x-media", transport: Transport)}
  end

  defp includes do
    %{
      "media" => [
        %{
          "media_key" => "3_1",
          "type" => "photo",
          "url" => "https://pbs.twimg.com/media/a.PNG",
          "width" => 640,
          "height" => 480
        },
        %{
          "media_key" => "7_2",
          "type" => "video",
          "preview_image_url" => "https://pbs.twimg.com/preview.jpg",
          "duration_ms" => 1500
        },
        %{"media_key" => "9_9", "type" => "photo"}
      ]
    }
  end

  defp v2_event(id, keys) do
    %{
      "id" => id,
      "event_type" => "MessageCreate",
      "sender_id" => "u1",
      "dm_conversation_id" => "c1",
      "text" => "look",
      "attachments" => %{"media_keys" => keys}
    }
  end

  test "incoming X API v2 events join attachment media keys with includes", %{client: client} do
    payload = %{"data" => [v2_event("m1", ["3_1", "7_2", "9_9", "missing"])], "includes" => includes()}

    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, payload)

    assert [image, video] = signal.data["media"]

    assert image == %{
             "kind" => "image",
             "resource_ref" => %{"client_id" => client.id, "kind" => "url", "id" => "https://pbs.twimg.com/media/a.PNG"},
             "media_type" => "image/png",
             "width" => 640,
             "height" => 480,
             "metadata" => %{"x" => %{"media_key" => "3_1"}}
           }

    assert video["kind"] == "video"
    assert video["resource_ref"]["id"] == "https://pbs.twimg.com/preview.jpg"
    assert video["duration"] == 1.5
    refute Map.has_key?(video, "media_type")
  end

  test "incoming Account Activity events read the attachment media object", %{client: client} do
    event = %{
      "type" => "message_create",
      "id" => "m2",
      "message_create" => %{
        "sender_id" => "u2",
        "message_data" => %{
          "text" => "pic",
          "attachment" => %{
            "type" => "media",
            "media" => %{"id" => 55, "type" => "animated_gif", "media_url_https" => "https://x/a.gif"}
          }
        }
      }
    }

    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, %{"direct_message_events" => [event]})

    assert [%{"kind" => "image", "media_type" => "image/gif", "metadata" => %{"x" => %{"id" => "55"}}}] =
             signal.data["media"]

    assert {:ok, %{signals: [plain]}} = Jido.Chat.normalize(client, v2_event("m3", []))
    refute Map.has_key?(plain.data, "media")
  end

  test "odd media fields are left out instead of failing the message", %{client: client} do
    payload = %{
      "data" => [v2_event("m4", ["a", "b"])],
      "includes" => %{
        "media" => [
          %{
            "media_key" => "a",
            "type" => "audio",
            "url" => "https://x/clip",
            "mime_type" => "Audio/MPEG; codecs=x",
            "width" => -1,
            "duration_ms" => "long"
          },
          %{"media_key" => "b", "type" => "photo", "url" => "https://x/noext", "mime_type" => "not a type"},
          "not-a-map"
        ]
      }
    }

    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, payload)
    assert [audio, photo] = signal.data["media"]
    assert audio["kind"] == "audio"
    assert audio["media_type"] == "audio/mpeg"
    refute Map.has_key?(audio, "width")
    refute Map.has_key?(audio, "duration")
    assert photo["kind"] == "image"
    refute Map.has_key?(photo, "media_type")

    for includes <- [%{"media" => "oops"}, "oops"] do
      assert {:ok, %{signals: [signal]}} =
               Jido.Chat.normalize(client, %{"data" => [v2_event("m5", ["a"])], "includes" => includes})

      refute Map.has_key?(signal.data, "media")
    end

    no_key = %{
      "type" => "message_create",
      "id" => "m6",
      "message_create" => %{
        "sender_id" => "u2",
        "message_data" => %{"text" => "x", "attachment" => %{"media" => %{"type" => "other", "url" => "https://x/f"}}}
      }
    }

    assert {:ok, %{signals: [signal]}} = Jido.Chat.normalize(client, no_key)
    assert [%{"kind" => "file"} = file] = signal.data["media"]
    refute Map.has_key?(file, "metadata")
  end

  test "fetched messages and history pages carry media", %{client: client} do
    response = %{"data" => v2_event("m1", ["3_1"]), "includes" => includes()}

    assert {:ok, fetched} =
             Jido.Chat.execute(
               client,
               Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.FetchMessage, %{
                 "client_id" => client.id,
                 "request_id" => "one",
                 "room_id" => "conversation:c1",
                 "message_id" => "m1"
               }),
               options: [response: response]
             )

    assert [%{"kind" => "image", "width" => 640}] = fetched.data["result"]["media"]

    page = %{"data" => [v2_event("m1", ["7_2"]), v2_event("m2", [])], "includes" => includes(), "meta" => %{}}

    assert {:ok, history} =
             Jido.Chat.execute(
               client,
               Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.FetchMessages, %{
                 "client_id" => client.id,
                 "request_id" => "page",
                 "room_id" => "conversation:c1"
               }),
               options: [response: page]
             )

    assert [with_media, without_media] = history.data["result"]["messages"]
    assert [%{"kind" => "video"}] = with_media["media"]
    refute Map.has_key?(without_media, "media")
  end
end
