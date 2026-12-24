defmodule Jido.Chat.Slack.ContractFixtures do
  @moduledoc false
  # Fixed clients, requests and Socket Mode fakes for the Slack Covenant contracts.

  alias Jido.Chat.AdapterTestKit.Factories
  alias Jido.Chat.Card

  @native ~w(stream_text send_message send_file edit_message delete_message fetch_metadata fetch_thread fetch_message get_user fetch_subject get_thread_participants mark_as_read download_file add_reaction remove_reaction post_ephemeral open_modal load_options fetch_messages list_threads open_dm)a

  @doc false
  def native, do: @native

  @doc false
  def client(id \\ "slack-contract", token \\ "xoxb-contract", config \\ []) do
    Jido.Chat.Client.new!(Jido.Chat.Slack.Adapter,
      id: id,
      credentials: %{bot_token: token, app_token: "xapp-" <> id, signing_secret: "secret-" <> id},
      config: Keyword.merge([test_pid: self(), bot_user_id: "UBOT"], config),
      transport: Jido.Chat.Slack.TestTransport
    )
  end

  @doc false
  def card(components \\ nil) do
    components = components || [Card.text("Ready to ship"), Card.actions([Card.button("Approve", "approve")])]
    %{title: "Deploy", components: components} |> Card.new() |> Card.to_map() |> Jason.encode!() |> Jason.decode!()
  end

  @doc false
  def card_request(client, data \\ %{}) do
    Jido.Chat.Signal.Policy.new!(
      Jido.Chat.Slack.Signal.SendCard,
      Map.merge(%{"client_id" => client.id, "request_id" => "card-1", "room_id" => "C1", "card" => card()}, data)
    )
  end

  @doc "Returns the fixed request, private options and transport call tag for one native operation."
  def native_case(client, operation) do
    {overrides, options} =
      case operation do
        :send_file ->
          {%{"source" => %{"content_base64" => Base.encode64("bytes"), "filename" => "a.txt"}}, []}

        :download_file ->
          {%{"resource_ref" => %{"client_id" => client.id, "kind" => "media", "id" => "https://files.slack.com/F1"}},
           []}

        :stream_text ->
          {%{}, [stream: ["he", "llo"]]}

        :open_modal ->
          {%{}, [trigger_id: "TR1"]}

        :load_options ->
          {%{}, [options_loader: fn _ -> [{"One", "1"}] end]}

        _ ->
          {%{}, []}
      end

    tag =
      case operation do
        :stream_text -> :send_message
        :fetch_subject -> :fetch_metadata
        :get_thread_participants -> :fetch_thread
        :load_options -> nil
        other -> other
      end

    {Factories.operation_request(client, operation, overrides), options, tag}
  end

  @doc "Runs an Action through Jido.Exec and builds its reply Signal."
  def exec(action, request, client, options \\ []) do
    with {:ok, data} <-
           Jido.Exec.run(action, request.data, %{client: client, signal: request, options: options}, max_attempts: 1) do
      subject =
        if request.data["room_id"],
          do: Jido.Chat.Signal.Identity.conversation_subject(client.id, request.data["room_id"])

      action.reply(request, data, source: client.source, subject: subject)
    end
  end

  @doc false
  def envelope(id, event \\ %{}) do
    %{
      "envelope_id" => id,
      "type" => "events_api",
      "payload" => %{
        "type" => "event_callback",
        "event_id" => "Ev-" <> id,
        "event" =>
          Map.merge(
            %{"type" => "message", "channel" => "C1", "user" => "U1", "text" => "hello", "ts" => "1700000000.000001"},
            event
          )
      }
    }
  end

  defmodule ScriptedTransport do
    @moduledoc false
    # Answers from the client config `:replies` map and otherwise delegates to TestTransport.
    @behaviour Jido.Chat.Slack.Transport

    for {name, arity} <- [
          send_message: 4,
          send_file: 4,
          edit_message: 5,
          delete_message: 4,
          fetch_metadata: 3,
          fetch_thread: 4,
          fetch_message: 4,
          get_user: 3,
          mark_as_read: 4,
          download_file: 3,
          fetch_messages: 3,
          list_threads: 3,
          add_reaction: 5,
          remove_reaction: 5,
          post_ephemeral: 5,
          open_dm: 3,
          open_modal: 4
        ] do
      args = Macro.generate_arguments(arity, __MODULE__)

      @impl true
      def unquote(name)(unquote_splicing(args)) do
        args = [unquote_splicing(args)]
        opts = List.last(args)

        case Map.fetch(opts[:replies] || %{}, unquote(name)) do
          {:ok, value} ->
            if pid = opts[:test_pid], do: send(pid, {unquote(name), args})
            value

          :error ->
            apply(Jido.Chat.Slack.TestTransport, unquote(name), args)
        end
      end
    end
  end

  @doc false
  def scripted_client(replies, id \\ "slack-scripted", token \\ "xoxb-contract") do
    Jido.Chat.Client.new!(Jido.Chat.Slack.Adapter,
      id: id,
      credentials: %{bot_token: token},
      config: [test_pid: self(), replies: replies],
      transport: ScriptedTransport
    )
  end

  defmodule OpenClient do
    @moduledoc false
    @behaviour Jido.Chat.Slack.SocketMode.Client

    @impl true
    def open_socket(token, opts) do
      send(opts[:test_pid], {:opened, token})
      {:ok, Keyword.get(opts, :url, "wss://slack.test/contract")}
    end
  end

  defmodule SocketClient do
    @moduledoc false
    @behaviour Jido.Chat.Slack.SocketMode.SocketClient

    @impl true
    def connect(_url, owner, opts) do
      test_pid = opts[:test_pid]
      socket = spawn(fn -> receive(do: (:close -> :ok)) end)
      Process.put({__MODULE__, socket}, test_pid)
      send(test_pid, {:socket, socket, owner})
      {:ok, socket}
    end

    @impl true
    def send_text(socket, payload) do
      if payload =~ "private-crash", do: raise("private-response #{payload}")
      send(Process.get({__MODULE__, socket}), {:ack, socket, Jason.decode!(payload)})
      :ok
    end

    @impl true
    def close(socket) do
      send(Process.get({__MODULE__, socket}), {:closed, socket})
      send(socket, :close)
      :ok
    end
  end
end
