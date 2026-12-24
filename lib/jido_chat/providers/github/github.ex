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

  `Jido.Chat.GitHub.OpenIssue` is a native Action that opens an issue with a
  title and an optional body in a repository room, `owner/repository`.

  See the GitHub provider guide for operations, events and errors.
  """

  alias Jido.Chat.GitHub.Adapter
  alias Jido.Chat.Operations.Definition, as: Operation

  @doc "Returns the canonical GitHub adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns the webhook helper module."
  @spec webhook() :: module()
  def webhook, do: Jido.Chat.GitHub.Webhook

  @doc "Returns the native GitHub Actions."
  @spec actions() :: [module()]
  def actions, do: Enum.map(Adapter.operation_definitions(), & &1.action)

  @doc "Returns native request and Action pairs."
  @spec operations() :: [{module(), module()}]
  def operations, do: Enum.map(Adapter.operation_definitions(), &Operation.pair/1)

  @doc "Returns native request, completion, and failure definitions."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: Enum.flat_map(Adapter.operation_definitions(), &Operation.signal_definitions/1)

  @doc "Returns the incoming facts normalized by GitHub."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.MessageDeleted,
      Jido.Chat.Signal.ThreadStarted,
      Jido.Chat.Signal.NormalizationFailed
    ]
  end

  @doc "Builds a catalog with core Chat and native GitHub definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())
end
