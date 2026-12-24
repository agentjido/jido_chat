defmodule Jido.Chat.Slack.WebhookCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Slack.{Adapter, InteractionResponse, Webhook}

  @secret "signing-secret"
  @timestamp "1700000000"

  defmodule Builder do
    @moduledoc false
    def build(prefix, %{mode: mode} = context),
      do: %{"text" => "#{prefix} #{mode} #{inspect(Enum.sort(Map.keys(context)))}"}
  end

  defp client, do: Jido.Chat.Client.new!(Adapter, id: "slack-webhook-coverage", credentials: %{signing_secret: @secret})

  defp signature(body),
    do: "v0=" <> Base.encode16(:crypto.mac(:hmac, :sha256, @secret, "v0:#{@timestamp}:#{body}"), case: :lower)

  describe "verify/4" do
    test "multi-value header lists use the first value" do
      body = ~s({"type":"event_callback"})

      headers = [
        {"x-slack-request-timestamp", [@timestamp, "1"]},
        {"X-Slack-Signature", [signature(body), "v0=other"]}
      ]

      assert :ok = Webhook.verify(client(), body, headers, now: 1_700_000_000)
    end

    test "missing, truncated, and malformed signature headers are invalid" do
      body = "{}"
      now = [now: 1_700_000_000]
      valid = signature(body)

      assert {:error, :invalid_signature} =
               Webhook.verify(client(), body, %{"x-slack-request-timestamp" => @timestamp}, now)

      truncated = %{"x-slack-request-timestamp" => @timestamp, "x-slack-signature" => binary_part(valid, 0, 10)}
      assert {:error, :invalid_signature} = Webhook.verify(client(), body, truncated, now)

      assert {:error, :invalid_signature} =
               Webhook.verify(client(), body, ["x-slack-signature: " <> valid], now)
    end
  end

  describe "decode/2" do
    test "a body without a content type is decoded as JSON" do
      assert {:ok, %{"type" => "url_verification"}} = Webhook.decode(~s({"type":"url_verification"}))
      assert {:error, :invalid_body} = Webhook.decode("[1, 2]")
    end

    test "non-binary and malformed form bodies are invalid" do
      assert {:error, :invalid_body} = Webhook.decode(%{"type" => "event_callback"}, [])
      form = [{"Content-Type", "application/x-www-form-urlencoded"}]
      assert {:error, :invalid_body} = Webhook.decode("payload=%ZZ", form)
    end
  end

  describe "InteractionResponse.socket_ack_payload/3" do
    test "an envelope that does not accept a response payload gets only its ID" do
      envelope = %{"envelope_id" => "E1", "payload" => %{}}
      assert InteractionResponse.socket_ack_payload(envelope, {:reply, "ignored"}) == %{"envelope_id" => "E1"}
    end

    test "a sink result without a reply acknowledges without a payload" do
      envelope = %{"envelope_id" => "E2", "accepts_response_payload" => true}
      assert InteractionResponse.socket_ack_payload(envelope, :ok) == %{"envelope_id" => "E2"}
    end

    test "atom-key envelopes and nested replies are supported" do
      envelope = %{envelope_id: "E3", accepts_response_payload: true}

      assert InteractionResponse.socket_ack_payload(envelope, {:ok, {:reply, "Done"}}) ==
               %{"envelope_id" => "E3", "payload" => %{"text" => "Done"}}
    end

    test "string-key HTTP bodies and plain maps become the payload, other values are dropped" do
      envelope = %{"envelope_id" => "E4", "accepts_response_payload" => true}
      blocks = %{"blocks" => [%{"type" => "divider"}]}

      assert InteractionResponse.socket_ack_payload(envelope, {:reply, %{"status" => 200, "body" => "Saved"}}) ==
               %{"envelope_id" => "E4", "payload" => %{"text" => "Saved"}}

      assert InteractionResponse.socket_ack_payload(envelope, {:reply, blocks}) ==
               %{"envelope_id" => "E4", "payload" => blocks}

      assert InteractionResponse.socket_ack_payload(envelope, {:reply, 42}) == %{"envelope_id" => "E4"}
    end

    test "an MFA builder receives the Socket Mode context and unknown builders are ignored" do
      envelope = %{"envelope_id" => "E5", "accepts_response_payload" => true, "payload" => %{"type" => "x"}}

      assert %{"envelope_id" => "E5", "payload" => %{"text" => text}} =
               InteractionResponse.socket_ack_payload(envelope, :ok, response_builder: {Builder, :build, ["Hi"]})

      assert text == "Hi socket_mode [:envelope, :mode, :payload, :sink_result]"

      assert InteractionResponse.socket_ack_payload(envelope, {:reply, "fallback"}, response_builder: :not_a_builder) ==
               %{"envelope_id" => "E5", "payload" => %{"text" => "fallback"}}
    end

    test "an explicit response payload option takes precedence" do
      envelope = %{"envelope_id" => "E6", "accepts_response_payload" => true}

      assert InteractionResponse.socket_ack_payload(envelope, {:reply, "sink"}, response_payload: "explicit") ==
               %{"envelope_id" => "E6", "payload" => %{"text" => "explicit"}}
    end
  end

  test "webhook_response/1 turns a reply into a 200 response" do
    assert InteractionResponse.webhook_response({:reply, "ok"}) == %{status: 200, body: "ok"}
    assert InteractionResponse.webhook_response(:ok) == nil
  end
end
