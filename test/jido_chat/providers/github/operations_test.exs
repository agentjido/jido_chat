defmodule Jido.Chat.GitHub.OperationsTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Client
  alias Jido.Chat.GitHub.{Adapter, FakeTransport, Operations}
  alias Jido.Chat.Signal.{FetchMessage, FetchMessages, GetUser, Policy}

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

  defp execute(client, definition, data) do
    request =
      Policy.new!(
        definition,
        Map.merge(data, %{"client_id" => client.id, "request_id" => "github:#{System.unique_integer([:positive])}"})
      )

    Jido.Chat.execute(client, request)
  end
end
