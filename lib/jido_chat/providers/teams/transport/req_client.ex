defmodule Jido.Chat.Teams.Transport.ReqClient do
  @moduledoc """
  `Req` transport for Microsoft Bot Connector activities and inbound media.

  Requests go only to HTTPS service URLs on `:allowed_service_hosts`. A cached
  token that the Bot Connector rejects with 401 is refreshed once. Failures keep
  the transport's vocabulary: `{:http_error, status}`,
  `{:http_error, status, body}`, `{:rate_limited, retry_after_ms}`,
  `:invalid_service_url`, `:untrusted_service_url`, a `Req` transport error, or
  `{:not_attempted, reason}` when no token could be obtained.
  """

  @behaviour Jido.Chat.Teams.Transport

  alias Jido.Chat.Teams.Auth.TokenCache
  alias Jido.Chat.Teams.ConversationRef

  @default_service_hosts [
    "smba.trafficmanager.net",
    "smba.infra.gcc.teams.microsoft.com",
    "smba.infra.gov.teams.microsoft.us",
    "smba.infra.dod.teams.microsoft.us"
  ]

  # Hosts of the pre-authenticated `downloadUrl` of files sent in a personal chat.
  @default_file_hosts ["sharepoint.com", "sharepoint.us", "sharepoint-mil.us"]
  @media_redirect_statuses [301, 302, 303, 307, 308]
  @max_media_redirects 3
  # Keeps a large attachment from being read fully into memory when no limit is set.
  @default_max_media_bytes 25 * 1024 * 1024

  @impl true
  def send_activity(%ConversationRef{} = reference, activity, opts) do
    request(
      :post,
      activity_url(reference),
      activity,
      reference,
      opts
    )
  end

  @impl true
  def reply_to_activity(%ConversationRef{} = reference, activity_id, activity, opts) do
    request(
      :post,
      activity_url(reference, activity_id),
      activity,
      reference,
      opts
    )
  end

  @impl true
  def update_activity(%ConversationRef{} = reference, activity_id, activity, opts) do
    request(
      :put,
      activity_url(reference, activity_id),
      activity,
      reference,
      opts
    )
  end

  @impl true
  def delete_activity(%ConversationRef{} = reference, activity_id, opts) do
    request(
      :delete,
      activity_url(reference, activity_id),
      nil,
      reference,
      opts
    )
  end

  @doc """
  Downloads the bytes of an inbound attachment.

  A URL on `:allowed_service_hosts` is fetched with the bot token; a URL on
  `:allowed_file_hosts` is pre-authenticated and fetched without it. Other
  hosts and non-HTTPS URLs are refused before any request. Up to three
  redirects are followed, each checked the same way. The download stops once
  the declared or received size passes `:max_media_bytes`, a positive integer
  (default 25 MB, 26,214,400 bytes), and returns `{:error, :media_too_large}`.
  """
  @impl true
  def download_media(url, opts) when is_binary(url) do
    with {:ok, max_bytes} <- max_media_bytes(opts) do
      download_media(url, opts, max_bytes, @max_media_redirects)
    end
  end

  defp download_media(url, opts, max_bytes, redirects_left) do
    case media_auth(URI.parse(url), opts) do
      {:ok, :bot_token} ->
        with {:ok, token} <- initial_token(opts) do
          download(url, token, opts, true, max_bytes, redirects_left)
        end

      {:ok, :pre_authenticated} ->
        download(url, nil, opts, false, max_bytes, redirects_left)

      {:error, _reason} = error ->
        error
    end
  end

  defp media_auth(%URI{scheme: "https", host: host}, opts) when is_binary(host) do
    cond do
      trusted_host?(host, Keyword.get(opts, :allowed_service_hosts, @default_service_hosts)) ->
        {:ok, :bot_token}

      trusted_host?(host, Keyword.get(opts, :allowed_file_hosts, @default_file_hosts)) ->
        {:ok, :pre_authenticated}

      true ->
        {:error, :untrusted_media_url}
    end
  end

  defp media_auth(_uri, _opts), do: {:error, :invalid_media_url}

  defp download(url, token, opts, retry_auth?, max_bytes, redirects_left) do
    req = Keyword.get(opts, :req, Req)

    request_opts =
      [
        method: :get,
        url: url,
        headers: if(token, do: [{"authorization", "Bearer #{token}"}], else: []),
        decode_body: false,
        retry: false,
        redirect: false
      ]
      |> limit_download(max_bytes)

    case req.request(request_opts) do
      {:ok, %Req.Response{status: status} = response} when status in 200..299 ->
        media_body(response, max_bytes)

      {:ok, %Req.Response{status: status} = response} when status in @media_redirect_statuses ->
        follow_media_redirect(response, url, opts, max_bytes, redirects_left)

      {:ok, %Req.Response{status: 401}} when retry_auth? ->
        if TokenCache.explicit?(opts) do
          {:error, {:http_error, 401}}
        else
          TokenCache.invalidate(opts)

          with {:ok, token} <- TokenCache.fetch(opts),
               do: download(url, token, opts, false, max_bytes, redirects_left)
        end

      result ->
        response(:get, result)
    end
  end

  defp follow_media_redirect(_response, _url, _opts, _max_bytes, 0), do: {:error, :too_many_redirects}

  defp follow_media_redirect(response, url, opts, max_bytes, redirects_left) do
    # The base URL is absolute, so URI.merge/2 accepts any location.
    case Req.Response.get_header(response, "location") do
      [location | _rest] when location != "" ->
        url |> URI.merge(location) |> URI.to_string() |> download_media(opts, max_bytes, redirects_left - 1)

      _other ->
        {:error, :invalid_media_redirect}
    end
  end

  defp media_body(%Req.Response{body: body} = response, max_bytes) when is_binary(body) do
    if too_large?(response, max_bytes), do: {:error, :media_too_large}, else: {:ok, body}
  end

  defp media_body(_response, _max_bytes), do: {:error, :invalid_media_body}

  defp limit_download(request_opts, max_bytes),
    do: Keyword.put(request_opts, :into, &collect_media(&1, &2, max_bytes))

  defp collect_media({:data, data}, {request, response}, max_bytes) do
    response = %{response | body: response.body <> data}
    if too_large?(response, max_bytes), do: {:halt, {request, response}}, else: {:cont, {request, response}}
  end

  defp too_large?(%Req.Response{body: body} = response, max_bytes),
    do: byte_size(body) > max_bytes or declared_size(response) > max_bytes

  defp declared_size(response) do
    with [value | _rest] <- Req.Response.get_header(response, "content-length"),
         {size, ""} <- Integer.parse(value) do
      size
    else
      _other -> 0
    end
  end

  defp max_media_bytes(opts) do
    case Keyword.fetch(opts, :max_media_bytes) do
      :error -> {:ok, @default_max_media_bytes}
      {:ok, max_bytes} when is_integer(max_bytes) and max_bytes > 0 -> {:ok, max_bytes}
      {:ok, _other} -> {:error, :invalid_max_media_bytes}
    end
  end

  defp request(method, url, body, reference, opts) do
    with :ok <- validate_service_url(reference.service_url, opts),
         {:ok, token} <- initial_token(opts) do
      do_request(method, url, body, token, opts, true)
    end
  end

  # No activity request is sent when the first token cannot be obtained.
  defp initial_token(opts) do
    case TokenCache.fetch(opts) do
      {:ok, token} -> {:ok, token}
      {:error, {:not_attempted, _reason}} = error -> error
      {:error, reason} -> {:error, {:not_attempted, reason}}
    end
  end

  defp do_request(method, url, body, token, opts, retry_auth?) do
    req = Keyword.get(opts, :req, Req)

    request_opts =
      [
        method: method,
        url: url,
        headers: [{"authorization", "Bearer #{token}"}],
        retry: false,
        redirect: false
      ]
      |> maybe_put_json(body)

    case {req.request(request_opts), retry_auth? and not TokenCache.explicit?(opts)} do
      {{:ok, %Req.Response{status: 401}}, true} ->
        TokenCache.invalidate(opts)

        with {:ok, next_token} <- TokenCache.fetch(opts) do
          do_request(method, url, body, next_token, opts, false)
        end

      {result, _retry?} ->
        response(method, result)
    end
  end

  defp response(:delete, {:ok, %Req.Response{status: status}}) when status in 200..299,
    do: {:ok, %{"acknowledged" => true}}

  defp response(_method, {:ok, %Req.Response{status: status, body: body}})
       when status in 200..299,
       do: {:ok, normalize_body(body)}

  defp response(_method, {:ok, %Req.Response{status: 429} = response}),
    do: {:error, {:rate_limited, retry_after_ms(response)}}

  defp response(_method, {:ok, %Req.Response{status: status}})
       when status in [412, 502, 503, 504],
       do: {:error, {:http_error, status}}

  defp response(_method, {:ok, %Req.Response{status: status, body: body}}),
    do: {:error, {:http_error, status, body}}

  defp response(_method, {:error, reason}), do: {:error, reason}

  defp activity_url(%ConversationRef{} = reference) do
    reference.service_url <>
      "/v3/conversations/" <> encode_segment(reference.conversation_id) <> "/activities"
  end

  defp activity_url(%ConversationRef{} = reference, activity_id) do
    activity_url(reference) <> "/" <> encode_segment(activity_id)
  end

  defp validate_service_url(service_url, opts) do
    uri = URI.parse(service_url)
    allowed_hosts = Keyword.get(opts, :allowed_service_hosts, @default_service_hosts)

    cond do
      uri.scheme != "https" -> {:error, :invalid_service_url}
      not is_binary(uri.host) -> {:error, :invalid_service_url}
      trusted_host?(uri.host, allowed_hosts) -> :ok
      true -> {:error, :untrusted_service_url}
    end
  end

  defp trusted_host?(host, allowed_hosts) do
    normalized_host = String.downcase(host)

    Enum.any?(allowed_hosts, fn allowed ->
      allowed = allowed |> to_string() |> String.downcase()
      normalized_host == allowed or String.ends_with?(normalized_host, "." <> allowed)
    end)
  end

  defp encode_segment(value) do
    value
    |> to_string()
    |> URI.encode(&URI.char_unreserved?/1)
  end

  defp maybe_put_json(opts, nil), do: opts
  defp maybe_put_json(opts, body), do: Keyword.put(opts, :json, body)

  defp normalize_body(body) when is_map(body), do: body
  defp normalize_body(""), do: %{}
  defp normalize_body(nil), do: %{}
  defp normalize_body(body), do: %{"body" => body}

  defp retry_after_ms(%Req.Response{} = response) do
    response
    |> Req.Response.get_header("retry-after")
    |> List.first()
    |> parse_retry_after()
  end

  defp parse_retry_after(nil), do: 1000

  defp parse_retry_after(value) do
    case Integer.parse(value) do
      {seconds, ""} when seconds >= 0 -> seconds * 1000
      _other -> 1000
    end
  end
end
