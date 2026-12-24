defmodule Jido.Chat.Slack do
  @moduledoc """
  Slack adapter for `Jido.Chat`.

  This package uses Slack's Web API. The host can use the Socket Mode Source or
  pure webhook helpers for ingress.
  """

  alias Jido.Chat.Operations.Definition, as: Operation
  alias Jido.Chat.Slack.{Adapter, Source, Webhook}

  @doc "Returns the canonical Slack adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns the Slack Socket Mode source module."
  @spec source() :: module()
  def source, do: Source

  @doc "Returns the Slack webhook helper module."
  @spec webhook() :: module()
  def webhook, do: Webhook

  @doc "Returns the native Slack extension Actions."
  @spec actions() :: [module()]
  def actions, do: Enum.map(Adapter.operation_definitions(), & &1.action)

  @doc "Returns native Slack request and Action pairs, derived from `actions/0`."
  @spec operations() :: [{module(), module()}]
  def operations, do: Enum.map(Adapter.operation_definitions(), &Operation.pair/1)

  @doc "Returns native Slack request, completion, and failure definitions."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: Enum.flat_map(Adapter.operation_definitions(), &Operation.signal_definitions/1)

  @doc "Builds a catalog with core Chat and native Slack definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())

  @doc "Returns the incoming facts normalized by Slack."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.MessageDeleted,
      Jido.Chat.Signal.ReactionAdded,
      Jido.Chat.Signal.ReactionRemoved,
      Jido.Chat.Signal.ActionReceived,
      Jido.Chat.Signal.ModalSubmitted,
      Jido.Chat.Signal.ModalClosed,
      Jido.Chat.Signal.OptionsRequested,
      Jido.Chat.Signal.SlashCommandReceived,
      Jido.Chat.Signal.AssistantThreadStarted,
      Jido.Chat.Signal.AssistantContextChanged,
      Jido.Chat.Signal.MembershipChanged,
      Jido.Chat.Signal.NormalizationFailed
    ]
  end
end
