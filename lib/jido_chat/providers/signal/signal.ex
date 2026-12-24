defmodule Jido.Chat.Signal do
  @moduledoc """
  Signal adapter for `Jido.Chat` using `signal-cli`.

  Native operations are `send_message`, `send_file`, and `fetch_metadata`.
  Put the account in `credentials: %{account: "+1..."}`.

  ## Client config

    * `:endpoint` - JSON-RPC URL of `signal-cli daemon --http`
      (default `SIGNAL_RPC_ENDPOINT` or `http://127.0.0.1:8080/api/v1/rpc`).
    * `:req_options` - extra `Req` options for the JSON-RPC transport. Req's
      default 15 s receive timeout applies to sends; a timeout fails with code
      `:timeout` and outcome `unknown`.
    * `:http_receive_timeout_ms` - HTTP deadline for a JSON-RPC `receive`
      (default the receive wait plus 5 s, at least 15 s).
    * `:executable` - `signal-cli` path for `CliClient` (default
      `SIGNAL_CLI_PATH` or `signal-cli`), and `:config_path` (or `:config`)
      for its `-c` directory.
    * `:receive_timeout_s` (or `:timeout_s`), `:max_messages` - receive wait
      in seconds and batch size.
    * `:ignore_attachments`, `:ignore_stories`, `:ignore_avatars`,
      `:ignore_stickers`, `:send_read_receipts` - `CliClient` receive flags.
    * `:quote_author`, `:quote_message` - private reply options. A direct
      reply quotes the peer by default; a group reply is sent unquoted unless
      `:quote_author` names the original sender.

  Per-call `options:` are merged over the Client config.
  """

  alias Jido.Chat.Signal.Adapter

  @doc "Returns the canonical Signal adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns the polling Source module."
  @spec source() :: module()
  def source, do: Jido.Chat.Signal.Source

  @doc "Returns native Signal Actions. Signal has none; core Actions are in `Jido.Chat.actions/0`."
  @spec actions() :: [module()]
  def actions, do: []

  @doc "Returns native Signal request and Action pairs. Signal has none."
  @spec operations() :: [{module(), module()}]
  def operations, do: []

  @doc "Returns native Signal request, completion, and failure definitions. Signal has none."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: []

  @doc "Builds a catalog with the core Chat definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())

  @doc "Returns the incoming facts normalized by Signal."
  @spec event_definitions() :: [module()]
  def event_definitions, do: [Jido.Chat.Signal.MessageReceived, Jido.Chat.Signal.NormalizationFailed]
end
