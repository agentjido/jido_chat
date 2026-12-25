defmodule Jido.Chat.Teams.Auth.JwtVerifier do
  @moduledoc """
  Verifies signed inbound Microsoft Bot Connector requests.

  Verification covers the RSA signature, algorithm, issuer, audience, token
  lifetime, and the `serviceUrl` claim, which must equal the Activity
  `serviceUrl` apart from a trailing slash. It needs the optional `:jose` and
  `:req` dependencies.

  ## Options

    * `:app_id` - the bot's Microsoft App ID, the expected audience. The
      credential aliases of `Jido.Chat.Teams.Auth.credential/2` apply.
    * `:jwks` - signing keys to use instead of fetching them, as a list or a
      JWKS document.
    * `:openid_keys_url` - the signing key endpoint (default
      `"https://login.botframework.com/v1/.well-known/keys"`).
    * `:openid_cache_seconds` - how long cached keys stay valid (default 6 hours).
    * `:openid_refetch_seconds` - the shortest time between two fetches caused
      by an unknown key ID (default 60).
    * `:issuer` - the expected issuer (default `"https://api.botframework.com"`).
    * `:clock_skew_seconds` - allowed clock skew for `exp` and `nbf` (default 300).
    * `:now` - the current Unix time, for tests.
    * `:req` - the HTTP client module (default `Req`), for tests.

  ## Key cache

  Add `Jido.Chat.Teams.Auth.JwtVerifier` to a supervision tree to cache the
  signing keys. Without it, each verification fetches them. A token signed with
  a key ID that the cached keys do not contain fetches the keys again, at most
  once per `:openid_refetch_seconds` for each key endpoint, so a rotated key is
  accepted before the cache expires. A failed refetch counts toward that limit
  and keeps the cached keys. Without valid cached keys, each verification
  fetches them until a fetch succeeds.
  """

  alias Jido.Chat.Providers.Dependencies
  alias Jido.Chat.Teams.Auth
  alias Jido.Chat.Teams.Auth.Table

  unless Code.ensure_loaded?(JOSE.JWT), do: @compile({:no_warn_undefined, [JOSE.JWT, JOSE.JWK]})

  @default_issuer "https://api.botframework.com"
  @default_keys_url "https://login.botframework.com/v1/.well-known/keys"
  @keys_table :jido_chat_teams_openid_keys_cache
  @default_cache_seconds 21_600
  @refetch_interval_seconds 60
  @default_clock_skew_seconds 300

  @doc "Returns a child specification for the process that owns the signing key cache."
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(_opts \\ []), do: Table.child_spec(id: __MODULE__, table: @keys_table)

  @doc "Starts the signing key cache process. Only one can run per node."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts \\ []), do: Table.start_link(table: @keys_table)

  @doc """
  Verifies an inbound webhook request.

  `request` holds `:headers` and `:payload` (atom or string keys). Headers are a
  map or a list of `{name, value}` pairs, such as Plug's `conn.req_headers`, and
  names match case-insensitively. `:payload` is the decoded Activity.
  """
  @spec verify(map(), keyword()) :: :ok | {:error, term()}
  def verify(request, opts \\ []) when is_map(request) do
    case verify_with_claims(request, opts) do
      {:ok, _claims} -> :ok
      {:error, _reason} = error -> error
    end
  end

  @doc "Verifies an inbound request and returns its JWT claims."
  @spec verify_with_claims(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def verify_with_claims(request, opts \\ []) when is_map(request) do
    with :ok <- Dependencies.teams(),
         {:ok, token} <- bearer_token(request),
         {:ok, app_id} <- Auth.credential(opts, :app_id),
         kid = key_id(token),
         {:ok, keys} <- signing_keys(kid, opts),
         {:ok, claims} <- verify_signature(token, kid, keys),
         :ok <-
           validate_claims(claims, request[:payload] || request["payload"] || %{}, app_id, opts) do
      {:ok, claims}
    end
  end

  @doc false
  @spec clear_cache() :: :ok
  def clear_cache, do: Table.clear(@keys_table)

  defp bearer_token(request) do
    case header(request[:headers] || request["headers"], "authorization") do
      value when is_binary(value) -> parse_bearer(value)
      _other -> {:error, :missing_authorization}
    end
  end

  # Headers are a map or a list of {name, value} pairs, such as Plug's
  # `conn.req_headers`. Names match case-insensitively.
  defp header(headers, name) when is_map(headers) or is_list(headers) do
    Enum.find_value(headers, fn
      {key, value} when is_binary(key) or is_atom(key) ->
        if String.downcase(to_string(key)) == name, do: header_value(value)

      _other ->
        nil
    end)
  end

  defp header(_headers, _name), do: nil

  defp header_value([first | _rest]), do: first
  defp header_value(value), do: value

  defp parse_bearer(value) do
    with [scheme, token] <- String.split(value, ~r/\s+/, parts: 2, trim: true),
         "bearer" <- String.downcase(scheme) do
      {:ok, token}
    else
      _other -> {:error, :invalid_authorization}
    end
  end

  defp signing_keys(kid, opts) do
    case Keyword.get(opts, :jwks) do
      %{"keys" => keys} when is_list(keys) -> {:ok, keys}
      %{keys: keys} when is_list(keys) -> {:ok, keys}
      keys when is_list(keys) -> {:ok, keys}
      _other -> cached_signing_keys(kid, opts)
    end
  end

  defp cached_signing_keys(kid, opts) do
    url = Keyword.get(opts, :openid_keys_url, @default_keys_url)
    now = System.system_time(:second)

    case Table.lookup(@keys_table, url) do
      [{^url, keys, expires_at, fetched_at}] when expires_at > now ->
        refetch_seconds = Keyword.get(opts, :openid_refetch_seconds, @refetch_interval_seconds)

        if known_key?(keys, kid) or now - fetched_at < refetch_seconds,
          do: {:ok, keys},
          else: refresh_signing_keys(url, now, {keys, expires_at}, opts)

      _other ->
        refresh_signing_keys(url, now, nil, opts)
    end
  end

  defp refresh_signing_keys(url, now, cached, opts) do
    case fetch_signing_keys(url, opts) do
      {:ok, keys} ->
        cache_seconds = Keyword.get(opts, :openid_cache_seconds, @default_cache_seconds)
        :ok = Table.insert(@keys_table, {url, keys, now + cache_seconds, now})
        {:ok, keys}

      {:error, _reason} = error ->
        # A failed refetch counts as an attempt, so unknown key IDs cannot make a
        # failing endpoint be asked more than once per refetch interval.
        with {keys, expires_at} <- cached, do: :ok = Table.insert(@keys_table, {url, keys, expires_at, now})
        error
    end
  end

  defp known_key?(_keys, nil), do: true
  defp known_key?(keys, kid), do: Enum.any?(keys, &(jwk_id(&1) == kid))

  defp key_id(token) do
    case JOSE.JWT.peek_protected(token) do
      %{__struct__: JOSE.JWS, fields: %{"kid" => kid}} when is_binary(kid) and kid != "" -> kid
      _other -> nil
    end
  rescue
    _exception -> nil
  end

  defp jwk_id(key) when is_map(key), do: key["kid"] || key[:kid]
  defp jwk_id(_key), do: nil

  defp fetch_signing_keys(url, opts) do
    req = Keyword.get(opts, :req, Req)

    case req.request(method: :get, url: url, retry: false, redirect: false) do
      {:ok, %Req.Response{status: status, body: %{"keys" => keys}}}
      when status in 200..299 and is_list(keys) ->
        {:ok, keys}

      {:ok, %Req.Response{status: status, body: %{keys: keys}}}
      when status in 200..299 and is_list(keys) ->
        {:ok, keys}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {:openid_keys_error, status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # A token names its key; other keys are tried only when none has that ID.
  defp verify_signature(token, kid, keys) do
    candidates =
      case Enum.filter(keys, &(is_binary(kid) and jwk_id(&1) == kid)) do
        [] -> keys
        matching -> matching
      end

    Enum.find_value(candidates, {:error, :invalid_signature}, fn key ->
      try do
        case JOSE.JWT.verify_strict(JOSE.JWK.from_map(key), ["RS256"], token) do
          {true, %{__struct__: JOSE.JWT, fields: claims}, _jws} when is_map(claims) -> {:ok, claims}
          _other -> nil
        end
      rescue
        _exception -> nil
      catch
        _kind, _reason -> nil
      end
    end)
  end

  defp validate_claims(claims, payload, app_id, opts) do
    with :ok <- validate_identity(claims, app_id, opts),
         :ok <- validate_lifetime(claims, opts) do
      validate_service_url(claims, map_get(payload, "serviceUrl"))
    end
  end

  defp validate_identity(claims, app_id, opts) do
    cond do
      claims["iss"] != Keyword.get(opts, :issuer, @default_issuer) -> {:error, :invalid_issuer}
      not valid_audience?(claims["aud"], app_id) -> {:error, :invalid_audience}
      true -> :ok
    end
  end

  defp validate_lifetime(claims, opts) do
    now = Keyword.get(opts, :now, System.system_time(:second))
    skew = Keyword.get(opts, :clock_skew_seconds, @default_clock_skew_seconds)

    cond do
      not is_integer(claims["exp"]) or claims["exp"] < now - skew -> {:error, :expired_token}
      is_integer(claims["nbf"]) and claims["nbf"] > now + skew -> {:error, :token_not_yet_valid}
      true -> :ok
    end
  end

  defp validate_service_url(_claims, service_url)
       when not is_binary(service_url) or service_url == "",
       do: {:error, :missing_service_url}

  defp validate_service_url(claims, service_url) do
    token_service_url = claims["serviceurl"] || claims["serviceUrl"]

    if normalize_url(token_service_url) == normalize_url(service_url),
      do: :ok,
      else: {:error, :service_url_mismatch}
  end

  defp valid_audience?(audience, app_id) when is_binary(audience), do: audience == app_id
  defp valid_audience?(audience, app_id) when is_list(audience), do: app_id in audience
  defp valid_audience?(_audience, _app_id), do: false

  defp normalize_url(value) when is_binary(value), do: String.trim_trailing(value, "/")
  defp normalize_url(_value), do: nil

  defp map_get(map, "serviceUrl") when is_map(map),
    do: Map.get(map, "serviceUrl") || Map.get(map, :serviceUrl)

  defp map_get(_map, _key), do: nil
end
