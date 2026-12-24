defmodule Jido.Chat.Discord.Webhook do
  @moduledoc """
  Pure helpers for Discord HTTP interactions. The host owns the HTTP server.

  `handle/4` verifies and decodes one request, answers PING, and normalizes an
  interaction. `response/1` turns its result into the HTTP status and body
  Discord expects.
  """

  @doc """
  Check the exact request body with the hex-encoded Ed25519 application public
  key stored as `public_key` in the Client credentials.

  Returns `{:error, :missing_public_key}` when the Client has no public key and
  `{:error, :invalid_signature}` for a missing, malformed, or wrong signature.
  """
  @spec verify(Jido.Chat.Client.t(), binary(), map() | list()) ::
          :ok | {:error, :invalid_signature | :missing_public_key}
  def verify(%Jido.Chat.Client{credentials: %{public_key: key}}, body, headers)
      when is_binary(key) and is_binary(body) do
    headers = Map.new(headers, fn {key, value} -> {key |> to_string() |> String.downcase(), value} end)

    with timestamp when is_binary(timestamp) <- headers["x-signature-timestamp"],
         signature when is_binary(signature) <- headers["x-signature-ed25519"],
         {:ok, public} when byte_size(public) == 32 <- Base.decode16(key, case: :mixed),
         {:ok, signature} when byte_size(signature) == 64 <- Base.decode16(signature, case: :mixed),
         true <- :crypto.verify(:eddsa, :none, timestamp <> body, signature, [public, :ed25519]) do
      :ok
    else
      _ -> {:error, :invalid_signature}
    end
  rescue
    _ -> {:error, :invalid_signature}
  end

  def verify(_, _, _), do: {:error, :missing_public_key}

  @doc """
  Verify, decode, and normalize one Discord interaction request.

  Returns `{:ok, :ping}` for Discord's PING and `{:ok, delivery}` for any other
  interaction. With `interaction_sink: {Module, :function, extra_args}` in
  `opts`, the sink receives the private `Jido.Chat.Discord.Interaction` before
  normalization, as with the Gateway Source; set `config: [bot_id:
  application_id]` on the Client. A sink failure returns
  `{:error, :interaction_rejected}`.
  """
  @spec handle(Jido.Chat.Client.t(), binary(), map() | list(), keyword()) ::
          {:ok, :ping}
          | {:ok, Jido.Chat.Delivery.t()}
          | {:error, :invalid_signature | :missing_public_key | :invalid_body | :interaction_rejected | term()}
  def handle(client, body, headers, opts \\ []) do
    with :ok <- verify(client, body, headers),
         {:ok, payload} <- decode(body) do
      if payload["type"] == 1 do
        {:ok, :ping}
      else
        with :ok <- Jido.Chat.Discord.Interaction.capture(client, payload, opts[:interaction_sink]),
             do: Jido.Chat.normalize(client, {"INTERACTION_CREATE", payload})
      end
    end
  end

  @doc """
  Build the HTTP response for a `handle/4` result.

  PING gets `200` with a PONG body. An accepted interaction gets `202` with no
  body: answer it within three seconds with `Jido.Chat.Discord.RespondInteraction`
  or another interaction Action. A bad signature or missing public key gets
  `401`; any other error gets `400`.
  """
  @spec response(term()) :: %{status: 200 | 202 | 400 | 401, body: map() | nil}
  def response({:ok, :ping}), do: %{status: 200, body: %{"type" => 1}}
  def response({:ok, _}), do: %{status: 202, body: nil}

  def response({:error, reason}) when reason in [:invalid_signature, :missing_public_key],
    do: %{status: 401, body: %{"error" => "invalid_signature"}}

  def response(_), do: %{status: 400, body: %{"error" => "invalid_request"}}

  defp decode(body) do
    case Jason.decode(body) do
      {:ok, %{} = payload} -> {:ok, payload}
      _ -> {:error, :invalid_body}
    end
  end
end
