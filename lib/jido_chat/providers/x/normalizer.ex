defmodule Jido.Chat.X.Normalizer do
  @moduledoc false

  import Jido.Chat.X.Fields

  alias Jido.Chat.{Client, Delivery}
  alias Jido.Chat.Signal.{Identity, MessageReceived, NormalizationFailed, Policy}
  alias Jido.Chat.X.Media

  @doc false
  @spec normalize(Client.t() | term(), term()) ::
          {:ok, Delivery.t()} | {:error, Jido.Chat.Errors.Contract.t()}
  def normalize(%Client{} = client, input) when is_map(input) or is_list(input) do
    events = inputs(input)
    delivery_id = "x:" <> digest({client.id, Enum.map(events, fn {event, _includes} -> event_key(event) end)})

    # Each malformed event becomes its own NormalizationFailed fact. There is no
    # catch-all: an exception here is an adapter defect, which
    # Jido.Chat.normalize/3 reports as :adapter_failure.
    with {:ok, signals} <- map_events(client, delivery_id, events),
         do: Delivery.new(client, delivery_id, signals)
  end

  def normalize(_, _), do: Policy.error(:invalid_delivery)

  defp inputs(items) when is_list(items), do: Enum.flat_map(items, &inputs/1)

  # Each event keeps its payload's included media for attachment lookup.
  defp inputs(payload) do
    events =
      cond do
        is_list(field(payload, "direct_message_events")) -> field(payload, "direct_message_events")
        is_list(field(payload, "dm_events")) -> field(payload, "dm_events")
        is_list(field(payload, "data")) -> field(payload, "data")
        is_map(field(payload, "dm_event")) -> [field(payload, "dm_event")]
        true -> [payload]
      end

    includes = Media.includes(payload)
    Enum.map(events, &{&1, includes})
  end

  defp map_events(client, delivery_id, events) do
    result =
      events
      |> Enum.with_index()
      |> Enum.reduce_while({:ok, []}, fn {{event, includes}, index}, {:ok, acc} ->
        case map_event(client, delivery_id, event, includes, index) do
          {:ok, signal} -> {:cont, {:ok, [signal | acc]}}
          error -> {:halt, error}
        end
      end)

    case result do
      {:ok, signals} -> {:ok, Enum.reverse(signals)}
      error -> error
    end
  end

  defp map_event(client, delivery_id, event, includes, index) when is_map(event) do
    details = event_details(event)

    with true <- message_event?(details),
         {:ok, signal} <- message_signal(client, delivery_id, event, includes, details) do
      {:ok, signal}
    else
      _ -> failure(client, delivery_id, event, index, details.kind, details.room_id)
    end
  end

  defp map_event(client, delivery_id, event, _includes, index),
    do: failure(client, delivery_id, event, index, "invalid", nil)

  defp event_details(event) do
    message_data = path(event, ["message_create", "message_data"])

    sender_id =
      identifier(field(event, "sender_id") || path(event, ["message_create", "sender_id"]))

    conversation_id =
      identifier(field(event, "dm_conversation_id") || field(event, "conversation_id"))

    %{
      kind: field(event, "type") || field(event, "event_type") || "message_create",
      # A legacy message_create body must be an object when present.
      shape_ok: is_nil(field(event, "message_create")) or is_map(field(event, "message_create")),
      message_data: message_data,
      sender_id: sender_id,
      message_id: event_id(event),
      conversation_id: conversation_id,
      room_id: room_id(conversation_id, sender_id)
    }
  end

  defp room_id(nil, sender_id), do: sender_id
  defp room_id(conversation_id, _sender_id), do: "conversation:" <> conversation_id

  defp message_event?(details) do
    details.kind in ["MessageCreate", "message_create"] and details.shape_ok and present?(details.room_id) and
      present?(details.message_id) and present?(details.sender_id)
  end

  defp message_signal(client, delivery_id, event, includes, details) do
    data =
      %{
        "item_id" => "x:item:" <> event_key(event),
        "delivery_id" => delivery_id,
        "room_id" => details.room_id,
        "message_id" => details.message_id,
        "sender" => %{"id" => details.sender_id},
        "text" => field(event, "text") || field(details.message_data, "text") || "",
        "conversation_kind" => "direct"
      }
      |> optional("thread_id", details.conversation_id)
      |> optional("media", non_empty(Media.items(client.id, event, includes)))
      |> optional(
        "timestamp",
        identifier(field(event, "created_at") || field(event, "created_timestamp"))
      )

    signal(client, MessageReceived, details.room_id, data)
  end

  defp failure(client, delivery_id, event, index, kind, room_id) do
    data =
      %{
        "item_id" => "x:item:" <> event_key(event),
        "delivery_id" => delivery_id,
        "code" =>
          if(kind in ["invalid", "message_create", "MessageCreate"],
            do: "invalid_item",
            else: "unsupported_item"
          ),
        "item_index" => index,
        "provider_kind" => if(is_binary(kind), do: kind, else: "invalid")
      }
      |> optional("room_id", room_id)

    signal(client, NormalizationFailed, room_id, data)
  end

  defp signal(client, definition, room_id, data) do
    subject = if present?(room_id), do: Identity.conversation_subject(client.id, room_id)
    definition.new(data, source: client.source, subject: subject)
  end

  defp event_key(event) when is_map(event), do: event_id(event) || digest(event)

  defp event_key(event), do: digest(event)

  defp digest(value),
    do:
      :crypto.hash(:sha256, :erlang.term_to_binary(canonical(value), [:deterministic]))
      |> Base.url_encode64(padding: false)

  defp canonical(%_{} = value), do: value |> Map.from_struct() |> canonical()

  defp canonical(value) when is_map(value),
    do: value |> Enum.map(fn {k, v} -> {canonical_key(k), canonical(v)} end) |> Enum.sort()

  defp canonical(value) when is_list(value), do: Enum.map(value, &canonical/1)
  defp canonical(value), do: value
  defp canonical_key(key) when is_atom(key) or is_binary(key), do: to_string(key)
  defp canonical_key(key), do: canonical(key)
  defp non_empty([]), do: nil
  defp non_empty(list), do: list
  defp present?(value), do: is_binary(value) and value != ""
end
