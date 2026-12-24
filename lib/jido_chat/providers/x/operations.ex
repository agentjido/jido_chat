defmodule Jido.Chat.X.Operations do
  @moduledoc false

  import Jido.Chat.X.Fields

  alias Jido.Chat.{Client, Signal}
  alias Jido.Chat.X.{Adapter, Media}
  alias Jido.Chat.X.Transport.XdkClient

  @doc false
  @spec invoke(atom(), Client.t() | term(), map(), keyword()) :: {:ok, map()} | {:error, term()}
  def invoke(operation, %Client{adapter: Adapter} = client, signal, opts) do
    opts = Keyword.merge(client.config, opts)

    if client.transport == XdkClient and not Keyword.has_key?(opts, :xdk_client) do
      {:error, {:not_attempted, :missing_xdk_client}}
    else
      operation |> call(client, signal.data, opts) |> classify()
    end
  end

  def invoke(_, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp call(:send_message, client, data, opts) do
    with {:ok, raw} <- send_text(client, data["room_id"], data["text"], opts) do
      message(raw, data["room_id"], "sent", client.id)
    end
  end

  defp call(:delete_message, client, data, opts) do
    with :ok <- client.transport.delete_dm_event(data["message_id"], opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:fetch_message, client, data, opts) do
    with {:ok, raw} <- client.transport.fetch_dm_event(data["message_id"], opts),
         {:ok, message} <- message(raw, data["room_id"], "received", client.id) do
      in_room(message, data["room_id"])
    end
  end

  defp call(:fetch_messages, client, data, opts) do
    room_id = data["room_id"]
    query = Keyword.merge(opts, limit: data["limit"], cursor: data["cursor"])

    with {:ok, raw} <- fetch_history(client, room_id, query),
         events when is_list(events) <- page_events(raw),
         {:ok, messages} <- map_messages(events, room_id, client.id, Media.includes(raw)) do
      next_cursor = path(raw, ["meta", "next_token"])

      {:ok, %{"messages" => messages, "next_cursor" => next_cursor, "complete" => is_nil(next_cursor)}}
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_provider_result}
    end
  end

  defp call(:open_dm, _client, data, _opts),
    do: {:ok, %{"id" => data["user_id"], "kind" => "direct"}}

  defp call(_, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  # Map XDK errors to the Chat outcome classes. X answered a rejected request;
  # a timeout or a server error may follow a send, so its outcome is unknown;
  # a connection that never opened was not attempted.
  defp classify({:error, %{__struct__: Xdk.Errors.RateLimitError} = error}) do
    hints =
      case Map.get(error, :retry_after_ms) do
        ms when is_integer(ms) and ms >= 0 -> %{retry_after_ms: ms}
        _ -> %{}
      end

    {:error, {:rejected, :rate_limited, hints}}
  end

  defp classify({:error, %{__struct__: Xdk.Errors.ApiError, status: status}}) do
    case status do
      401 -> {:error, {:rejected, :unauthorized}}
      403 -> {:error, {:rejected, :forbidden}}
      404 -> {:error, {:rejected, :not_found}}
      429 -> {:error, {:rejected, :rate_limited, %{}}}
      status when is_integer(status) and status in 400..499 -> {:error, {:rejected, :provider_failure}}
      _ -> {:error, {:unknown, :provider_failure, %{}}}
    end
  end

  defp classify({:error, %{__struct__: Xdk.Errors.TransportError, reason: reason}}) do
    case transport_reason(reason) do
      :timeout ->
        {:error, {:unknown, :timeout, %{}}}

      reason when reason in [:econnrefused, :nxdomain, :ehostunreach, :enetunreach] ->
        {:error, {:not_attempted, reason}}

      _ ->
        {:error, {:unknown, :provider_failure, %{}}}
    end
  end

  defp classify({:error, %{__struct__: Xdk.Errors.DecodeError}}), do: {:error, :invalid_provider_result}
  defp classify(result), do: result

  defp transport_reason(%{reason: reason}), do: transport_reason(reason)
  defp transport_reason(reason), do: reason

  defp send_text(client, "conversation:" <> conversation_id, text, opts),
    do: client.transport.send_conversation_message(conversation_id, text, opts)

  defp send_text(client, participant_id, text, opts),
    do: client.transport.send_dm(participant_id, text, opts)

  defp fetch_history(client, "conversation:" <> conversation_id, query),
    do: client.transport.fetch_conversation_messages(conversation_id, query)

  defp fetch_history(client, participant_id, query),
    do: client.transport.fetch_participant_messages(participant_id, query)

  # X omits "data" from an empty page and returns only "meta".
  defp page_events(raw) when is_list(raw), do: raw

  defp page_events(raw) do
    case field(raw, "data") do
      nil -> if is_map(field(raw, "meta")), do: []
      events -> events
    end
  end

  # A conversation history also lists participant join and leave events.
  defp map_messages(events, room_id, client_id, includes) do
    result =
      events
      |> Enum.reject(&(is_map(&1) and field(&1, "event_type") not in [nil, "MessageCreate"]))
      |> Enum.reduce_while({:ok, []}, fn event, {:ok, acc} ->
        case message(event, room_id, "received", client_id, includes) do
          {:ok, value} -> {:cont, {:ok, [value | acc]}}
          error -> {:halt, error}
        end
      end)

    case result do
      {:ok, messages} -> {:ok, Enum.reverse(messages)}
      error -> error
    end
  end

  defp in_room(%{"thread_id" => conversation_id}, "conversation:" <> room_conversation)
       when conversation_id != room_conversation,
       do: {:error, {:rejected, :not_found}}

  defp in_room(message, _room_id), do: {:ok, message}

  defp message(raw, requested_room, status, client_id),
    do: message(raw, requested_room, status, client_id, Media.includes(raw))

  defp message(raw, requested_room, status, client_id, includes) when is_map(raw) do
    raw = if is_map(field(raw, "data")), do: field(raw, "data"), else: raw
    media = Media.items(client_id, raw, includes)

    result =
      %{"id" => event_id(raw), "room_id" => requested_room, "status" => status}
      |> optional(
        "text",
        field(raw, "text") || path(raw, ["message_create", "message_data", "text"])
      )
      |> optional(
        "sender",
        actor(identifier(field(raw, "sender_id") || path(raw, ["message_create", "sender_id"])))
      )
      |> optional(
        "thread_id",
        identifier(field(raw, "dm_conversation_id") || field(raw, "conversation_id"))
      )
      |> optional("media", if(media != [], do: media))
      |> optional(
        "timestamp",
        identifier(field(raw, "created_at") || field(raw, "created_timestamp"))
      )

    case Zoi.parse(Signal.Schemas.result(:message), result) do
      {:ok, checked} -> {:ok, checked}
      _ -> {:error, :invalid_provider_result}
    end
  end

  defp message(_, _, _, _, _), do: {:error, :invalid_provider_result}

  defp actor(nil), do: nil
  defp actor(id), do: %{"id" => id}
end
