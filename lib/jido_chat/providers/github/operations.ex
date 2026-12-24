defmodule Jido.Chat.GitHub.Operations do
  @moduledoc false

  import Jido.Chat.GitHub.Fields

  alias Jido.Chat.{Client, Signal}
  alias Jido.Chat.GitHub.Adapter

  @doc false
  @spec invoke(atom(), Client.t() | term(), map(), keyword()) :: {:ok, map()} | {:error, term()}
  def invoke(operation, %Client{adapter: Adapter, credentials: %{token: token}} = client, request, opts)
      when is_binary(token) and token != "" do
    call(operation, client, request.data, token, Keyword.merge(client.config, opts))
  end

  def invoke(_, %Client{adapter: Adapter}, _, _), do: {:error, {:not_attempted, :missing_token}}
  def invoke(_, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp call(:send_message, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, raw} <- api(client, token, :post, comments_path(target), [json: %{body: data["text"]}], opts) do
      message(raw, data["room_id"], "sent")
    end
  end

  defp call(:edit_message, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, raw} <-
           api(client, token, :patch, comment_path(target, data["message_id"]), [json: %{body: data["text"]}], opts) do
      message(raw, data["room_id"], "updated")
    end
  end

  defp call(:delete_message, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, _} <- api(client, token, :delete, comment_path(target, data["message_id"]), [], opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:fetch_message, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, raw} <- api(client, token, :get, comment_path(target, data["message_id"]), [], opts) do
      message(raw, data["room_id"], "received")
    end
  end

  defp call(:fetch_messages, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, page} <- page(data),
         {:ok, raw} <- api(client, token, :get, comments_path(target), [params: page], opts),
         {:ok, messages} <- messages(raw, data["room_id"]) do
      complete = length(raw) < page[:per_page]
      next_cursor = if complete, do: nil, else: to_string(page[:page] + 1)
      {:ok, %{"messages" => messages, "next_cursor" => next_cursor, "complete" => complete}}
    end
  end

  defp call(:get_user, client, data, token, opts) do
    case api(client, token, :get, user_path(data["user_id"]), [], opts) do
      {:ok, raw} when is_map(raw) ->
        {:ok,
         %{"id" => identifier(raw["id"] || raw["login"] || data["user_id"])}
         |> optional("username", raw["login"])
         |> optional("display_name", raw["name"])}

      {:ok, _} ->
        {:error, :invalid_provider_result}

      error ->
        error
    end
  end

  defp call(_, _, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp api(client, token, method, path, request, opts), do: client.transport.request(token, method, path, request, opts)

  defp issue_path(target), do: ["repos", target.owner, target.repo, "issues", target.number]
  defp comments_path(target), do: issue_path(target) ++ ["comments"]
  defp comment_path(target, id), do: ["repos", target.owner, target.repo, "issues", "comments", id]

  # GitHub serves numeric account IDs at /user/:id and logins at /users/:login.
  defp user_path(user_id) do
    if user_id =~ ~r/^\d+$/, do: ["user", user_id], else: ["users", user_id]
  end

  # GitHub owners use letters, digits and hyphens. Repository names add "." and "_",
  # but cannot be "." or "..". Anything else would change the REST path.
  defp target(room_id) when is_binary(room_id) do
    case Regex.run(~r|^([A-Za-z0-9-]+)/(?!\.{1,2}#)([A-Za-z0-9._-]+)#([1-9][0-9]*)$|, room_id) do
      [_, owner, repo, number] -> {:ok, %{owner: owner, repo: repo, number: String.to_integer(number)}}
      _ -> {:error, {:not_attempted, :invalid_room_id}}
    end
  end

  defp target(_), do: {:error, {:not_attempted, :invalid_room_id}}

  defp page(data) do
    with {:limit, limit} when is_integer(limit) and limit in 1..100 <- {:limit, data["limit"] || 30},
         {:cursor, {page, ""}} when page > 0 <- {:cursor, Integer.parse(data["cursor"] || "1")} do
      {:ok, [per_page: limit, page: page]}
    else
      {:limit, _} -> {:error, {:not_attempted, :invalid_query_limit}}
      {:cursor, _} -> {:error, {:not_attempted, :invalid_query_cursor}}
    end
  end

  defp messages(items, room_id) when is_list(items) do
    items
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, acc} ->
      case message(item, room_id, "received") do
        {:ok, result} -> {:cont, {:ok, [result | acc]}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, messages} -> {:ok, Enum.reverse(messages)}
      error -> error
    end
  end

  defp messages(_, _), do: {:error, :invalid_provider_result}

  defp message(raw, room_id, status) when is_map(raw) do
    result =
      %{"id" => identifier(raw["id"]), "room_id" => room_id, "text" => raw["body"] || "", "status" => status}
      |> optional("sender", actor(raw["user"]))
      |> optional("timestamp", raw["updated_at"] || raw["created_at"])

    case Jido.Joi.parse(Signal.Schemas.result(:message), result) do
      {:ok, checked} -> {:ok, checked}
      _ -> {:error, :invalid_provider_result}
    end
  end

  defp message(_, _, _), do: {:error, :invalid_provider_result}
end
