defmodule Jido.Chat.GitHub.Adapter do
  @moduledoc "Stateless GitHub Issues adapter for Jido Chat. Issues and pull requests are rooms; comments are messages."
  use Jido.Chat.Adapter

  alias Jido.Chat.GitHub
  alias Jido.Chat.GitHub.{Normalizer, Operations, Transport.ReqClient}

  @native ~w(send_message edit_message delete_message fetch_message fetch_messages get_user)a

  @impl true
  def channel_type, do: :github

  @impl true
  def default_transport, do: ReqClient

  @impl true
  def event_definitions, do: GitHub.event_definitions()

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
