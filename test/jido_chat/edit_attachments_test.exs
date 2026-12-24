defmodule Jido.Chat.EditAttachmentsTest do
  use ExUnit.Case, async: true
  @moduletag capture_log: true
  alias Jido.Chat.{Client, Signal}

  defmodule Native do
    use Jido.Chat.Adapter
    def channel_type, do: :attachments
    def capabilities, do: Jido.Chat.Adapter.native_capabilities([:edit_message, :edit_attachments])
    def normalize(_, _, _), do: {:error, :unused}

    # Reports one image per new file; an empty files list cannot reach here, so
    # a request for removal is modelled by the observer's :media option.
    def invoke(_client, request, opts) do
      send(opts[:observer], {:invoke, request})
      files = request.data["files"] || []

      media =
        Keyword.get_lazy(opts, :media, fn ->
          for {_file, index} <- Enum.with_index(files, 1) do
            %{
              "kind" => "image",
              "resource_ref" => %{"id" => "media-#{index}", "client_id" => "test", "kind" => "media"}
            }
          end
        end)

      {:ok,
       %{
         "id" => request.data["message_id"],
         "room_id" => request.data["room_id"],
         "text" => request.data["text"],
         "status" => "updated",
         "media" => media
       }}
    end
  end

  defmodule TextOnly do
    use Jido.Chat.Adapter
    def channel_type, do: :text_only
    def capabilities, do: %{edit_message: :native}
    def normalize(_, _, _), do: {:error, :unused}

    def invoke(_client, request, opts) do
      send(opts[:observer], {:invoke, request})
      {:ok, %{"id" => request.data["message_id"], "room_id" => request.data["room_id"], "status" => "updated"}}
    end
  end

  defp client(adapter), do: Client.new!(adapter, id: "test")
  defp ref(id), do: %{"id" => id, "client_id" => "test", "kind" => "file"}

  test "an adapter declaring edit_attachments receives the files and reports the resulting media" do
    files = [ref("file-1"), %{"content_base64" => Base.encode64("bytes"), "filename" => "b.png"}]

    assert {:ok, completed} =
             Jido.Chat.edit_message(client(Native), "room", "message", "caption",
               files: files,
               options: [observer: self()]
             )

    assert_receive {:invoke, request}
    assert request.type == Signal.EditMessage.type()
    assert request.data["files"] == files
    assert request.data["text"] == "caption"

    assert [%{"resource_ref" => %{"id" => "media-1"}}, %{"resource_ref" => %{"id" => "media-2"}}] =
             completed.data["result"]["media"]
  end

  test "an empty media result confirms removal and a text-only edit carries no files" do
    assert {:ok, completed} =
             Jido.Chat.edit_message(client(Native), "room", "message", "text", options: [observer: self(), media: []])

    assert_receive {:invoke, request}
    refute Map.has_key?(request.data, "files")
    assert completed.data["result"]["media"] == []
  end

  test "edit_attachments is declared separately from edit_message and defaults to unsupported" do
    assert Jido.Chat.capabilities(client(Native))[:edit_attachments] == :native
    assert Jido.Chat.capabilities(client(TextOnly))[:edit_message] == :native
    assert Jido.Chat.capabilities(client(TextOnly))[:edit_attachments] == :unsupported
    assert Jido.Chat.Adapter.native_capabilities([:edit_message])[:edit_attachments] == :unsupported
  end

  defmodule AttachmentsWithoutEdit do
    use Jido.Chat.Adapter
    def channel_type, do: :attachments_without_edit
    def capabilities, do: %{edit_attachments: :native}
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  test "edit_attachments without edit_message fails capability validation" do
    assert {:error, %Jido.Chat.Errors.Contract{code: :invalid_capabilities}} =
             Jido.Chat.Adapter.validate_capabilities(AttachmentsWithoutEdit)

    assert :ok = Jido.Chat.Adapter.validate_capabilities(Native)
  end

  test "an edit with files to a text-only editor fails before invoke while a text edit proceeds" do
    client = client(TextOnly)

    assert {:error, %Jido.Chat.Error{code: :unsupported, signal: failed}} =
             Jido.Chat.edit_message(client, "room", "message", "text",
               files: [ref("file-1")],
               options: [observer: self()]
             )

    assert failed.type == Jido.Chat.EditMessage.Failed.type()
    assert failed.data["outcome"] == "not_attempted"
    refute_received {:invoke, _}

    assert {:ok, _} = Jido.Chat.edit_message(client, "room", "message", "text", options: [observer: self()])
    assert_received {:invoke, _}
    assert :ok = Jido.Chat.AdapterTestKit.Assertions.assert_unsupported_operations(client)
    refute_received {:invoke, _}
  end

  test "files hold 1 to 10 client-scoped file sources" do
    data = %{"client_id" => "test", "request_id" => "r", "room_id" => "room", "message_id" => "m", "text" => "t"}

    assert {:ok, _} = Signal.EditMessage.new(Map.put(data, "files", Enum.map(1..10, &ref("f#{&1}"))))
    assert {:error, _} = Signal.EditMessage.new(Map.put(data, "files", []))
    assert {:error, _} = Signal.EditMessage.new(Map.put(data, "files", Enum.map(1..11, &ref("f#{&1}"))))
    assert {:error, _} = Signal.EditMessage.new(Map.put(data, "files", [%{"url" => "https://example.com/a.png"}]))

    foreign = [%{"id" => "file-1", "client_id" => "other", "kind" => "file"}]

    assert {:error, %Jido.Chat.Errors.Contract{code: :context_mismatch}} =
             Jido.Chat.edit_message(client(Native), "room", "message", "text",
               files: foreign,
               options: [observer: self()]
             )

    refute_received {:invoke, _}
  end
end
