defmodule Jido.Chat.Discord.ExtensionsTest do
  use ExUnit.Case, async: true
  import Jido.Chat.Discord.Fixtures
  @moduletag capture_log: true

  test "rich messages preserve embeds, native controls and reply routing" do
    test = self()

    c =
      client(fn _, :post, path, payload ->
        send(test, {path, payload})
        {:ok, message()}
      end)

    s =
      request(Jido.Chat.Discord.Signal.SendRichMessage, %{
        "room_id" => "202",
        "text" => "hi",
        "embeds" => [%{"title" => "hello"}],
        "components" => [],
        "tts" => true
      })

    assert {:ok, _} = Jido.Chat.execute(c, s)
    assert_receive {"/channels/202/messages", %{"embeds" => [%{"title" => "hello"}], "tts" => true}}

    s =
      request(Jido.Chat.Discord.Signal.StartMessageThread, %{
        "room_id" => "202",
        "message_id" => "101",
        "name" => "thread"
      })

    c =
      client(fn _, :post, path, payload ->
        send(test, {path, payload})
        {:ok, %{"id" => "thread", "name" => "thread", "parent_id" => "202"}}
      end)

    assert {:ok, result} = Jido.Chat.execute(c, s)
    assert result.data["result"]["parent_message_id"] == "101"
    assert_receive {"/channels/202/messages/101/threads", %{"name" => "thread"}}

    for action <- Jido.Chat.Discord.actions() do
      assert %{"input_schema" => _, "output_schema" => _} = action.authoring_contract()
      assert is_map(action.result_schema())
    end
  end

  test "shared keyboard buttons become Discord components" do
    c =
      client(fn _, _, _, payload ->
        assert payload["components"] == [
                 %{
                   "type" => 1,
                   "components" => [
                     %{"type" => 2, "style" => 1, "label" => "Action", "custom_id" => "action"},
                     %{"type" => 2, "style" => 5, "label" => "Link", "url" => "https://example.com"}
                   ]
                 }
               ]

        {:ok, message()}
      end)

    assert {:ok, _} =
             Jido.Chat.send_text(c, "202", "hello",
               keyboard: %{
                 "rows" => [
                   [%{"text" => "Action", "value" => "action"}, %{"text" => "Link", "url" => "https://example.com"}]
                 ]
               }
             )
  end

  test "webhook verifies the exact body with a private public-key setting" do
    {public, private} = :crypto.generate_key(:eddsa, :ed25519)
    c = %{client() | credentials: %{public_key: Base.encode16(public)}}
    body = ~s({"type":1})
    timestamp = "100"
    signature = :crypto.sign(:eddsa, :none, timestamp <> body, [private, :ed25519]) |> Base.encode16()
    headers = [{"X-Signature-Timestamp", timestamp}, {"X-Signature-Ed25519", signature}]
    assert :ok = Jido.Chat.Discord.Webhook.verify(c, body, headers)
    assert {:error, :invalid_signature} = Jido.Chat.Discord.Webhook.verify(c, body <> " ", headers)
    assert {:error, :invalid_signature} = Jido.Chat.Discord.Webhook.verify(c, body, [])

    assert {:error, :invalid_signature} =
             Jido.Chat.Discord.Webhook.verify(%{c | credentials: %{public_key: "invalid"}}, body, headers)

    assert {:error, :missing_public_key} = Jido.Chat.Discord.Webhook.verify(client(), body, headers)
    assert {:error, :invalid_signature} = Jido.Chat.Discord.Webhook.verify(c, body, [{nil, nil}, :bad])
  end

  def keep(private, target) do
    send(target, {:kept, private})
    :ok
  end

  def refuse(_private), do: {:error, :full}

  test "webhook handling answers PING, normalizes interactions, and builds HTTP responses" do
    alias Jido.Chat.Discord.Webhook
    {public, private} = :crypto.generate_key(:eddsa, :ed25519)
    c = %{client() | credentials: %{token: "test-secret", public_key: Base.encode16(public)}}

    signed = fn body ->
      signature = :crypto.sign(:eddsa, :none, "100" <> body, [private, :ed25519]) |> Base.encode16()
      [{"x-signature-timestamp", "100"}, {"x-signature-ed25519", signature}]
    end

    ping = ~s({"type":1})
    assert {:ok, :ping} = result = Webhook.handle(c, ping, signed.(ping))
    assert Webhook.response(result) == %{status: 200, body: %{"type" => 1}}

    body =
      Jason.encode!(%{
        "type" => 3,
        "id" => "909",
        "application_id" => "bot",
        "channel_id" => "202",
        "token" => "interaction-token",
        "member" => %{"user" => %{"id" => "404"}},
        "data" => %{"custom_id" => "proof"}
      })

    assert {:ok, delivery} =
             result = Webhook.handle(c, body, signed.(body), interaction_sink: {__MODULE__, :keep, [self()]})

    assert [%{type: "jido.chat.action.received", data: %{"interaction_id" => "909"}} = fact] = delivery.signals
    refute Jason.encode!(Jido.Signal.Codec.to_map(fact)) =~ "interaction-token"
    assert Webhook.response(result) == %{status: 202, body: nil}

    assert_receive {:kept,
                    %Jido.Chat.Discord.Interaction{interaction_id: "909", room_id: "202", user_id: "404"} = control}

    assert control.token == "interaction-token"

    assert {:error, :interaction_rejected} =
             Webhook.handle(c, body, signed.(body), interaction_sink: {__MODULE__, :refuse, []})

    assert {:ok, %Jido.Chat.Delivery{}} = Webhook.handle(c, body, signed.(body))
    refute_received {:kept, _}

    assert {:error, :invalid_signature} = result = Webhook.handle(c, body, signed.(ping))
    assert Webhook.response(result) == %{status: 401, body: %{"error" => "invalid_signature"}}
    assert Webhook.response({:error, :missing_public_key}).status == 401

    assert {:error, :invalid_body} = result = Webhook.handle(c, "[]", signed.("[]"))
    assert Webhook.response(result) == %{status: 400, body: %{"error" => "invalid_request"}}
  end
end
