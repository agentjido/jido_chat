defmodule Jido.Chat.WhatsApp.Message do
  @moduledoc """
  Normalization helpers for Amarula messages.
  """

  unless Code.ensure_loaded?(Amarula.Address), do: @compile({:no_warn_undefined, Amarula.Address})

  @media_type_pattern ~r/^[a-z0-9!#$&^_.+-]+\/[a-z0-9!#$&^_.+-]+$/

  @doc "Converts an Amarula message into a plain payload map suitable for listener ingress."
  @spec to_payload(Amarula.Msg.t(), map()) :: map()
  def to_payload(msg, metadata \\ %{}) when is_struct(msg, Amarula.Msg) and is_map(metadata) do
    forwarded = msg.forwarded == true
    preview = normalize_content_value(msg.preview)

    %{
      id: msg.id,
      channel_jid: address_to_jid(msg.channel),
      from_jid: address_to_jid(msg.from),
      to_jid: address_to_jid(msg.to),
      from_me: msg.from_me == true,
      pushname: msg.pushname,
      timestamp: msg.timestamp,
      type: normalize_type(msg.type),
      content: normalize_content(msg.type, msg.content),
      text: text_for(msg.type, msg.content),
      quoted: normalize_quoted(msg.quoted),
      mentions: Enum.map(List.wrap(msg.mentions), &address_to_jid/1),
      forwarded: forwarded,
      preview: preview,
      metadata: Map.merge(%{source: :amarula, forwarded: forwarded, preview: preview}, metadata)
    }
  end

  @doc "Builds canonical incoming attrs from an Amarula message or normalized payload."
  @spec incoming_attrs(Amarula.Msg.t() | map()) :: {:ok, map()} | {:error, term()}
  def incoming_attrs(msg) when is_struct(msg, Amarula.Msg), do: msg |> to_payload() |> incoming_attrs()

  def incoming_attrs(payload) when is_map(payload) do
    channel_jid = payload |> map_get([:channel_jid, "channel_jid", :channel, "channel"]) |> address_to_jid()
    from_jid = payload |> map_get([:from_jid, "from_jid", :from, "from"]) |> address_to_jid()
    to_jid = payload |> map_get([:to_jid, "to_jid", :to, "to"]) |> address_to_jid()
    type = payload |> map_get([:type, "type"]) |> normalize_type()
    payload_metadata = payload |> map_get([:metadata, "metadata"]) |> normalize_metadata()

    cond do
      is_nil(channel_jid) ->
        {:error, :missing_channel}

      chat_type(channel_jid) == :unsupported ->
        {:error, :unsupported_chat_type}

      true ->
        chat_type = chat_type(channel_jid)
        aliases = normalize_jids(map_get(payload, [:account_jids, "account_jids"]))

        mentions =
          Enum.map(normalize_jids(map_get(payload, [:mentions, "mentions"])), &%{user_id: &1, is_self: &1 in aliases})

        from_me = truthy?(map_get(payload, [:from_me, "from_me"]))
        from_jid = from_jid || if(from_me, do: List.first(aliases) || "unknown")
        display_name = normalize_pushname(map_get(payload, [:pushname, "pushname"]))
        thread_id = reply_thread_id(map_get(payload, [:quoted, "quoted"]), channel_jid)

        {:ok,
         %{
           external_room_id: channel_jid,
           external_user_id: from_jid,
           author: author(from_jid, from_me, display_name),
           mentions: mentions,
           was_mentioned: Enum.any?(mentions, & &1.is_self),
           text: map_get(payload, [:text, "text"]) || text_for(type, map_get(payload, [:content, "content"])),
           media: media_for(type, map_get(payload, [:content, "content"])),
           username: from_jid,
           display_name: display_name,
           external_message_id: map_get(payload, [:id, "id"]),
           timestamp: normalize_timestamp(map_get(payload, [:timestamp, "timestamp"])),
           chat_type: chat_type,
           chat_title: nil,
           external_thread_id: thread_id,
           delivery_external_room_id: channel_jid,
           channel_meta: %{
             adapter_name: :whatsapp,
             external_room_id: channel_jid,
             external_thread_id: thread_id,
             delivery_external_room_id: channel_jid,
             chat_type: chat_type,
             chat_title: nil,
             is_dm: chat_type == :dm,
             metadata: %{to_jid: to_jid}
           },
           raw: payload,
           metadata: %{
             history: map_get(payload_metadata, [:history, "history"]) == true,
             profile: map_get(payload_metadata, [:profile, "profile"]),
             from_me: truthy?(map_get(payload, [:from_me, "from_me"])),
             message_type: type,
             to_jid: to_jid,
             forwarded:
               truthy?(
                 map_get(payload, [:forwarded, "forwarded"]) || map_get(payload_metadata, [:forwarded, "forwarded"])
               ),
             preview: map_get(payload, [:preview, "preview"]) || map_get(payload_metadata, [:preview, "preview"])
           }
         }}
    end
  end

  @doc "Builds a canonical reaction event from a normalized Amarula reaction payload."
  @spec reaction_event(map()) :: {:ok, map()} | {:error, term()}
  def reaction_event(payload) when is_map(payload) do
    content = map_get(payload, [:content, "content"]) || %{}
    key = map_get(content, [:key, "key"])
    {channel_jid, message_id} = reaction_key(key, payload)
    emoji = map_get(content, [:emoji, "emoji"]) || ""

    if is_nil(channel_jid) or is_nil(message_id) do
      {:error, :missing_reaction_target}
    else
      {:ok,
       %{
         thread_id: thread_id(channel_jid),
         channel_id: channel_jid,
         message_id: to_string(message_id),
         emoji: emoji,
         added: emoji != "",
         user: reaction_user(payload),
         raw: payload,
         metadata: %{from_me: truthy?(map_get(payload, [:from_me, "from_me"]))}
       }}
    end
  end

  @doc "Returns a stable Jido thread id for a WhatsApp chat JID."
  @spec thread_id(String.t() | nil) :: String.t() | nil
  def thread_id(nil), do: nil
  def thread_id(jid), do: "whatsapp:#{jid}"

  @doc "Returns the chat-scoped routing key for an immediate reply target."
  @spec thread_id(String.t(), String.t() | nil) :: String.t()
  def thread_id(jid, nil), do: thread_id(jid)
  def thread_id(jid, target), do: "whatsapp:#{jid}:#{target}"

  @doc "Converts an Amarula address, normalized address map, or JID string to a JID string."
  @spec address_to_jid(term()) :: String.t() | nil
  def address_to_jid(nil), do: nil
  def address_to_jid(""), do: nil
  def address_to_jid(jid) when is_binary(jid), do: jid

  def address_to_jid(address) when is_struct(address, Amarula.Address) do
    case Amarula.Address.to_jid(address) do
      {:ok, jid} -> jid
      {:error, _reason} -> nil
    end
  end

  def address_to_jid(%{} = address) do
    user = map_get(address, [:user, "user"])
    kind = address |> map_get([:kind, "kind"]) |> normalize_kind()
    device = map_get(address, [:device, "device"])

    cond do
      is_nil(user) or user == "" or is_nil(kind) ->
        nil

      is_nil(device) ->
        "#{user}@#{server_for(kind)}"

      true ->
        "#{user}:#{device}@#{server_for(kind)}"
    end
  end

  def address_to_jid(_), do: nil

  defp normalize_content(:text, content) when is_binary(content), do: content
  defp normalize_content("text", content) when is_binary(content), do: content

  defp normalize_content(_type, %_{} = struct),
    do: struct |> Map.from_struct() |> normalize_content_map()

  defp normalize_content(_type, content) when is_map(content), do: normalize_content_map(content)
  defp normalize_content(_type, content), do: content

  defp normalize_content_map(map) when is_map(map) do
    Map.new(map, fn {key, value} -> {key, normalize_content_value(value)} end)
  end

  defp normalize_content_value(address) when is_struct(address, Amarula.Address), do: address_to_jid(address)

  defp normalize_content_value(%_{} = struct),
    do: struct |> Map.from_struct() |> normalize_content_map()

  defp normalize_content_value({jid, id}), do: %{jid: address_to_jid(jid), id: id}

  defp normalize_content_value({jid, id, from_me}),
    do: %{jid: address_to_jid(jid), id: id, from_me: from_me}

  defp normalize_content_value({jid, id, from_me, participant}),
    do: %{jid: address_to_jid(jid), id: id, from_me: from_me, participant: address_to_jid(participant)}

  defp normalize_content_value(value) when is_map(value), do: normalize_content_map(value)
  defp normalize_content_value(value) when is_list(value), do: Enum.map(value, &normalize_content_value/1)
  defp normalize_content_value(value), do: value

  defp normalize_quoted(nil), do: nil

  defp normalize_quoted(quoted) when is_map(quoted) do
    %{
      id: map_get(quoted, [:id, "id"]),
      from_jid: quoted |> map_get([:from, "from"]) |> address_to_jid(),
      channel_jid: quoted |> map_get([:channel, "channel"]) |> address_to_jid()
    }
  end

  defp text_for(type, content) when type in [:text, "text"] and is_binary(content), do: content

  defp text_for(type, content) when type in [:media, "media"] and is_map(content),
    do: map_get(content, [:caption, "caption"])

  defp text_for(type, content) when type in [:edit, "edit"] and is_map(content),
    do: map_get(content, [:text, "text"])

  defp text_for(_type, _content), do: nil

  defp media_for(type, content) when type in [:media, "media"] and is_map(content) do
    kind = content |> map_get([:kind, "kind"]) |> media_kind()

    [
      %{
        kind: kind,
        audio_role: audio_role(kind, Map.get(content, :ptt, Map.get(content, "ptt"))),
        media_type:
          content
          |> map_get([:mimetype, "mimetype", :media_type, "media_type"])
          |> normalize_media_type(),
        filename: map_get(content, [:file_name, "file_name", :filename, "filename"]),
        size_bytes: map_get(content, [:file_length, "file_length", :size_bytes, "size_bytes"]),
        width: map_get(content, [:width, "width"]),
        height: map_get(content, [:height, "height"]),
        duration: map_get(content, [:seconds, "seconds", :duration, "duration"]),
        metadata: content
      }
    ]
  end

  defp media_for(_type, _content), do: []

  # WhatsApp marks a recorded voice note with ptt ("push to talk").
  defp audio_role(:audio, true), do: :voice_note
  defp audio_role(:audio, false), do: :audio_file
  defp audio_role(_kind, _ptt), do: nil

  defp media_kind(:document), do: :file
  defp media_kind("document"), do: :file
  defp media_kind(:sticker), do: :image
  defp media_kind("sticker"), do: :image
  defp media_kind(kind) when kind in [:image, :audio, :video, :file], do: kind
  defp media_kind("image"), do: :image
  defp media_kind("audio"), do: :audio
  defp media_kind("video"), do: :video
  defp media_kind("file"), do: :file
  defp media_kind(_), do: :file

  defp normalize_media_type(value) when is_binary(value) do
    trimmed = String.trim(value)

    if Regex.match?(@media_type_pattern, canonical_media_type(trimmed)),
      do: trimmed,
      else: nil
  end

  defp normalize_media_type(_value), do: nil

  defp canonical_media_type(value) do
    value
    |> String.split(";", parts: 2)
    |> hd()
    |> String.trim()
    |> String.downcase()
  end

  defp reply_thread_id(quoted, room) when is_map(quoted) do
    id = map_get(quoted, [:id, "id"])
    channel = map_get(quoted, [:channel_jid, "channel_jid", :channel, "channel"])

    if is_binary(id) and byte_size(id) <= 255 and String.valid?(id) and
         String.trim(id) != "" and (is_nil(channel) or address_to_jid(channel) == room) do
      id
    end
  end

  defp reply_thread_id(_, _), do: nil

  defp reaction_key(%{jid: jid, id: id}, _payload), do: {address_to_jid(jid), id}
  defp reaction_key(%{"jid" => jid, "id" => id}, _payload), do: {address_to_jid(jid), id}
  defp reaction_key({jid, id}, _payload), do: {address_to_jid(jid), id}
  defp reaction_key({jid, id, _from_me}, _payload), do: {address_to_jid(jid), id}
  defp reaction_key({jid, id, _from_me, _participant}, _payload), do: {address_to_jid(jid), id}

  defp reaction_key(_key, _payload), do: {nil, nil}

  defp reaction_user(payload) do
    user_id = map_get(payload, [:from_jid, "from_jid"]) || "unknown"
    %{user_id: user_id, user_name: user_id}
  end

  defp normalize_type(type) when type in [:text, "text"], do: :text
  defp normalize_type(type) when type in [:media, "media"], do: :media
  defp normalize_type(type) when type in [:edit, "edit"], do: :edit
  defp normalize_type(type) when type in [:revoke, "revoke"], do: :revoke
  defp normalize_type(type) when type in [:reaction, "reaction"], do: :reaction
  defp normalize_type(_), do: :other

  defp normalize_kind(kind) when kind in [:pn, "pn"], do: :pn
  defp normalize_kind(kind) when kind in [:lid, "lid"], do: :lid
  defp normalize_kind(kind) when kind in [:group, "group"], do: :group
  defp normalize_kind(_), do: nil

  defp server_for(:pn), do: "s.whatsapp.net"
  defp server_for(:lid), do: "lid"
  defp server_for(:group), do: "g.us"

  defp chat_type(jid) when is_binary(jid) do
    cond do
      String.ends_with?(jid, "@g.us") -> :group
      String.ends_with?(jid, ["@s.whatsapp.net", "@lid"]) -> :dm
      true -> :unsupported
    end
  end

  @doc "Normalizes an identity JID by removing its device suffix."
  @spec identity_jid(term()) :: String.t() | nil
  def identity_jid(value) do
    case address_to_jid(value) do
      nil -> nil
      jid -> Regex.replace(~r/:[0-9]+@/, jid, "@")
    end
  end

  @doc "Normalizes and deduplicates JID aliases using the same identity rules as mentions."
  @spec normalize_jids(term()) :: [String.t()]
  def normalize_jids(values),
    do: values |> List.wrap() |> Enum.map(&identity_jid/1) |> Enum.reject(&is_nil/1) |> Enum.uniq()

  defp author(nil, _self, _name), do: nil
  defp author(jid, is_self, name), do: %{user_id: jid, user_name: jid, full_name: name, is_me: is_self}

  defp normalize_pushname(name) when is_binary(name) do
    case String.trim(name) do
      name when name in ["", "~"] -> nil
      name -> name
    end
  end

  defp normalize_pushname(_), do: nil

  defp normalize_timestamp(nil), do: nil
  defp normalize_timestamp(value) when is_integer(value), do: value

  defp normalize_timestamp(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> int
      _ -> value
    end
  end

  defp normalize_timestamp(value), do: value

  defp normalize_metadata(%{} = metadata), do: metadata
  defp normalize_metadata(_), do: %{}

  defp truthy?(value) when value in [true, "true", "1", 1], do: true
  defp truthy?(_), do: false

  defp map_get(map, keys) when is_map(map) and is_list(keys) do
    Enum.find_value(keys, fn key -> Map.get(map, key) end)
  end

  defp map_get(_other, _keys), do: nil
end
