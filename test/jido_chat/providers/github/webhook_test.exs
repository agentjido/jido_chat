defmodule Jido.Chat.GitHub.WebhookTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.GitHub.{Adapter, Webhook}

  @body ~s({"action":"created"})
  # The example from GitHub's "Validating webhook deliveries" documentation.
  @doc_secret "It's a Secret to Everybody"
  @doc_body "Hello, World!"
  @doc_signature "sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17"

  test "accepts GitHub's documented signature example" do
    assert :ok = Webhook.verify(client(@doc_secret), @doc_body, %{"X-Hub-Signature-256" => @doc_signature})
    assert :ok = Webhook.verify(client(@doc_secret), @doc_body, [{"x-hub-signature-256", [@doc_signature]}])
  end

  test "rejects a wrong, missing or malformed signature" do
    client = client("secret")
    valid = "sha256=" <> Base.encode16(:crypto.mac(:hmac, :sha256, "secret", @body), case: :lower)

    assert :ok = Webhook.verify(client, @body, [{"x-hub-signature-256", valid}])
    assert {:error, :invalid_signature} = Webhook.verify(client, @body <> " ", [{"x-hub-signature-256", valid}])
    assert {:error, :invalid_signature} = Webhook.verify(client, @body, [])
    assert {:error, :invalid_signature} = Webhook.verify(client, @body, [{"x-hub-signature-256", "sha256=00"}])
    assert {:error, :invalid_signature} = Webhook.verify(client, @body, [{"x-hub-signature", valid}])
    assert {:error, :invalid_signature} = Webhook.verify(client, @body, :invalid)
  end

  test "requires a webhook secret in the client credentials" do
    assert {:error, :missing_webhook_secret} = Webhook.verify(client(""), @body, [])
    assert {:error, :missing_webhook_secret} = Webhook.verify(Client.new!(Adapter, id: "github"), @body, [])
    assert {:error, :missing_webhook_secret} = Webhook.verify(client("secret"), nil, [])
  end

  defp client(secret), do: Client.new!(Adapter, id: "github", credentials: %{token: "t", webhook_secret: secret})
end
