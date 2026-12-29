defmodule Jido.Chat.Plumbline.Obligations do
  @moduledoc false
  # Keeps the Covenant obligations gate (formerly Plumbline 0.7's `obligations`
  # check) required: every declared obligation must have a passing contract test.
  @behaviour Plumbline.Plugin
  alias Plumbline.{Check, Command}

  @impl true
  def check, do: Check.new!(:required, "obligations", equals: 0)

  @impl true
  def command, do: Command.mix(~w(test.contracts), :test)
end

[:jido, :plumbline_credo, Jido.Chat.Plumbline.Obligations]
