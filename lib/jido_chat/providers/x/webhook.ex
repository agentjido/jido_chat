defmodule Jido.Chat.X.Webhook do
  @moduledoc """
  Pure Account Activity webhook checks. The host owns HTTP routing and
  responses and passes verified bodies to `Jido.Chat.normalize/3`.

  Both functions read the app's consumer secret from
  `Client.credentials.consumer_secret` and perform no I/O.
  """

  alias Jido.Chat.Client

  @doc """
  Checks the `x-twitter-webhooks-signature` header of a POST against the
  HMAC-SHA256 of the raw request body. The header name is matched in any case
  in a map or a list of `{name, value}` pairs.

  Returns `{:error, :missing_consumer_secret}` when the Client has no secret
  and `{:error, :invalid_signature}` when the header is absent or wrong.
  """
  @spec verify(Client.t(), map() | list(), binary()) ::
          :ok | {:error, :missing_consumer_secret | :invalid_signature}
  def verify(%Client{} = client, headers, raw_body) when is_binary(raw_body) do
    with {:ok, secret} <- secret(client) do
      expected = "sha256=" <> hmac(secret, raw_body)
      actual = header(headers, "x-twitter-webhooks-signature")

      if is_binary(actual) and byte_size(actual) == byte_size(expected) and :crypto.hash_equals(actual, expected),
        do: :ok,
        else: {:error, :invalid_signature}
    end
  end

  @doc """
  Builds the body for X's GET challenge-response check (CRC):
  `%{"response_token" => "sha256=..."}` for the `crc_token` query value.

  Returns `{:error, :missing_consumer_secret}` or `{:error, :missing_crc_token}`.
  """
  @spec crc_response(Client.t(), String.t() | nil) ::
          {:ok, %{String.t() => String.t()}} | {:error, :missing_consumer_secret | :missing_crc_token}
  def crc_response(%Client{} = client, crc_token) do
    with {:ok, secret} <- secret(client) do
      if is_binary(crc_token) and crc_token != "",
        do: {:ok, %{"response_token" => "sha256=" <> hmac(secret, crc_token)}},
        else: {:error, :missing_crc_token}
    end
  end

  defp secret(%Client{credentials: credentials}) do
    case credentials[:consumer_secret] do
      secret when is_binary(secret) and secret != "" -> {:ok, secret}
      _ -> {:error, :missing_consumer_secret}
    end
  end

  defp header(headers, name) when is_map(headers) or is_list(headers) do
    Enum.find_value(headers, fn
      {key, value} -> if String.downcase(to_string(key)) == name, do: value
      _ -> nil
    end)
  end

  defp header(_headers, _name), do: nil

  defp hmac(secret, data), do: :crypto.mac(:hmac, :sha256, secret, data) |> Base.encode64()
end
