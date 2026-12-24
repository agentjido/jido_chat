defmodule Jido.Chat.X.WebhookTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.X.{Adapter, Webhook}

  @secret "consumer-secret"

  defp client(credentials \\ %{consumer_secret: @secret}),
    do: Client.new!(Adapter, id: "x-webhook", credentials: credentials)

  defp sign(data), do: "sha256=" <> Base.encode64(:crypto.mac(:hmac, :sha256, @secret, data))

  test "verify accepts the HMAC-SHA256 signature of the raw body in any header case" do
    body = ~s({"direct_message_events":[]})

    assert :ok = Webhook.verify(client(), %{"x-twitter-webhooks-signature" => sign(body)}, body)
    assert :ok = Webhook.verify(client(), [{"X-Twitter-Webhooks-Signature", sign(body)}], body)

    for headers <- [
          %{},
          nil,
          [:not_a_pair],
          [{"x-twitter-webhooks-signature", sign(body <> " ")}],
          %{"x-twitter-webhooks-signature" => "x"}
        ] do
      assert {:error, :invalid_signature} = Webhook.verify(client(), headers, body)
    end

    for credentials <- [%{}, %{consumer_secret: ""}] do
      assert {:error, :missing_consumer_secret} =
               Webhook.verify(client(credentials), %{"x-twitter-webhooks-signature" => sign(body)}, body)
    end
  end

  test "crc_response answers the challenge with the signed token" do
    assert {:ok, %{"response_token" => token}} = Webhook.crc_response(client(), "challenge")
    assert token == sign("challenge")

    assert {:error, :missing_crc_token} = Webhook.crc_response(client(), "")
    assert {:error, :missing_crc_token} = Webhook.crc_response(client(), nil)
    assert {:error, :missing_consumer_secret} = Webhook.crc_response(client(%{}), "challenge")
  end
end
