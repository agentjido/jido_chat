defmodule Jido.Chat.Discord do
  @moduledoc """
  Discord Client, native Actions, and a host-owned Gateway Source.

  Client credentials:

    * `:token` - the bot token. Required for every operation and the Source.
    * `:public_key` - the application's hex-encoded Ed25519 public key, used by
      `Jido.Chat.Discord.Webhook` to verify HTTP interactions.

  Client config (per-call options are merged over it):

    * `:bot_id` - the application ID. Interaction responses, PostEphemeral, and
      OpenModal require it; the Source sets it from Gateway READY.
    * `:timeout` - HTTP receive timeout in milliseconds, default `15_000`.

  Private execution options:

    * `:interaction` - a `Jido.Chat.Discord.Interaction` for RespondInteraction,
      PostEphemeral, and OpenModal.

  Source options, in the Sensor's `options` list:

    * `:intents` - Gateway intents, default `46593`.
    * `:interaction_sink` - `{module, function, extra_args}` that receives each
      private `Jido.Chat.Discord.Interaction` first.
    * `:push_timeout`, `:connect_timeout`, `:reconnect_delay` - milliseconds for
      Sensor admission (default `5_000`), Gateway HELLO (default `15_000`), and a
      fixed reconnect delay (default: exponential backoff up to 30 seconds).
  """

  alias Jido.Chat.Discord.Adapter
  alias Jido.Chat.Operations.Definition, as: Operation

  @doc "Return the Discord adapter module."
  @spec adapter() :: module()
  def adapter, do: Jido.Chat.Discord.Adapter

  @doc "Return the Gateway Source module."
  @spec source() :: module()
  def source, do: Jido.Chat.Discord.Source

  @doc "Return the HTTP interaction webhook module."
  @spec webhook() :: module()
  def webhook, do: Jido.Chat.Discord.Webhook

  @doc "Return the native Discord Actions."
  @spec actions() :: [module()]
  def actions, do: Enum.map(Adapter.operation_definitions(), & &1.action)

  @doc "Return native request and Action pairs."
  @spec operations() :: [{module(), module()}]
  def operations, do: Enum.map(Adapter.operation_definitions(), &Operation.pair/1)
  @doc "Return native request, completion, and failure definitions."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: Enum.flat_map(Adapter.operation_definitions(), &Operation.signal_definitions/1)

  @doc "Return the incoming fact definitions."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.MessageDeleted,
      Jido.Chat.Signal.ReactionAdded,
      Jido.Chat.Signal.ReactionRemoved,
      Jido.Chat.Signal.ThreadStarted,
      Jido.Chat.Signal.SlashCommandReceived,
      Jido.Chat.Signal.ActionReceived,
      Jido.Chat.Signal.ModalSubmitted,
      Jido.Chat.Signal.NormalizationFailed
    ]
  end

  @doc "Build a catalog with core Chat and native Discord definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())
end
