defmodule Jido.Chat.Slack.AgentTest do
  # Covers the "Reply from an Agent" example in guides/providers/slack.md.
  use ExUnit.Case, async: false
  @moduletag capture_log: true

  alias Jido.Chat.Slack.AgentFixture

  setup do
    {:ok, _} = Application.ensure_all_started(:jido)
    Process.register(self(), AgentFixture.observer())
    start_supervised!({Jido, name: __MODULE__.Jido})
    :ok
  end

  defp envelope(id) do
    Jason.encode!(%{
      "envelope_id" => id,
      "type" => "events_api",
      "payload" => %{
        "type" => "event_callback",
        "event_id" => "Ev-agent",
        "event" => %{
          "type" => "message",
          "channel" => "C1",
          "user" => "U1",
          "text" => "hello",
          "ts" => "1700000000.000001"
        }
      }
    })
  end

  test "a Socket Mode message reaches the Agent route and its reply Action sends one Slack reply" do
    {:ok, server} = Jido.start_agent(__MODULE__.Jido, AgentFixture.Agent, id: "slack-agent")
    assert :ok = Jido.AgentServer.await_ready(server)
    assert_receive {:socket, socket, worker}, 2_000

    send(worker, {:socket_mode, socket, {:text, envelope("E1")}})

    assert_receive {:ack, ^socket, %{"envelope_id" => "E1"}}, 2_000
    assert_receive {:send_message, "xoxb-agent", "C1", "Received", opts}, 3_000
    assert opts[:thread_ts] == "1700000000.000001"
    assert_receive {:result, completed}, 3_000
    assert completed.type == "jido.chat.command.send_message.completed"
    assert completed.data["client_id"] == "slack/support"
    assert completed.data["result"]["room_id"] == "C1"
    refute Jason.encode!(Jido.Signal.Codec.to_map(completed)) =~ "xoxb-agent"

    send(worker, {:socket_mode, socket, {:text, envelope("E-duplicate")}})
    assert_receive {:ack, ^socket, %{"envelope_id" => "E-duplicate"}}, 2_000
    refute_receive {:send_message, _, _, _, _}, 100
  end
end
