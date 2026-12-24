defmodule Jido.Chat.Slack.Transport.ReqClientCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Slack.Transport.ReqClient

  defmodule AdapterReq do
    @moduledoc false
    # Runs the real Req pipeline with a Req adapter that answers from the calling test.

    def request(opts), do: Req.request(opts ++ [retry: false, adapter: __MODULE__])

    def run(request) do
      handler = Process.get(:slack_req_handler)
      form = if form_body?(request), do: URI.decode_query(request.body), else: request.body
      send(self(), {:http, request.method, URI.to_string(request.url), form, request.headers})

      case handler.(request.method, URI.to_string(request.url), form) do
        {:transport, reason} ->
          {request, Req.TransportError.exception(reason: reason)}

        {status, body} when is_map(body) ->
          {request, Req.Response.new(status: status, body: Jason.encode!(body)) |> json()}

        {status, body, headers} ->
          {request, Req.Response.new(status: status, body: body, headers: headers)}

        {status, body} ->
          {request, Req.Response.new(status: status, body: body)}
      end
    end

    defp form_body?(request),
      do: Req.Request.get_header(request, "content-type") == ["application/x-www-form-urlencoded"]

    defp json(response), do: Req.Response.put_header(response, "content-type", "application/json")
  end

  defp stub(handler), do: Process.put(:slack_req_handler, handler)
  defp opts(extra \\ []), do: [req: AdapterReq] ++ extra

  describe "Web API responses" do
    test "edits and deletes post the Slack message identity and blocks" do
      stub(fn :post, _url, _form -> {200, %{"ok" => true, "channel" => "C1", "ts" => "M1"}} end)
      blocks = [%{"type" => "divider"}]

      assert {:ok, %{"ts" => "M1"}} = ReqClient.edit_message("xoxb", "C1", "M1", "new", opts(blocks: blocks))
      assert_received {:http, :post, "https://slack.com/api/chat.update", form, headers}
      assert form == %{"channel" => "C1", "ts" => "M1", "text" => "new", "blocks" => Jason.encode!(blocks)}
      assert headers["authorization"] == ["Bearer xoxb"]

      assert {:ok, true} = ReqClient.delete_message("xoxb", "C1", "M1", opts())
      assert_received {:http, :post, "https://slack.com/api/chat.delete", %{"channel" => "C1", "ts" => "M1"}, _}
    end

    test "HTTP failures, transport failures, and malformed bodies are explicit errors" do
      stub(fn _, _, _ -> {429, %{"ok" => false, "error" => "ratelimited"}} end)

      assert {:error, {:http_error, 429, %{"ok" => false, "error" => "ratelimited"}}} =
               ReqClient.send_message("xoxb", "C1", "hi", opts())

      stub(fn _, _, _ -> {:transport, :econnrefused} end)
      assert {:error, %Req.TransportError{reason: :econnrefused}} = ReqClient.send_message("xoxb", "C1", "hi", opts())

      stub(fn _, _, _ -> {200, "plain text"} end)
      assert {:error, {:invalid_response, "plain text"}} = ReqClient.send_message("xoxb", "C1", "hi", opts())
    end

    test "a JSON object without an ok flag is returned as the result" do
      stub(fn _, _, _ -> {200, %{"channel" => "C1", "ts" => "M2"}} end)
      assert {:ok, %{"channel" => "C1", "ts" => "M2"}} = ReqClient.send_message("xoxb", "C1", "hi", opts())
    end

    test "a failed acknowledgement keeps the Slack error" do
      stub(fn _, _, _ -> {200, %{"ok" => false, "error" => "already_reacted"}} end)

      assert {:error, {:slack_api_error, "already_reacted", _}} =
               ReqClient.add_reaction("xoxb", "C1", "M1", "eyes", opts())

      assert_received {:http, :post, "https://slack.com/api/reactions.add", form, _}
      assert form["name"] == "eyes"
    end

    test "a base URL and extra headers apply to every Web API call" do
      stub(fn _, _, _ -> {200, %{"ok" => true}} end)

      assert {:ok, true} =
               ReqClient.mark_as_read(
                 "xoxb",
                 "C1",
                 "M1",
                 opts(base_url: "https://proxy.test/api/", headers: [{:x_trace, 7}])
               )

      assert_received {:http, :post, "https://proxy.test/api/conversations.mark", _, headers}
      assert headers["x_trace"] == ["7"]
    end
  end

  describe "objects unwrapped from Web API results" do
    test "a missing channel, user, or DM channel is an error" do
      stub(fn _, _, _ -> {200, %{"ok" => true}} end)
      assert {:error, :missing_channel} = ReqClient.fetch_metadata("xoxb", "C1", opts())
      assert {:error, :missing_user} = ReqClient.get_user("xoxb", "U1", opts())
      assert {:error, :missing_channel} = ReqClient.open_dm("xoxb", "U1", opts())
    end

    test "Slack errors from object reads pass through" do
      stub(fn _, _, _ -> {200, %{"ok" => false, "error" => "channel_not_found"}} end)

      for result <- [
            ReqClient.fetch_metadata("xoxb", "C1", opts()),
            ReqClient.get_user("xoxb", "U1", opts()),
            ReqClient.open_dm("xoxb", "U1", opts()),
            ReqClient.fetch_message("xoxb", "C1", "M1", opts()),
            ReqClient.fetch_message("xoxb", "C1", "M1", opts(thread_ts: "T1"))
          ] do
        assert {:error, {:slack_api_error, "channel_not_found", _}} = result
      end
    end

    test "metadata reads ask for member counts unless disabled" do
      stub(fn _, _, _ -> {200, %{"ok" => true, "channel" => %{"id" => "C1"}}} end)
      assert {:ok, %{"id" => "C1"}} = ReqClient.fetch_metadata("xoxb", "C1", opts())
      assert_received {:http, _, _, %{"include_num_members" => "true"}, _}
      assert {:ok, _} = ReqClient.fetch_metadata("xoxb", "C1", opts(include_num_members: false))
      assert_received {:http, _, _, %{"include_num_members" => "false"}, _}
    end
  end

  describe "file upload" do
    test "an upload needs non-empty bytes and a filename" do
      assert {:error, :missing_file_source} = ReqClient.send_file("xoxb", "C1", %{body: "", filename: "a"}, opts())
      assert {:error, :missing_file_source} = ReqClient.send_file("xoxb", "C1", %{body: "a"}, opts())
      refute_received {:http, _, _, _, _}
    end

    test "an upload URL response without an upload URL or file ID stops the upload" do
      stub(fn _, _, _ -> {200, %{"ok" => true, "file_id" => "F1"}} end)
      assert {:error, :invalid_upload_response} = ReqClient.send_file("xoxb", "C1", upload(), opts())

      stub(fn _, _, _ -> {200, %{"ok" => true, "upload_url" => "https://files.slack.com/up"}} end)
      assert {:error, :invalid_upload_response} = ReqClient.send_file("xoxb", "C1", upload(), opts())
    end

    test "a rejected upload URL request or byte upload does not complete the upload" do
      stub(fn _, _, _ -> {200, %{"ok" => false, "error" => "invalid_auth"}} end)
      assert {:error, {:slack_api_error, "invalid_auth", _}} = ReqClient.send_file("xoxb", "C1", upload(), opts())

      stub(fn
        :post, "https://slack.com/api/files.getUploadURLExternal", _ ->
          {200, %{"ok" => true, "upload_url" => "https://files.slack.com/up", "file_id" => "F1"}}

        :post, "https://files.slack.com/up", _ ->
          {500, "upload failed"}
      end)

      assert {:error, {:http_error, 500, "upload failed"}} = ReqClient.send_file("xoxb", "C1", upload(), opts())

      stub(fn
        :post, "https://slack.com/api/files.getUploadURLExternal", _ ->
          {200, %{"ok" => true, "upload_url" => "https://files.slack.com/up", "file_id" => "F1"}}

        :post, "https://files.slack.com/up", _ ->
          {:transport, :closed}
      end)

      assert {:error, %Req.TransportError{reason: :closed}} = ReqClient.send_file("xoxb", "C1", upload(), opts())
      refute_received {:http, _, "https://slack.com/api/files.completeUploadExternal", _, _}
    end

    test "the completion request carries the title, thread, and comment" do
      stub(fn
        :post, "https://slack.com/api/files.getUploadURLExternal", _ ->
          {200, %{"ok" => true, "upload_url" => "https://files.slack.com/up", "file_id" => "F1"}}

        :post, "https://files.slack.com/up", _ ->
          {200, "OK - 5"}

        :post, "https://slack.com/api/files.completeUploadExternal", _ ->
          {200, %{"ok" => true, "files" => [%{"id" => "F1"}]}}
      end)

      assert {:ok, %{"files" => [%{"id" => "F1"}]}} =
               ReqClient.send_file("xoxb", "C1", upload(), opts(thread_ts: "T1", initial_comment: "see file"))

      assert_received {:http, :post, "https://slack.com/api/files.getUploadURLExternal", first, _}
      assert first == %{"filename" => "a.txt", "length" => "5"}
      assert_received {:http, :post, "https://files.slack.com/up", "bytes", _}
      assert_received {:http, :post, "https://slack.com/api/files.completeUploadExternal", complete, _}

      assert Jason.decode!(complete["files"]) == [%{"id" => "F1", "title" => "a.txt"}]
      assert complete["thread_ts"] == "T1"
      assert complete["initial_comment"] == "see file"
      assert complete["channel_id"] == "C1"
    end

    defp upload, do: %{body: "bytes", filename: "a.txt"}
  end

  describe "rate limits" do
    test "a 429 carries Slack's Retry-After delay in milliseconds" do
      stub(fn _, _, _ -> {429, "slow down", [{"retry-after", "30"}]} end)

      assert {:error, {:http_error, 429, "slow down", %{retry_after_ms: 30_000}}} =
               ReqClient.send_message("xoxb", "C1", "hi", opts())

      stub(fn _, _, _ -> {429, "slow down", [{"retry-after", "soon"}]} end)
      assert {:error, {:http_error, 429, "slow down"}} = ReqClient.send_message("xoxb", "C1", "hi", opts())

      stub(fn :get, _, _ -> {429, "slow down", [{"retry-after", "2"}]} end)

      assert {:error, {:http_error, 429, "slow down", %{retry_after_ms: 2_000}}} =
               ReqClient.download_file("xoxb", "https://files.slack.com/F1", opts())
    end
  end

  describe "downloads" do
    test "HTTP and transport failures are explicit" do
      stub(fn :get, _, _ -> {404, "missing"} end)

      assert {:error, {:http_error, 404, "missing"}} =
               ReqClient.download_file("xoxb", "https://files.slack.com/F1", opts())

      stub(fn :get, _, _ -> {:transport, :timeout} end)

      assert {:error, %Req.TransportError{reason: :timeout}} =
               ReqClient.download_file("xoxb", "https://files.slack.com/F1", opts())
    end

    test "only HTTPS files.slack.com URLs are requested with the bot token" do
      stub(fn _, url, _ -> flunk("unexpected request to #{url}") end)

      for url <- [
            "https://files.slack-edge.com/F1",
            "http://files.slack.com/F1",
            "https://user:pass@files.slack.com/F1",
            "https://files.slack.com.example.com/F1",
            "https://example.com/files.slack.com/F1",
            "files.slack.com/F1"
          ] do
        assert {:error, {:not_attempted, :invalid_media_reference}} = ReqClient.download_file("xoxb", url, opts())
        refute_received {:http, _, _, _, _}
      end
    end

    test "a redirect away from files.slack.com does not carry the bot token" do
      stub(fn
        :get, "https://files.slack.com/F1", _ -> {302, "", [{"location", "https://cdn.example.com/F1"}]}
        :get, "https://cdn.example.com/F1", _ -> {200, "bytes", [{"content-type", "application/octet-stream"}]}
      end)

      assert {:ok, "bytes"} = ReqClient.download_file("xoxb", "https://files.slack.com/F1", opts())
      assert_received {:http, :get, "https://files.slack.com/F1", _, first}
      assert first["authorization"] == ["Bearer xoxb"]
      assert_received {:http, :get, "https://cdn.example.com/F1", _, second}
      refute Map.has_key?(second, "authorization")
    end

    test "an XHTML sign-in page is rejected while other content types are bytes" do
      stub(fn :get, _, _ -> {200, "<html/>", [{"content-type", "Application/XHTML+xml"}]} end)

      assert {:error, :unexpected_html_response} =
               ReqClient.download_file("xoxb", "https://files.slack.com/F1", opts())

      stub(fn :get, _, _ -> {200, "%PDF", [{"content-type", "application/pdf"}]} end)
      assert {:ok, "%PDF"} = ReqClient.download_file("xoxb", "https://files.slack.com/F1", opts())
      assert_received {:http, :get, "https://files.slack.com/F1", _, headers}
      assert headers["authorization"] == ["Bearer xoxb"]
    end
  end

  test "reaction names without colons are sent unchanged" do
    stub(fn _, _, _ -> {200, %{"ok" => true}} end)
    assert {:ok, true} = ReqClient.remove_reaction("xoxb", "C1", "M1", "thumbsup", opts())
    assert_received {:http, :post, "https://slack.com/api/reactions.remove", form, _}
    assert form == %{"channel" => "C1", "timestamp" => "M1", "name" => "thumbsup"}
  end
end
