defmodule Jido.Chat.Teams.Auth.TokenCache do
  @moduledoc """
  Cache for Bot Connector OAuth access tokens, owned by the host.

  Starting `:jido_chat` starts no cache. Add `Jido.Chat.Teams.Auth.TokenCache`
  to a supervision tree to reuse tokens until a minute before they expire:

      children = [Jido.Chat.Teams.Auth.TokenCache]

  Without the cache process, `fetch/1` requests a new token on every call.
  Tokens are keyed by app ID, resolved token URL and scope, so one cache serves
  several apps and tenants.
  """

  alias Jido.Chat.Teams.Auth
  alias Jido.Chat.Teams.Auth.Table

  @table :jido_chat_teams_token_cache
  @early_refresh_seconds 60

  @doc "Returns a child specification for the cache process that owns the token table."
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(_opts \\ []), do: Table.child_spec(id: __MODULE__, table: @table)

  @doc "Starts the cache process. Only one can run per node."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts \\ []), do: Table.start_link(table: @table)

  @doc "Returns an explicit token or a cached client-credentials token."
  @spec fetch(keyword()) :: {:ok, String.t()} | {:error, term()}
  def fetch(opts) when is_list(opts) do
    if explicit?(opts), do: {:ok, Keyword.fetch!(opts, :access_token)}, else: fetch_cached(opts)
  end

  @doc "Returns true when the options carry a non-empty caller-supplied access token."
  @spec explicit?(keyword()) :: boolean()
  def explicit?(opts) when is_list(opts) do
    case Keyword.get(opts, :access_token) do
      token when is_binary(token) and token != "" -> true
      _other -> false
    end
  end

  @doc "Removes the cached token for the supplied options."
  @spec invalidate(keyword()) :: :ok
  def invalidate(opts) when is_list(opts) do
    case Auth.token_url(opts) do
      {:ok, token_url} -> Table.delete(@table, cache_key(opts, token_url))
      {:error, _reason} -> :ok
    end
  end

  @doc false
  @spec clear() :: :ok
  def clear, do: Table.clear(@table)

  defp fetch_cached(opts) do
    with {:ok, token_url} <- Auth.token_url(opts) do
      lookup_or_fetch(opts, cache_key(opts, token_url))
    end
  end

  defp lookup_or_fetch(opts, key) do
    now = System.system_time(:second)

    case Table.lookup(@table, key) do
      [{^key, token, expires_at}] when expires_at > now + @early_refresh_seconds ->
        {:ok, token}

      _other ->
        with {:ok, result} <- Auth.fetch_token(opts) do
          :ok = Table.insert(@table, {key, result.access_token, now + result.expires_in})
          {:ok, result.access_token}
        end
    end
  end

  # Uses the same credential lookup and resolved token URL as the token
  # request, so the key names the app and tenant whose token it holds.
  defp cache_key(opts, token_url) do
    app_id =
      case Auth.credential(opts, :app_id) do
        {:ok, app_id} -> app_id
        {:error, _reason} -> nil
      end

    {app_id, token_url, Keyword.get(opts, :scope, :default)}
  end
end
