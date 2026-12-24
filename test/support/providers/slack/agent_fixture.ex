defmodule Jido.Chat.Slack.AgentFixture do
  @moduledoc false
  # The Agent from guides/providers/slack.md ("Reply from an Agent"), with a
  # recording Web API transport and a scripted Socket Mode connection.

  @doc false
  def observer, do: __MODULE__.Observer

  defmodule OpenClient do
    @moduledoc false
    @behaviour Jido.Chat.Slack.SocketMode.Client

    @impl true
    def open_socket(_app_token, _opts), do: {:ok, "wss://slack.test/agent"}
  end

  defmodule SocketClient do
    @moduledoc false
    @behaviour Jido.Chat.Slack.SocketMode.SocketClient

    @impl true
    def connect(_url, owner, _opts) do
      socket = spawn(fn -> receive(do: (:close -> :ok)) end)
      send(Jido.Chat.Slack.AgentFixture.observer(), {:socket, socket, owner})
      {:ok, socket}
    end

    @impl true
    def send_text(socket, payload) do
      send(Jido.Chat.Slack.AgentFixture.observer(), {:ack, socket, Jason.decode!(payload)})
      :ok
    end

    @impl true
    def close(socket) do
      send(socket, :close)
      :ok
    end
  end

  defmodule Reply do
    @moduledoc false
    use Jido.Action, name: "slack_support_reply", schema: Jido.Joi.map()

    @impl true
    def run(params, context) do
      command =
        Jido.Chat.Signal.SendMessage.new!(%{
          "client_id" => context.chat.client_id,
          "request_id" => params["item_id"] <> ":reply",
          "room_id" => params["room_id"],
          "reply_to_id" => params["message_id"],
          "text" => "Received"
        })

      {:ok, context.agent_state, [Jido.Agent.Directive.emit(command)]}
    end
  end

  defmodule Record do
    @moduledoc false
    use Jido.Action, name: "slack_support_record", schema: Jido.Joi.map()

    @impl true
    def run(_params, context) do
      send(Jido.Chat.Slack.AgentFixture.observer(), {:result, context.signal})
      {:ok, context.agent_state}
    end
  end

  defmodule Agent do
    @moduledoc false
    use Jido.Agent, name: "slack_support", plugins: [Jido.Chat.Plugin]

    state do
      schema Jido.Joi.object(%{})
    end

    chat do
      connection :slack do
        client Jido.Chat.Slack.Adapter,
          id: "slack/support",
          credentials: %{bot_token: "xoxb-agent", app_token: "xapp-agent"},
          config: [bot_user_id: "UBOT", test_pid: Jido.Chat.Slack.AgentFixture.Observer],
          transport: Jido.Chat.Slack.TestTransport

        rooms ["C1"]
        commands [Jido.Chat.SendMessage]

        source Jido.Chat.Slack.Source,
          emit: "jido.chat.message.received",
          options: [
            open_client: Jido.Chat.Slack.AgentFixture.OpenClient,
            socket_client: Jido.Chat.Slack.AgentFixture.SocketClient
          ]
      end
    end

    routes do
      route "jido.chat.message.received", Jido.Chat.Slack.AgentFixture.Reply
      route "jido.chat.command.*", Jido.Chat.Plugin.Execute
      route "jido.chat.command.send_message.completed", Jido.Chat.Slack.AgentFixture.Record
      route "jido.chat.command.send_message.failed", Jido.Chat.Slack.AgentFixture.Record
    end
  end
end
