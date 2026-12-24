defmodule Jido.Chat.GitHub.OperationsTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.GitHub.{Adapter, FakeTransport, Operations}

  alias Jido.Chat.Signal.{
    AddReaction,
    CreateThread,
    FetchMessage,
    FetchMessages,
    FetchSubject,
    FetchThread,
    GetThreadParticipants,
    GetUser,
    ListThreads,
    Policy,
    RemoveReaction,
    SendFile
  }

  @room "agentjido/chat#1"

  setup do
    %{client: Client.new!(Adapter, id: "github-test", credentials: %{token: "test-secret"}, transport: FakeTransport)}
  end

  test "runs the comment lifecycle through public Chat Actions", %{client: client} do
    client = %{client | config: [observer: self()]}

    assert {:ok, sent} = Jido.Chat.send_text(client, @room, "hello")
    assert sent.data["result"]["id"] == "1"
    assert sent.data["result"]["status"] == "sent"
    assert sent.data["result"]["sender"] == %{"id" => "u1", "username" => "octocat"}
    assert_receive {:github_request, _, :post, _, [json: %{body: "hello"}], _}

    assert {:ok, edited} = Jido.Chat.edit_message(client, @room, "1", "edited")
    assert edited.data["result"]["text"] == "edited"
    assert edited.data["result"]["status"] == "updated"

    assert_receive {:github_request, _, :patch, ["repos", "agentjido", "chat", "issues", "comments", "1"],
                    [json: %{body: "edited"}], _}

    assert {:ok, fetched} = execute(client, FetchMessage, %{"room_id" => @room, "message_id" => "1"})
    assert fetched.data["result"]["text"] == "hello"
    assert_receive {:github_request, _, :get, ["repos", "agentjido", "chat", "issues", "comments", "1"], [], _}

    assert {:ok, deleted} = Jido.Chat.delete_message(client, @room, "1")
    assert deleted.data["result"] == %{"acknowledged" => true}
    assert_receive {:github_request, _, :delete, ["repos", "agentjido", "chat", "issues", "comments", "1"], [], _}
  end

  test "rejects a comment of another issue before editing or deleting it", %{client: client} do
    other =
      Map.put(FakeTransport.comment("7", "hello"), "issue_url", "https://api.github.com/repos/agentjido/chat/issues/2")

    responder = fn
      :get, ["repos", _, _, "issues", "comments", "7"], _ -> {:ok, other}
      method, path, request -> FakeTransport.respond(method, path, request)
    end

    client = %{client | config: [observer: self(), responder: responder]}

    for {result, method} <- [
          {execute(client, FetchMessage, %{"room_id" => @room, "message_id" => "7"}), :get},
          {Jido.Chat.edit_message(client, @room, "7", "edited"), :patch},
          {Jido.Chat.delete_message(client, @room, "7"), :delete}
        ] do
      assert {:error, %Jido.Chat.Error{signal: failed}} = result
      assert failed.data["outcome"] == "rejected"
      assert failed.data["code"] == "not_found"
      refute_received {:github_request, _, ^method, _, [json: _], _}
      refute_received {:github_request, _, :delete, _, _, _}
    end

    # The same comment is accepted under its own issue, matching names case-insensitively
    # and GitHub Enterprise Server API URLs.
    for url <- [
          "https://api.github.com/repos/AgentJido/Chat/issues/2",
          "https://ghe.example/api/v3/repos/agentjido/chat/issues/2"
        ] do
      responder = fn
        :get, ["repos", _, _, "issues", "comments", "7"], _ -> {:ok, Map.put(other, "issue_url", url)}
        method, path, request -> FakeTransport.respond(method, path, request)
      end

      client = %{client | config: [responder: responder]}
      assert {:ok, _} = execute(client, FetchMessage, %{"room_id" => "agentjido/chat#2", "message_id" => "7"})
      assert {:ok, _} = Jido.Chat.edit_message(client, "agentjido/chat#2", "7", "edited")
      assert {:ok, _} = Jido.Chat.delete_message(client, "agentjido/chat#2", "7")
    end

    for raw <- [Map.delete(other, "issue_url"), Map.put(other, "issue_url", 2)] do
      responder = fn _, _, _ -> {:ok, raw} end
      request = %{data: %{"room_id" => @room, "message_id" => "7", "text" => "edited"}}

      assert {:error, :invalid_provider_result} =
               Operations.invoke(:edit_message, client, request, responder: responder)
    end
  end

  @tag requirement: "token stays out of transport options"
  test "passes credentials separately from adapter config", %{client: client} do
    client = %{client | config: [observer: self(), marker: :kept]}

    assert {:ok, _} = Jido.Chat.send_text(client, @room, "hello")

    assert_receive {:github_request, "test-secret", :post, ["repos", "agentjido", "chat", "issues", 1, "comments"], _,
                    opts}

    assert opts[:marker] == :kept
    refute Keyword.has_key?(opts, :token)
    refute Keyword.has_key?(opts, :credentials)
  end

  test "per-call options override the client config", %{client: client} do
    client = %{client | config: [observer: self(), marker: :config]}
    request = %{data: %{"room_id" => @room, "text" => "hello"}}

    assert {:ok, _} = Operations.invoke(:send_message, client, request, marker: :call)
    assert_receive {:github_request, _, _, _, _, opts}
    assert opts[:marker] == :call
  end

  test "fetches a message page and a normalized user", %{client: client} do
    observed = %{client | config: [observer: self()]}

    assert {:ok, page} = execute(observed, FetchMessages, %{"room_id" => @room, "limit" => 1, "cursor" => "2"})
    assert_receive {:github_request, _, :get, _, [params: [per_page: 1, page: 2]], _}
    assert page.data["result"]["complete"] == false
    assert page.data["result"]["next_cursor"] == "3"
    assert [%{"id" => "1", "text" => "hello"}] = page.data["result"]["messages"]

    assert {:ok, last} = execute(observed, FetchMessages, %{"room_id" => "agentjido/my.repo-x#7"})

    assert_receive {:github_request, _, :get, ["repos", "agentjido", "my.repo-x", "issues", 7, "comments"],
                    [params: [per_page: 30, page: 1]], _}

    assert last.data["result"]["complete"] == true
    assert last.data["result"]["next_cursor"] == nil

    assert {:ok, user} = execute(observed, GetUser, %{"user_id" => "42"})
    assert_receive {:github_request, _, :get, ["user", "42"], [], _}
    assert user.data["result"] == %{"id" => "42", "username" => "octocat", "display_name" => "Octo Cat"}

    assert {:ok, _} = execute(observed, GetUser, %{"user_id" => "octocat"})
    assert_receive {:github_request, _, :get, ["users", "octocat"], [], _}
  end

  # Regression for de4b09f: Room IDs must use GitHub owner and repository characters.
  # Regression for eb6699e: input rejected before I/O reports not_attempted.
  @tag requirement: "invalid input is not attempted"
  test "rejects invalid operation input before transport I/O", %{client: client} do
    client = %{client | config: [observer: self()]}

    for room_id <- ["invalid", nil, "agentjido/chat/extra#1", "agentjido/..#1", "agentjido/.#1", "agentjido/chat#0"] do
      assert {:error, {:not_attempted, :invalid_room_id}} =
               Operations.invoke(:send_message, client, %{data: %{"room_id" => room_id, "text" => "hello"}}, [])
    end

    assert {:error, {:not_attempted, :invalid_query_cursor}} =
             Operations.invoke(:fetch_messages, client, %{data: %{"room_id" => @room, "cursor" => "zero"}}, [])

    for limit <- [0, 101] do
      assert {:error, {:not_attempted, :invalid_query_limit}} =
               Operations.invoke(:fetch_messages, client, %{data: %{"room_id" => @room, "limit" => limit}}, [])
    end

    refute_received {:github_request, _, _, _, _, _}

    assert {:error, %Jido.Chat.Error{signal: failed}} = Jido.Chat.send_text(client, "agentjido/chat/extra#1", "hello")
    assert failed.data["outcome"] == "not_attempted"
    refute_received {:github_request, _, _, _, _, _}

    assert {:error, {:not_attempted, :unsupported}} = Operations.invoke(:unknown, client, %{data: %{}}, [])

    assert {:error, {:not_attempted, :unsupported}} =
             Operations.invoke(:send_message, :invalid_client, %{data: %{}}, [])
  end

  test "rejects invalid provider results", %{client: client} do
    request = %{data: %{"room_id" => @room, "message_id" => "1"}}

    for result <- [{:ok, :invalid}, {:ok, %{}}] do
      assert {:error, :invalid_provider_result} =
               Operations.invoke(:fetch_message, client, request, responder: fn _, _, _ -> result end)
    end

    assert {:error, :invalid_provider_result} =
             Operations.invoke(:get_user, client, %{data: %{"user_id" => "42"}}, responder: fn _, _, _ -> {:ok, []} end)

    for result <- [{:ok, :invalid}, {:ok, [FakeTransport.comment("1", "hello"), :invalid]}] do
      assert {:error, :invalid_provider_result} =
               Operations.invoke(:fetch_messages, client, %{data: %{"room_id" => @room}},
                 responder: fn _, _, _ -> result end
               )
    end
  end

  test "reports provider failures with their outcome", %{client: client} do
    client = %{
      client
      | config: [responder: fn _, _, _ -> {:error, {:rejected, :rate_limited, %{retry_after_ms: 5000}}} end]
    }

    assert {:error, %Jido.Chat.Error{signal: failed}} = Jido.Chat.send_text(client, @room, "hello")
    assert failed.data["outcome"] == "rejected"
    assert failed.data["code"] == "rate_limited"
    assert failed.data["retry_after_ms"] == 5000

    client = %{client | config: [responder: fn _, _, _ -> {:error, {:unknown, :timeout, %{}}} end]}
    assert {:error, %Jido.Chat.Error{signal: failed}} = Jido.Chat.delete_message(client, @room, "1")
    assert failed.data["outcome"] == "unknown"
    assert failed.data["code"] == "timeout"

    client = %{client | config: [responder: fn _, _, _ -> {:error, {:rejected, :not_found, %{}}} end]}
    assert {:error, _} = Operations.invoke(:get_user, client, %{data: %{"user_id" => "42"}}, [])
  end

  @tag requirement: "missing token is not attempted"
  test "rejects a missing or empty token before transport I/O", %{client: client} do
    client = %{client | config: [observer: self()]}
    request = %{data: %{"room_id" => @room, "text" => "hello"}}

    assert {:error, {:not_attempted, :missing_token}} =
             Operations.invoke(:send_message, %{client | credentials: %{}}, request, [])

    assert {:error, {:not_attempted, :missing_token}} =
             Operations.invoke(:send_message, %{client | credentials: %{token: ""}}, request, [])

    refute_received {:github_request, _, _, _, _, _}
  end

  describe "V1 operations (issue #32)" do
    test "sends a file at a public URL as a comment link", %{client: client} do
      client = %{client | config: [observer: self()]}
      url = "https://example.com/files/report%20v1.pdf"

      assert {:ok, sent} =
               execute(client, SendFile, %{"room_id" => @room, "source" => url_ref(client, url), "caption" => "Report"})

      assert_receive {:github_request, _, :post, ["repos", "agentjido", "chat", "issues", 1, "comments"],
                      [json: %{body: "Report\n\n[report v1.pdf](https://example.com/files/report%20v1.pdf)"}], _}

      assert sent.data["result"]["status"] == "sent"

      image = "https://example.com/a[1].png"

      assert {:ok, _} =
               Operations.invoke(
                 :send_file,
                 client,
                 %{
                   data: %{
                     "room_id" => @room,
                     "source" => url_ref(client, "https://example.com/"),
                     "media_kind" => "image"
                   }
                 },
                 []
               )

      assert_receive {:github_request, _, :post, _, [json: %{body: "![file](https://example.com/)"}], _}

      for source <- [
            url_ref(client, "ftp://example.com/a.txt"),
            url_ref(client, image),
            url_ref(client, "https://example.com/a b.txt"),
            url_ref(client, "/relative.txt")
          ] do
        assert {:error, {:not_attempted, :invalid_file_url}} =
                 Operations.invoke(:send_file, client, %{data: %{"room_id" => @room, "source" => source}}, [])
      end

      for source <- [
            %{"content_base64" => Base.encode64("hi"), "filename" => "a.txt"},
            %{"id" => "file-1", "client_id" => client.id, "kind" => "file"}
          ] do
        assert {:error, {:not_attempted, :unsupported_file_source}} =
                 Operations.invoke(:send_file, client, %{data: %{"room_id" => @room, "source" => source}}, [])
      end

      assert {:error, %Jido.Chat.Error{signal: failed}} =
               execute(client, SendFile, %{
                 "room_id" => @room,
                 "source" => %{"content_base64" => Base.encode64("hi"), "filename" => "a.txt"}
               })

      assert failed.data["outcome"] == "not_attempted"
      refute_received {:github_request, _, _, _, _, _}
    end

    test "adds and removes the token user's comment reaction", %{client: client} do
      client = %{client | config: [observer: self()]}
      reaction = %{"room_id" => @room, "message_id" => "9", "reaction" => ":ThumbsUp:"}

      assert {:ok, added} = execute(client, AddReaction, reaction)
      assert added.data["result"] == %{"acknowledged" => true}

      assert_receive {:github_request, _, :post, ["repos", "agentjido", "chat", "issues", "comments", "9", "reactions"],
                      [json: %{content: "+1"}], _}

      assert {:ok, removed} = execute(client, RemoveReaction, Map.put(reaction, "reaction", "🚀"))
      assert removed.data["result"] == %{"acknowledged" => true}
      assert_receive {:github_request, _, :get, ["user"], [], _}

      assert_receive {:github_request, _, :get, ["repos", "agentjido", "chat", "issues", "comments", "9", "reactions"],
                      [params: [content: "rocket", per_page: 100, page: 1]], _}

      assert_receive {:github_request, _, :delete,
                      ["repos", "agentjido", "chat", "issues", "comments", "9", "reactions", 5], [], _}

      configured = %{client | config: [observer: self(), user_login: "other"]}
      assert {:ok, _} = execute(configured, RemoveReaction, reaction)
      refute_received {:github_request, _, :get, ["user"], _, _}
      assert_receive {:github_request, _, :get, [_, _, _, _, _, _, "reactions"], [params: [content: "+1"] ++ _], _}
      assert_receive {:github_request, _, :delete, [_, _, _, _, _, _, _, 4], [], _}

      assert {:error, {:not_attempted, :unsupported_reaction}} =
               Operations.invoke(:add_reaction, client, %{data: Map.put(reaction, "reaction", "party")}, [])

      assert {:error, {:not_attempted, :unsupported_reaction}} =
               Operations.invoke(:remove_reaction, client, %{data: Map.put(reaction, "reaction", nil)}, [])

      refute_received {:github_request, _, _, _, _, _}
    end

    test "pages reactions and reports a missing own reaction", %{client: client} do
      full_page = for id <- 1..100, do: %{"id" => id, "user" => %{"login" => "someone"}}

      responder = fn
        :get, ["user"], _ ->
          {:ok, %{"login" => "octocat"}}

        :get, _, [params: params] ->
          if params[:page] == 1, do: {:ok, full_page}, else: {:ok, [%{"id" => 7, "user" => %{"login" => "octocat"}}]}

        :delete, path, _ ->
          {:ok, send(self(), {:deleted, List.last(path)})}
      end

      request = %{data: %{"room_id" => @room, "message_id" => "9", "reaction" => "eyes"}}
      assert {:ok, _} = Operations.invoke(:remove_reaction, client, request, responder: responder)
      assert_received {:deleted, 7}

      always_full = fn
        :get, ["user"], _ -> {:ok, %{"login" => "octocat"}}
        :get, _, _ -> {:ok, full_page}
      end

      assert {:error, {:rejected, :not_found, %{}}} =
               Operations.invoke(:remove_reaction, client, request, responder: always_full)

      for result <- [{:ok, %{}}, {:ok, %{"login" => ""}}] do
        assert {:error, :invalid_provider_result} =
                 Operations.invoke(:remove_reaction, client, request, responder: fn _, _, _ -> result end)
      end

      assert {:error, :invalid_provider_result} =
               Operations.invoke(:remove_reaction, client, request,
                 user_login: "octocat",
                 responder: fn _, _, _ -> {:ok, %{}} end
               )

      assert {:error, {:rejected, :forbidden, %{}}} =
               Operations.invoke(:remove_reaction, client, request,
                 responder: fn _, _, _ -> {:error, {:rejected, :forbidden, %{}}} end
               )
    end

    test "lists, fetches and creates issue threads in a repository room", %{client: client} do
      client = %{client | config: [observer: self()]}

      assert {:ok, page} = execute(client, ListThreads, %{"room_id" => "agentjido/chat", "limit" => 2})

      assert_receive {:github_request, _, :get, ["repos", "agentjido", "chat", "issues"],
                      [params: [per_page: 2, page: 1]], _}

      assert page.data["result"] == %{
               "threads" => [
                 %{
                   "id" => "agentjido/chat#1",
                   "room_id" => "agentjido/chat",
                   "name" => "Issue 1",
                   "delivery_room_ref" => "agentjido/chat#1"
                 },
                 %{
                   "id" => "agentjido/chat#2",
                   "room_id" => "agentjido/chat",
                   "name" => "Issue 2",
                   "delivery_room_ref" => "agentjido/chat#2"
                 }
               ],
               "next_cursor" => "2",
               "complete" => false
             }

      assert {:ok, last} = execute(client, ListThreads, %{"room_id" => "agentjido/chat", "cursor" => "2"})
      assert last.data["result"]["complete"] == true

      assert {:ok, thread} =
               execute(client, FetchThread, %{"room_id" => "agentjido/chat", "thread_id" => "agentjido/chat#4"})

      assert_receive {:github_request, _, :get, ["repos", "agentjido", "chat", "issues", 4], [], _}

      assert thread.data["result"] == %{
               "id" => "agentjido/chat#4",
               "room_id" => "agentjido/chat",
               "name" => "Issue 4",
               "delivery_room_ref" => "agentjido/chat#4"
             }

      assert {:ok, _} = execute(client, FetchThread, %{"room_id" => @room, "thread_id" => "agentjido/chat#4"})

      assert {:ok, created} = execute(client, CreateThread, %{"room_id" => "agentjido/chat", "name" => "Bug"})
      assert_receive {:github_request, _, :post, ["repos", "agentjido", "chat", "issues"], [json: %{title: "Bug"}], _}

      assert created.data["result"] == %{
               "id" => "agentjido/chat#3",
               "room_id" => "agentjido/chat",
               "name" => "Bug",
               "delivery_room_ref" => "agentjido/chat#3"
             }
    end

    test "rejects invalid thread input and results", %{client: client} do
      client = %{client | config: [observer: self()]}

      for room_id <- [@room, "agentjido/..", "agentjido", "agentjido/chat/x"] do
        assert {:error, {:not_attempted, :invalid_room_id}} =
                 Operations.invoke(:list_threads, client, %{data: %{"room_id" => room_id}}, [])

        assert {:error, {:not_attempted, :invalid_room_id}} =
                 Operations.invoke(:create_thread, client, %{data: %{"room_id" => room_id, "name" => "x"}}, [])
      end

      for thread_id <- ["agentjido/other#1", "agentjido/chat", "1", nil] do
        assert {:error, {:not_attempted, :invalid_thread_id}} =
                 Operations.invoke(
                   :fetch_thread,
                   client,
                   %{data: %{"room_id" => "agentjido/chat", "thread_id" => thread_id}},
                   []
                 )
      end

      assert {:error, {:not_attempted, :invalid_room_id}} =
               Operations.invoke(:fetch_thread, client, %{data: %{"room_id" => "bad", "thread_id" => @room}}, [])

      assert {:error, {:not_attempted, :invalid_query_limit}} =
               Operations.invoke(:list_threads, client, %{data: %{"room_id" => "agentjido/chat", "limit" => 101}}, [])

      refute_received {:github_request, _, _, _, _, _}

      for result <- [{:ok, :invalid}, {:ok, [%{"title" => "no number"}]}] do
        assert {:error, :invalid_provider_result} =
                 Operations.invoke(:list_threads, client, %{data: %{"room_id" => "agentjido/chat"}},
                   responder: fn _, _, _ -> result end
                 )
      end

      for result <- [{:ok, []}, {:ok, %{"number" => "3"}}] do
        assert {:error, :invalid_provider_result} =
                 Operations.invoke(:create_thread, client, %{data: %{"room_id" => "agentjido/chat", "name" => "x"}},
                   responder: fn _, _, _ -> result end
                 )
      end

      assert {:error, :invalid_provider_result} =
               Operations.invoke(:fetch_thread, client, %{data: %{"room_id" => @room, "thread_id" => @room}},
                 responder: fn _, _, _ -> {:ok, []} end
               )

      assert {:error, {:rejected, :not_found, %{}}} =
               Operations.invoke(:create_thread, client, %{data: %{"room_id" => "agentjido/chat", "name" => "x"}},
                 responder: fn _, _, _ -> {:error, {:rejected, :not_found, %{}}} end
               )
    end

    test "fetches the subject of an issue room or thread", %{client: client} do
      assert {:ok, subject} = execute(client, FetchSubject, %{"room_id" => @room})

      assert subject.data["result"] == %{
               "id" => @room,
               "room_id" => @room,
               "kind" => "conversation",
               "title" => "Issue 1"
             }

      assert {:ok, thread} =
               execute(client, FetchSubject, %{"room_id" => "agentjido/chat", "thread_id" => "agentjido/chat#2"})

      assert thread.data["result"] == %{
               "id" => "agentjido/chat#2",
               "room_id" => "agentjido/chat",
               "kind" => "thread",
               "title" => "Issue 2"
             }

      assert {:error, {:not_attempted, :invalid_room_id}} =
               Operations.invoke(:fetch_subject, client, %{data: %{"room_id" => "agentjido/chat"}}, [])
    end

    test "collects issue participants from the author, assignees and comments", %{client: client} do
      client = %{client | config: [observer: self()]}

      assert {:ok, result} = execute(client, GetThreadParticipants, %{"room_id" => @room, "thread_id" => @room})

      assert_receive {:github_request, _, :get, ["repos", "agentjido", "chat", "issues", 1, "comments"],
                      [params: [per_page: 100, page: 1]], _}

      assert result.data["result"] == %{
               "participants" => [%{"id" => "u1", "username" => "octocat"}, %{"id" => "u2", "username" => "hubot"}],
               "complete" => true,
               "scope" => "observed",
               "next_cursor" => nil
             }

      full_page = for id <- 1..100, do: FakeTransport.comment(id, "hi", %{"id" => "c#{id}", "login" => "c#{id}"})

      responder = fn
        :get, [_, _, _, _, _], _ -> {:ok, FakeTransport.issue(1)}
        :get, _, _ -> {:ok, full_page ++ ([:invalid] -- [:invalid])}
      end

      request = %{data: %{"room_id" => @room, "thread_id" => @room}}
      assert {:ok, capped} = Operations.invoke(:get_thread_participants, client, request, responder: responder)
      assert capped["complete"] == false
      assert length(capped["participants"]) == 102

      assert {:error, :invalid_provider_result} =
               Operations.invoke(:get_thread_participants, client, request,
                 responder: fn
                   :get, [_, _, _, _, _], _ -> {:ok, FakeTransport.issue(1)}
                   :get, _, _ -> {:ok, :invalid}
                 end
               )

      assert {:error, {:rejected, :forbidden, %{}}} =
               Operations.invoke(:get_thread_participants, client, request,
                 responder: fn
                   :get, [_, _, _, _, _], _ -> {:ok, FakeTransport.issue(1)}
                   :get, _, _ -> {:error, {:rejected, :forbidden, %{}}}
                 end
               )
    end
  end

  defp url_ref(client, url), do: %{"id" => url, "client_id" => client.id, "kind" => "url"}

  defp execute(client, definition, data) do
    request =
      Policy.new!(
        definition,
        Map.merge(data, %{"client_id" => client.id, "request_id" => "github:#{System.unique_integer([:positive])}"})
      )

    Jido.Chat.execute(client, request)
  end
end
