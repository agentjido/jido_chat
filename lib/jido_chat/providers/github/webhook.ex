defmodule Jido.Chat.GitHub.Webhook do
  @moduledoc """
  Pure GitHub webhook signature check. The host owns HTTP, decoding and acknowledgements.

  Store the webhook secret in the Client credentials as `webhook_secret`. Verify
  the exact request body before decoding it and passing it to `Jido.Chat.normalize/3`.
  """

  @doc "Checks `x-hub-signature-256` against the HMAC-SHA256 of the exact request body."
  @spec verify(Jido.Chat.Client.t(), binary(), map() | list()) :: :ok | {:error, atom()}
  def verify(%Jido.Chat.Client{credentials: %{webhook_secret: secret}}, body, headers)
      when is_binary(secret) and secret != "" and is_binary(body) do
    expected = "sha256=" <> Base.encode16(:crypto.mac(:hmac, :sha256, secret, body), case: :lower)

    case header(headers, "x-hub-signature-256") do
      signature when is_binary(signature) and byte_size(signature) == byte_size(expected) ->
        if :crypto.hash_equals(signature, expected), do: :ok, else: {:error, :invalid_signature}

      _ ->
        {:error, :invalid_signature}
    end
  rescue
    _ -> {:error, :invalid_signature}
  end

  def verify(_, _, _), do: {:error, :missing_webhook_secret}

  defp header(headers, name) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(to_string(key)) == name do
        case value do
          [first | _] -> first
          other -> other
        end
      end
    end)
  end
end
