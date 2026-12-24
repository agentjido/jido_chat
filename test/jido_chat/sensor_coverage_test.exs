defmodule Jido.Chat.SensorCoverageTest do
  use ExUnit.Case, async: false
  alias Jido.Chat.{Client, Sensor}

  defmodule KeyedSource do
    @behaviour Jido.Chat.Sensor.Source
    def mode, do: :poll
    def poll_interval(_options), do: 60_000
    def signal_types, do: ["jido.chat.message.received"]
    def key(_client, options), do: options[:key]
    def read(_client, cursor, _options), do: {:ok, [], cursor}
  end

  defmodule BrokenSource do
    @behaviour Jido.Chat.Sensor.Source
    def mode, do: :poll
    def poll_interval(_options), do: 60_000
    def signal_types, do: raise("provider catalog unavailable")
    def read(_client, cursor, _options), do: {:ok, [], cursor}
  end

  defp options(source, options) do
    [
      client: Client.new!(Jido.Chat.PluginFixture.Adapter, id: "sensor-coverage"),
      source: source,
      emit: "jido.chat.message.received",
      options: options,
      dispatch: {:pid, target: self()}
    ]
  end

  test "a source key names one Sensor per key and a nil key leaves Sensors unnamed" do
    key = "coverage-#{System.unique_integer([:positive])}"
    first = start_supervised!({Sensor, options(KeyedSource, key: key)}, id: :first)
    assert :global.whereis_name({Sensor, KeyedSource, key}) == first

    assert {:error, {:already_started, ^first}} = Sensor.start_link(options(KeyedSource, key: key))

    unnamed = start_supervised!({Sensor, options(KeyedSource, [])}, id: :unnamed)
    other = start_supervised!({Sensor, options(KeyedSource, [])}, id: :other)
    assert unnamed != other
    assert Sensor.status(unnamed) == %{process: :running, provider: :unknown}
  end

  test "a source whose signal catalog fails is rejected as invalid options" do
    assert {:error, :invalid_sensor_options} = Sensor.start_link(options(BrokenSource, []))
  end

  test "status formatting keeps only the source and mode and redacts process data" do
    status = %{
      state: %{source: KeyedSource, mode: :poll, client: :private_client, cursor: "private"},
      reason: {:provider_failure, "private detail"},
      message: {:private, "message"},
      log: [:private_log],
      dictionary: [private: true],
      name: :sensor
    }

    assert Sensor.format_status(status) == %{
             state: %{source: KeyedSource, mode: :poll},
             reason: :sensor_failure,
             message: :redacted,
             log: [],
             dictionary: [],
             name: :sensor
           }

    assert Sensor.format_status(%{reason: :shutdown}) == %{reason: :shutdown}
  end

  test "a poll Sensor without a worker stops cleanly" do
    {:ok, pid} = Sensor.start_link(options(KeyedSource, []))
    ref = Process.monitor(pid)
    assert :ok = GenServer.stop(pid, :normal)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
  end
end
