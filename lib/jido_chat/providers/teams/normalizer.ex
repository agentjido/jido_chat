defmodule Jido.Chat.Teams.Normalizer do
  @moduledoc false

  alias Jido.Chat.{Client, Delivery}

  alias Jido.Chat.Signal.{
    Identity,
    MembershipChanged,
    MessageDeleted,
    MessageReceived,
    MessageUpdated,
    NormalizationFailed,
    Policy,
    ReactionAdded,
    ReactionRemoved
  }

  alias Jido.Chat.Teams.ConversationRef

  @max_room_bytes 2_048

  @media_extensions %{
    ".aac" => "audio",
    ".avi" => "video",
    ".avif" => "image",
    ".bmp" => "image",
    ".flac" => "audio",
    ".gif" => "image",
    ".heic" => "image",
    ".heif" => "image",
    ".jpeg" => "image",
    ".jpg" => "image",
    ".m4a" => "audio",
    ".m4v" => "video",
    ".mkv" => "video",
    ".mov" => "video",
    ".mp3" => "audio",
    ".mp4" => "video",
    ".ogg" => "audio",
    ".png" => "image",
    ".svg" => "image",
    ".tif" => "image",
    ".tiff" => "image",
    ".wav" => "audio",
    ".webm" => "video",
    ".webp" => "image"
  }

  @doc false
  @spec normalize(Client.t() | term(), term()) :: {:ok, Delivery.t()} | {:error, term()}
  def normalize(%Client{} = client, input) when is_map(input) or is_list(input) do
    items = if is_list(input), do: input, else: [input]
    delivery_id = "teams:" <> digest({client.id, items})

    signals =
      items
      |> Enum.with_index()
      |> Enum.flat_map(fn {item, index} ->
        map_item(%{client: client, delivery_id: delivery_id, item: item, index: index})
      end)

    Delivery.new(client, delivery_id, signals)
  end

  def normalize(_, _), do: Policy.error(:invalid_delivery)

  # Each item yields its facts, or one NormalizationFailed fact. Malformed
  # fields are detected by the readers below instead of rescued.
  defp map_item(%{item: activity} = c) when is_map(activity) do
    case value(activity, "type") do
      "message" -> message(c, MessageReceived)
      "messageUpdate" -> message(c, MessageUpdated)
      "messageDelete" -> deleted(c)
      "messageReaction" -> reactions(c)
      "conversationUpdate" -> membership(c)
      _other -> [failure(c, "unsupported_item")]
    end
  end

  defp map_item(c), do: [failure(c, "invalid_item")]

  defp message(%{item: activity} = c, definition) do
    with {:ok, reference, room} <- room(activity),
         id when is_binary(id) <- identifier(value(activity, "id")),
         sender when is_binary(sender) <- sender_id(activity),
         {:ok, media} <- media(c.client, value(activity, "attachments")) do
      data =
        %{
          "room_id" => room,
          "message_id" => id,
          "sender" => %{"id" => sender} |> optional("display_name", path(activity, ["from", "name"])),
          "text" => value(activity, "text") || ""
        }
        |> optional("timestamp", value(activity, "timestamp") || value(activity, "localTimestamp"))
        |> optional("media", if(media != [], do: media))
        |> received_fields(definition, reference, activity)

      facts(c, [{definition, room, data, nil}])
    else
      _invalid -> [failure(c, "invalid_item")]
    end
  end

  # MessageUpdated has no reply or conversation kind fields.
  defp received_fields(data, MessageReceived, reference, activity) do
    data
    |> Map.put("conversation_kind", ConversationRef.kind(reference))
    |> optional("reply_to_id", identifier(value(activity, "replyToId")))
  end

  defp received_fields(data, _definition, _reference, _activity), do: data

  defp deleted(%{item: activity} = c) do
    with {:ok, _reference, room} <- room(activity),
         id when is_binary(id) <- identifier(value(activity, "id")) do
      data =
        %{"room_id" => room, "message_id" => id}
        |> optional("actor_id", sender_id(activity))
        |> optional("timestamp", value(activity, "timestamp") || value(activity, "localTimestamp"))

      facts(c, [{MessageDeleted, room, data, nil}])
    else
      _invalid -> [failure(c, "invalid_item")]
    end
  end

  defp reactions(%{item: activity} = c) do
    with {:ok, _reference, room} <- room(activity),
         message_id when is_binary(message_id) <- identifier(value(activity, "replyToId")),
         actor when is_binary(actor) <- sender_id(activity),
         {:ok, added} <- reaction_types(value(activity, "reactionsAdded")),
         {:ok, removed} <- reaction_types(value(activity, "reactionsRemoved")),
         [_ | _] = changes <-
           Enum.map(added, &{ReactionAdded, "added", &1}) ++
             Enum.map(removed, &{ReactionRemoved, "removed", &1}) do
      changes
      |> Enum.with_index()
      |> Enum.map(fn {{definition, change, reaction}, ordinal} ->
        data = %{"room_id" => room, "message_id" => message_id, "actor_id" => actor, "reaction" => reaction}
        {definition, room, data, "#{change}:#{ordinal}"}
      end)
      |> then(&facts(c, &1))
    else
      _invalid -> [failure(c, "invalid_item")]
    end
  end

  defp reaction_types(nil), do: {:ok, []}

  defp reaction_types(reactions) when is_list(reactions) do
    types = Enum.map(reactions, &value(&1, "type"))
    if Enum.all?(types, &present?/1), do: {:ok, types}, else: :error
  end

  defp reaction_types(_reactions), do: :error

  defp membership(%{item: activity} = c) do
    with {:ok, _reference, room} <- room(activity),
         {:ok, added} <- members(value(activity, "membersAdded")),
         {:ok, removed} <- members(value(activity, "membersRemoved")) do
      actor = sender_id(activity)
      bot_id = identifier(path(activity, ["recipient", "id"]))

      changes =
        Enum.map(added, &{:joined, &1}) ++ Enum.map(removed, &{:removed, &1})

      changes
      |> Enum.with_index()
      |> Enum.map(fn {{change, member}, ordinal} ->
        data = membership_data(change, member, room, actor, bot_id)
        {MembershipChanged, room, data, "member:#{ordinal}"}
      end)
      |> membership_facts(c)
    else
      _invalid -> [failure(c, "invalid_item")]
    end
  end

  # A conversationUpdate without member changes (a rename, for example) has
  # no core fact.
  defp membership_facts([], c), do: [failure(c, "unsupported_item")]
  defp membership_facts(changes, c), do: facts(c, changes)

  defp members(nil), do: {:ok, []}

  defp members(members) when is_list(members) do
    ids = Enum.map(members, &{member_id(&1), identifier(value(&1, "id"))})
    if Enum.all?(ids, fn {id, _raw} -> is_binary(id) end), do: {:ok, ids}, else: :error
  end

  defp members(_members), do: :error

  defp member_id(member), do: identifier(value(member, "aadObjectId") || value(member, "id"))

  defp membership_data(:joined, {participant, raw_id}, room, actor, bot_id) do
    %{
      "room_id" => room,
      "participant_id" => participant,
      "actor_id" => actor,
      "bot_self" => raw_id == bot_id,
      "transition" => "joined",
      "evidence" => "explicit_join",
      "previous" => nil,
      "current" => %{"status" => "member", "is_member" => true}
    }
  end

  # Teams reports a leave and a removal the same way; the sender tells them apart.
  defp membership_data(:removed, {participant, raw_id}, room, actor, bot_id) do
    {transition, evidence} =
      if actor == participant, do: {"left", "explicit_leave"}, else: {"removed", "explicit_remove"}

    %{
      "room_id" => room,
      "participant_id" => participant,
      "actor_id" => actor,
      "bot_self" => raw_id == bot_id,
      "transition" => transition,
      "evidence" => evidence,
      "previous" => nil,
      "current" => %{"status" => transition, "is_member" => false}
    }
  end

  defp media(_client, nil), do: {:ok, []}

  defp media(client, attachments) when is_list(attachments) do
    {:ok, Enum.flat_map(attachments, &attachment(client, &1))}
  end

  defp media(_client, _attachments), do: :error

  # Cards and inline HTML have no file. A personal-chat file carries a
  # pre-authenticated `content.downloadUrl`; `contentUrl` is then the
  # SharePoint page. Inline images carry only `contentUrl`.
  defp attachment(client, attachment) when is_map(attachment) do
    content_type = text(value(attachment, "contentType"))
    name = text(value(attachment, "name"))
    url = text(path(attachment, ["content", "downloadUrl"])) || text(value(attachment, "contentUrl"))

    if is_nil(url) or card?(content_type) do
      []
    else
      media_type = if content_type && not vendor_type?(content_type), do: content_type

      [
        %{
          "kind" => media_kind(media_type, name, url),
          "resource_ref" => %{"client_id" => client.id, "kind" => "media", "id" => url}
        }
        |> optional("name", name)
        |> optional("media_type", media_type)
      ]
    end
  end

  defp attachment(_client, _attachment), do: []

  defp card?(nil), do: false
  defp card?(type), do: String.starts_with?(String.downcase(type), "application/vnd.microsoft.card.")

  defp vendor_type?(type), do: String.starts_with?(String.downcase(type), "application/vnd.microsoft.")

  defp media_kind(media_type, name, url) do
    case media_type && media_type |> String.downcase() |> String.split("/", parts: 2) do
      [kind, _subtype] when kind in ["image", "audio", "video"] -> kind
      _other -> extension_kind(name) || extension_kind(URI.parse(url).path) || "file"
    end
  end

  defp extension_kind(nil), do: nil
  defp extension_kind(path), do: Map.get(@media_extensions, path |> Path.extname() |> String.downcase())

  defp room(activity) do
    with {:ok, reference} <- reference(activity), do: {:ok, reference, ConversationRef.encode(reference)}
  end

  # The sender is part of the room only in a personal chat, so every member
  # of a group chat or channel shares one room ID.
  defp reference(activity) do
    scope = path(activity, ["conversation", "conversationType"])

    ConversationRef.cast(%{
      conversation_id: path(activity, ["conversation", "id"]),
      service_url: value(activity, "serviceUrl"),
      tenant_id: path(activity, ["channelData", "tenant", "id"]),
      team_id: path(activity, ["channelData", "team", "id"]),
      channel_id: path(activity, ["channelData", "channel", "id"]),
      scope: scope,
      bot_id: path(activity, ["recipient", "id"]),
      user_id: if(scope == "personal", do: sender_id(activity))
    })
  end

  defp facts(c, specs) do
    Enum.reduce_while(specs, [], fn {definition, room, data, suffix}, acc ->
      item_id = item_id(c.item) <> if(suffix, do: ":" <> suffix, else: "")
      data = Map.merge(data, %{"item_id" => item_id, "delivery_id" => c.delivery_id})

      with true <- subject_room?(room),
           {:ok, signal} <- Policy.new(definition, data, signal_options(c.client, room)) do
        {:cont, [signal | acc]}
      else
        _invalid -> {:halt, :invalid}
      end
    end)
    |> case do
      :invalid -> [failure(c, "invalid_item")]
      signals -> Enum.reverse(signals)
    end
  end

  defp failure(c, code) do
    data = %{
      "item_id" => item_id(c.item),
      "delivery_id" => c.delivery_id,
      "code" => code,
      "item_index" => c.index,
      "provider_kind" => "bot_activity"
    }

    {:ok, signal} = Policy.new(NormalizationFailed, data, signal_options(c.client, nil))
    signal
  end

  defp signal_options(client, nil), do: [source: client.source]

  defp signal_options(client, room),
    do: [source: client.source, subject: Identity.conversation_subject(client.id, room)]

  # A Room ID must be a valid conversation subject key: non-empty UTF-8 within 2,048 bytes.
  defp subject_room?(nil), do: true

  defp subject_room?(room),
    do: is_binary(room) and byte_size(room) in 1..@max_room_bytes and String.valid?(room)

  defp item_id(item), do: "teams:item:" <> digest(item)

  defp sender_id(activity) do
    identifier(path(activity, ["from", "aadObjectId"]) || path(activity, ["from", "id"]))
  end

  # Returns nil for a missing value and :malformed when a parent is not a map.
  defp path(value, []), do: value
  defp path(nil, _keys), do: nil
  defp path(map, [key | rest]) when is_map(map), do: map |> value(key) |> path(rest)
  defp path(_value, _keys), do: :malformed

  defp identifier(value) when is_binary(value) and value != "", do: value
  defp identifier(value) when is_integer(value), do: Integer.to_string(value)
  defp identifier(_value), do: nil

  defp text(value) when is_binary(value), do: if(String.trim(value) == "", do: nil, else: value)
  defp text(_value), do: nil

  defp present?(value), do: is_binary(value) and value != ""

  defp value(map, key) when is_map(map) and not is_struct(map) do
    Map.get(map, key) ||
      Enum.find_value(map, fn
        {atom, item} when is_atom(atom) -> if Atom.to_string(atom) == key, do: item
        _ -> nil
      end)
  end

  defp value(_, _), do: nil
  defp optional(map, _key, nil), do: map
  defp optional(map, key, value), do: Map.put(map, key, value)

  defp digest(value) do
    :crypto.hash(:sha256, :erlang.term_to_binary(value, [:deterministic]))
    |> Base.url_encode64(padding: false)
  end
end
