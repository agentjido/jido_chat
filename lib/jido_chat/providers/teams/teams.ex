defmodule Jido.Chat.Teams do
  @moduledoc """
  Microsoft Teams provider for `Jido.Chat`, built on the Microsoft Bot Connector.

  Use `Jido.Chat.Teams.Adapter` with `Jido.Chat.Client`. Verify each inbound
  request with `Jido.Chat.Teams.Auth.JwtVerifier.verify/2` before normalizing
  its Activity. Room IDs are encoded `Jido.Chat.Teams.ConversationRef` values;
  build one with `Jido.Chat.Teams.ConversationRef.encode/1`.

  The provider needs the optional `:req` and `:jose` dependencies. Without them,
  operations and request verification return
  `{:error, {:not_attempted, {:missing_dependency, app}}}`.

  ## Configuration

  Per-call options override the client `config`. Client `credentials` take
  priority over both: a credential set on the client cannot be replaced by
  config or per-call options, under its own name or an alias.

    * `:app_id` (aliases `:microsoft_app_id`, `:client_id`) - the bot's
      Microsoft App ID. Required for tokens and request verification.
    * `:app_password` (aliases `:microsoft_app_password`, `:client_secret`) -
      the bot's client secret. Required for tokens.
    * `:app_tenant_id` (alias `:microsoft_app_tenant_id`) - the Microsoft Entra
      tenant of a single-tenant bot. Selects that tenant's token endpoint.
    * `:access_token` - a caller-supplied Bot Connector token. A non-empty value
      skips the token request and the refresh after a 401.
    * `:token_url` - overrides the OAuth token endpoint.
    * `:scope` - overrides the OAuth scope (default
      `"https://api.botframework.com/.default"`).
    * `:service_url`, `:tenant_id`, `:scope`, `:team_id`, `:channel_id`,
      `:bot_id`, `:user_id`, `:conversation_ref` - route a plain conversation ID
      room. See `Jido.Chat.Teams.ConversationRef.cast/2`.
    * `:allowed_service_hosts` - Bot Connector hosts the transport may call
      (default: the public and government `smba` hosts).
    * `:allowed_file_hosts` - hosts of pre-authenticated attachment download
      URLs (default: `sharepoint.com`, `sharepoint.us`, `sharepoint-mil.us`).
    * `:max_media_bytes` - the largest attachment `download_file` returns, a
      positive integer (default 25 MB, 26,214,400 bytes).
    * `:req` - the HTTP client module (default `Req`), for tests.
    * Request verification options are listed in
      `Jido.Chat.Teams.Auth.JwtVerifier`.

  Application environment `config :jido_chat, Jido.Chat.Teams, app_id: ...`
  supplies credentials that are absent from the client and call options.

  ## Caches

  `Jido.Chat.Teams.Auth.TokenCache` and `Jido.Chat.Teams.Auth.JwtVerifier` each
  expose `child_spec/1`. Add them to the host's supervision tree to cache
  access tokens and signing keys. Without them, every call requests a new token
  and every verification fetches the signing keys.
  """

  alias Jido.Chat.Teams.Adapter

  @doc "Returns the canonical adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns provider-specific request and Action pairs."
  @spec operations() :: []
  def operations, do: []

  @doc "Returns native Teams Actions. Teams has none; core Actions are in `Jido.Chat.actions/0`."
  @spec actions() :: [module()]
  def actions, do: []

  @doc "Returns native Teams request, completion, and failure definitions. Teams has none."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: []

  @doc "Builds a catalog with the core Chat definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())

  @doc "Returns the incoming facts normalized by Teams."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.MessageDeleted,
      Jido.Chat.Signal.ReactionAdded,
      Jido.Chat.Signal.ReactionRemoved,
      Jido.Chat.Signal.MembershipChanged,
      Jido.Chat.Signal.NormalizationFailed
    ]
  end
end
