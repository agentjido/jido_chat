ExUnit.start(
  exclude: [:live],
  assert_receive_timeout: 1_000,
  capture_log: true,
  formatters: [ExUnit.CLIFormatter, Covenant.Formatter, Jido.Chat.LiveCase.Formatter]
)

Jido.Chat.LiveCase.init_halts()

Code.require_file("contracts/support/fixtures_helper.exs", __DIR__)
Code.require_file("support/providers/telegram/fixtures_helper.exs", __DIR__)

# Amarula logs when a connection's event sink exits. In tests the sink is the test
# process, which exits before on_exit stops the connection, so the line lands
# outside every test's log capture. Nothing asserts on it.
:logger.add_primary_filter(:amarula_sink_down, {
  fn
    %{meta: %{mfa: {Amarula.Connection, :handle_info, 2}}, msg: {:string, message}} = event, _ ->
      if IO.chardata_to_string(message) =~ "Consumer event sink", do: :stop, else: event

    event, _ ->
      event
  end,
  nil
})
