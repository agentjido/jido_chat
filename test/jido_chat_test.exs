defmodule Jido.ChatTest do
  use ExUnit.Case, async: true

  @actions [
    Jido.Chat.AddReaction,
    Jido.Chat.CreateThread,
    Jido.Chat.DeleteMessage,
    Jido.Chat.DownloadFile,
    Jido.Chat.EditMessage,
    Jido.Chat.FetchMessage,
    Jido.Chat.FetchMessages,
    Jido.Chat.FetchMetadata,
    Jido.Chat.FetchSubject,
    Jido.Chat.FetchThread,
    Jido.Chat.GetThreadParticipants,
    Jido.Chat.GetUser,
    Jido.Chat.ListThreads,
    Jido.Chat.LoadOptions,
    Jido.Chat.MarkAsRead,
    Jido.Chat.OpenDm,
    Jido.Chat.OpenModal,
    Jido.Chat.PostEphemeral,
    Jido.Chat.RemoveReaction,
    Jido.Chat.SendFile,
    Jido.Chat.SendMessage,
    Jido.Chat.StartTyping,
    Jido.Chat.StreamText
  ]

  test "the public facade exposes native operations and pure rendering" do
    assert Enum.sort(Jido.Chat.actions()) == @actions
    assert Jido.Chat.emoji(":thumbsup:") == "👍"

    for {name, arity} <- [message: 1, new_room: 1, new_participant: 1, text: 1] do
      refute function_exported?(Jido.Chat, name, arity)
    end
  end

  test "the core catalog holds 86 distinct Signal definitions" do
    definitions = Jido.Chat.signal_definitions()
    assert length(definitions) == 86
    assert Enum.uniq(definitions) == definitions
    assert %Jido.Signal.Catalog{} = Jido.Chat.catalog()
  end

  test "SDK startup starts core execution without registering Chat processes" do
    assert :jido in Application.spec(:jido_chat, :applications)
    assert Application.spec(:jido_chat, :registered) == []
    assert Application.spec(:jido_chat, :mod) == []
  end
end
