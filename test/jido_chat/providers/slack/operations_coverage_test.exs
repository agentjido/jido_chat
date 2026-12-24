defmodule Jido.Chat.Slack.OperationsCoverageTest do
  use ExUnit.Case, async: true

  import Jido.Chat.AdapterTestKit.Factories

  alias Jido.Chat.Slack.Adapter

  @moduletag capture_log: true

  defmodule ScriptedTransport do
    @moduledoc false
    # Delegates to the shared TestTransport unless the client config scripts a reply.

    @behaviour Jido.Chat.Slack.Transport

    alias Jido.Chat.Slack.TestTransport

    for {name, arity} <- [
          send_message: 4,
          send_file: 4,
          edit_message: 5,
          delete_message: 4,
          fetch_metadata: 3,
          fetch_thread: 4,
          fetch_message: 4,
          get_user: 3,
          mark_as_read: 4,
          download_file: 3,
          fetch_messages: 3,
          list_threads: 3,
          add_reaction: 5,
          remove_reaction: 5,
          post_ephemeral: 5,
          open_dm: 3,
          open_modal: 4
        ] do
      args = Macro.generate_arguments(arity, __MODULE__)

      @impl true
      def unquote(name)(unquote_splicing(args)) do
        reply(unquote(name), [unquote_splicing(args)])
      end
    end

    defp reply(name, args) do
      opts = List.last(args)

      case Map.fetch(opts[:replies] || %{}, name) do
        {:ok, script} when is_function(script, 1) ->
          if pid = opts[:test_pid], do: send(pid, {name, args})
          script.(args)

        {:ok, value} ->
          if pid = opts[:test_pid], do: send(pid, {name, args})
          value

        :error ->
          apply(TestTransport, name, args)
      end
    end
  end

  defmodule StubReq do
    @moduledoc false
    def request(opts) do
      body =
        case opts[:url] do
          "https://slack.com/api/conversations.info" ->
            %{"ok" => true, "channel" => %{"id" => "C9", "name" => "req-room"}}

          _ ->
            %{"ok" => false, "error" => "unknown_method"}
        end

      {:ok, Req.Response.new(status: 200, body: body)}
    end
  end

  defmodule Loader do
    @moduledoc false
    def load(prefix, data), do: {:ok, [%{"label" => prefix <> data["query"], "value" => data["query"]}]}
  end

  defp client(replies \\ %{}, config \\ []) do
    Jido.Chat.Client.new!(Adapter,
      id: "slack-ops-#{System.unique_integer([:positive])}",
      credentials: %{bot_token: "xoxb-ops"},
      config: Keyword.merge([test_pid: self(), replies: replies], config),
      transport: ScriptedTransport
    )
  end

  defp run(client, operation, overrides, options) do
    Jido.Chat.execute(client, operation_request(client, operation, overrides), options: options)
  end

  defp result!(client, operation, overrides \\ %{}, options \\ []) do
    assert {:ok, signal} = run(client, operation, overrides, options)
    signal.data["result"]
  end

  defp failure(client, operation, overrides \\ %{}, options \\ []) do
    assert {:error, %Jido.Chat.Error{code: code, signal: signal}} = run(client, operation, overrides, options)
    {code, signal.data["outcome"]}
  end

  describe "provider error classification" do
    test "a missing message and Slack's message_not_found are rejected as not_found" do
      missing = client(%{fetch_message: {:error, :not_found}})
      assert failure(missing, :fetch_message) == {:not_found, "rejected"}

      slack_missing = client(%{delete_message: {:error, {:slack_api_error, "message_not_found", %{}}}})
      assert failure(slack_missing, :delete_message) == {:not_found, "rejected"}
    end

    test "Slack API errors are rejected with a safe category" do
      for {code, category} <- [
            {"invalid_blocks", :provider_failure},
            {"invalid_blocks_format", :provider_failure},
            {"expired_trigger_id", :provider_failure},
            {"invalid_auth", :unauthorized},
            {"not_authed", :unauthorized},
            {"token_revoked", :unauthorized},
            {"missing_scope", :forbidden},
            {"not_in_channel", :forbidden},
            {"channel_not_found", :not_found},
            {"user_not_found", :not_found},
            {"ratelimited", :rate_limited}
          ] do
        value = client(%{send_message: {:error, {:slack_api_error, code, %{"ok" => false}}}})
        assert failure(value, :send_message) == {category, "rejected"}
        request = operation_request(value, :send_message)
        assert Adapter.invoke(value, request, []) == {:error, {:rejected, category}}
      end
    end

    test "HTTP statuses map to categories and a 429 keeps its retry delay" do
      for {status, category} <- [{401, :unauthorized}, {403, :forbidden}, {404, :not_found}, {429, :rate_limited}] do
        value = client(%{send_message: {:error, {:http_error, status, "body"}}})
        assert failure(value, :send_message) == {category, "rejected"}
      end

      limited = client(%{send_message: {:error, {:http_error, 429, "slow", %{retry_after_ms: 30_000}}}})
      assert {:error, %Jido.Chat.Error{code: :rate_limited, signal: failed}} = run(limited, :send_message, %{}, [])
      assert failed.data["retry_after_ms"] == 30_000
      assert failed.data["outcome"] == "rejected"

      unavailable = client(%{send_message: {:error, {:http_error, 503, "offline"}}})
      assert failure(unavailable, :send_message) == {:provider_failure, "unknown"}
    end

    test "a transport timeout has an unknown outcome" do
      value = client(%{send_message: {:error, Req.TransportError.exception(reason: :timeout)}})
      assert failure(value, :send_message) == {:timeout, "unknown"}
    end

    test "a request that never reached Slack was not attempted" do
      for reason <- [:econnrefused, :nxdomain, :ehostunreach, :enetunreach] do
        value = client(%{send_message: {:error, Req.TransportError.exception(reason: reason)}})
        assert failure(value, :send_message) == {:provider_failure, "not_attempted"}
      end

      closed = client(%{send_message: {:error, Req.TransportError.exception(reason: :closed)}})
      assert failure(closed, :send_message) == {:provider_failure, "unknown"}
    end

    test "a transport failure on an acknowledgement is not reported as acknowledged" do
      value = client(%{add_reaction: {:error, :timeout}})
      assert {:error, :timeout} = Adapter.invoke(value, operation_request(value, :add_reaction), [])
      assert failure(value, :add_reaction) == {:provider_failure, "unknown"}
    end

    test "a non-map provider message is an invalid provider result" do
      value = client(%{send_message: {:ok, "not a message"}})
      assert failure(value, :send_message) == {:invalid_provider_result, "unknown"}
    end
  end

  describe "dispatch boundaries" do
    test "a client for another adapter and Slack's typing request are unsupported" do
      slack = client()
      request = operation_request(slack, :send_message)
      other = %{slack | adapter: Jido.Chat.Telegram.Adapter}
      assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(other, request, [])

      typing = operation_request(slack, :start_typing)
      assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(slack, typing, [])
    end

    test "the default Req transport is used when the configured Req module is available" do
      value =
        Jido.Chat.Client.new!(Adapter,
          id: "slack-req-#{System.unique_integer([:positive])}",
          credentials: %{bot_token: "xoxb-req"},
          config: [req: StubReq]
        )

      assert value.transport == Jido.Chat.Slack.Transport.ReqClient

      assert {:ok, signal} = Jido.Chat.fetch_metadata(value, "C9")
      assert signal.data["result"] == %{"id" => "C9", "kind" => "channel", "name" => "req-room"}
    end
  end

  describe "files" do
    test "a provider URL reference is not uploaded and other references are invalid" do
      value = client()

      url_source = %{"id" => "https://example.com/a.png", "client_id" => value.id, "kind" => "url"}
      request = operation_request(value, :send_file, %{"source" => url_source})

      assert {:error, {:not_attempted, {:unsupported_file_reference, "https://example.com/a.png"}}} =
               Adapter.invoke(value, request, [])

      file_source = %{"id" => "file-1", "client_id" => value.id, "kind" => "file"}
      request = operation_request(value, :send_file, %{"source" => file_source})
      assert {:error, :invalid_resource_reference} = Adapter.invoke(value, request, [])
      assert failure(value, :send_file, %{"source" => file_source}) == {:provider_failure, "unknown"}
      refute_received {:send_file, _, _, _, _}
    end

    test "a public file share in the room supplies the sent message ID" do
      raw = %{
        "files" => [
          %{"id" => "F1", "shares" => %{"public" => %{"room/1" => [%{"ts" => "1700000000.000009"}]}}}
        ]
      }

      value = client(%{send_file: {:ok, raw}})
      source = %{"content_base64" => Base.encode64("bytes"), "filename" => "a.txt"}

      assert result!(value, :send_file, %{"source" => source}) == %{
               "id" => "1700000000.000009",
               "room_id" => "room/1",
               "status" => "sent",
               "text" => ""
             }
    end

    test "a download HTTP failure is classified" do
      value = client(%{download_file: {:error, {:http_error, 403, "denied"}}})
      reference = %{"client_id" => value.id, "kind" => "media", "id" => "https://files.slack.com/F1"}
      request = operation_request(value, :download_file, %{"resource_ref" => reference})

      assert {:error, {:rejected, :forbidden}} = Adapter.invoke(value, request, [])
      assert_received {:download_file, ["xoxb-ops", "https://files.slack.com/F1", _]}
    end
  end

  describe "conversations and subjects" do
    test "direct and multi-person conversations are classified from Slack flags" do
      im = client(%{fetch_metadata: {:ok, %{"id" => "D1", "is_im" => true}}})
      assert result!(im, :fetch_metadata, %{"room_id" => "D1"}) == %{"id" => "D1", "kind" => "direct"}

      mpim = client(%{fetch_metadata: {:ok, %{"id" => "G1", "is_mpim" => true, "name" => "mpdm-a-b"}}})

      assert result!(mpim, :fetch_metadata, %{"room_id" => "G1"}) == %{
               "id" => "G1",
               "kind" => "group",
               "name" => "mpdm-a-b"
             }
    end

    test "a conversation subject uses the channel name, then its topic" do
      named = client()

      assert result!(named, :fetch_subject) == %{
               "id" => "room/1",
               "room_id" => "room/1",
               "kind" => "conversation",
               "title" => "general"
             }

      assert_received {:fetch_metadata, "xoxb-ops", "room/1", _}

      topic_only = client(%{fetch_metadata: {:ok, %{"name" => " ", "topic" => %{"value" => "Incidents"}}}})
      assert result!(topic_only, :fetch_subject)["title"] == "Incidents"

      untitled = client(%{fetch_metadata: {:ok, %{}}})
      refute Map.has_key?(result!(untitled, :fetch_subject), "title")

      failing = client(%{fetch_metadata: {:error, :not_found}})
      assert failure(failing, :fetch_subject) == {:not_found, "rejected"}
    end
  end

  describe "participants" do
    test "participants are collected across pages, skip authorless messages, and keep unknown bots" do
      pages = fn [_, _, _, opts] ->
        case opts[:cursor] do
          nil ->
            {:ok,
             %{
               "messages" => [%{"user" => "U2"}, %{"subtype" => "channel_join"}, %{"bot_id" => "B7"}],
               "response_metadata" => %{"next_cursor" => "page-2"}
             }}

          "page-2" ->
            {:ok, %{"messages" => [%{"user" => "U1"}, %{"user" => "U2", "text" => " "}]}}
        end
      end

      users = fn
        [_, "B7", _] -> {:error, {:slack_api_error, "user_not_found", %{}}}
        [_, id, _] -> {:ok, %{"id" => id, "name" => String.downcase(id), "is_bot" => "no"}}
      end

      value = client(%{fetch_thread: pages, get_user: users})
      result = result!(value, :get_thread_participants, %{}, page_size: 2)

      assert result["participants"] == [
               %{"id" => "B7", "is_bot" => true},
               %{"id" => "U1", "username" => "u1"},
               %{"id" => "U2", "username" => "u2"}
             ]

      assert result["complete"]
      assert_received {:fetch_thread, [_, "room/1", "thread-1", first]}
      assert first[:limit] == 2 and first[:cursor] == nil
      assert_received {:fetch_thread, [_, "room/1", "thread-1", second]}
      assert second[:cursor] == "page-2"
    end

    test "an unknown human participant fails the request" do
      value =
        client(%{
          fetch_thread: {:ok, %{"messages" => [%{"user" => "U1"}]}},
          get_user: {:error, {:slack_api_error, "user_not_found", %{}}}
        })

      request = operation_request(value, :get_thread_participants)
      assert {:error, {:rejected, :not_found}} = Adapter.invoke(value, request, [])
    end

    test "thread pagination stops at the configured page limit" do
      endless = {:ok, %{"messages" => [%{"user" => "U1"}], "response_metadata" => %{"next_cursor" => "more"}}}
      value = client(%{fetch_thread: endless})
      request = operation_request(value, :get_thread_participants)

      assert {:error, :participant_page_limit_exceeded} = Adapter.invoke(value, request, max_pages: 2)
      assert_received {:fetch_thread, _}
      assert_received {:fetch_thread, _}
      refute_received {:fetch_thread, _}
    end
  end

  describe "pages" do
    test "a page without a message list or with a non-message item is invalid" do
      missing = client(%{fetch_messages: {:ok, %{"ok" => true}}})
      assert failure(missing, :fetch_messages) == {:invalid_provider_result, "unknown"}

      bad_item = client(%{fetch_messages: {:ok, %{"messages" => [%{"ts" => "1700000000.1"}, "oops"]}}})
      assert failure(bad_item, :fetch_messages) == {:invalid_provider_result, "unknown"}

      no_threads = client(%{list_threads: {:ok, %{"messages" => []}}})
      assert failure(no_threads, :list_threads) == {:invalid_provider_result, "unknown"}

      rootless = client(%{list_threads: {:ok, %{"threads" => [%{"text" => "no ts"}]}}})
      assert failure(rootless, :list_threads) == {:invalid_provider_result, "unknown"}
    end

    test "messages without an author or a representable timestamp omit those fields" do
      raw = %{
        "messages" => [
          %{"ts" => "1700000000.000100", "text" => "system"},
          %{"ts" => "99999999999999999999", "user" => "U1"}
        ]
      }

      value = client(%{fetch_messages: {:ok, raw}})

      assert result!(value, :fetch_messages)["messages"] == [
               %{
                 "id" => "1700000000.000100",
                 "room_id" => "room/1",
                 "status" => "received",
                 "text" => "system",
                 "timestamp" => "2023-11-14T22:13:20.000100Z"
               },
               %{
                 "id" => "99999999999999999999",
                 "room_id" => "room/1",
                 "status" => "received",
                 "sender" => %{"id" => "U1"}
               }
             ]
    end

    test "a forward page request is not sent to Slack" do
      value = client()
      request = operation_request(value, :fetch_messages, %{"direction" => "forward"})
      assert {:error, :unsupported_direction} = Adapter.invoke(value, request, [])
      refute_received {:fetch_messages, _, _, _}
    end
  end

  describe "modals" do
    test "a modal that Slack cannot render is not opened" do
      value = client()
      title = String.duplicate("t", 25)
      request = operation_request(value, :open_modal, %{"modal" => %{"title" => title}})

      assert {:error, {:provider_limit, :modal_title, 24}} = Adapter.invoke(value, request, trigger_id: "TR1")
      refute_received {:open_modal, _, _, _, _}
    end

    test "a modal open failure from Slack is returned" do
      value = client(%{open_modal: {:error, {:slack_api_error, "expired_trigger_id", %{}}}})
      request = operation_request(value, :open_modal)

      assert {:error, {:rejected, :provider_failure}} = Adapter.invoke(value, request, trigger_id: "TR1")
    end
  end

  describe "options" do
    test "two-arity and MFA loaders receive the request" do
      value = client()

      two = fn data, opts ->
        send(opts[:test_pid], {:loader_call, data["limit"], opts[:marker]})
        {:ok, %{"options" => [{"Alpha", :a}, {"Beta", :b}], "complete" => false}}
      end

      result = result!(value, :load_options, %{"limit" => 1}, options_loader: two, marker: :seen)
      assert result == %{"options" => [%{"label" => "Alpha", "value" => "a"}], "complete" => false}
      assert_received {:loader_call, 1, :seen}

      mfa = {Loader, :load, ["Match: "]}

      assert result!(value, :load_options, %{"query" => "ad"}, options_loader: mfa)["options"] ==
               [%{"label" => "Match: ad", "value" => "ad"}]
    end

    test "atom-key options keep their description" do
      loader = fn _ -> [%{label: :open, value: 1, description: "Needs triage"}] end

      assert result!(client(), :load_options, %{}, options_loader: loader)["options"] == [
               %{"label" => "open", "value" => "1", "description" => "Needs triage"}
             ]
    end

    test "missing loaders, loader errors, and malformed results fail" do
      value = client()
      request = operation_request(value, :load_options)

      assert {:error, {:not_attempted, :missing_options_loader}} = Adapter.invoke(value, request, [])

      assert {:error, {:not_attempted, :missing_options_loader}} =
               Adapter.invoke(value, request, options_loader: {Loader, "load", []})

      assert {:error, :lookup_failed} =
               Adapter.invoke(value, request, options_loader: fn _ -> {:error, :lookup_failed} end)

      assert {:error, :invalid_options_result} =
               Adapter.invoke(value, request, options_loader: fn _ -> :not_options end)

      assert {:error, :invalid_options_result} = Adapter.invoke(value, request, options_loader: fn _ -> [42] end)

      assert failure(value, :load_options, %{}, options_loader: fn _ -> [42] end) == {:provider_failure, "unknown"}
    end
  end
end
