defmodule Jido.Chat.Teams.Transport.ReqClientTest do
  use ExUnit.Case, async: false

  alias Jido.Chat.Teams.Auth.TokenCache
  alias Jido.Chat.Teams.ConversationRef
  alias Jido.Chat.Teams.Transport.ReqClient

  defmodule FakeReq do
    def request(opts) do
      send(Process.get(:test_pid), {:request, opts})

      case Process.get(:responses, []) do
        [response | rest] ->
          Process.put(:responses, rest)
          response

        [] ->
          raise "FakeReq has no response"
      end
    end
  end

  setup do
    start_supervised!(TokenCache)
    Process.put(:test_pid, self())
    Process.delete(:responses)
    :ok
  end

  test "gets a token and sends an activity to the stored service URL" do
    responses([
      ok(200, %{"access_token" => "token-1", "expires_in" => 3600}),
      ok(200, %{"id" => "activity-1"})
    ])

    assert {:ok, %{"id" => "activity-1"}} =
             ReqClient.send_activity(reference(), %{"type" => "message", "text" => "hello"},
               req: FakeReq,
               app_id: "app-1",
               app_password: "secret"
             )

    assert_received {:request, token_request}
    assert token_request[:url] =~ "login.microsoftonline.com"
    assert token_request[:form][:client_id] == "app-1"
    assert token_request[:form][:client_secret] == "secret"

    assert_received {:request, activity_request}

    assert activity_request[:url] ==
             "https://smba.trafficmanager.net/amer/v3/conversations/19%3Athread%40thread.tacv2/activities"

    assert {"authorization", "Bearer token-1"} in activity_request[:headers]
    assert activity_request[:json] == %{"type" => "message", "text" => "hello"}
  end

  test "uses an explicit access token without an OAuth request" do
    responses([ok(200, %{"id" => "reply-1"})])

    assert {:ok, %{"id" => "reply-1"}} =
             ReqClient.reply_to_activity(
               reference(),
               "activity/parent",
               %{"type" => "message"},
               req: FakeReq,
               access_token: "direct-token"
             )

    assert_received {:request, request}
    assert request[:url] =~ "/activities/activity%2Fparent"
    assert {"authorization", "Bearer direct-token"} in request[:headers]
    refute_received {:request, _other}
  end

  test "returns the Microsoft retry interval for a rate limit" do
    responses([
      {:ok,
       %Req.Response{
         status: 429,
         headers: %{"retry-after" => ["2"]},
         body: %{"error" => "slow down"}
       }}
    ])

    assert {:error, {:rate_limited, 2_000}} =
             ReqClient.send_activity(reference(), %{"type" => "typing"},
               req: FakeReq,
               access_token: "direct-token"
             )
  end

  test "rejects a service URL that is not trusted" do
    reference =
      ConversationRef.new(%{
        conversation_id: "conversation-1",
        service_url: "https://example.test/connector"
      })

    assert {:error, :untrusted_service_url} =
             ReqClient.send_activity(reference, %{"type" => "message"},
               req: FakeReq,
               access_token: "direct-token"
             )

    refute_received {:request, _opts}
  end

  test "updates and deletes activities by ID" do
    responses([ok(200, ""), ok(204, nil)])
    opts = [req: FakeReq, access_token: "direct-token"]

    assert {:ok, %{}} = ReqClient.update_activity(reference(), "a1", %{"text" => "x"}, opts)
    assert_received {:request, update}
    assert update[:method] == :put
    assert update[:url] =~ "/activities/a1"

    assert {:ok, %{"acknowledged" => true}} = ReqClient.delete_activity(reference(), "a1", opts)
    assert_received {:request, delete}
    assert delete[:method] == :delete
    refute Keyword.has_key?(delete, :json)
  end

  test "wraps a non-map success body" do
    responses([ok(201, "created"), ok(200, nil)])
    opts = [req: FakeReq, access_token: "direct-token"]

    assert {:ok, %{"body" => "created"}} = ReqClient.send_activity(reference(), %{}, opts)
    assert {:ok, %{}} = ReqClient.send_activity(reference(), %{}, opts)
  end

  test "refreshes a cached token once after a 401" do
    responses([
      ok(200, %{"access_token" => "stale"}),
      ok(401, "expired"),
      ok(200, %{"access_token" => "fresh"}),
      ok(401, "still expired")
    ])

    assert {:error, {:http_error, 401, "still expired"}} =
             ReqClient.send_activity(reference(), %{},
               req: FakeReq,
               app_id: "app-1",
               app_password: "secret"
             )

    tokens =
      for {:request, request} <- drain(), {"authorization", value} <- request[:headers] || [] do
        value
      end

    assert tokens == ["Bearer stale", "Bearer fresh"]
  end

  test "treats an empty access token as absent and refreshes after a 401" do
    responses([
      ok(200, %{"access_token" => "stale"}),
      ok(401, "expired"),
      ok(200, %{"access_token" => "fresh"}),
      ok(200, %{"id" => "sent"})
    ])

    assert {:ok, %{"id" => "sent"}} =
             ReqClient.send_activity(reference(), %{},
               req: FakeReq,
               access_token: "",
               app_id: "app-1",
               app_password: "secret"
             )
  end

  test "does not refresh an explicit token after a 401" do
    responses([ok(401, %{"error" => "denied"})])

    assert {:error, {:http_error, 401, %{"error" => "denied"}}} =
             ReqClient.send_activity(reference(), %{}, req: FakeReq, access_token: "direct-token")

    assert [_one_request] = drain()
  end

  test "maps transient, client and transport failures" do
    responses([
      ok(503, "busy"),
      ok(412, "precondition"),
      ok(404, %{"error" => "missing"}),
      {:error, :econnrefused},
      {:ok, %Req.Response{status: 429, headers: %{"retry-after" => ["soon"]}}},
      {:ok, %Req.Response{status: 429, headers: %{}}}
    ])

    opts = [req: FakeReq, access_token: "direct-token"]

    assert {:error, {:http_error, 503}} = ReqClient.send_activity(reference(), %{}, opts)
    assert {:error, {:http_error, 412}} = ReqClient.send_activity(reference(), %{}, opts)

    assert {:error, {:http_error, 404, %{"error" => "missing"}}} =
             ReqClient.send_activity(reference(), %{}, opts)

    assert {:error, :econnrefused} = ReqClient.send_activity(reference(), %{}, opts)
    assert {:error, {:rate_limited, 1000}} = ReqClient.send_activity(reference(), %{}, opts)
    assert {:error, {:rate_limited, 1000}} = ReqClient.send_activity(reference(), %{}, opts)
  end

  test "requires HTTPS and accepts configured hosts and their subdomains" do
    opts = [req: FakeReq, access_token: "direct-token", allowed_service_hosts: ["Example.TEST"]]

    for url <- ["http://smba.trafficmanager.net/amer", "https:no-host"] do
      reference = ConversationRef.new(%{conversation_id: "c1", service_url: url})
      assert {:error, :invalid_service_url} = ReqClient.send_activity(reference, %{}, opts)
    end

    responses([ok(200, %{"id" => "ok"})])

    reference =
      ConversationRef.new(%{conversation_id: "c1", service_url: "https://eu.example.test"})

    assert {:ok, %{"id" => "ok"}} = ReqClient.send_activity(reference, %{}, opts)

    reference =
      ConversationRef.new(%{conversation_id: "c1", service_url: "https://badexample.test"})

    assert {:error, :untrusted_service_url} = ReqClient.send_activity(reference, %{}, opts)
  end

  test "reports a token failure as not attempted without sending the activity" do
    responses([ok(401, %{"error" => "invalid_client"})])

    assert {:error, {:not_attempted, {:oauth_error, 401, _body}}} =
             ReqClient.send_activity(reference(), %{}, req: FakeReq, app_id: "a", app_password: "p")

    assert [{:request, token_request}] = drain()
    assert token_request[:form][:grant_type] == "client_credentials"

    assert {:error, {:not_attempted, {:missing_credential, :app_id}}} =
             ReqClient.send_activity(reference(), %{}, req: FakeReq)
  end

  defp drain(acc \\ []) do
    receive do
      message -> drain([message | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp reference do
    ConversationRef.new(%{
      conversation_id: "19:thread@thread.tacv2",
      service_url: "https://smba.trafficmanager.net/amer"
    })
  end

  defp responses(values), do: Process.put(:responses, values)
  defp ok(status, body), do: {:ok, %Req.Response{status: status, headers: %{}, body: body}}
end
