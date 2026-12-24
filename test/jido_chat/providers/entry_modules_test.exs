defmodule Jido.Chat.Providers.EntryModulesTest do
  use ExUnit.Case, async: true

  @entries [
    Jido.Chat.Discord,
    Jido.Chat.GitHub,
    Jido.Chat.Signal,
    Jido.Chat.Slack,
    Jido.Chat.Teams,
    Jido.Chat.Telegram,
    Jido.Chat.WhatsApp,
    Jido.Chat.X
  ]

  for entry <- @entries do
    test "#{inspect(entry)} exposes the shared discovery functions" do
      entry = unquote(entry)
      adapter = entry.adapter()

      assert adapter.event_definitions() == entry.event_definitions()
      assert Jido.Chat.Signal.NormalizationFailed in entry.event_definitions()
      assert length(entry.operations()) == length(entry.actions())
      assert Enum.map(entry.operations(), &elem(&1, 1)) |> Enum.sort() == Enum.sort(entry.actions())

      registered = for {_, versions} <- entry.catalog().definitions, {_, {module, _}} <- versions, do: module
      assert MapSet.new(registered) == MapSet.new(Jido.Chat.signal_definitions() ++ entry.signal_definitions())

      for {function, child} <- [source: Source, webhook: Webhook] do
        module = Module.concat(entry, child)

        if Code.ensure_loaded?(module) do
          assert apply(entry, function, []) == module
        else
          refute function_exported?(entry, function, 0)
        end
      end
    end
  end
end
