defmodule Jido.Chat.Teams.Adapter do
  @moduledoc "Stateless Microsoft Teams adapter for Jido Chat."
  use Jido.Chat.Adapter

  alias Jido.Chat.Teams
  alias Jido.Chat.Teams.{Normalizer, Operations}

  @native ~w(send_message edit_message delete_message start_typing fetch_metadata download_file)a

  @impl true
  def channel_type, do: :teams

  @impl true
  def default_transport, do: Jido.Chat.Teams.Transport.ReqClient

  @impl true
  def event_definitions, do: Teams.event_definitions()

  @impl true
  def capabilities, do: Jido.Chat.Adapter.native_capabilities(@native)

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
