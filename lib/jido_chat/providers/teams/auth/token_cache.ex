defmodule Jido.Chat.Teams.Auth.TokenCache do
  @moduledoc """
  Small process-independent cache for Bot Connector OAuth access tokens.
  """

  alias Jido.Chat.Teams.Auth

  @table :jido_chat_teams_token_cache
  @early_refresh_seconds 60

  @doc "Returns an explicit token or a cached client-credentials token."
  @spec fetch(keyword()) :: {:ok, String.t()} | {:error, term()}
  def fetch(opts) when is_list(opts) do
    if explicit?(opts), do: {:ok, Keyword.fetch!(opts, :access_token)}, else: fetch_cached(opts)
  end

  @doc "Returns true when the options carry a caller-supplied access token."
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
    ensure_table()

    with {:ok, token_url} <- Auth.token_url(opts) do
      :ets.delete(@table, cache_key(opts, token_url))
    end

    :ok
  end

  @doc false
  @spec clear() :: :ok
  def clear do
    ensure_table()
    :ets.delete_all_objects(@table)
    :ok
  end

  defp fetch_cached(opts) do
    ensure_table()

    with {:ok, token_url} <- Auth.token_url(opts) do
      lookup_or_fetch(opts, cache_key(opts, token_url))
    end
  end

  defp lookup_or_fetch(opts, key) do
    now = System.system_time(:second)

    case :ets.lookup(@table, key) do
      [{^key, token, expires_at}] when expires_at > now + @early_refresh_seconds ->
        {:ok, token}

      _other ->
        with {:ok, result} <- Auth.fetch_token(opts) do
          expires_at = now + result.expires_in
          true = :ets.insert(@table, {key, result.access_token, expires_at})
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

  defp ensure_table do
    case :ets.whereis(@table) do
      :undefined ->
        try do
          :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
        rescue
          ArgumentError -> @table
        end

      table ->
        table
    end
  end
end
