defmodule Jido.Chat.Signal.BehaviorTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.Signal.Adapter
  alias Jido.Chat.Signal.Transport.JsonRpcClient

  defmodule Receiver do
    def receive_messages(account, opts) do
      send(opts[:test_pid], {:receive_messages, account})

      {:ok,
       [
         %{
           "envelope" => %{
             "sourceNumber" => "+15555550100",
             "timestamp" => 1_776_000_000_000,
             "dataMessage" => %{"timestamp" => 1_776_000_000_000, "message" => "hello"}
           }
         }
       ]}
    end
  end

  # Req deprecates function adapters. The test is the calling process or its ancestor.
  defmodule StubAdapter do
    def run(request) do
      test_pid = List.last(Process.get(:"$callers", [])) || self()
      send(test_pid, {:rpc, Jason.decode!(request.body)["params"]})
      {request, %{Req.Response.json(%{"result" => %{"timestamp" => 7}}) | status: 200}}
    end
  end

  defp rpc_options, do: [adapter: StubAdapter, retry: false]

  @tag requirement: "group replies through Jido.Chat are sent without a quote"
  test "group replies through Jido.Chat are sent without a quote" do
    client =
      Client.new!(Adapter,
        id: "signal-behavior",
        credentials: %{account: "+15555550101"},
        config: [endpoint: "http://signal.test/api/v1/rpc", req_options: rpc_options()]
      )

    assert client.transport == JsonRpcClient

    assert {:ok, sent} =
             Jido.Chat.send_text(client, "group:group-1", "reply", reply_to_id: "1775999999")

    assert sent.data["result"]["id"] == "7"
    # The quote was dropped, so the result does not claim a reply.
    refute Map.has_key?(sent.data["result"], "reply_to_id")
    assert_received {:rpc, params}
    assert params["groupId"] == "group-1"
    refute Map.has_key?(params, "quoteAuthor")

    assert {:ok, sent} =
             Jido.Chat.send_text(client, "+15555550100", "reply", reply_to_id: "1775999999")

    assert sent.data["result"]["reply_to_id"] == "1775999999"
    assert_received {:rpc, params}
    assert params["quoteAuthor"] == "+15555550100"
    assert params["quoteTimestamp"] == "1775999999"

    # An explicit quote author lets a group reply carry its quote.
    client = %{client | config: Keyword.put(client.config, :quote_author, "+15555550102")}

    assert {:ok, sent} =
             Jido.Chat.send_text(client, "group:group-1", "reply", reply_to_id: "1775999999")

    assert sent.data["result"]["reply_to_id"] == "1775999999"
    assert_received {:rpc, params}
    assert params["quoteAuthor"] == "+15555550102"
  end

  @tag requirement: "the Sensor polls the Signal Source"
  test "the Sensor polls the Signal Source and dispatches received messages" do
    client =
      Client.new!(Adapter,
        id: "signal-sensor-behavior",
        transport: Receiver,
        credentials: %{account: "+15555550101"},
        config: [test_pid: self()]
      )

    start_supervised!(
      {Jido.Chat.Sensor,
       client: client,
       source: Jido.Chat.Signal.Source,
       emit: "jido.chat.**",
       options: [poll_interval_ms: 10],
       dispatch: {:pid, target: self()}}
    )

    assert_receive {:receive_messages, "+15555550101"}, 5_000
    assert_receive {:signal, %Jido.Signal{type: "jido.chat.message.received"} = signal}, 5_000
    assert signal.data["text"] == "hello"
  end
end
