defmodule Jido.Chat.GitHub.Transport.ReqClient do
  @moduledoc """
  Req-backed GitHub REST transport.

  Options read from the merged Client config: `:base_url` (default
  `https://api.github.com`), `:receive_timeout` in milliseconds, and
  `:req_adapter`, a Req adapter module used in tests. Without `:req_adapter`
  Req uses its default adapter.

  HTTP 401, 403, 404 and 429 map to `:unauthorized`, `:forbidden`, `:not_found`
  and `:rate_limited`. A 403 with `x-ratelimit-remaining: 0` or `retry-after` is
  a rate limit; its hints carry `retry_after_ms` when GitHub sends a delay.
  Other 4xx responses are rejected. 5xx responses and transport errors have an
  unknown outcome.
  """
  @behaviour Jido.Chat.GitHub.Transport
  @compile {:no_warn_undefined, Req}

  alias Jido.Chat.Providers.Dependencies

  @api_version "2026-03-10"
  @default_base_url "https://api.github.com"

  @impl true
  def request(token, method, path, request, opts) do
    with :ok <- Dependencies.req() do
      [
        method: method,
        url: Keyword.get(opts, :base_url, @default_base_url) <> encode_path(path),
        headers: [
          {"authorization", "Bearer " <> token},
          {"accept", "application/vnd.github+json"},
          {"x-github-api-version", @api_version}
        ],
        retry: false,
        redirect: false
      ]
      |> Keyword.merge(adapter(opts))
      |> Keyword.merge(Keyword.take(opts, [:receive_timeout]))
      |> Keyword.merge(Keyword.take(request, [:json, :params]))
      |> Req.request()
      |> response()
    end
  end

  # Without a configured adapter, leave the option out so Req uses its default.
  defp adapter(opts) do
    case Keyword.get(opts, :req_adapter) do
      adapter when is_atom(adapter) and not is_nil(adapter) -> [adapter: adapter]
      _ -> []
    end
  end

  # Encode each value as one path segment so "/" or ".." cannot change the endpoint.
  defp encode_path(path), do: Enum.map_join(path, &("/" <> segment(&1)))
  @unreached [:econnrefused, :nxdomain, :ehostunreach, :enetunreach]

  defp segment(value), do: URI.encode(to_string(value), &URI.char_unreserved?/1)

  defp response({:ok, %Req.Response{status: status, body: body}}) when status in 200..299, do: {:ok, body}
  defp response({:ok, %Req.Response{} = response}), do: {:error, status_error(response)}
  defp response({:error, %Req.TransportError{reason: :timeout}}), do: {:error, {:unknown, :timeout, %{}}}

  # The request never reached GitHub.
  defp response({:error, %Req.TransportError{reason: reason}}) when reason in @unreached,
    do: {:error, {:not_attempted, reason}}

  defp response({:error, _reason}), do: {:error, {:unknown, :provider_failure, %{}}}

  defp status_error(%Req.Response{status: status} = response) do
    cond do
      status == 429 or (status == 403 and rate_limited?(response)) -> {:rejected, :rate_limited, hints(response)}
      status == 401 -> {:rejected, :unauthorized, %{}}
      status == 403 -> {:rejected, :forbidden, %{}}
      status == 404 -> {:rejected, :not_found, %{}}
      status in 400..499 -> {:rejected, :provider_failure, %{}}
      true -> {:unknown, :provider_failure, %{}}
    end
  end

  defp rate_limited?(response),
    do: header(response, "x-ratelimit-remaining") == "0" or header(response, "retry-after") != nil

  defp hints(response) do
    with nil <- seconds(header(response, "retry-after")),
         reset when is_integer(reset) <- seconds(header(response, "x-ratelimit-reset")) do
      %{retry_after_ms: max(reset - System.system_time(:second), 0) * 1000}
    else
      seconds when is_integer(seconds) -> %{retry_after_ms: seconds * 1000}
      nil -> %{}
    end
  end

  defp seconds(value) when is_binary(value) do
    case Integer.parse(value) do
      {seconds, ""} when seconds >= 0 -> seconds
      _ -> nil
    end
  end

  defp seconds(_), do: nil

  defp header(response, name), do: response |> Req.Response.get_header(name) |> List.first()
end
