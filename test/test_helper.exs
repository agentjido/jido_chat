# Plumbline requires Elixir 1.20. Older test lanes do not load it, so the API
# contracts in test/plumbline/api compile to nothing there.
unless Code.ensure_loaded?(Plumbline.APICase) do
  defmodule Plumbline.APICase do
    @moduledoc false
    defmacro __using__(_opts), do: quote(do: import(Plumbline.APICase))
    defmacro public_api(_module, _block), do: nil
    defmacro internal(_module), do: nil
  end
end

ExUnit.start(
  exclude: [:live],
  assert_receive_timeout: 1_000,
  formatters: [ExUnit.CLIFormatter, Covenant.Formatter, Jido.Chat.LiveCase.Formatter]
)

Jido.Chat.LiveCase.init_halts()

Code.require_file("contracts/support/fixtures_helper.exs", __DIR__)
Code.require_file("support/providers/telegram/fixtures_helper.exs", __DIR__)
