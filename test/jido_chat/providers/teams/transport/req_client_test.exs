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
          if is_function(response, 1), do: response.(opts), else: response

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

  describe "download_media/2" do
    @image_url "https://smba.trafficmanager.net/amer/v3/attachments/0-abc/views/original"
    @download_url "https://contoso-my.sharepoint.com/personal/ada/_layouts/15/download.aspx?tempauth=x"
    @bytes <<137, 80, 78, 71, 13, 10, 26, 10>>

    test "does not refresh an explicit token after a 401" do
      responses([ok(401, "")])

      assert {:error, {:http_error, 401}} =
               ReqClient.download_media(@image_url, req: FakeReq, access_token: "direct-token")
    end

    test "rejects a redirect without a usable location" do
      responses([ok(302, "", %{}), ok(302, "", %{"location" => ["http://[bad"]}), ok(200, nil)])

      assert {:error, :invalid_media_redirect} = ReqClient.download_media(@download_url, credentials())
      assert {:error, :invalid_media_url} = ReqClient.download_media(@download_url, credentials())

      assert {:error, :invalid_media_body} = ReqClient.download_media(@download_url, credentials())
    end

    test "downloads a Bot Connector attachment with the bot token" do
      responses([token(200, "token-1"), ok(200, @bytes)])

      assert {:ok, @bytes} = ReqClient.download_media(@image_url, credentials())

      assert_received {:request, token_request}
      assert token_request[:url] =~ "login.microsoftonline.com"

      assert_received {:request, request}
      assert request[:method] == :get
      assert request[:url] == @image_url
      assert {"authorization", "Bearer token-1"} in request[:headers]
      assert request[:decode_body] == false
      assert request[:redirect] == false
    end

    test "gets a new token once after a 401" do
      responses([token(200, "old-token"), ok(401, ""), token(200, "new-token"), ok(200, @bytes)])

      assert {:ok, @bytes} = ReqClient.download_media(@image_url, credentials())

      assert_received {:request, _token_request}
      assert_received {:request, first}
      assert {"authorization", "Bearer old-token"} in first[:headers]
      assert_received {:request, _token_request}
      assert_received {:request, second}
      assert {"authorization", "Bearer new-token"} in second[:headers]
    end

    test "returns the HTTP status for other failures" do
      responses([ok(404, "missing")])

      assert {:error, {:http_error, 404, "missing"}} =
               ReqClient.download_media(@image_url, req: FakeReq, access_token: "direct-token")
    end

    test "downloads a pre-authenticated file URL without the bot token" do
      responses([ok(200, "pdf-bytes")])

      assert {:ok, "pdf-bytes"} = ReqClient.download_media(@download_url, credentials())

      assert_received {:request, request}
      assert request[:url] == @download_url
      assert request[:headers] == []
      refute_received {:request, _token_request}
    end

    test "never retries a file download with the bot token" do
      responses([ok(401, "expired")])

      assert {:error, {:http_error, 401, "expired"}} =
               ReqClient.download_media(@download_url, credentials())

      assert_received {:request, request}
      assert request[:headers] == []
      refute_received {:request, _request}
    end

    test "uses configured file hosts" do
      responses([ok(200, "bytes")])

      assert {:ok, "bytes"} =
               ReqClient.download_media(
                 "https://files.example.test/download?tempauth=x",
                 credentials(allowed_file_hosts: ["files.example.test"])
               )

      assert_received {:request, request}
      assert request[:headers] == []
    end

    test "follows a redirect after it validates the destination" do
      redirect_url = "https://contoso-my.sharepoint.com/personal/ada/download?tempauth=y"

      responses([
        ok(302, "", %{"location" => [redirect_url]}),
        ok(200, "redirected-bytes")
      ])

      assert {:ok, "redirected-bytes"} = ReqClient.download_media(@download_url, credentials())

      assert_received {:request, first_request}
      assert first_request[:url] == @download_url
      assert first_request[:redirect] == false

      assert_received {:request, second_request}
      assert second_request[:url] == redirect_url
      assert second_request[:headers] == []
    end

    test "does not follow a redirect to an untrusted host" do
      responses([ok(302, "", %{"location" => ["https://untrusted.example/download"]})])

      assert {:error, :untrusted_media_url} =
               ReqClient.download_media(@download_url, credentials())

      assert_received {:request, request}
      assert request[:url] == @download_url
      refute_received {:request, _request}
    end

    test "does not send a bot token to an untrusted redirect host" do
      responses([
        token(200, "token-1"),
        ok(302, "", %{"location" => ["https://untrusted.example/download"]})
      ])

      assert {:error, :untrusted_media_url} = ReqClient.download_media(@image_url, credentials())

      assert_received {:request, _token_request}
      assert_received {:request, request}
      assert {"authorization", "Bearer token-1"} in request[:headers]
      refute_received {:request, _request}
    end

    test "stops after three redirects" do
      responses([
        redirect(@download_url, 1),
        redirect(@download_url, 2),
        redirect(@download_url, 3),
        redirect(@download_url, 4)
      ])

      assert {:error, :too_many_redirects} =
               ReqClient.download_media(@download_url, credentials())
    end

    test "refuses a download larger than max_media_bytes" do
      responses([ok(200, "12345")])

      assert {:error, :media_too_large} =
               ReqClient.download_media(@download_url, credentials(max_media_bytes: 4))
    end

    test "stops reading once the download passes the limit" do
      responses([streamed(200, ["abc", "def", "ghi"])])

      assert {:error, :media_too_large} =
               ReqClient.download_media(@download_url, credentials(max_media_bytes: 4))

      assert_received {:chunk, "def"}
      refute_received {:chunk, "ghi"}
    end

    test "stops at the first chunk when the declared size is above the limit" do
      responses([streamed(200, ["a", "b"], %{"content-length" => ["1000"]})])

      assert {:error, :media_too_large} =
               ReqClient.download_media(@download_url, credentials(max_media_bytes: 10))

      assert_received {:chunk, "a"}
      refute_received {:chunk, "b"}
    end

    test "applies a 25 MB limit when none is given" do
      responses([ok(200, "the whole file")])
      assert {:ok, "the whole file"} = ReqClient.download_media(@download_url, credentials())

      responses([streamed(200, ["a", "b"], %{"content-length" => ["26214400"]})])
      assert {:ok, "ab"} = ReqClient.download_media(@download_url, credentials())
      assert_received {:chunk, "a"}
      assert_received {:chunk, "b"}

      responses([streamed(200, ["a", "b"], %{"content-length" => ["26214401"]})])
      assert {:error, :media_too_large} = ReqClient.download_media(@download_url, credentials())
      assert_received {:chunk, "a"}
      refute_received {:chunk, "b"}
    end

    for invalid_limit <- [0, -1, "4"] do
      test "rejects invalid max_media_bytes value #{inspect(invalid_limit)}" do
        assert {:error, :invalid_max_media_bytes} =
                 ReqClient.download_media(
                   @download_url,
                   credentials(max_media_bytes: unquote(invalid_limit))
                 )

        refute_received {:request, _request}
      end
    end

    for {url, reason} <- [
          {"https://bad.example/v3/attachments/1", :untrusted_media_url},
          {"http://smba.trafficmanager.net/amer/v3/attachments/1", :invalid_media_url}
        ] do
      test "refuses #{url} without a request" do
        assert {:error, unquote(reason)} = ReqClient.download_media(unquote(url), credentials())
        refute_received {:request, _request}
      end
    end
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

  defp credentials(extra \\ []),
    do: [req: FakeReq, app_id: "app-1", app_password: "secret"] ++ extra

  defp streamed(status, chunks, headers \\ %{}) do
    fn opts ->
      response = %Req.Response{status: status, headers: headers, body: ""}

      {_request, response} =
        Enum.reduce_while(chunks, {nil, response}, fn chunk, acc ->
          send(Process.get(:test_pid), {:chunk, chunk})
          opts[:into].({:data, chunk}, acc)
        end)

      {:ok, response}
    end
  end

  defp token(status, access_token),
    do: ok(status, %{"access_token" => access_token, "expires_in" => 3600})

  defp redirect(url, number),
    do: ok(302, "", %{"location" => [url <> "&redirect=#{number}"]})

  defp ok(status, body), do: ok(status, body, %{})

  defp ok(status, body, headers),
    do: {:ok, %Req.Response{status: status, headers: headers, body: body}}
end
