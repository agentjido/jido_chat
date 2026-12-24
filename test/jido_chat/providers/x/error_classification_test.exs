defmodule Jido.Chat.X.ErrorClassificationTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.X.Adapter

  defmodule FailingTransport do
    @behaviour Jido.Chat.X.Transport

    @impl true
    def send_dm(_participant_id, _text, opts), do: {:error, opts[:fail]}
    @impl true
    def send_conversation_message(_conversation_id, _text, opts), do: {:error, opts[:fail]}
    @impl true
    def delete_dm_event(_id, opts), do: {:error, opts[:fail]}
    @impl true
    def fetch_dm_event(_id, opts), do: {:error, opts[:fail]}
    @impl true
    def fetch_conversation_messages(_id, opts), do: {:error, opts[:fail]}
    @impl true
    def fetch_participant_messages(_id, opts), do: {:error, opts[:fail]}
  end

  setup do
    %{client: Client.new!(Adapter, id: "x-errors", transport: FailingTransport)}
  end

  test "XDK errors map to rejected, rate-limited, unknown, or not attempted outcomes", %{client: client} do
    cases = [
      {Xdk.Errors.ApiError.exception(status: 401, body: %{}), :unauthorized, "rejected"},
      {Xdk.Errors.ApiError.exception(status: 403, body: %{}), :forbidden, "rejected"},
      {Xdk.Errors.ApiError.exception(status: 404, body: %{}), :not_found, "rejected"},
      {Xdk.Errors.ApiError.exception(status: 400, body: %{}), :provider_failure, "rejected"},
      {Xdk.Errors.ApiError.exception(status: 503, body: %{}), :provider_failure, "unknown"},
      {Xdk.Errors.TransportError.exception(reason: %Mint.TransportError{reason: :timeout}), :timeout, "unknown"},
      {Xdk.Errors.TransportError.exception(reason: :timeout), :timeout, "unknown"},
      {Xdk.Errors.TransportError.exception(reason: %Mint.TransportError{reason: :econnrefused}), :provider_failure,
       "not_attempted"},
      {Xdk.Errors.TransportError.exception(reason: :closed), :provider_failure, "unknown"},
      {Xdk.Errors.DecodeError.exception(error: :bad, raw_body: "x"), :invalid_provider_result, "unknown"}
    ]

    for {error, code, outcome} <- cases do
      assert {:error, %Jido.Chat.Error{code: ^code, signal: failed}} =
               Jido.Chat.send_text(client, "u1", "hello", options: [fail: error])

      assert {error, failed.data["outcome"]} == {error, outcome}
    end
  end

  test "a rate limit keeps the retry hint on every operation", %{client: client} do
    limited = Xdk.Errors.RateLimitError.exception(status: 429, retry_after_ms: 9_000)

    for call <- [
          fn opts -> Jido.Chat.send_text(client, "conversation:c1", "hello", opts) end,
          fn opts -> Jido.Chat.delete_message(client, "u1", "m1", opts) end,
          fn opts ->
            request =
              Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.FetchMessages, %{
                "client_id" => client.id,
                "request_id" => "page",
                "room_id" => "u1"
              })

            Jido.Chat.execute(client, request, opts)
          end
        ] do
      assert {:error, %Jido.Chat.Error{code: :rate_limited, signal: failed}} = call.(options: [fail: limited])
      assert failed.data["outcome"] == "rejected"
      assert failed.data["retry_after_ms"] == 9_000
    end

    no_hint = Xdk.Errors.RateLimitError.exception(status: 429, retry_after_ms: nil)

    assert {:error, %Jido.Chat.Error{code: :rate_limited, signal: failed}} =
             Jido.Chat.send_text(client, "u1", "hello", options: [fail: no_hint])

    refute Map.has_key?(failed.data, "retry_after_ms")
  end

  test "the XDK transport without a configured :xdk_client is not attempted" do
    client = Client.new!(Adapter, id: "x-no-client")

    assert {:error, %Jido.Chat.Error{code: :provider_failure, signal: failed}} =
             Jido.Chat.send_text(client, "u1", "hello")

    assert failed.data["outcome"] == "not_attempted"
  end
end
