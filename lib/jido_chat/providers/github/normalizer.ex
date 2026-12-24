defmodule Jido.Chat.GitHub.Normalizer do
  @moduledoc false

  import Jido.Chat.GitHub.Fields

  alias Jido.Chat.{Client, Delivery}

  alias Jido.Chat.Signal.{
    Identity,
    MessageDeleted,
    MessageReceived,
    MessageUpdated,
    NormalizationFailed,
    Policy,
    ThreadStarted
  }

  @comment_actions %{"created" => MessageReceived, "edited" => MessageUpdated, "deleted" => MessageDeleted}

  @spec normalize(Client.t(), term()) :: {:ok, Delivery.t()} | {:error, term()}
  def normalize(%Client{} = client, input) when is_map(input) or is_list(input) do
    items = if is_list(input), do: input, else: [input]
    delivery_id = "github:" <> digest({client.id, items})

    with {:ok, signals} <- map_items(client, delivery_id, items),
         do: Delivery.new(client, delivery_id, signals)
  catch
    _, _ -> Policy.error(:invalid_delivery)
  end

  def normalize(_, _), do: Policy.error(:invalid_delivery)

  defp map_items(client, delivery_id, items) do
    result =
      items
      |> Enum.with_index()
      |> Enum.reduce_while({:ok, []}, fn {item, index}, {:ok, acc} ->
        case map_item(client, delivery_id, item, index) do
          {:ok, signal} -> {:cont, {:ok, [signal | acc]}}
          error -> {:halt, error}
        end
      end)

    case result do
      {:ok, signals} -> {:ok, Enum.reverse(signals)}
      error -> error
    end
  end

  defp map_item(client, delivery_id, item, index) when is_map(item) do
    {kind, room_id} = classify(item)

    if kind == :unsupported do
      failure(client, delivery_id, item, index, "unsupported_item", room_id)
    else
      # An item the Signal schema rejects, such as a comment without an ID, fails on its own.
      with {:error, _reason} <- item_signal(kind, client, delivery_id, item, room_id),
           do: failure(client, delivery_id, item, index, "invalid_item", room_id)
    end
  end

  defp map_item(client, delivery_id, item, index),
    do: failure(client, delivery_id, item, index, "unsupported_item", nil)

  # issue_comment events carry a comment; issues events carry only the issue. Only the
  # listed actions are facts, so a missing or unknown action is unsupported.
  defp classify(%{"comment" => comment, "action" => action} = item) when is_map(comment) do
    room_id = room(item["repository"], item["issue"])

    if is_map_key(@comment_actions, action),
      do: {{:comment, @comment_actions[action]}, room_id},
      else: {:unsupported, room_id}
  end

  defp classify(%{"issue" => issue, "action" => "opened"} = item)
       when is_map(issue) and not is_map_key(item, "comment"),
       do: {:issue_opened, repository(item["repository"])}

  defp classify(item), do: {:unsupported, room(item["repository"], item["issue"])}

  defp item_signal({:comment, definition}, client, delivery_id, item, room_id) do
    comment = item["comment"]

    data =
      %{
        "item_id" => item_id(item),
        "delivery_id" => delivery_id,
        "room_id" => room_id,
        "message_id" => identifier(comment["id"])
      }
      |> comment_data(definition, item)

    signal(client, definition, room_id, data)
  end

  # An opened issue starts a thread in its repository room. The issue room is the thread.
  defp item_signal(:issue_opened, client, delivery_id, item, room_id) do
    issue = item["issue"]

    data =
      %{
        "item_id" => item_id(item),
        "delivery_id" => delivery_id,
        "room_id" => room_id,
        "thread_id" => room(item["repository"], issue)
      }
      |> optional("actor_id", identifier(get_in(issue, ["user", "id"])))
      |> optional("name", issue["title"])

    signal(client, ThreadStarted, room_id, data)
  end

  defp comment_data(data, MessageDeleted, item),
    do: optional(data, "actor_id", identifier(get_in(item, ["sender", "id"])))

  defp comment_data(data, definition, %{"comment" => comment} = item) do
    data
    # The inbound Signal requires a sender ID.
    |> Map.put("sender", actor(comment["user"] || item["sender"]) || %{"id" => "unknown"})
    |> Map.put("text", comment["body"] || "")
    |> maybe_received(definition, comment, item["issue"])
  end

  # MessageUpdated has no timestamp or conversation fields.
  defp maybe_received(data, MessageReceived, comment, issue) do
    data
    |> Map.put("conversation_kind", "thread")
    |> optional("conversation_name", issue && issue["title"])
    |> optional("timestamp", comment["created_at"])
  end

  defp maybe_received(data, _, _, _), do: data

  defp failure(client, delivery_id, item, index, code, room_id) do
    data =
      %{
        "item_id" => item_id(item),
        "delivery_id" => delivery_id,
        "code" => code,
        "item_index" => index,
        "provider_kind" => "github_webhook"
      }
      |> optional("room_id", room_id)

    signal(client, NormalizationFailed, room_id, data)
  end

  defp signal(client, definition, room_id, data) do
    subject = if is_binary(room_id), do: Identity.conversation_subject(client.id, room_id)
    definition.new(data, source: client.source, subject: subject)
  end

  defp room(%{"full_name" => full_name}, %{"number" => number})
       when is_binary(full_name) and not is_nil(number),
       do: full_name <> "#" <> to_string(number)

  defp room(_, _), do: nil

  defp repository(%{"full_name" => full_name}) when is_binary(full_name), do: full_name
  defp repository(_), do: nil

  defp item_id(item), do: "github:item:" <> digest(item)

  defp digest(value) do
    :crypto.hash(:sha256, :erlang.term_to_binary(value, [:deterministic]))
    |> Base.url_encode64(padding: false)
  end
end
