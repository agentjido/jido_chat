defmodule Jido.Chat.GitHub.Transport do
  @moduledoc """
  Transport contract for the GitHub REST API calls the adapter makes.

  `path` is a list of path segments. A transport encodes each segment on its own,
  so a value such as `"1/../../user"` stays one segment and cannot change the
  endpoint. `request` holds the JSON body (`:json`) and the query (`:params`).
  `opts` is the Client config merged with per-call options; it never holds the token.

  A transport returns `{:ok, body}` for a 2xx response. Failures use the Jido Chat
  provider error shapes: `{:rejected, code, hints}`, `{:unknown, code, hints}` or
  `{:not_attempted, reason}`.
  """

  @typedoc "HTTP method of a GitHub REST request."
  @type method :: :get | :post | :patch | :delete

  @typedoc "Unencoded path segments, such as `[\"repos\", owner, repo, \"issues\", 1]`."
  @type path :: [String.t() | integer()]

  @doc "Sends one GitHub REST request authenticated with `token`."
  @callback request(token :: String.t(), method(), path(), request :: keyword(), opts :: keyword()) ::
              {:ok, term()} | {:error, term()}
end
