defmodule Jido.Chat.Slack.Signal.SendCard do
  @moduledoc """
  Typed Slack request that sends one canonical card as Block Kit blocks.

  `card` is a `Jido.Chat.Card` value. `Jido.Chat.Slack.Renderer.card/1` renders it,
  and its accessible fallback text becomes the message `text`. `thread_id` posts the
  card as a thread reply.
  """
  use Jido.Signal,
    type: "jido.chat.slack.command.send_card",
    dataschema: "urn:jido:chat:slack:send_card:2",
    default_source: "urn:jido:chat:producer:local",
    schema:
      Zoi.map(
        %{
          "client_id" => Jido.Chat.Signal.Schemas.id(),
          "request_id" => Jido.Chat.Signal.Schemas.id(),
          "room_id" => Jido.Chat.Signal.Schemas.id(),
          "card" => Jido.Chat.Signal.Schemas.card(),
          "thread_id" => Jido.Chat.Signal.Schemas.id() |> Zoi.optional()
        },
        unrecognized_keys: :error
      )
end
