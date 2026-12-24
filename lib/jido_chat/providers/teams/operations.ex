defmodule Jido.Chat.Teams.Operations do
  @moduledoc false
  alias Jido.Chat.{Client, Signal}
  alias Jido.Chat.Teams.{Adapter, Auth, ConversationRef}

  @before_io [
    :invalid_conversation_reference,
    :missing_conversation_reference,
    :invalid_service_url,
    :untrusted_service_url,
    :invalid_media_url,
    :untrusted_media_url,
    :invalid_max_media_bytes
  ]
  # Keys that decide where credentials and the bot token are sent. Only the
  # Client config may set them; per-call options cannot redirect a credential.
  @config_only [:token_url, :allowed_service_hosts, :allowed_file_hosts, :req]
  @refused_media [:media_too_large, :too_many_redirects, :invalid_media_redirect, :invalid_media_body]

  @doc false
  @spec invoke(atom(), Client.t() | term(), map(), keyword()) :: {:ok, map()} | {:error, term()}
  def invoke(operation, %Client{adapter: Adapter} = client, request, opts) do
    credentials = for {key, value} <- client.credentials, is_atom(key), do: {key, value}
    # Neither the config nor per-call options can replace a client credential,
    # under its own name or an alias that Auth.credential/2 would read first.
    protected = Enum.flat_map(credentials, fn {key, _value} -> Auth.credential_aliases(key) end)

    transport_opts =
      client.config
      |> Keyword.put(:transport, client.transport)
      |> Keyword.merge(Keyword.drop(opts, @config_only))
      |> Keyword.drop(protected)
      |> Keyword.merge(credentials)

    operation
    |> call(client, request.data, transport_opts)
    |> classify()
  end

  def invoke(_, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp call(:send_message, client, data, opts) do
    with {:ok, reference} <- ConversationRef.cast(data["room_id"], opts),
         activity <- activity(data["text"]),
         {:ok, raw} <- send(client, reference, data["reply_to_id"], activity, opts) do
      message(raw, data["room_id"], data["text"], "sent", nil)
    end
  end

  defp call(:edit_message, client, data, opts) do
    with {:ok, reference} <- ConversationRef.cast(data["room_id"], opts),
         {:ok, raw} <-
           client.transport.update_activity(
             reference,
             data["message_id"],
             activity(data["text"]),
             opts
           ) do
      message(raw, data["room_id"], data["text"], "updated", data["message_id"])
    end
  end

  defp call(:delete_message, client, data, opts) do
    with {:ok, reference} <- ConversationRef.cast(data["room_id"], opts),
         {:ok, _} <- client.transport.delete_activity(reference, data["message_id"], opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:start_typing, client, data, opts) do
    with {:ok, reference} <- ConversationRef.cast(data["room_id"], opts),
         {:ok, _} <- client.transport.send_activity(reference, %{"type" => "typing"}, opts) do
      {:ok, %{"acknowledged" => true}}
    end
  end

  defp call(:fetch_metadata, _client, data, opts) do
    with {:ok, reference} <- ConversationRef.cast(data["room_id"], opts) do
      {:ok,
       %{
         "id" => reference.conversation_id,
         "kind" => ConversationRef.kind(reference)
       }}
    end
  end

  defp call(:download_file, client, %{"resource_ref" => %{"kind" => "media", "id" => url}}, opts) do
    with {:ok, bytes} when is_binary(bytes) <- client.transport.download_media(url, opts) do
      {:ok, %{"content_base64" => Base.encode64(bytes)}}
    end
  end

  defp call(:download_file, _client, _data, _opts), do: {:error, {:not_attempted, :invalid_media_reference}}

  defp call(_, _, _, _), do: {:error, {:not_attempted, :unsupported}}

  defp send(client, reference, reply_to_id, activity, opts) when is_binary(reply_to_id),
    do: client.transport.reply_to_activity(reference, reply_to_id, activity, opts)

  defp send(client, reference, _, activity, opts),
    do: client.transport.send_activity(reference, activity, opts)

  defp activity(text), do: %{"type" => "message", "text" => text, "textFormat" => "plain"}

  defp message(raw, room_id, text, status, fallback_id) when is_map(raw) do
    result = %{
      "id" => identifier(raw["id"] || fallback_id),
      "room_id" => room_id,
      "text" => text,
      "status" => status
    }

    case Zoi.parse(Signal.Schemas.result(:message), result) do
      {:ok, checked} -> {:ok, checked}
      _ -> {:error, :invalid_provider_result}
    end
  end

  # Maps transport failures to the core outcome classes. A failure after the
  # request may have reached Microsoft leaves the outcome unknown.
  defp classify({:ok, _} = ok), do: ok
  defp classify({:error, reason}), do: {:error, failure(reason)}

  @unreached [:econnrefused, :nxdomain, :ehostunreach, :enetunreach]

  defp failure(:invalid_provider_result), do: :invalid_provider_result
  defp failure({class, _} = reason) when class == :not_attempted, do: reason
  defp failure({class, _, _} = reason) when class in [:rejected, :unknown], do: reason
  defp failure({:http_error, status, _body}), do: failure({:http_error, status})
  defp failure({:http_error, 401}), do: {:rejected, :unauthorized}
  defp failure({:http_error, 403}), do: {:rejected, :forbidden}
  defp failure({:http_error, 404}), do: {:rejected, :not_found}
  defp failure({:http_error, 429}), do: {:rejected, :rate_limited, %{retry_after_ms: 1000}}
  defp failure({:rate_limited, ms}), do: {:rejected, :rate_limited, %{retry_after_ms: ms}}
  defp failure({:http_error, status}) when status in 400..499, do: {:rejected, :provider_failure}
  defp failure({:http_error, _status}), do: {:unknown, :provider_failure, %{}}
  defp failure(%{__exception__: true, reason: :timeout}), do: {:unknown, :timeout, %{}}
  defp failure(:timeout), do: {:unknown, :timeout, %{}}

  # The request never reached the Bot Connector.
  defp failure(%{__exception__: true, reason: reason}) when reason in @unreached, do: {:not_attempted, reason}
  defp failure(reason) when reason in @before_io, do: {:not_attempted, reason}
  defp failure(reason) when reason in @refused_media, do: {:rejected, :provider_failure}
  defp failure(_reason), do: {:unknown, :provider_failure, %{}}

  defp identifier(nil), do: nil
  defp identifier(value), do: to_string(value)
end
