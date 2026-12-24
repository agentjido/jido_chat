defmodule Jido.Chat.Discord.Normalizer do
  @moduledoc false
  alias Jido.Chat.Signal

  @doc "Convert private provider input to a scoped public delivery."
  @spec normalize(Jido.Chat.Client.t(), term()) ::
          {:ok, Jido.Chat.Delivery.t()} | {:error, Jido.Chat.Errors.Contract.t()}
  def normalize(client, input) do
    items = if is_list(input), do: input, else: [input]
    delivery = "discord:" <> digest({client.id, items})
    context = %{client: client, delivery: delivery}

    items
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {item, index}, {:ok, acc} ->
      {kind, payload} = unpack(item)
      item_id = "discord:#{kind}:" <> digest(item)

      case safe_map_item(context, kind, payload, item_id) do
        {:ok, facts} ->
          {:cont, {:ok, acc ++ List.wrap(facts)}}

        _ ->
          case fact(context, Signal.NormalizationFailed, item_id, %{
                 "code" => "invalid_item",
                 "provider_kind" => kind,
                 "item_index" => index,
                 "room_id" => id(payload, "channel_id")
               }) do
            {:ok, failure} -> {:cont, {:ok, acc ++ [failure]}}
            error -> {:halt, error}
          end
      end
    end)
    |> case do
      {:ok, facts} -> Jido.Chat.Delivery.new(client, delivery, facts)
      error -> error
    end
  rescue
    _ -> Signal.Policy.error(:invalid_delivery)
  end

  defp unpack({kind, payload, _}), do: unpack({kind, payload})
  defp unpack({kind, {_, payload}}), do: unpack({kind, payload})
  defp unpack({kind, payload}), do: {kind |> to_string() |> String.upcase(), payload}

  defp unpack(%{} = input) do
    unpack(
      {field(input, "t") || field(input, "event") || "MESSAGE_CREATE",
       field(input, "d") || field(input, "payload") || input}
    )
  end

  defp unpack(_), do: {"invalid", nil}

  defp safe_map_item(context, kind, payload, item_id) do
    map_item(context, kind, payload, item_id)
  rescue
    _ -> {:error, :invalid_item}
  end

  defp map_item(c, "MESSAGE_CREATE", p, item) when is_map(p) do
    with {:ok, message} <- message(c.client, p, "received") do
      data =
        message
        |> Map.drop(["id", "status"])
        |> Map.put("message_id", message["id"])
        |> Map.put("text", message["text"] || "")
        |> Map.put("sender", actor(c.client, field(p, "author")))
        |> Map.put("reply_context", reply_context(c.client, p, message["reply_to_id"]))
        |> Map.put("mentions", Enum.map(field(p, "mentions") || [], &id(&1, "id")))
        |> Map.put("mentioned", Enum.any?(field(p, "mentions") || [], &(id(&1, "id") == bot_id(c.client))))
        |> Map.put(
          "conversation_kind",
          if(field(p, "guild_id"), do: if(thread_id(p), do: "thread", else: "channel"), else: "direct")
        )

      fact(c, Signal.MessageReceived, item, data)
    end
  end

  defp map_item(c, "MESSAGE_UPDATE", p, item) when is_map(p) do
    data = %{
      "room_id" => room(p),
      "thread_id" => thread_id(p),
      "message_id" => id(p, "id"),
      "text" => field(p, "content"),
      "timestamp" => time(field(p, "edited_timestamp"))
    }

    data = if field(p, "author"), do: Map.put(data, "sender", actor(c.client, field(p, "author"))), else: data
    data = if field(p, "attachments"), do: Map.put(data, "media", media(c.client, p)), else: data
    fact(c, Signal.MessageUpdated, item, data)
  end

  defp map_item(c, "MESSAGE_DELETE", p, item),
    do:
      fact(c, Signal.MessageDeleted, item, %{
        "room_id" => room(p),
        "thread_id" => thread_id(p),
        "message_id" => id(p, "id")
      })

  defp map_item(c, kind, p, item) when kind in ["MESSAGE_REACTION_ADD", "MESSAGE_REACTION_REMOVE"] do
    emoji = field(p, "emoji")
    reaction = if id(emoji, "id"), do: "#{field(emoji, "name")}:#{id(emoji, "id")}", else: field(emoji, "name")
    definition = if kind == "MESSAGE_REACTION_ADD", do: Signal.ReactionAdded, else: Signal.ReactionRemoved

    fact(c, definition, item, %{
      "room_id" => room(p),
      "thread_id" => thread_id(p),
      "message_id" => id(p, "message_id"),
      "actor_id" => id(p, "user_id"),
      "reaction" => reaction
    })
  end

  defp map_item(c, "THREAD_CREATE", p, item),
    do:
      fact(c, Signal.ThreadStarted, item, %{
        "room_id" => id(p, "parent_id"),
        "thread_id" => id(p, "id"),
        "name" => field(p, "name"),
        "actor_id" => id(p, "owner_id")
      })

  defp map_item(c, "INTERACTION_CREATE", p, item) do
    d = field(p, "data") || %{}
    user = field(p, "user") || field(field(p, "member"), "user")

    base = %{
      "room_id" => room(p),
      "thread_id" => thread_id(p),
      "interaction_id" => id(p, "id"),
      "actor_id" => id(user, "id")
    }

    case field(p, "type") do
      1 ->
        {:ok, []}

      2 ->
        fact(
          c,
          Signal.SlashCommandReceived,
          item,
          Map.merge(base, %{
            "command" => "/" <> to_string(field(d, "name")),
            "text" => Enum.map_join(field(d, "options") || [], " ", &to_string(field(&1, "value")))
          })
        )

      3 ->
        values = field(d, "values") || []

        fact(
          c,
          Signal.ActionReceived,
          item,
          Map.merge(base, %{
            "action_id" => field(d, "custom_id"),
            "value" => List.first(values),
            "values" => %{to_string(field(d, "custom_id")) => values},
            "message_id" => id(field(p, "message"), "id")
          })
        )

      5 ->
        values =
          for row <- field(d, "components") || [],
              f <- field(row, "components") || [],
              into: %{},
              do: {field(f, "custom_id"), field(f, "value")}

        fact(
          c,
          Signal.ModalSubmitted,
          item,
          # The core ModalSubmitted schema has no thread_id.
          base
          |> Map.delete("thread_id")
          |> Map.merge(%{"view_id" => id(p, "id"), "callback_id" => field(d, "custom_id"), "values" => values})
        )

      _ ->
        {:error, :unsupported}
    end
  end

  defp map_item(_, _, _, _), do: {:error, :unsupported}

  defp fact(c, definition, item, data) do
    room = data["room_id"]
    subject = if is_binary(room) and room != "", do: Signal.Identity.conversation_subject(c.client.id, room)

    Signal.Policy.new(definition, data |> compact() |> Map.merge(%{"item_id" => item, "delivery_id" => c.delivery}),
      id: item,
      source: c.client.source,
      subject: subject
    )
  end

  @doc "Project and validate a public message result."
  @spec message(Jido.Chat.Client.t(), map(), String.t()) :: {:ok, map()} | {:error, [Zoi.Error.t()]}
  def message(client, p, status) do
    result =
      %{
        "id" => id(p, "id"),
        "room_id" => id(p, "parent_id") || id(p, "channel_id"),
        "thread_id" => if(id(p, "parent_id"), do: id(p, "channel_id")),
        "text" => field(p, "content"),
        "status" => status,
        "timestamp" => time(field(p, "timestamp")),
        "reply_to_id" => reply_to_id(p),
        "media" => media(client, p)
      }
      |> compact()

    Zoi.parse(Signal.Schemas.result(:message), result)
  end

  # Only a type 19 reply in the same channel is a reply. Forwards and
  # crossposts also carry a message_reference, to another channel's message.
  # Flags 2 and 16_384 are IS_CROSSPOST and HAS_SNAPSHOT.
  defp reply_to_id(p) do
    reference = field(p, "message_reference")
    flags = field(p, "flags")

    if field(p, "type") == 19 and not (is_integer(flags) and Bitwise.band(flags, 2 + 16_384) != 0) and
         field(reference, "type") in [nil, 0] and same_place?(reference, p),
       do: id(reference, "message_id")
  end

  # Trust the referenced message only when it is the reply target in the same place.
  defp reply_context(_client, _p, nil), do: nil

  defp reply_context(client, p, reply_to_id) do
    referenced = field(p, "referenced_message")

    if is_map(referenced) and id(referenced, "id") == reply_to_id and same_place?(referenced, p) and
         same_place?(referenced, field(p, "message_reference")) do
      author = field(referenced, "author")
      referenced = Map.put_new(referenced, "channel_id", id(p, "channel_id"))

      compact(%{
        "message_id" => reply_to_id,
        "text" => field(referenced, "content"),
        "sender" => if(id(author, "id"), do: actor(client, author)),
        "media" => if(field(referenced, "attachments") not in [nil, []], do: media(client, referenced))
      })
    end
  end

  defp same_place?(left, right), do: same_id?(left, right, "channel_id") and same_id?(left, right, "guild_id")

  defp same_id?(left, right, key),
    do: is_nil(id(left, key)) or is_nil(id(right, key)) or id(left, key) == id(right, key)

  # Flag 8_192 is IS_VOICE_MESSAGE; any other audio attachment is an uploaded file.
  defp media(client, p) do
    flags = field(p, "flags")
    audio_role = if is_integer(flags) and Bitwise.band(flags, 8_192) != 0, do: "voice_note", else: "audio_file"

    Enum.map(field(p, "attachments") || [], fn a ->
      true = is_binary(id(a, "id"))
      type = field(a, "content_type")

      kind =
        cond do
          is_binary(type) and String.starts_with?(type, "image/") -> "image"
          is_binary(type) and String.starts_with?(type, "audio/") -> "audio"
          is_binary(type) and String.starts_with?(type, "video/") -> "video"
          true -> "file"
        end

      %{
        "kind" => kind,
        "name" => field(a, "filename"),
        "width" => field(a, "width"),
        "height" => field(a, "height"),
        "media_type" => type,
        "audio_role" => if(kind == "audio", do: audio_role),
        "resource_ref" => %{
          "client_id" => client.id,
          "kind" => "media",
          "id" => "discord://attachment/#{id(p, "channel_id")}/#{id(p, "id")}/#{id(a, "id")}"
        }
      }
      |> compact()
    end)
  end

  defp actor(client, p),
    do:
      compact(%{
        "id" => id(p, "id"),
        "username" => field(p, "username"),
        "display_name" => field(p, "global_name") || field(p, "username"),
        "is_bot" => field(p, "bot") == true,
        "is_self" => id(p, "id") == bot_id(client)
      })

  @doc "Return the public room ID: a known thread's parent channel, otherwise the channel."
  @spec room(term()) :: String.t() | nil
  def room(p), do: id(p, "parent_id") || id(p, "channel_id")
  defp thread_id(p), do: if(id(p, "parent_id"), do: id(p, "channel_id"))
  defp bot_id(client), do: client.config[:bot_id]

  @doc "Read a provider field from atom or string keys."
  @spec field(term(), String.t()) :: term()
  def field(p, key) when is_map(p) do
    case Map.fetch(p, key) do
      {:ok, value} -> value
      :error -> Enum.find_value(p, fn {k, v} -> if is_atom(k) and Atom.to_string(k) == key, do: v end)
    end
  end

  def field(_, _), do: nil
  @doc "Read a provider identifier as a string."
  @spec id(term(), String.t()) :: String.t() | nil
  def id(p, key), do: identifier(field(p, key))
  @doc "Convert a provider identifier to a string."
  @spec identifier(term()) :: String.t() | nil
  def identifier(nil), do: nil
  def identifier(value), do: to_string(value)
  @doc "Remove absent fields from a public projection."
  @spec compact(map()) :: map()
  def compact(map), do: Map.reject(map, fn {_, value} -> is_nil(value) end)
  defp time(%DateTime{} = value), do: DateTime.to_iso8601(value)
  defp time(value) when is_binary(value), do: value
  defp time(_), do: nil
  defp digest(value), do: :crypto.hash(:sha256, :erlang.term_to_binary(value)) |> Base.url_encode64(padding: false)
end
