defmodule Jido.Chat.GitHub.Transport.ReqClientTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.GitHub.Transport.ReqClient

  defmodule RecordingAdapter do
    def run(request) do
      send(self(), {:req_client_request, request})
      {request, Process.get(:req_client_response)}
    end
  end

  setup do
    respond(200, %{})
    on_exit(fn -> Process.delete(:req_client_response) end)
  end

  test "sends private authentication, the API version and a JSON body" do
    respond(201, %{"id" => 7})

    assert {:ok, %{"id" => 7}} =
             ReqClient.request(
               "secret",
               :post,
               ["repos", "agentjido", "jido_chat", "issues", 12, "comments"],
               [json: %{body: "hello"}],
               options()
             )

    request = request()
    assert request.method == :post
    assert request.url.host == "api.github.test"
    assert request.url.path == "/repos/agentjido/jido_chat/issues/12/comments"
    assert Req.Request.get_header(request, "authorization") == ["Bearer secret"]
    assert Req.Request.get_header(request, "accept") == ["application/vnd.github+json"]
    assert Req.Request.get_header(request, "x-github-api-version") == ["2026-03-10"]
    assert Jason.decode!(IO.iodata_to_binary(request.body)) == %{"body" => "hello"}
  end

  test "sends query parameters and returns empty bodies" do
    assert {:ok, %{}} =
             ReqClient.request(
               "secret",
               :get,
               ["repos", "o", "r", "issues", 4, "comments"],
               [params: [per_page: 100, page: 3]],
               options()
             )

    assert URI.decode_query(request().url.query) == %{"page" => "3", "per_page" => "100"}

    assert {:ok, %{}} = ReqClient.request("secret", :get, ["user"], [], options())
    assert request().url.query == nil

    respond(204, "")
    assert {:ok, ""} = ReqClient.request("secret", :delete, ["repos", "o", "r", "issues", "comments", 9], [], options())
    assert request().method == :delete
  end

  # Regression for de4b09f: each caller value is one percent-encoded path segment.
  test "encodes each caller value as a single path segment" do
    assert {:ok, %{}} =
             ReqClient.request(
               "secret",
               :get,
               ["repos", "owner", "repo", "issues", "comments", "1/../../user"],
               [],
               options()
             )

    assert request().url.path == "/repos/owner/repo/issues/comments/1%2F..%2F..%2Fuser"

    assert {:ok, %{}} =
             ReqClient.request("secret", :post, ["repos", "own/er", "re?po", "issues", 4, "comments"], [], options())

    assert request().url.path == "/repos/own%2Fer/re%3Fpo/issues/4/comments"

    assert {:ok, %{}} = ReqClient.request("secret", :get, ["users", "octo cat"], [], options())
    assert request().url.path == "/users/octo%20cat"
  end

  # Regression for de4b09f: without :req_adapter, Req's default adapter sends the request
  # instead of failing on `adapter: nil`.
  test "uses Req's default adapter when no req_adapter is configured" do
    {:ok, socket} = :gen_tcp.listen(0, [:binary, active: false])
    {:ok, port} = :inet.port(socket)
    :ok = :gen_tcp.close(socket)

    assert {:error, {:not_attempted, :econnrefused}} =
             ReqClient.request("secret", :get, ["users", "octocat"], [], base_url: "http://127.0.0.1:#{port}")

    assert {:error, {:not_attempted, :econnrefused}} =
             ReqClient.request("secret", :get, ["users", "octocat"], [],
               base_url: "http://127.0.0.1:#{port}",
               req_adapter: nil
             )
  end

  test "maps HTTP statuses to provider error codes" do
    for {status, code} <- [{401, :unauthorized}, {403, :forbidden}, {404, :not_found}, {422, :provider_failure}] do
      respond(status, %{"message" => "no"})
      assert {:error, {:rejected, ^code, %{}}} = get()
      request()
    end

    respond(500, %{})
    assert {:error, {:unknown, :provider_failure, %{}}} = get()
  end

  test "reports rate limits with the delay GitHub sends" do
    respond(429, %{}, %{"retry-after" => ["30"]})
    assert {:error, {:rejected, :rate_limited, %{retry_after_ms: 30_000}}} = get()

    respond(403, %{}, %{"retry-after" => ["2"]})
    assert {:error, {:rejected, :rate_limited, %{retry_after_ms: 2000}}} = get()

    reset = System.system_time(:second) + 60
    respond(403, %{}, %{"x-ratelimit-remaining" => ["0"], "x-ratelimit-reset" => [to_string(reset)]})
    assert {:error, {:rejected, :rate_limited, %{retry_after_ms: delay}}} = get()
    assert delay in 58_000..60_000

    respond(403, %{}, %{"x-ratelimit-remaining" => ["0"], "x-ratelimit-reset" => ["soon"]})
    assert {:error, {:rejected, :rate_limited, %{}}} = get()

    respond(429, %{})
    assert {:error, {:rejected, :rate_limited, %{}}} = get()
  end

  test "reports transport errors with an unknown outcome" do
    Process.put(:req_client_response, %Req.TransportError{reason: :timeout})
    assert {:error, {:unknown, :timeout, %{}}} = get()

    Process.put(:req_client_response, %Req.TransportError{reason: :closed})
    assert {:error, {:unknown, :provider_failure, %{}}} = get()
  end

  test "reports a request that never reached GitHub as not attempted" do
    for reason <- [:econnrefused, :nxdomain, :ehostunreach, :enetunreach] do
      Process.put(:req_client_response, %Req.TransportError{reason: reason})
      assert {:error, {:not_attempted, ^reason}} = get()
    end
  end

  defp get, do: ReqClient.request("secret", :get, ["users", "octocat"], [], options())

  defp options, do: [base_url: "https://api.github.test", req_adapter: RecordingAdapter, receive_timeout: 1000]

  defp respond(status, body, headers \\ %{}) do
    Process.put(:req_client_response, %Req.Response{status: status, body: body, headers: headers})
  end

  defp request do
    assert_receive {:req_client_request, request}
    request
  end
end
