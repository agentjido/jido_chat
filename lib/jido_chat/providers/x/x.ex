defmodule Jido.Chat.X do
  @moduledoc """
  X/Twitter Direct Messages adapter for `Jido.Chat`.

  Native operations are `send_message`, `delete_message`, `fetch_message`,
  `fetch_messages`, and `open_dm`. Rooms are a numeric user id or
  `conversation:<dm_conversation_id>`.

  ## Client config

    * `:xdk_client` - the host's `Xdk` client, required by the default
      `Jido.Chat.X.Transport.XdkClient` transport.
    * `:expansions`, `:dm_event_fields`, `:user_fields`, `:media_fields` -
      X API v2 field options sent with fetches. The page comes only from the
      request's `cursor` and `limit`.

  Put the consumer secret in `credentials: %{consumer_secret: ...}` for
  `Jido.Chat.X.Webhook`. Per-call `options:` are merged over the Client config.
  """

  alias Jido.Chat.X.Adapter

  @doc "Returns the canonical X adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns the webhook helper module."
  @spec webhook() :: module()
  def webhook, do: Jido.Chat.X.Webhook

  @doc "Returns native X Actions. X has none; core Actions are in `Jido.Chat.actions/0`."
  @spec actions() :: [module()]
  def actions, do: []

  @doc "Returns native X request and Action pairs. X has none."
  @spec operations() :: [{module(), module()}]
  def operations, do: []

  @doc "Returns native X request, completion, and failure definitions. X has none."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: []

  @doc "Builds a catalog with the core Chat definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())

  @doc "Returns the incoming facts normalized by X."
  @spec event_definitions() :: [module()]
  def event_definitions, do: [Jido.Chat.Signal.MessageReceived, Jido.Chat.Signal.NormalizationFailed]
end
