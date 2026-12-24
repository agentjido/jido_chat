defmodule Jido.Chat.WhatsApp.Adapter do
  @moduledoc "Stateless WhatsApp linked-device adapter for Chat request and result Signals."

  use Jido.Chat.Adapter

  alias Jido.Chat.WhatsApp.{Normalizer, Operations, PairingSession}

  @native ~w(stream_text send_message send_file edit_message delete_message start_typing fetch_metadata fetch_thread get_user download_file add_reaction remove_reaction open_dm)a

  @impl true
  def channel_type, do: :whatsapp

  @impl true
  def default_transport, do: Jido.Chat.WhatsApp.Transport.AmarulaClient

  @impl true
  def event_definitions, do: Jido.Chat.WhatsApp.event_definitions()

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
  def normalize(client, input, opts), do: Normalizer.normalize(client, input, opts)

  @impl true
  def authenticate(request, owner_id, opts), do: PairingSession.authenticate(request, owner_id, opts)
end
