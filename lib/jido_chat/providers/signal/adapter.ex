defmodule Jido.Chat.Signal.Adapter do
  @moduledoc "Stateless Signal adapter for native Chat request and result Signals."
  use Jido.Chat.Adapter

  alias Jido.Chat.Signal.{Normalizer, Operations}

  @native [:send_message, :send_file, :fetch_metadata]

  @impl true
  def channel_type, do: :signal

  @impl true
  def default_transport, do: Jido.Chat.Signal.Transport.JsonRpcClient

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
