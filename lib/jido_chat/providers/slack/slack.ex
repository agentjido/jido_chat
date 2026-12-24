defmodule Jido.Chat.Slack do
  @moduledoc """
  Slack adapter for `Jido.Chat`.

  Requests use Slack's Web API through `Jido.Chat.Slack.Adapter`. Incoming events
  arrive through the Socket Mode `Jido.Chat.Slack.Source` or the pure
  `Jido.Chat.Slack.Webhook` helpers, which also echo Slack's `url_verification`
  challenge. `Jido.Chat.Slack.SendCard` is the native card Action.

  ## Credentials

    * `:bot_token` - `xoxb-` token for Web API operations.
    * `:app_token` - `xapp-` token with `connections:write`, for Socket Mode.
    * `:signing_secret` - signing secret for `Jido.Chat.Slack.Webhook.verify/4`.

  ## Config keys

  Client `config` is merged with per-call `options:`. The adapter type-checks the
  Slack keys before any request and rejects a mistyped value as
  `{:not_attempted, {:invalid_option, key}}`.

    * `:bot_user_id`, `:bot_id` - the bot's own IDs, for mentions, `is_self` and
      membership `bot_self`.
    * `:base_url`, `:req`, `:headers` - default transport settings.
    * `:mrkdwn`, `:unfurl_links`, `:unfurl_media`, `:reply_broadcast` (booleans),
      `:username`, `:icon_emoji`, `:icon_url` (strings), `:blocks`, `:attachments`
      (lists or JSON strings) and `:thread_ts` - `chat.postMessage` fields.
    * `:initial_comment` - file upload comment when the request has no caption.
    * `:include_num_members`, `:inclusive`, `:cursor`, `:limit` - query fields.
    * `:max_pages`, `:page_size` - thread pages read for participants (10 and 100).
    * `:trigger_id` - per-call interaction trigger for `open_modal`.
    * `:options_loader` - function or MFA that answers `load_options`.

  Downloads send the bot token only to HTTPS `files.slack.com` URLs. See the
  Slack provider guide for setup, Socket Mode, webhooks, facts and errors.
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
