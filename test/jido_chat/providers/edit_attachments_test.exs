defmodule Jido.Chat.Providers.EditAttachmentsTest do
  # Global call tracing must not observe other tests' provider calls.
  use ExUnit.Case, async: false

  @adapters [
    Jido.Chat.Discord.Adapter,
    Jido.Chat.GitHub.Adapter,
    Jido.Chat.Signal.Adapter,
    Jido.Chat.Slack.Adapter,
    Jido.Chat.Teams.Adapter,
    Jido.Chat.Telegram.Adapter,
    Jido.Chat.WhatsApp.Adapter,
    Jido.Chat.X.Adapter
  ]

  setup do
    for adapter <- @adapters, do: :erlang.trace_pattern({adapter, :invoke, 3}, true, [:global])
    :erlang.trace(:new_processes, true, [:call, {:tracer, self()}])

    on_exit(fn ->
      :erlang.trace(:new_processes, false, [:call])
      for adapter <- @adapters, do: :erlang.trace_pattern({adapter, :invoke, 3}, false, [:global])
    end)
  end

  test "no provider supports attachment edits, and an edit with files fails before invoke" do
    for adapter <- @adapters do
      assert adapter.capabilities()[:edit_attachments] == :unsupported
      client = Jido.Chat.Client.new!(adapter, id: "edit-attachments")
      assert Jido.Chat.capabilities(client)[:edit_attachments] == :unsupported

      files = [%{"id" => "file-1", "client_id" => client.id, "kind" => "file"}]

      assert {:error, %Jido.Chat.Error{code: :unsupported, signal: failed}} =
               Jido.Chat.edit_message(client, "room-1", "message-1", "hello", files: files)

      assert failed.type == Jido.Chat.EditMessage.Failed.type()
      assert failed.data["code"] == "unsupported"
      assert failed.data["outcome"] == "not_attempted"
      refute_received {:trace, _, :call, {^adapter, :invoke, _}}, "#{inspect(adapter)} reached invoke/3"
    end
  end
end
