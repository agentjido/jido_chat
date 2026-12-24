defmodule Jido.Chat.Signal.AdapterTest do
  use Jido.Chat.AdapterTestKit, adapter: Jido.Chat.Signal.Adapter

  alias Jido.Chat.Client
  alias Jido.Chat.Signal, as: SignalPackage
  alias Jido.Chat.Signal.{Adapter, Operations}
  alias Jido.Signal.Codec

  defmodule FakeTransport do
    @behaviour Jido.Chat.Signal.Transport

    @impl true
    def send_message(account, target, text, opts) do
      if pid = opts[:test_pid], do: send(pid, {:signal_send, account, target, text, opts})

      case opts[:provider_result] do
        :atom_key -> {:ok, %{timestamp: 1_776_000_001}}
        :invalid -> {:ok, %{}}
        :error -> {:error, :provider_down}
        {:fail, reason} -> {:error, reason}
        _ -> {:ok, %{"timestamp" => 1_776_000_000}}
      end
    end

    @impl true
    def receive_messages(_account, _opts), do: {:ok, []}

    @impl true
    def list_groups(account, opts) do
      if pid = opts[:test_pid], do: send(pid, {:signal_list_groups, account})
      opts[:groups] || {:ok, [%{"id" => "group-1", "name" => "Team"}, %{"id" => "group-2", "name" => ""}]}
    end
  end

  defmodule SendOnlyTransport do
    @behaviour Jido.Chat.Signal.Transport

    @impl true
    def send_message(_account, _target, _text, _opts), do: {:ok, %{"timestamp" => 1}}
  end

  setup do
    client =
      Client.new!(Adapter,
        id: "signal-test",
        transport: FakeTransport,
        credentials: %{account: "+15555550101"},
        config: [test_pid: self()]
      )

    %{client: client}
  end

  test "sends text and inline files through public Chat Actions", %{client: client} do
    assert {:ok, sent} = Jido.Chat.send_text(client, "+15555550100", "hello")
    assert sent.data["result"]["id"] == "1776000000"
    assert_received {:signal_send, "+15555550101", "+15555550100", "hello", opts}
    refute Keyword.has_key?(opts, :account)
    refute Keyword.has_key?(opts, :credentials)

    source = %{"content_base64" => Base.encode64("report"), "filename" => "report.txt"}

    assert {:ok, file} =
             Jido.Chat.send_file(client, "+15555550100", source, caption: "file caption")

    assert file.data["result"]["id"] == "1776000000"
    assert_received {:signal_send, "+15555550101", "+15555550100", "file caption", opts}
    assert [%{data: encoded, filename: "report.txt"}] = opts[:attachments]
    assert encoded == Base.encode64("report")
  end

  test "keeps reply and thread options private and accepts resource references", %{client: client} do
    assert {:ok, sent} =
             Jido.Chat.send_text(client, "+15555550100", "reply",
               reply_to_id: "1775999999",
               thread_id: "thread-1"
             )

    assert sent.data["result"]["reply_to_id"] == "1775999999"
    # Signal has no threads, so thread_id is neither forwarded nor echoed.
    refute Map.has_key?(sent.data["result"], "thread_id")

    assert_received {:signal_send, _, _, "reply", opts}
    assert opts[:reply_to_id] == "1775999999"
    refute Keyword.has_key?(opts, :thread_id)

    source = %{"kind" => "file", "id" => "/tmp/report.txt"}

    assert {:ok, _} =
             Operations.invoke(
               :send_file,
               client,
               %{
                 data: %{
                   "room_id" => "+15555550100",
                   "source" => source,
                   "caption" => nil
                 }
               },
               []
             )

    assert_received {:signal_send, _, _, "", file_opts}
    assert file_opts[:attachments] == ["/tmp/report.txt"]
  end

  test "reports unsupported input and provider failures", %{client: client} do
    assert {:error, {:not_attempted, :unsupported}} =
             Operations.invoke(:unknown, client, %{data: %{}}, [])

    assert {:error, {:not_attempted, :unsupported}} =
             Operations.invoke(:send_message, :invalid_client, %{data: %{}}, [])

    invalid_file = %{
      data: %{
        "room_id" => "+15555550100",
        "source" => %{"kind" => "file", "id" => "https://example.test/file.txt"}
      }
    }

    # A remote URL is a valid source Signal cannot send; a malformed source is invalid.
    assert {:error, {:not_attempted, :unsupported}} =
             Operations.invoke(:send_file, client, invalid_file, [])

    url = %{data: %{"room_id" => "+15555550100", "source" => %{"kind" => "url", "id" => "/tmp/report.txt"}}}
    assert {:error, {:not_attempted, :unsupported}} = Operations.invoke(:send_file, client, url, [])

    for source <- [
          %{"content_base64" => 123, "filename" => "report.txt"},
          %{"kind" => "other", "id" => "/tmp/report.txt"},
          %{"kind" => "file", "id" => 42}
        ] do
      assert {:error, {:not_attempted, :invalid_file_source}} =
               Operations.invoke(
                 :send_file,
                 client,
                 %{data: %{"room_id" => "+15555550100", "source" => source}},
                 []
               )
    end

    refute_received {:signal_send, _, _, _, _}

    request = %{data: %{"room_id" => "+15555550100", "text" => "hello"}}

    assert {:ok, %{"id" => "1776000001"}} =
             Operations.invoke(
               :send_message,
               %{client | config: [provider_result: :atom_key]},
               request,
               []
             )

    assert {:error, :invalid_provider_result} =
             Operations.invoke(
               :send_message,
               %{client | config: [provider_result: :invalid]},
               request,
               []
             )

    assert {:error, :provider_down} =
             Operations.invoke(
               :send_message,
               %{client | config: [provider_result: :error]},
               request,
               []
             )
  end

  test "send_file failures keep distinct classified codes through the public API", %{client: client} do
    for remote <- [
          %{"client_id" => client.id, "kind" => "file", "id" => "https://example.test/file.txt"},
          %{"client_id" => client.id, "kind" => "url", "id" => "https://example.test/file.txt"}
        ] do
      assert {:error, %Jido.Chat.Error{code: :unsupported, signal: failed}} =
               Jido.Chat.send_file(client, "+15555550100", remote)

      assert failed.data["outcome"] == "not_attempted"
    end

    refute_received {:signal_send, _, _, _, _}

    invalid = %{"client_id" => client.id, "kind" => "file", "id" => "/tmp/report.txt"}
    rejected = {:fail, {:invalid_attachment, :bad}}

    assert {:error, %Jido.Chat.Error{code: :provider_failure, signal: failed}} =
             Jido.Chat.send_file(client, "+15555550100", invalid, options: [provider_result: rejected])

    assert failed.data["outcome"] == "not_attempted"
  end

  test "transport failures map to rejected, unknown, or not attempted outcomes", %{client: client} do
    cases = [
      {{:signal_rpc_error, 401, %{}}, :unauthorized, "rejected"},
      {{:signal_rpc_error, 403, %{}}, :forbidden, "rejected"},
      {{:signal_rpc_error, 404, %{}}, :not_found, "rejected"},
      {{:signal_rpc_error, 429, %{}}, :rate_limited, "rejected"},
      {{:signal_rpc_error, 200, %{"code" => -1, "message" => "Unregistered user"}}, :provider_failure, "rejected"},
      {{:signal_rpc_error, 500, "oops"}, :provider_failure, "unknown"},
      {%Req.TransportError{reason: :timeout}, :timeout, "unknown"},
      {:timeout, :timeout, "unknown"},
      {%Req.TransportError{reason: :econnrefused}, :provider_failure, "not_attempted"},
      {%Req.TransportError{reason: :enetunreach}, :provider_failure, "not_attempted"},
      {{:signal_cli_error, :enoent}, :provider_failure, "not_attempted"},
      {{:signal_cli_error, 1, "failed"}, :provider_failure, "unknown"},
      {{:unsupported_remote_attachment, "https://x"}, :unsupported, "not_attempted"}
    ]

    for {reason, code, outcome} <- cases do
      assert {:error, %Jido.Chat.Error{code: ^code, signal: failed}} =
               Jido.Chat.send_text(client, "+15555550100", "hi", options: [provider_result: {:fail, reason}])

      assert {reason, failed.data["outcome"]} == {reason, outcome}
    end
  end

  test "fetch_metadata reads group names and answers direct rooms without I/O", %{client: client} do
    assert {:ok, direct} = Jido.Chat.fetch_metadata(client, "+15555550100")
    assert direct.data["result"] == %{"id" => "+15555550100", "kind" => "direct"}
    refute_received {:signal_list_groups, _}

    assert {:ok, group} = Jido.Chat.fetch_metadata(client, "group:group-1")
    assert group.data["result"] == %{"id" => "group:group-1", "kind" => "group", "name" => "Team"}
    assert_received {:signal_list_groups, "+15555550101"}

    assert {:ok, unnamed} = Jido.Chat.fetch_metadata(client, "group:group-2")
    assert unnamed.data["result"] == %{"id" => "group:group-2", "kind" => "group"}

    for {groups, code, outcome} <- [
          {{:ok, []}, :not_found, "rejected"},
          {{:ok, :bad}, :invalid_provider_result, "unknown"},
          {{:error, {:signal_rpc_error, 401, %{}}}, :unauthorized, "rejected"}
        ] do
      assert {:error, %Jido.Chat.Error{code: ^code, signal: failed}} =
               Jido.Chat.fetch_metadata(client, "group:group-1", options: [groups: groups])

      assert failed.data["outcome"] == outcome
    end

    send_only = %{client | transport: SendOnlyTransport}

    assert {:error, %Jido.Chat.Error{code: :unsupported}} =
             Jido.Chat.fetch_metadata(send_only, "group:group-1")
  end

  test "every native capability has a working operation", %{client: client} do
    # Ties @native to Operations: adding a native operation without a clause,
    # or a clause without declaring it, fails here.
    calls = %{
      send_message: fn -> Jido.Chat.send_text(client, "+15555550100", "hi") end,
      send_file: fn ->
        Jido.Chat.send_file(client, "+15555550100", %{
          "content_base64" => Base.encode64("x"),
          "filename" => "x.txt"
        })
      end,
      fetch_metadata: fn -> Jido.Chat.fetch_metadata(client, "group:group-1") end
    }

    native = for {operation, :native} <- Adapter.capabilities(), do: operation
    assert Enum.sort(native) == Enum.sort(Map.keys(calls))

    for {operation, call} <- calls do
      assert {{:ok, _}, ^operation} = {call.(), operation}
    end

    for {operation, :unsupported} <- Adapter.capabilities() do
      assert {:error, {:not_attempted, :unsupported}} =
               Operations.invoke(operation, client, %{data: %{"room_id" => "+15555550100"}}, [])
    end
  end

  test "normalizes messages, quotes, groups, and attachment references", %{client: client} do
    payload =
      message(1_776_000_000, "hello")
      |> put_in(["envelope", "dataMessage", "groupInfo"], %{"groupId" => "group/1"})
      |> put_in(["envelope", "dataMessage", "quote"], %{"id" => 1_775_999_999})
      |> put_in(["envelope", "dataMessage", "attachments"], [
        %{"contentType" => "image/png", "filename" => "image.png", "size" => 123}
      ])

    assert {:ok, first} = Jido.Chat.normalize(client, payload)
    assert {:ok, second} = Jido.Chat.normalize(client, payload)
    assert first.id == second.id
    assert [signal] = first.signals
    assert signal.type == "jido.chat.message.received"
    assert signal.data["room_id"] == "group:group/1"
    assert signal.data["thread_id"] == "group/1"
    assert signal.data["reply_to_id"] == "1775999999"
    assert [%{"kind" => "image", "resource_ref" => reference}] = signal.data["media"]
    assert reference["client_id"] == client.id
    refute Jason.encode!(Codec.to_map(signal)) =~ "\"size\""
  end

  test "keeps stable ordered facts and reports invalid provider items", %{client: client} do
    input = [message(1, "first"), nil, message(2, "last")]
    assert {:ok, first} = Jido.Chat.normalize(client, input)
    assert {:ok, second} = Jido.Chat.normalize(client, input)
    assert first.id == second.id

    assert Enum.map(first.signals, & &1.type) == [
             "jido.chat.message.received",
             "jido.chat.normalization.failed",
             "jido.chat.message.received"
           ]

    assert Enum.map(first.signals, & &1.data["item_id"]) ==
             Enum.map(second.signals, & &1.data["item_id"])
  end

  test "normalizes sent messages and supported JSON-RPC envelope shapes", %{client: client} do
    sent = %{
      "params" => %{
        "result" => %{
          "envelope" => %{
            "sourceNumber" => "+15555550101",
            "syncMessage" => %{
              "sentMessage" => %{
                "destinationNumber" => "+15555550100",
                "timestamp" => "1776000000",
                "message" => "sent"
              }
            }
          }
        }
      }
    }

    assert {:ok, delivery} = Jido.Chat.normalize(client, sent)
    assert [signal] = delivery.signals
    assert signal.data["room_id"] == "+15555550100"
    assert signal.data["sender"]["is_self"] == true
    refute Map.has_key?(signal.data, "timestamp")

    received = %{"params" => message(2, "received")}
    assert {:ok, delivery} = Jido.Chat.normalize(client, received)
    assert [signal] = delivery.signals
    assert signal.data["text"] == "received"
  end

  test "classifies attachment media and invalid group messages", %{client: client} do
    attachments = [
      %{"contentType" => "audio/ogg; codecs=opus", "filename" => "voice.ogg"},
      %{"content_type" => "video/mp4", "fileName" => "clip.mp4"},
      %{"contentType" => "invalid", "filename" => "photo.JPG"},
      %{"filename" => "report.txt"},
      %{}
    ]

    payload =
      put_in(message(3, "attachments")["envelope"]["dataMessage"]["attachments"], attachments)

    assert {:ok, delivery} = Jido.Chat.normalize(client, payload)
    assert [signal] = delivery.signals

    assert Enum.map(signal.data["media"], & &1["kind"]) == [
             "audio",
             "video",
             "image",
             "file",
             "file"
           ]

    invalid_group =
      put_in(message(4, "legacy group")["envelope"]["dataMessage"]["groupV2"], %{})

    assert {:ok, delivery} = Jido.Chat.normalize(client, invalid_group)
    assert [failure] = delivery.signals
    assert failure.data["code"] == "invalid_item"
    assert failure.data["provider_kind"] == "message"
  end

  test "malformed items become per-item failures instead of failing the delivery", %{client: client} do
    bad_items = [
      put_in(message(2, "x"), ["envelope", "dataMessage", "attachments"], ["not-a-map"]),
      put_in(message(3, "x"), ["envelope", "dataMessage", "attachments"], [%URI{path: "/a"}]),
      %{"envelope" => %URI{path: "/a"}},
      put_in(message(4, "x"), ["envelope", "dataMessage"], %URI{path: "/a"}),
      put_in(message(5, "x"), ["envelope", "syncMessage"], %URI{path: "/a"})
      |> pop_in(["envelope", "dataMessage"])
      |> elem(1),
      %{{:tuple, :key} => 1}
    ]

    quoted_struct = put_in(message(6, "kept"), ["envelope", "dataMessage", "quote"], %URI{path: "/q"})

    assert {:ok, delivery} =
             Jido.Chat.normalize(client, [message(1, "first")] ++ bad_items ++ [quoted_struct])

    assert Enum.map(delivery.signals, & &1.type) ==
             ["jido.chat.message.received"] ++
               List.duplicate("jido.chat.normalization.failed", length(bad_items)) ++
               ["jido.chat.message.received"]

    failures = Enum.filter(delivery.signals, &(&1.type == "jido.chat.normalization.failed"))
    assert Enum.map(failures, & &1.data["item_index"]) == Enum.to_list(1..length(bad_items))
    refute Map.has_key?(List.last(delivery.signals).data, "reply_to_id")
  end

  test "enforces delivery limits and canonicalizes struct input", %{client: client} do
    # An oversized message is one failed item; the rest of the batch is kept.
    assert {:ok, delivery} =
             Jido.Chat.normalize(client, [
               message(4, "fits"),
               message(5, String.duplicate("x", 300_000))
             ])

    assert [kept, failed] = delivery.signals
    assert kept.data["text"] == "fits"
    assert failed.type == "jido.chat.normalization.failed"
    assert failed.data["code"] == "invalid_item"
    assert failed.data["item_index"] == 1

    assert {:error, %Jido.Chat.Errors.Contract{code: :too_many_signals}} =
             Jido.Chat.normalize(client, Enum.map(1..101, &message(&1, "m")))

    assert {:ok, delivery} = Jido.Chat.normalize(client, %URI{scheme: "signal"})
    assert [failure] = delivery.signals
    assert failure.data["code"] == "unsupported_item"

    large_stamp = message(9_999_999_999_999_999_999, "future")
    assert {:ok, delivery} = Jido.Chat.normalize(client, large_stamp)
    assert [signal] = delivery.signals
    refute Map.has_key?(signal.data, "timestamp")

    assert {:error, _} = Jido.Chat.normalize(client, :invalid)
  end

  test "exposes adapter events and the unsupported request boundary", %{client: client} do
    assert SignalPackage.adapter() == Adapter

    assert SignalPackage.event_definitions() == [
             Jido.Chat.Signal.MessageReceived,
             Jido.Chat.Signal.NormalizationFailed
           ]

    assert {:error, {:not_attempted, :unsupported}} =
             Adapter.invoke(client, %{type: "unknown"}, [])
  end

  defp message(stamp, text) do
    %{
      "envelope" => %{
        "sourceNumber" => "+15555550100",
        "sourceName" => "Tester",
        "timestamp" => stamp,
        "dataMessage" => %{"timestamp" => stamp, "message" => text}
      }
    }
  end
end
