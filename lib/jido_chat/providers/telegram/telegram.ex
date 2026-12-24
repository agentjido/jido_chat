defmodule Jido.Chat.Telegram do
  @moduledoc """
  Telegram adapter for `Jido.Chat`.

  Use core Chat Actions with this adapter. Telegram-specific Actions use the
  same Client, Signal, Flow, and Router contracts. The adapter starts no
  processes. The host owns update offsets and retries. The adapter supplies
  only defaults the host can override: `stream_text` writes intermediate
  updates every 1000 ms, and `Jido.Chat.Telegram.Source` polls every 1000 ms.

  Build request Signals with the request modules under
  `Jido.Chat.Telegram.Signal` (or `Jido.Chat.Signal.Policy.new!/2`). Each Action
  module, such as `Jido.Chat.Telegram.SendPoll`, delegates its `new/2` and
  related functions to that request module, so both build the same Signal.

  Discovery scope: `actions/0`, `operations/0`, and `signal_definitions/0`
  return only the Telegram extension modules; core Actions and Signals are in
  `Jido.Chat.actions/0` and `Jido.Chat.signal_definitions/0`.
  `event_definitions/0` returns the core incoming fact modules Telegram emits.
  `catalog/0` combines core and Telegram definitions.

  ## Client config

    * `:bot_id` and `:bot_username` - identify the bot in incoming facts
      (`is_self`, `mentioned`).
    * `:stream_delivery` - `:auto` (default), `:draft`, or `:edit`.
    * `:receive_timeout` - milliseconds to wait for a Bot API response or for
      each read of a file download (default 60,000). A timeout fails with code
      `:timeout` and outcome `unknown`, because Telegram may have received the
      request.
    * `:download_timeout` - total milliseconds for a file download (default
      300,000). A download that is still running fails with code `:timeout`
      and outcome `unknown`.
    * `:connect_timeout` (default 30,000) and `:pool_timeout` (default 5,000)
      - connection deadlines in milliseconds.
    * `:base_url`, `:connect_options`, `:finch`, and `:adapter_opts` - HTTP
      settings for the default `ExGramClient` transport.

  Per-call `options:` are merged over the Client config.
  """

  alias Jido.Chat.Operations.Definition, as: Operation
  alias Jido.Chat.Telegram.Adapter

  @doc "Returns the canonical Telegram adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns the long-polling Source module."
  @spec source() :: module()
  def source, do: Jido.Chat.Telegram.Source

  @doc "Returns the webhook helper module."
  @spec webhook() :: module()
  def webhook, do: Jido.Chat.Telegram.Webhook

  @doc "Returns the native Telegram extension Actions. Core Actions are in Jido.Chat.actions/0."
  @spec actions() :: [module()]
  def actions, do: Enum.map(Adapter.operation_definitions(), & &1.action)

  @doc "Returns Telegram extension request/Action pairs. The host owns routing and execution."
  @spec operations() :: [{module(), module()}]
  def operations, do: Enum.map(Adapter.operation_definitions(), &Operation.pair/1) |> Enum.sort()

  @doc "Returns the incoming facts normalized by Telegram."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.ReactionAdded,
      Jido.Chat.Signal.ReactionRemoved,
      Jido.Chat.Signal.ActionReceived,
      Jido.Chat.Signal.MembershipChanged,
      Jido.Chat.Signal.SlashCommandReceived,
      Jido.Chat.Signal.NormalizationFailed,
      Jido.Chat.Signal.ThreadStarted,
      Jido.Chat.Signal.ThreadChanged
    ]
  end

  @doc "Returns Telegram request, completion, and failure definitions for a host catalog."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: Enum.flat_map(Adapter.operation_definitions(), &Operation.signal_definitions/1)

  @doc """
  Returns a catalog with core Chat and Telegram extension definitions.

  It equals `Jido.Chat.catalog(client)` for a Telegram Client and needs no Client.
  """
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())
end
