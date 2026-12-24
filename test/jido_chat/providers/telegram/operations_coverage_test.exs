defmodule Jido.Chat.Telegram.OperationsCoverageTest do
  use ExUnit.Case, async: true
  @moduletag capture_log: true

  alias Jido.Chat.Client
  alias Jido.Chat.Telegram, as: Telegram

  defmodule Transport do
    def call(_token, method, payload, opts) do
      send(opts[:observer], {:wire, method, payload})
      Map.get(opts[:responses] || %{}, method, {:ok, true})
    end
  end

  defp client(transport \\ Transport),
    do: Client.new!(Telegram.Adapter, id: "telegram", credentials: %{token: "private-token"}, transport: transport)

  defp options(responses), do: [options: [observer: self(), responses: responses]]

  test "chat metadata maps each Telegram chat type to its portable conversation kind" do
    for {type, kind} <- [
          {"group", "group"},
          {"supergroup", "group"},
          {"channel", "channel"},
          {"private", "direct"},
          {"future_type", "unknown"}
        ] do
      chat = %{"id" => -100, "type" => type, "title" => "Room"}

      assert {:ok, completed} =
               Jido.Chat.fetch_metadata(client(), "-100", options(%{"getChat" => {:ok, chat}}))

      assert completed.data["result"] == %{"id" => "-100", "kind" => kind, "name" => "Room"}
      assert_received {:wire, "getChat", %{"chat_id" => "-100"}}
    end
  end

  test "provider rejections of acknowledged commands and file lookups keep their safe category" do
    rejection = {:error, {:rejected, :forbidden, %{"description" => "private provider detail"}}}

    assert {:error, %Jido.Chat.Error{code: :forbidden, signal: failed}} =
             Jido.Chat.delete_message(client(), "123", "7", options(%{"deleteMessage" => rejection}))

    assert failed.data["outcome"] == "rejected"
    refute inspect(failed.data) =~ "private provider detail"

    ref = %{"client_id" => "telegram", "kind" => "media", "id" => "telegram://file/abc"}

    assert {:error, %Jido.Chat.Error{code: :forbidden}} =
             Jido.Chat.download_file(client(), ref, options(%{"getFile" => rejection}))

    assert_received {:wire, "getFile", %{"file_id" => "abc"}}
    refute_received {:wire, "downloadFile", _}
  end

  test "a download whose provider body is not bytes is an invalid provider result" do
    ref = %{"client_id" => "telegram", "kind" => "media", "id" => "telegram://file/abc"}
    file = {:ok, %{"file_id" => "abc", "file_path" => "documents/1.bin"}}

    assert {:error, %Jido.Chat.Error{code: :invalid_provider_result}} =
             Jido.Chat.download_file(
               client(),
               ref,
               options(%{"getFile" => file, "downloadFile" => {:ok, %{"unexpected" => true}}})
             )

    assert_received {:wire, "downloadFile", %{"file_path" => "documents/1.bin"}}
  end

  test "media captions in markdown are sent with the MarkdownV2 parse mode" do
    request =
      Telegram.SendDocument.signal_definition().new!(%{
        "client_id" => "telegram",
        "request_id" => "doc",
        "room_id" => "123",
        "source" => %{"client_id" => "telegram", "kind" => "media", "id" => "telegram://file/doc"},
        "caption" => "*bold*",
        "format" => "markdown"
      })

    response = {:ok, %{"message_id" => 9, "chat" => %{"id" => 123}, "document" => %{"file_id" => "doc"}}}
    assert {:ok, completed} = Jido.Chat.execute(client(), request, options(%{"sendDocument" => response}))
    assert completed.data["result"]["id"] == "9"
    assert_received {:wire, "sendDocument", %{"document" => "doc", "parse_mode" => "MarkdownV2"}}
  end

  test "an operation Telegram does not implement is not attempted with the default transport" do
    request =
      Jido.Chat.Signal.FetchThread.new!(%{
        "client_id" => "telegram",
        "request_id" => "thread",
        "room_id" => "123",
        "thread_id" => "5"
      })

    assert Telegram.Adapter.capabilities()[:fetch_thread] == :unsupported

    assert {:error, {:not_attempted, :unsupported}} =
             Telegram.Adapter.invoke(client(Telegram.Transport.ExGramClient), request, [])
  end
end
