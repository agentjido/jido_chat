defmodule Jido.Chat.Signal.Operations do
  @moduledoc false

  alias Jido.Chat.{Client, Signal}
  alias Jido.Chat.Signal.{Adapter, AttachmentRef}

  @doc false
  @spec invoke(atom(), Client.t(), Jido.Signal.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def invoke(operation, %Client{adapter: Adapter} = client, request, opts) do
    call(
      operation,
      client,
      request.data,
      client.credentials[:account],
      Keyword.merge(client.config, opts)
    )
  end

  def invoke(_, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp call(:send_message, client, data, account, opts) do
    send_message(client, data["room_id"], data["text"], data, account, opts)
  end

  defp call(:send_file, client, data, account, opts) do
    with {:ok, attachment} <- attachment(data["source"]) do
      send_opts = Keyword.put(opts, :attachments, [attachment])
      send_message(client, data["room_id"], data["caption"] || "", data, account, send_opts)
    end
  end

  # A direct room is the peer's number or UUID and needs no provider read. A
  # group room is looked up in the account's group list for its name.
  defp call(:fetch_metadata, client, %{"room_id" => "group:" <> group_id = room}, account, opts) do
    transport = client.transport

    if Code.ensure_loaded?(transport) and function_exported?(transport, :list_groups, 2) do
      with {:ok, groups} <- classify(transport.list_groups(account, opts)) do
        group_metadata(room, group_id, groups)
      end
    else
      {:error, {:not_attempted, :unsupported}}
    end
  end

  defp call(:fetch_metadata, _client, data, _account, _opts),
    do: {:ok, %{"id" => data["room_id"], "kind" => "direct"}}

  defp call(_, _, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp group_metadata(room, group_id, groups) when is_list(groups) do
    case Enum.find(groups, &(is_map(&1) and field(&1, "id") == group_id)) do
      nil ->
        {:error, {:rejected, :not_found}}

      group ->
        name = field(group, "name")
        {:ok, optional(%{"id" => room, "kind" => "group"}, "name", if(is_binary(name) and name != "", do: name))}
    end
  end

  defp group_metadata(_room, _group_id, _groups), do: {:error, :invalid_provider_result}

  # Signal has no threads: a group is its own room. A request's thread_id is
  # accepted for portability but is neither sent to the transport nor echoed.
  defp send_message(client, room_id, text, data, account, opts) do
    opts = optional(opts, :reply_to_id, data["reply_to_id"])

    with {:ok, raw} <- classify(client.transport.send_message(account, room_id, text, opts)) do
      result =
        %{
          "id" => identifier(field(raw, "timestamp") || field(raw, "id")),
          "room_id" => room_id,
          "text" => text,
          "status" => "sent"
        }
        |> optional("reply_to_id", if(quoted?(room_id, data["reply_to_id"], opts), do: data["reply_to_id"]))

      case Zoi.parse(Signal.Schemas.result(:message), result) do
        {:ok, checked} -> {:ok, checked}
        _ -> {:error, :invalid_provider_result}
      end
    end
  end

  # Both transports drop the quote for a group target without an explicit
  # author, so echo reply_to_id only when a quote was sent.
  defp quoted?(_room_id, reply_to_id, _opts) when reply_to_id in [nil, ""], do: false

  defp quoted?("group:" <> _, _reply_to_id, opts),
    do: Enum.any?([opts[:quote_author], opts[:reply_author]], &(&1 not in [nil, ""]))

  defp quoted?(_room_id, _reply_to_id, _opts), do: true

  defp attachment(%{"content_base64" => content, "filename" => filename}) do
    value = %{data: content, filename: filename}

    with {:ok, _} <- attachment_ref(value), do: {:ok, value}
  end

  defp attachment(%{"kind" => kind, "id" => id}) when kind in ["file", "media"] do
    with {:ok, _} <- attachment_ref(id), do: {:ok, id}
  end

  defp attachment(%{"kind" => "url"}), do: {:error, {:not_attempted, :unsupported}}
  defp attachment(_), do: {:error, {:not_attempted, :invalid_file_source}}

  # signal-cli needs a local file or inline bytes. A remote URL is a valid
  # source that Signal cannot send, so it is unsupported rather than invalid.
  defp attachment_ref(value) do
    case AttachmentRef.ref(value) do
      {:ok, _} = ok -> ok
      {:error, {:unsupported_remote_attachment, _}} -> {:error, {:not_attempted, :unsupported}}
      {:error, _} -> {:error, {:not_attempted, :invalid_file_source}}
    end
  end

  # Map transport failures to the Chat outcome classes. A timeout or a failed
  # command may follow a send, so its outcome stays unknown.
  defp classify({:ok, _} = result), do: result
  defp classify({:error, {:not_attempted, _}} = error), do: error
  defp classify({:error, {:unsupported_remote_attachment, _}}), do: {:error, {:not_attempted, :unsupported}}

  defp classify({:error, {reason, _}}) when reason in [:invalid_attachment, :invalid_attachments],
    do: {:error, {:not_attempted, :invalid_file_source}}

  defp classify({:error, {:signal_rpc_error, status, _}}) when status in [401, 403, 404, 429],
    do: {:error, {:rejected, http_code(status)}}

  defp classify({:error, {:signal_rpc_error, status, _}}) when status in 200..499,
    do: {:error, {:rejected, :provider_failure}}

  defp classify({:error, %{__struct__: _, reason: :timeout}}), do: {:error, {:unknown, :timeout, %{}}}
  defp classify({:error, :timeout}), do: {:error, {:unknown, :timeout, %{}}}

  defp classify({:error, %{__struct__: _, reason: reason}})
       when reason in [:econnrefused, :nxdomain, :ehostunreach, :enetunreach],
       do: {:error, {:not_attempted, reason}}

  defp classify({:error, {:signal_cli_error, reason}}) when is_atom(reason),
    do: {:error, {:not_attempted, :signal_cli_unavailable}}

  defp classify(error), do: error

  defp http_code(401), do: :unauthorized
  defp http_code(403), do: :forbidden
  defp http_code(404), do: :not_found
  defp http_code(429), do: :rate_limited

  defp identifier(nil), do: nil
  defp identifier(value), do: to_string(value)
  defp optional(value, _key, nil), do: value
  defp optional(value, key, item), do: put(value, key, item)
  defp put(value, key, item) when is_map(value), do: Map.put(value, key, item)
  defp put(value, key, item) when is_list(value), do: Keyword.put(value, key, item)

  defp field(map, key) when is_map(map) do
    Map.get(map, key) ||
      Enum.find_value(map, fn
        {atom, value} when is_atom(atom) -> if Atom.to_string(atom) == key, do: value
        _ -> nil
      end)
  end

  defp field(_, _), do: nil
end
