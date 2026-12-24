defmodule Jido.Chat.TelegramTest do
  use ExUnit.Case, async: true

  test "adapter/0 returns the telegram adapter module" do
    assert Jido.Chat.Telegram.adapter() == Jido.Chat.Telegram.Adapter
  end

  test "the adapter does not attempt a request type that is not a core operation" do
    client = Jido.Chat.Client.new!(Jido.Chat.Telegram.Adapter, id: "telegram", credentials: %{token: "token"})

    assert {:error, {:not_attempted, :unsupported}} =
             Jido.Chat.Telegram.Adapter.invoke(client, %{type: "jido.chat.telegram.command.unknown"}, [])
  end
end
