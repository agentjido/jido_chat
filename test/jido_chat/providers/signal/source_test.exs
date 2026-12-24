defmodule Jido.Chat.Signal.SourceTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.Signal.{Adapter, Source}

  defmodule Receiver do
    def receive_messages(account, opts) do
      send(opts[:test_pid], {:received, account, opts})

      {:ok,
       [
         %{
           "envelope" => %{
             "sourceNumber" => "+15555550100",
             "timestamp" => 1,
             "dataMessage" => %{"timestamp" => 1, "message" => "hello"}
           }
         }
       ]}
    end
  end

  defmodule EmptyReceiver do
    def receive_messages(_account, _opts), do: {:ok, []}
  end

  defmodule InvalidReceiver do
    def receive_messages(_account, _opts), do: {:ok, :invalid}
  end

  defmodule ErrorReceiver do
    def receive_messages(_account, _opts), do: {:error, :provider_down}
  end

  defmodule UnsupportedReceiver do
  end

  defmodule LimitReceiver do
    def receive_messages(_account, opts),
      do: {:ok, Enum.map(opts[:batch], fn {stamp, text} -> message(stamp, text) end)}

    def message(stamp, text) do
      %{
        "envelope" => %{
          "sourceNumber" => "+15555550100",
          "timestamp" => stamp,
          "dataMessage" => %{"timestamp" => stamp, "message" => text}
        }
      }
    end
  end

  test "a destructive receive batch that hits a limit keeps every message" do
    client = Client.new!(Adapter, id: "signal-source-limits")

    # One oversized message fails alone and the message that fits is kept.
    batch = [{1, "fits"}, {2, String.duplicate("x", 300_000)}]
    assert {:ok, [kept, failed], cursor} = Source.read(client, "cursor-2", receiver: LimitReceiver, batch: batch)
    assert kept.data["text"] == "fits"
    assert failed.type == "jido.chat.normalization.failed"
    assert is_binary(cursor) and cursor != "cursor-2"

    # Batches beyond the delivery count or size limits are read in smaller deliveries.
    for batch <- [
          Enum.map(1..101, &{&1, "m#{&1}"}),
          Enum.map(1..6, &{&1, String.duplicate("y", 200_000)})
        ] do
      assert {:ok, signals, _cursor} = Source.read(client, nil, receiver: LimitReceiver, batch: batch)
      assert Enum.map(signals, & &1.data["message_id"]) == Enum.map(batch, &to_string(elem(&1, 0)))
      assert Enum.all?(signals, &(&1.type == "jido.chat.message.received"))
    end
  end

  test "reads receive batches through the shared Sensor source contract" do
    client =
      Client.new!(Adapter,
        id: "signal-source",
        credentials: %{account: "+15555550101"},
        config: [endpoint: "http://signal.test", marker: :kept]
      )

    assert {:ok, [signal], cursor} =
             Source.read(client, nil, receiver: Receiver, test_pid: self())

    assert_received {:received, "+15555550101", private}
    assert private[:endpoint] == "http://signal.test"
    assert private[:marker] == :kept
    assert private[:test_pid] == self()
    refute Keyword.has_key?(private, :account)
    refute Keyword.has_key?(private, :credentials)
    assert signal.type == "jido.chat.message.received"
    assert is_binary(cursor)
    assert Source.mode() == :poll
    assert Source.poll_interval(poll_interval_ms: 50) == 50
    assert Source.key(client, []) == Source.key(client, [])

    refute Source.key(client, []) ==
             Source.key(%{client | credentials: %{account: "+15555550102"}}, [])

    refute Source.key(client, []) ==
             Source.key(
               %{client | config: Keyword.put(client.config, :config_path, "/other")},
               []
             )
  end

  test "loads a receiver module before checking its receive support" do
    beam_dir =
      Path.join(System.tmp_dir!(), "jido_signal_beams_#{System.unique_integer([:positive])}")

    File.mkdir_p!(beam_dir)
    on_exit(fn -> File.rm_rf(beam_dir) end)

    module =
      :"Elixir.Jido.Chat.Signal.SourceTest.UnloadedReceiver#{System.unique_integer([:positive])}"

    [{^module, beam}] =
      Code.compile_quoted(
        quote do
          defmodule unquote(module) do
            def receive_messages(_account, _opts), do: {:ok, []}
          end
        end
      )

    File.write!(Path.join(beam_dir, "#{module}.beam"), beam)
    :code.purge(module)
    :code.delete(module)
    true = Code.prepend_path(beam_dir)
    on_exit(fn -> Code.delete_path(beam_dir) end)
    refute :code.is_loaded(module)

    client = Client.new!(Adapter, id: "signal-source-unloaded")
    assert {:ok, [], nil} = Source.read(client, nil, receiver: module)
  end

  test "keeps an empty cursor and reports receive boundary errors" do
    client = Client.new!(Adapter, id: "signal-source-errors")

    assert {:ok, [], "cursor-1"} =
             Source.read(client, "cursor-1", receiver: EmptyReceiver)

    assert {:error, :invalid_receive_result} =
             Source.read(client, nil, receiver: InvalidReceiver)

    assert {:error, :provider_down} = Source.read(client, nil, receiver: ErrorReceiver)

    assert {:error, :receive_not_supported} =
             Source.read(client, nil, receiver: UnsupportedReceiver)

    assert Source.poll_interval([]) == 1_000
    assert Source.poll_interval(poll_interval_ms: 0) == 1_000

    assert Source.signal_types() == [
             "jido.chat.message.received",
             "jido.chat.normalization.failed"
           ]
  end
end
