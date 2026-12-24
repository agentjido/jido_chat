defmodule Jido.Chat.WhatsApp.OperationsTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Jido.Chat
  alias Jido.Chat.Client
  alias Jido.Chat.WhatsApp.Adapter
  alias Jido.Chat.WhatsApp.Transport.AmarulaClient

  @room "15551234567@s.whatsapp.net"

  # Answers Amarula's send calls with a fixed reply, standing in for a connection.
  defmodule Connection do
    @moduledoc false
    use GenServer

    def start_link(reply), do: GenServer.start_link(__MODULE__, reply)
    @impl true
    def init(reply), do: {:ok, reply}
    @impl true
    def handle_call(_request, _from, reply), do: {:reply, reply, reply}
  end

  defp client, do: Client.new!(Adapter, id: "whatsapp-ops-#{System.unique_integer([:positive])}")

  defp send_text(conn) do
    capture_log(fn -> send(self(), {:result, Chat.send_text(client(), @room, "hi", options: [conn: conn])}) end)
    assert_received {:result, result}
    result
  end

  defp failure({:error, %Jido.Chat.Error{code: code, signal: signal}}), do: {code, signal.data["outcome"]}

  # jido_chat_whatsapp#47: Amarula errors reached callers as provider_failure
  # with an unknown outcome, hiding safe retries and provider rejections.
  test "the default transport classifies Amarula errors for callers" do
    cases = [
      {{:error, :not_found}, {:not_found, "rejected"}},
      {{:error, :timeout}, {:timeout, "unknown"}},
      {{:error, :not_connected}, {:provider_failure, "not_attempted"}},
      {{:error, :newsletter_send_unsupported}, {:unsupported, "not_attempted"}},
      {{:error, {:http, 429}}, {:rate_limited, "rejected"}},
      {{:error, {:unexpected, "private"}}, {:provider_failure, "unknown"}}
    ]

    for {reply, expected} <- cases do
      conn = start_supervised!({Connection, reply}, id: make_ref())
      assert failure(send_text(conn)) == expected
    end

    assert {:ok, sent} = send_text(start_supervised!({Connection, {:ok, "wamid.1"}}, id: :ok))
    assert sent.data["result"]["id"] == "wamid.1"
  end

  test "a send to a stopped connection was not attempted" do
    conn = start_supervised!({Connection, {:ok, "unused"}})
    :ok = stop_supervised(Connection)
    assert failure(send_text(conn)) == {:provider_failure, "not_attempted"}
  end

  test "classify/1 maps provider errors to the shared classification" do
    assert AmarulaClient.classify(:not_connected) == {:not_attempted, :not_connected}
    assert AmarulaClient.classify(:bot_send_unsupported) == {:not_attempted, :unsupported}
    assert AmarulaClient.classify(:invalid_media) == {:not_attempted, :invalid_request}
    assert AmarulaClient.classify(:ack_timeout) == {:unknown, :timeout, %{}}
    assert AmarulaClient.classify(:not_found) == {:rejected, :not_found}
    assert AmarulaClient.classify({:http, 401}) == {:rejected, :unauthorized}
    assert AmarulaClient.classify({:http, 403}) == {:rejected, :forbidden}
    assert AmarulaClient.classify({:http, 410}) == {:rejected, :not_found}
    assert AmarulaClient.classify({:http, 500}) == {:unknown, :provider_failure, %{}}
    assert AmarulaClient.classify(:bad_mac) == {:rejected, :bad_mac}
    assert AmarulaClient.classify(%RuntimeError{}) == {:unknown, :provider_failure, %{}}
  end
end
