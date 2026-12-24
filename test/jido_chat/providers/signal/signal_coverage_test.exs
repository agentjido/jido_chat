defmodule Jido.Chat.Signal.SignalCoverageTest do
  use ExUnit.Case, async: true
  @moduletag capture_log: true

  alias Jido.Chat.Client
  alias Jido.Chat.Signal.{Adapter, Operations}

  defmodule Transport do
    @behaviour Jido.Chat.Signal.Transport

    @impl true
    def send_message(account, target, text, opts) do
      send(opts[:test_pid], {:signal_send, account, target, text, opts[:attachments]})
      opts[:provider_result] || {:ok, %{"timestamp" => 1_776_000_000}}
    end

    @impl true
    def receive_messages(_account, _opts), do: {:ok, []}
  end

  setup do
    client =
      Client.new!(Adapter,
        id: "signal-coverage",
        transport: Transport,
        credentials: %{account: "+15555550101"},
        config: [test_pid: self()]
      )

    %{client: client}
  end

  defp message(stamp, data) do
    %{
      "envelope" => %{
        "sourceNumber" => "+15555550100",
        "timestamp" => stamp,
        "dataMessage" => Map.merge(%{"timestamp" => stamp, "message" => "hello"}, data)
      }
    }
  end

  defp send_request(fields),
    do: %{data: Map.merge(%{"room_id" => "+15555550100"}, fields)}

  test "a quote without any provider id does not invent a reply target", %{client: client} do
    assert {:ok, delivery} = Jido.Chat.normalize(client, message(1, %{"quote" => %{"text" => "quoted"}}))
    assert [signal] = delivery.signals
    assert signal.type == "jido.chat.message.received"
    refute Map.has_key?(signal.data, "reply_to_id")

    assert {:ok, delivery} = Jido.Chat.normalize(client, message(1, %{"quote" => %{"quoteTimestamp" => 5}}))
    assert hd(delivery.signals).data["reply_to_id"] == "5"
  end

  test "unsupported items with nested lists have stable, content-derived identities", %{client: client} do
    first = %{"receipt" => %{"timestamps" => [1, 2]}}
    reordered = %{"receipt" => %{"timestamps" => [2, 1]}}

    assert {:ok, one} = Jido.Chat.normalize(client, first)
    assert {:ok, again} = Jido.Chat.normalize(client, first)
    assert {:ok, other} = Jido.Chat.normalize(client, reordered)

    assert [failure] = one.signals
    assert failure.data["code"] == "unsupported_item"
    assert failure.data["provider_kind"] == "unknown"
    assert one.id == again.id
    assert failure.data["item_id"] == hd(again.signals).data["item_id"]
    refute failure.data["item_id"] == hd(other.signals).data["item_id"]
  end

  test "an attachment entry that is not an object makes the item fail", %{client: client} do
    assert {:ok, %{signals: [failure]}} =
             Jido.Chat.normalize(client, message(1, %{"attachments" => ["not-an-object"]}))

    assert failure.type == "jido.chat.normalization.failed"
    assert failure.data["code"] == "invalid_item"
  end

  test "file sources that cannot become Signal attachments fail before provider I/O", %{client: client} do
    for source <- [
          %{"content_base64" => 123, "filename" => "report.txt"},
          %{"url" => "https://example.test/report.txt"}
        ] do
      assert {:error, {:not_attempted, :invalid_file_source}} =
               Operations.invoke(:send_file, client, send_request(%{"source" => source}), [])
    end

    refute_received {:signal_send, _, _, _, _}
  end

  test "provider send results use a string id when no timestamp is present and reject non-objects", %{
    client: client
  } do
    request = send_request(%{"text" => "hello"})

    assert {:ok, %{"id" => "77", "status" => "sent"}} =
             Operations.invoke(:send_message, client, request, provider_result: {:ok, %{"id" => 77}})

    assert {:error, :invalid_provider_result} =
             Operations.invoke(:send_message, client, request, provider_result: {:ok, "1776000000"})

    assert_received {:signal_send, "+15555550101", "+15555550100", "hello", nil}
  end

  defmodule OddReceiver do
    def receive_messages(_account, _opts), do: :unexpected
  end

  test "a receiver result that is neither ok nor error is an invalid receive result", %{client: client} do
    assert {:error, :invalid_receive_result} = Jido.Chat.Signal.Source.read(client, "cursor", receiver: OddReceiver)
  end
end
