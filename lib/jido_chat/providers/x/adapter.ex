defmodule Jido.Chat.X.Adapter do
  @moduledoc "Stateless X Direct Messages adapter for Jido Chat."
  use Jido.Chat.Adapter

  alias Jido.Chat.X.{Normalizer, Operations, Transport.XdkClient}

  @native ~w(send_message delete_message fetch_message fetch_messages open_dm)a

  @impl true
  def channel_type, do: :x

  @impl true
  def default_transport, do: XdkClient

  @impl true
  def event_definitions do
    [Jido.Chat.Signal.MessageReceived, Jido.Chat.Signal.NormalizationFailed]
  end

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
