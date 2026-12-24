defmodule Jido.Chat.GitHub do
  @moduledoc """
  GitHub Issues adapter for `Jido.Chat`.

  An issue or pull request is a room with the Room ID `owner/repository#number`.
  Its comments are the room's messages, and a comment ID is a Message ID.

  Credentials: `token`, a GitHub token sent as a bearer token.

  Config keys (`Jido.Chat.Client` `config`, merged with per-call options):

    * `:base_url` - GitHub REST API base URL. Defaults to `https://api.github.com`.
    * `:receive_timeout` - Req receive timeout in milliseconds.
    * `:req_adapter` - Req adapter module, for tests. Req's default adapter is used when unset.

  See the GitHub provider guide for operations, events and errors.
  """

  alias Jido.Chat.GitHub.Adapter

  @doc "Returns the canonical GitHub adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns provider-specific request and Action pairs."
  @spec operations() :: [{module(), module()}]
  def operations, do: []

  @doc "Returns the incoming facts normalized by GitHub."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.NormalizationFailed
    ]
  end
end
