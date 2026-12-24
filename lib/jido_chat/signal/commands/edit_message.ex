defmodule Jido.Chat.Signal.EditMessage do
  @moduledoc """
  Typed command for edit_message. Unsupported request fields are rejected.

  `text` replaces the message text. Optional `format` and `keyboard` match
  SendMessage. Optional `files` replaces the message's attachments with 1 to 10
  file sources, each in the shape of `Jido.Chat.Signal.SendFile` `source`.
  A request with `files` needs the `:edit_attachments` capability in addition to
  `:edit_message`; without it, execution fails with code `unsupported` and
  outcome `not_attempted` before any provider call. Omit `files` to keep the
  current attachments; `files: []` and `nil` are invalid. `text` stays required,
  so to replace only the attachments, send the current text with the new files.

  The completed message result reports the attachments after the edit in
  `media` when the adapter knows them. `media: []` confirms that every
  attachment was removed; an absent `media` means the adapter does not report them.
  """
  use Jido.Signal,
    type: "jido.chat.command.edit_message",
    dataschema: "urn:jido:chat:schema:command_edit_message:3",
    default_source: "urn:jido:chat:producer:local",
    schema:
      Jido.Joi.map(
        %{
          "client_id" => Jido.Chat.Signal.Schemas.id(),
          "request_id" => Jido.Chat.Signal.Schemas.id(),
          "room_id" => Jido.Chat.Signal.Schemas.id(),
          "message_id" => Jido.Chat.Signal.Schemas.id(),
          "text" => Jido.Chat.Signal.Schemas.id(),
          "format" => Jido.Joi.enum(["plain", "markdown", "html"]) |> Jido.Joi.optional(),
          "keyboard" => Jido.Chat.Signal.Schemas.keyboard() |> Jido.Joi.optional(),
          "files" =>
            Jido.Joi.array(Jido.Chat.Signal.Schemas.file_source())
            |> Jido.Joi.min(1)
            |> Jido.Joi.max(10)
            |> Jido.Joi.optional()
        },
        unrecognized_keys: :error
      )
end
