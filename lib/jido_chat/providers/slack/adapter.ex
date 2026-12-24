defmodule Jido.Chat.Slack.Adapter do
  @moduledoc "Stateless Slack adapter for core and native Slack Chat request and result Signals."

  use Jido.Chat.Adapter

  alias Jido.Chat.Operations.Builtins
  alias Jido.Chat.Signal.Schemas, as: ChatSchemas
  alias Jido.Chat.Slack.{Normalizer, Operations, Signal}

  @native ~w(stream_text send_message send_file edit_message delete_message fetch_metadata fetch_thread fetch_message get_user fetch_subject get_thread_participants mark_as_read download_file add_reaction remove_reaction post_ephemeral open_modal load_options fetch_messages list_threads open_dm)a

  @definitions Enum.map(
                 [{:send_card, Jido.Chat.Slack.SendCard, Signal.SendCard, ChatSchemas.result(:message)}],
                 fn {operation, action, request, result_schema} ->
                   Builtins.define(
                     action,
                     request,
                     result_schema,
                     "slack_#{operation}",
                     [
                       invoke: {Operations, :invoke, [operation]},
                       doc: "Sends one canonical card to a Slack conversation as Block Kit blocks."
                     ],
                     __ENV__
                   )
                 end
               )

  @impl true
  def channel_type, do: :slack

  @impl true
  def default_transport, do: Jido.Chat.Slack.Transport.ReqClient

  @impl true
  def operation_definitions, do: @definitions

  @impl true
  def event_definitions, do: Jido.Chat.Slack.event_definitions()

  @impl true
  def capabilities do
    Jido.Chat.Adapter.native_capabilities(@native)
  end

  @impl true
  def invoke(client, request, opts) do
    case Jido.Chat.Adapter.core_operation(request.type) do
      nil -> {:error, {:not_attempted, :unsupported}}
      operation -> Operations.invoke(operation, client, request, opts)
    end
  end

  @impl true
  def normalize(client, input, _opts), do: Normalizer.normalize(client, input)
end
