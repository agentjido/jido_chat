defmodule Jido.Chat.GitHub.Operations do
  @moduledoc false

  import Jido.Chat.GitHub.Fields

  alias Jido.Chat.{Client, Signal}
  alias Jido.Chat.GitHub.Adapter

  @page_size 100
  @max_pages 10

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
         {:ok, _} <- issue_comment(client, token, target, data["message_id"], opts),
         {:ok, raw} <-
           api(client, token, :patch, comment_path(target, data["message_id"]), [json: %{body: data["text"]}], opts) do
      message(raw, data["room_id"], "updated")
    end
  end

  defp call(:delete_message, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, _} <- issue_comment(client, token, target, data["message_id"], opts),
         {:ok, _} <- api(client, token, :delete, comment_path(target, data["message_id"]), [], opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:fetch_message, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, raw} <- issue_comment(client, token, target, data["message_id"], opts) do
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

  defp call(:send_file, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, body} <- file_body(data),
         {:ok, raw} <- api(client, token, :post, comments_path(target), [json: %{body: body}], opts) do
      message(raw, data["room_id"], "sent")
    end
  end

  defp call(:add_reaction, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, content} <- reaction(data["reaction"]),
         {:ok, _} <-
           api(client, token, :post, reactions_path(target, data["message_id"]), [json: %{content: content}], opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:remove_reaction, client, data, token, opts) do
    with {:ok, target} <- target(data["room_id"]),
         {:ok, content} <- reaction(data["reaction"]),
         {:ok, login} <- login(client, token, opts),
         path = reactions_path(target, data["message_id"]),
         {:ok, id} <- own_reaction(client, token, path, content, login, opts, 1),
         {:ok, _} <- api(client, token, :delete, path ++ [id], [], opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:fetch_thread, client, data, token, opts) do
    with {:ok, target} <- thread_target(data["room_id"], data["thread_id"]),
         {:ok, raw} <- issue(client, token, target, opts) do
      {:ok, thread(target, raw, data["room_id"])}
    end
  end

  defp call(:list_threads, client, data, token, opts) do
    with {:ok, repository} <- repository(data["room_id"]),
         {:ok, page} <- page(data),
         {:ok, raw} <- api(client, token, :get, issues_path(repository), [params: page], opts),
         {:ok, threads} <- threads(raw, repository, data["room_id"]) do
      complete = length(raw) < page[:per_page]
      next_cursor = if complete, do: nil, else: to_string(page[:page] + 1)
      {:ok, %{"threads" => threads, "next_cursor" => next_cursor, "complete" => complete}}
    end
  end

  defp call(:create_thread, client, data, token, opts),
    do: call(:open_issue, client, %{"room_id" => data["room_id"], "title" => data["name"]}, token, opts)

  defp call(:open_issue, client, data, token, opts) do
    body = if data["text"], do: %{title: data["title"], body: data["text"]}, else: %{title: data["title"]}

    with {:ok, repository} <- repository(data["room_id"]),
         {:ok, %{"number" => number} = raw} when is_integer(number) and number > 0 <-
           api(client, token, :post, issues_path(repository), [json: body], opts) do
      thread = repository |> Map.put(:number, number) |> thread(raw, data["room_id"])
      {:ok, Map.put_new(thread, "name", data["title"])}
    else
      {:ok, _} -> {:error, :invalid_provider_result}
      error -> error
    end
  end

  defp call(:fetch_subject, client, data, token, opts) do
    {kind, parsed} =
      case data["thread_id"] do
        nil -> {"conversation", target(data["room_id"])}
        thread_id -> {"thread", thread_target(data["room_id"], thread_id)}
      end

    with {:ok, target} <- parsed,
         {:ok, raw} <- issue(client, token, target, opts) do
      {:ok,
       %{"id" => room_id(target), "room_id" => data["room_id"], "kind" => kind}
       |> optional("title", raw["title"])}
    end
  end

  defp call(:get_thread_participants, client, data, token, opts) do
    with {:ok, target} <- thread_target(data["room_id"], data["thread_id"]),
         {:ok, raw} <- issue(client, token, target, opts),
         {:ok, users, complete} <- comment_users(client, token, target, opts, 1, []) do
      participants =
        [raw["user"] | List.wrap(raw["assignees"])]
        |> Kernel.++(users)
        |> Enum.map(&actor/1)
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq_by(& &1["id"])

      {:ok, %{"participants" => participants, "complete" => complete, "scope" => "observed", "next_cursor" => nil}}
    end
  end

  defp call(_, _, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp api(client, token, method, path, request, opts), do: client.transport.request(token, method, path, request, opts)

  defp issues_path(target), do: ["repos", target.owner, target.repo, "issues"]
  defp issue_path(target), do: issues_path(target) ++ [target.number]
  defp comments_path(target), do: issue_path(target) ++ ["comments"]
  defp comment_path(target, id), do: issues_path(target) ++ ["comments", id]
  defp reactions_path(target, id), do: comment_path(target, id) ++ ["reactions"]
  defp room_id(target), do: "#{target.owner}/#{target.repo}##{target.number}"

  defp issue(client, token, target, opts) do
    case api(client, token, :get, issue_path(target), [], opts) do
      {:ok, raw} when is_map(raw) -> {:ok, raw}
      {:ok, _} -> {:error, :invalid_provider_result}
      error -> error
    end
  end

  # GitHub addresses a comment by repository and ID only, so a comment of another issue
  # would be accepted under any issue room. Its `issue_url` names the issue it belongs to.
  defp issue_comment(client, token, target, id, opts) do
    case api(client, token, :get, comment_path(target, id), [], opts) do
      {:ok, %{"issue_url" => url} = raw} when is_binary(url) ->
        suffix = String.downcase("/repos/#{target.owner}/#{target.repo}/issues/#{target.number}")

        if String.ends_with?(String.downcase(url), suffix),
          do: {:ok, raw},
          else: {:error, {:rejected, :not_found, %{}}}

      {:ok, _} ->
        {:error, :invalid_provider_result}

      error ->
        error
    end
  end

  # GitHub serves numeric account IDs at /user/:id and logins at /users/:login.
  defp user_path(user_id) do
    if user_id =~ ~r/^\d+$/, do: ["user", user_id], else: ["users", user_id]
  end

  # GitHub owners use letters, digits and hyphens. Repository names add "." and "_",
  # but cannot be "." or "..". Anything else would change the REST path.
  @room_pattern ~r/^([A-Za-z0-9-]+)\/(?!\.{1,2}(?:#|$))([A-Za-z0-9._-]+)(?:#([1-9][0-9]*))?$/

  defp parse_room(room_id) when is_binary(room_id) do
    case Regex.run(@room_pattern, room_id) do
      [_, owner, repo] -> %{owner: owner, repo: repo}
      [_, owner, repo, number] -> %{owner: owner, repo: repo, number: String.to_integer(number)}
      _ -> nil
    end
  end

  defp parse_room(_), do: nil

  # An issue or pull request room: owner/repository#number.
  defp target(room_id) do
    case parse_room(room_id) do
      %{number: _} = target -> {:ok, target}
      _ -> {:error, {:not_attempted, :invalid_room_id}}
    end
  end

  # A repository room, which holds issues and pull requests as threads: owner/repository.
  defp repository(room_id) do
    case parse_room(room_id) do
      %{owner: _} = target when not is_map_key(target, :number) -> {:ok, target}
      _ -> {:error, {:not_attempted, :invalid_room_id}}
    end
  end

  # A thread is an issue room in the repository of the requested room.
  defp thread_target(room_id, thread_id) do
    with %{owner: owner, repo: repo} <- parse_room(room_id),
         {:thread, %{owner: ^owner, repo: ^repo, number: _} = target} <- {:thread, parse_room(thread_id)} do
      {:ok, target}
    else
      nil -> {:error, {:not_attempted, :invalid_room_id}}
      {:thread, _} -> {:error, {:not_attempted, :invalid_thread_id}}
    end
  end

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

  # The issue room is both the thread ID and the room that receives its messages.
  defp thread(target, raw, room_id) do
    issue_room = room_id(target)

    %{"id" => issue_room, "room_id" => room_id, "delivery_room_ref" => issue_room}
    |> optional("name", raw["title"])
  end

  defp threads(items, repository, room_id) when is_list(items) do
    Enum.reduce_while(items, {:ok, []}, fn
      %{"number" => number} = raw, {:ok, acc} when is_integer(number) and number > 0 ->
        {:cont, {:ok, [thread(Map.put(repository, :number, number), raw, room_id) | acc]}}

      _, _ ->
        {:halt, {:error, :invalid_provider_result}}
    end)
    |> case do
      {:ok, threads} -> {:ok, Enum.reverse(threads)}
      error -> error
    end
  end

  defp threads(_, _, _), do: {:error, :invalid_provider_result}

  defp comment_users(client, token, target, opts, page, acc) do
    case api(client, token, :get, comments_path(target), [params: [per_page: @page_size, page: page]], opts) do
      {:ok, comments} when is_list(comments) ->
        users = acc ++ Enum.map(comments, &(is_map(&1) && &1["user"]))

        cond do
          length(comments) < @page_size -> {:ok, users, true}
          page >= @max_pages -> {:ok, users, false}
          true -> comment_users(client, token, target, opts, page + 1, users)
        end

      {:ok, _} ->
        {:error, :invalid_provider_result}

      error ->
        error
    end
  end

  # GitHub only accepts its eight reaction contents. Common names and emoji map to them.
  @reactions %{
    "+1" => "+1",
    "thumbsup" => "+1",
    "thumbs_up" => "+1",
    <<0x1F44D::utf8>> => "+1",
    "-1" => "-1",
    "thumbsdown" => "-1",
    "thumbs_down" => "-1",
    <<0x1F44E::utf8>> => "-1",
    "laugh" => "laugh",
    "smile" => "laugh",
    <<0x1F604::utf8>> => "laugh",
    "confused" => "confused",
    <<0x1F615::utf8>> => "confused",
    "heart" => "heart",
    <<0x2764::utf8>> => "heart",
    <<0x2764::utf8, 0xFE0F::utf8>> => "heart",
    "hooray" => "hooray",
    "tada" => "hooray",
    <<0x1F389::utf8>> => "hooray",
    "rocket" => "rocket",
    <<0x1F680::utf8>> => "rocket",
    "eyes" => "eyes",
    <<0x1F440::utf8>> => "eyes"
  }

  defp reaction(value) when is_binary(value) do
    case Map.fetch(@reactions, value |> String.trim() |> String.trim(":") |> String.downcase()) do
      {:ok, content} -> {:ok, content}
      :error -> {:error, {:not_attempted, :unsupported_reaction}}
    end
  end

  defp reaction(_), do: {:error, {:not_attempted, :unsupported_reaction}}

  defp login(client, token, opts) do
    case Keyword.get(opts, :user_login) do
      login when is_binary(login) and login != "" ->
        {:ok, login}

      _ ->
        case api(client, token, :get, ["user"], [], opts) do
          {:ok, %{"login" => login}} when is_binary(login) and login != "" -> {:ok, login}
          {:ok, _} -> {:error, :invalid_provider_result}
          error -> error
        end
    end
  end

  # GitHub deletes a reaction by ID, so find the one this token's user left.
  defp own_reaction(client, token, path, content, login, opts, page) do
    params = [content: content, per_page: @page_size, page: page]

    case api(client, token, :get, path, [params: params], opts) do
      {:ok, reactions} when is_list(reactions) ->
        case Enum.find(reactions, &(is_map(&1) and get_in(&1, ["user", "login"]) == login)) do
          %{"id" => id} when not is_nil(id) -> {:ok, id}
          _ when length(reactions) < @page_size or page >= @max_pages -> {:error, {:rejected, :not_found, %{}}}
          _ -> own_reaction(client, token, path, content, login, opts, page + 1)
        end

      {:ok, _} ->
        {:error, :invalid_provider_result}

      error ->
        error
    end
  end

  # GitHub has no API to upload a comment attachment, so a file must already be at a
  # public URL. The comment links to it, as the Jido Chat V1 adapter did.
  defp file_body(%{"source" => %{"kind" => "url", "id" => url}} = data) do
    uri = URI.parse(url)

    if uri.scheme in ["http", "https"] and is_binary(uri.host) and uri.host != "" and
         not String.match?(url, ~r/[\s()<>\[\]]/) do
      label = file_label(uri.path)
      link = if data["media_kind"] == "image", do: "![#{label}](#{url})", else: "[#{label}](#{url})"
      {:ok, Enum.join(Enum.reject([data["caption"], link], &(&1 in [nil, ""])), "\n\n")}
    else
      {:error, {:not_attempted, :invalid_file_url}}
    end
  end

  defp file_body(_), do: {:error, {:not_attempted, :unsupported_file_source}}

  defp file_label(path) when is_binary(path) and path not in ["", "/"] do
    label = path |> Path.basename() |> URI.decode()
    if String.valid?(label), do: String.replace(label, ~r/([\\\[\]])/, "\\\\\\1"), else: "file"
  rescue
    ArgumentError -> "file"
  end

  defp file_label(_), do: "file"
end
