defmodule Jido.Chat.GitHub.Signal.OpenIssue do
  @moduledoc """
  Typed request to open an issue with a title and an optional Markdown body.

  `room_id` is a repository room, `owner/repository`. The result is a created
  thread whose ID and delivery room are the new issue room.
  """
  use Jido.Signal,
    type: "jido.chat.github.command.open_issue",
    dataschema: "urn:jido:chat:github:open_issue:1",
    default_source: "urn:jido:chat:producer:local",
    schema:
      Jido.Chat.Signal.Schemas.object(%{
        "client_id" => Jido.Chat.Signal.Schemas.id(),
        "request_id" => Jido.Chat.Signal.Schemas.id(),
        "room_id" => Jido.Chat.Signal.Schemas.id(),
        "title" => Jido.Chat.Signal.Schemas.id(),
        "text" => Jido.Joi.string() |> Jido.Joi.optional()
      })
end
