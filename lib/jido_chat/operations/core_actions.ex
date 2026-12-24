defmodule Jido.Chat.Operations.CoreActions do
  @moduledoc false
  alias Jido.Chat.Operations.{Builtins, Definitions, Execution}

  for operation <- Definitions.definitions() do
    opts =
      case operation.capability do
        :create_thread ->
          [
            description: "Create a named chat thread",
            doc: "Creates a named chat thread. Agent routes defer provider execution until after commit."
          ]

        :stream_text ->
          [
            doc: "Streams text from an Enumerable supplied in `context.options[:stream]`.",
            invoke: {Execution, :invoke_stream, []}
          ]

        _ ->
          []
      end

    Builtins.define(operation, "chat_#{operation.capability}", opts, __ENV__)
  end
end
