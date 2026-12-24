defmodule Jido.Chat.GitHub.FakeTransport do
  @moduledoc false
  @behaviour Jido.Chat.GitHub.Transport

  # Reports each request to `opts[:observer]` and answers with `opts[:responder]`
  # (a 3-arity function of method, path and request) or a canned GitHub response.
  @impl true
  def request(token, method, path, request, opts) do
    if observer = opts[:observer], do: send(observer, {:github_request, token, method, path, request, opts})

    case opts[:responder] do
      responder when is_function(responder, 3) -> responder.(method, path, request)
      _ -> respond(method, path, request)
    end
  end

  @doc false
  def respond(:post, ["repos", _, _, "issues", _, "comments"], request), do: {:ok, comment("1", request[:json].body)}
  def respond(:get, ["repos", _, _, "issues", _, "comments"], _), do: {:ok, [comment("1", "hello")]}
  def respond(:patch, ["repos", _, _, "issues", "comments", id], request), do: {:ok, comment(id, request[:json].body)}
  def respond(:get, ["repos", _, _, "issues", "comments", id], _), do: {:ok, comment(id, "hello")}

  def respond(:post, ["repos", _, _, "issues", "comments", _, "reactions"], request),
    do: {:ok, %{"id" => 5, "content" => request[:json].content}}

  def respond(:get, ["repos", _, _, "issues", "comments", _, "reactions"], request) do
    content = request[:params][:content]

    {:ok,
     [
       %{"id" => 4, "content" => content, "user" => %{"login" => "other"}},
       %{"id" => 5, "content" => content, "user" => %{"login" => "octocat"}}
     ]}
  end

  def respond(:get, ["repos", _, _, "issues", number], _), do: {:ok, issue(number)}
  def respond(:get, ["repos", _, _, "issues"], _), do: {:ok, [issue(1), issue(2)]}

  def respond(:post, ["repos", _, _, "issues"], request),
    do: {:ok, Map.merge(issue(3), %{"title" => request[:json].title, "body" => request[:json][:body]})}

  def respond(:get, ["user"], _), do: {:ok, user("u1")}
  def respond(:delete, _, _), do: {:ok, ""}
  def respond(:get, [kind, id], _) when kind in ["user", "users"], do: {:ok, user(id)}
  def respond(_, _, _), do: {:error, {:rejected, :not_found, %{}}}

  @doc false
  def comment(id, body, user \\ %{"id" => "u1", "login" => "octocat"}) do
    %{
      "id" => id,
      "body" => body,
      "created_at" => "2026-01-01T00:00:00Z",
      "user" => user,
      "issue_url" => "https://api.github.com/repos/agentjido/chat/issues/1"
    }
  end

  @doc false
  def issue(number) do
    %{
      "number" => number,
      "title" => "Issue #{number}",
      "user" => %{"id" => "u1", "login" => "octocat"},
      "assignees" => [%{"id" => "u2", "login" => "hubot"}]
    }
  end

  @doc false
  def user(id), do: %{"id" => id, "login" => "octocat", "name" => "Octo Cat"}
end
