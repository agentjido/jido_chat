defmodule Jido.Chat.PluginCoverageTest do
  use ExUnit.Case, async: false
  @moduletag capture_log: true

  alias Jido.Chat.Plugin
  alias Jido.Chat.Signal

  defmodule HostIdentity do
    @behaviour Jido.Chat.IdentityProvider

    @impl true
    def resolve(%{external_id: external_id}, _context),
      do: {:ok, %{id: "host:" <> external_id, kind: :human, assurance: :verified}}
  end

  defmodule RecordingAuthorizer do
    @behaviour Jido.Chat.Authorizer

    @impl true
    def authorize(_principal, action, resource, context) do
      send(context.options.observer, {:authorize, action, resource.id})
      {:error, :not_authorized}
    end
  end

  defmodule OptionsAdapter do
    use Jido.Chat.Adapter
    def channel_type, do: :mock
    def capabilities, do: %{send_message: :native, load_options: :native}
    def normalize(_client, _input, _opts), do: {:error, :not_used}

    def invoke(client, request, _opts) do
      send(client.config[:observer], {:invoked, request.type})

      if request.type == Signal.LoadOptions.type(),
        do: {:ok, %{"options" => [%{"label" => "One", "value" => "one"}]}},
        else: {:ok, %{"id" => "sent", "room_id" => request.data["room_id"], "text" => request.data["text"]}}
    end
  end

  setup do
    {:ok, _} = Application.ensure_all_started(:jido)
    start_supervised!({Jido, name: __MODULE__.Jido})
    :ok
  end

  defp connection(changes \\ %{}) do
    Map.merge(
      %{
        name: :mock,
        rooms: ["room-1"],
        commands: [Jido.Chat.SendMessage],
        source: nil,
        client: %{adapter: Jido.Chat.PluginFixture.Adapter, id: "mock/coverage", config: [observer: self()]}
      },
      changes
    )
  end

  defp start_root(connections, options \\ []) do
    spec = Plugin.child_spec(%{options: [connections: connections] ++ options, agent_server: self()})
    root = start_supervised!(spec)
    %{root: root, connections: Plugin.connections(self())}
  end

  defp secured do
    start_root([connection()],
      identity_provider: HostIdentity,
      authorizer: RecordingAuthorizer,
      authorization_options: %{observer: self()}
    )
  end

  defp event(definition, client, data) do
    base = %{"item_id" => "item", "delivery_id" => "delivery", "room_id" => "room-1"}
    actor = if Map.has_key?(data, "sender"), do: %{}, else: %{"actor_id" => "human"}
    Signal.Policy.new!(definition, base |> Map.merge(actor) |> Map.merge(data), source: client.source)
  end

  test "a connection without an adapter and id is invalid configuration" do
    c = connection()

    for client <- [%{id: "only-id"}, %{adapter: Jido.Chat.PluginFixture.Adapter}, nil] do
      assert {:error, :invalid_chat_config} = Plugin.normalize(%{connections: [%{c | client: client}]})
    end

    assert {:ok, %{connections: [_]}} = Plugin.normalize(%{connections: [c]})
  end

  test "activation rejects invalid rooms, duplicate Client IDs and invalid access configuration" do
    assert_raise ArgumentError, "Chat connection mock: invalid rooms", fn ->
      Plugin.child_spec(%{options: [connections: [connection(%{rooms: ["room-1", ""]})]], agent_server: self()})
    end

    duplicate = connection(%{name: :other})

    assert_raise ArgumentError, "Chat Client IDs must be unique", fn ->
      Plugin.child_spec(%{options: [connections: [connection(), duplicate]], agent_server: self()})
    end

    assert_raise ArgumentError, "invalid Chat identity or authorization configuration", fn ->
      Plugin.child_spec(%{
        options: [connections: [connection()], identity_provider: HostIdentity, authorizer: "not-a-module"],
        agent_server: self()
      })
    end
  end

  test "each ingress fact type is authorized as its documented action" do
    %{connections: [%{client: client}]} = secured()
    interaction = %{"interaction_id" => "interaction"}
    view = Map.merge(interaction, %{"view_id" => "view", "callback_id" => "callback"})

    for {definition, data, action} <- [
          {Signal.MessageUpdated, %{"message_id" => "m", "sender" => %{"id" => "human"}, "text" => "x"},
           :message_update_receive},
          {Signal.MessageDeleted, %{"message_id" => "m"}, :message_delete_receive},
          {Signal.ReactionAdded, %{"message_id" => "m", "reaction" => "👍"}, :reaction_add_receive},
          {Signal.ReactionRemoved, %{"message_id" => "m", "reaction" => "👍"}, :reaction_remove_receive},
          {Signal.ActionReceived, Map.put(interaction, "action_id", "confirm"), :action_receive},
          {Signal.SlashCommandReceived, Map.merge(interaction, %{"command" => "help", "text" => ""}),
           :slash_command_receive},
          {Signal.ModalSubmitted, Map.put(view, "values", %{}), :modal_submit_receive},
          {Signal.ModalClosed, view, :modal_close_receive},
          {Signal.OptionsRequested, Map.merge(interaction, %{"action_id" => "pick", "query" => "o"}),
           :options_request_receive},
          {Signal.ThreadStarted, %{"thread_id" => "thread"}, :event_receive}
        ] do
      signal = event(definition, client, data)
      assert {:error, :not_authorized} = Plugin.ingest(self(), :mock, signal)
      assert_received {:authorize, ^action, "room-1"}
    end
  end

  test "admission requires the exact registered Principal for a configured inbound Client" do
    %{root: root, connections: [%{client: client}]} = secured()

    signal =
      event(Signal.MessageReceived, client, %{"message_id" => "m", "sender" => %{"id" => "human"}, "text" => "x"})

    principal = Jido.Chat.Principal.new(%{id: "host:human", kind: :human})
    other = Jido.Chat.Principal.new(%{id: "host:other", kind: :human})
    input = fn caller -> %{signal: signal, caller_context: caller} end

    assert {:ok, nil} = Plugin.admit(root, %{input.(%{}) | signal: %{signal | source: "urn:other"}}, [])
    assert {:error, :identity_admission_missing} = Plugin.admit(root, input.(%{}), [])

    assert :ok = Plugin.Runtime.register_identity(self(), client.id, signal, principal)

    assert {:error, :identity_admission_mismatch} =
             Plugin.admit(root, input.(%{chat: %{client_id: client.id, principal: other}}), [])

    assert :ok = Plugin.Runtime.register_identity(self(), client.id, signal, principal)

    assert {:ok, %{principal: ^principal, authorization: :granted}} =
             Plugin.admit(root, input.(%{chat: %{client_id: client.id, principal: principal}}), [])
  end

  describe "Runtime" do
    test "status reports a Sensor that has not reported as starting and a dead Sensor as stopped" do
      source = %{module: Jido.Chat.PluginFixture.Source, options: [], emit: "jido.chat.message.received"}
      connections = [%{name: :polled, source: source}, %{name: :webhook, source: nil}]
      start_supervised!({Plugin.Runtime, {self(), connections}})

      assert Plugin.status(self()) == %{
               polled: %{process: :starting, provider: :unknown},
               webhook: %{process: :disabled, provider: :unknown}
             }

      dead = spawn(fn -> :ok end)
      ref = Process.monitor(dead)
      assert_receive {:DOWN, ^ref, :process, ^dead, _}
      GenServer.cast({:global, {Plugin.Runtime, self()}}, {:sensor_status, :polled, dead, :read_succeeded})
      assert Plugin.status(self()).polled == %{process: :stopped, provider: :unknown}
    end

    test "an identity admission for a changed Signal with the same ID is a mismatch and is consumed" do
      %{root: root, connections: [%{client: client}]} = secured()

      signal =
        event(Signal.MessageReceived, client, %{"message_id" => "m", "sender" => %{"id" => "human"}, "text" => "x"})

      principal = Jido.Chat.Principal.new(%{id: "host:human", kind: :human})
      assert :ok = Plugin.Runtime.register_identity(self(), client.id, signal, principal)
      changed = %{signal | data: %{signal.data | "text" => "changed"}}

      assert {:error, :identity_admission_mismatch} = Plugin.Runtime.consume_identity(root, client.id, changed)
      assert {:error, :identity_admission_missing} = Plugin.Runtime.consume_identity(root, client.id, signal)
    end

    test "identity admissions are bounded" do
      %{connections: [%{client: client}]} = secured()
      principal = Jido.Chat.Principal.new(%{id: "host:human", kind: :human})
      signal = event(Signal.MessageReceived, client, %{"message_id" => "m", "sender" => %{"id" => "h"}, "text" => "x"})

      for index <- 1..1_024 do
        assert :ok = Plugin.Runtime.register_identity(self(), client.id, %{signal | id: "id-#{index}"}, principal)
      end

      assert {:error, :identity_admission_overloaded} =
               Plugin.Runtime.register_identity(self(), client.id, %{signal | id: "one-more"}, principal)
    end

    test "a Plugin supervisor without its connection store is rejected" do
      empty = start_supervised!(%{id: :empty, start: {Supervisor, :start_link, [[], [strategy: :one_for_one]]}})

      assert_raise ArgumentError, "Chat Plugin runtime store is unavailable", fn ->
        Plugin.Runtime.inbound_client(empty, "urn:any")
      end
    end
  end

  describe "dispatch" do
    defp runtime_context, do: %{jido: __MODULE__.Jido, agent_id: "not-running"}

    defp deliver(root, signal), do: Plugin.dispatch(root, %Plugin.Deliver{signal: signal}, runtime_context(), [])

    test "an executed command whose Agent is gone reports the Agent as unavailable" do
      %{root: root} = start_root([connection()])

      command =
        Signal.Policy.new!(Signal.SendMessage, %{
          "client_id" => "mock/coverage",
          "request_id" => "request",
          "room_id" => "room-1",
          "text" => "hello"
        })

      assert {:error, :agent_unavailable} = deliver(root, command)
      assert_received {:mock_send, "mock/coverage", %{type: "jido.chat.command.send_message"}}
    end

    test "invalid command data and unknown command types are rejected without provider I/O" do
      %{root: root} = start_root([connection()])
      valid = %{"client_id" => "mock/coverage", "request_id" => "request", "room_id" => "room-1", "text" => "hello"}
      command = Signal.Policy.new!(Signal.SendMessage, valid)

      for data <- [%{valid | "text" => 42}, Map.delete(valid, "request_id")] do
        assert {:error, %Jido.Chat.Errors.Contract{}} = deliver(root, %{command | data: data})
      end

      unknown = Jido.Signal.new!("test.chat.unknown", %{"client_id" => "missing"}, source: "urn:test")
      assert {:error, :unknown_chat_client} = deliver(root, unknown)
      refute_received {:mock_send, _, _}
    end

    test "a command without a room uses the room of its admitted interaction" do
      client = %{adapter: OptionsAdapter, id: "mock/options", config: [observer: self()]}
      %{root: root} = start_root([connection(%{client: client, commands: [Jido.Chat.LoadOptions]})])

      request = fn interaction ->
        Signal.Policy.new!(Signal.LoadOptions, %{
          "client_id" => "mock/options",
          "request_id" => "options:" <> interaction,
          "interaction_id" => interaction,
          "query" => "o"
        })
      end

      assert {:error, :chat_scope_denied} = deliver(root, request.("unknown"))
      refute_received {:invoked, _}

      admitted = %{data: %{"interaction_id" => "known", "room_id" => "room-1"}}
      :ok = GenServer.call({:global, {Plugin.Runtime, self()}}, {:admit, "mock/options", admitted})

      assert {:error, :agent_unavailable} = deliver(root, request.("known"))
      assert_received {:invoked, "jido.chat.query.load_options"}
    end
  end
end
