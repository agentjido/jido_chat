defmodule Jido.Chat.Discord.GatewayWorkerCoverageTest do
  use ExUnit.Case, async: true
  @moduletag capture_log: true
  import Jido.Chat.Discord.Fixtures
  alias Jido.Chat.Discord.{GatewayWorker, TestGateway}

  setup do
    Process.flag(:trap_exit, true)
    :ok
  end

  defp gateway_url(_token, :get, "/gateway/bot", nil), do: {:ok, %{"url" => "wss://gateway.example"}}

  defp start_worker(handler, sensor, opts \\ []) do
    c = client(handler, token: "token-#{System.unique_integer([:positive])}")
    opts = Keyword.merge([gateway: TestGateway, test_pid: self(), reconnect_delay: 60_000], opts)
    {:ok, worker} = GatewayWorker.start_link({c, sensor, opts})
    worker
  end

  defp connected(sensor, opts \\ []) do
    worker = start_worker(&gateway_url/4, sensor, opts)
    assert_receive {:gateway_open, ^worker, connection, "wss://gateway.example"}
    send(worker, {:gateway_up, connection})
    send(worker, {:gateway_upgrade, connection, connection})
    {worker, connection}
  end

  defp packet(worker, connection, data),
    do: send(worker, {:gateway_ws, connection, connection, {:text, Jason.encode!(data)}})

  test "a Gateway discovery call that raises or throws stops the worker as a Gateway failure" do
    for handler <- [
          fn _, _, _, _ -> raise "transport bug" end,
          fn _, _, _, _ -> throw(:transport_bug) end
        ] do
      worker = start_worker(handler, self())
      assert_receive {:EXIT, ^worker, :gateway_failure}
    end

    refute_received {:gateway_open, _, _, _}
  end

  test "the exit of the linked Sensor stops the worker with the Sensor's reason" do
    {worker, connection} = connected(self())
    send(worker, {:EXIT, self(), :sensor_stopped})
    assert_receive {:EXIT, ^worker, :sensor_stopped}
    assert_receive {:gateway_closed, ^connection}
  end

  test "a malformed Gateway packet stops the worker as a Gateway failure" do
    {worker, connection} = connected(self())
    packet(worker, connection, %{"op" => 0, "t" => "GUILD_CREATE", "s" => 2, "d" => %{"threads" => "not-a-list"}})
    assert_receive {:EXIT, ^worker, :gateway_failure}
  end

  test "a Sensor that does not accept a batch in time rejects the input" do
    sensor = spawn_link(fn -> receive(do: (:never -> :ok)) end)
    {worker, connection} = connected(sensor, push_timeout: 10)

    packet(worker, connection, %{"op" => 0, "t" => "MESSAGE_CREATE", "s" => 2, "d" => message()})
    assert_receive {:EXIT, ^worker, :input_rejected}, 1_000
  end

  test "status formatting replaces an unexpected stop reason with a Gateway failure" do
    assert GatewayWorker.format_status(%{state: "secret", reason: {:provider, "private detail"}}) == %{
             state: :redacted,
             message: :redacted,
             log: :redacted,
             dictionary: :redacted,
             reason: :gateway_failure
           }

    assert GatewayWorker.format_status(%{reason: {:gateway_closed, 4004}}).reason == {:gateway_closed, 4004}
  end
end
