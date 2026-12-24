defmodule Jido.Chat.Signal.Source do
  @moduledoc "Receive-only Signal polling source for the shared Chat Sensor."
  @behaviour Jido.Chat.Sensor.Source

  alias Jido.Chat.Signal

  @split_limits [:delivery_too_large, :too_many_signals, :too_many_failures]

  @impl true
  def mode, do: :poll

  @impl true
  def signal_types, do: Enum.map(Signal.event_definitions(), & &1.type())

  @impl true
  def poll_interval(opts), do: positive_integer(opts[:poll_interval_ms], 1_000)

  @impl true
  def key(client, _opts) do
    identity =
      {
        client.transport,
        client.credentials[:account],
        client.config[:endpoint],
        client.config[:executable],
        client.config[:config_path] || client.config[:config]
      }

    :crypto.hash(:sha256, :erlang.term_to_binary(identity, [:deterministic]))
  end

  @impl true
  def read(client, cursor, opts) do
    receiver = Keyword.get(opts, :receiver, client.transport)

    private = Keyword.merge(client.config, Keyword.drop(opts, [:receiver, :poll_interval_ms]))

    with true <- Code.ensure_loaded?(receiver) and function_exported?(receiver, :receive_messages, 2),
         {:ok, messages} when is_list(messages) <-
           receiver.receive_messages(client.credentials[:account], private),
         {:ok, signals, delivery_id} <- normalize(client, messages) do
      next_cursor = if messages == [], do: cursor, else: delivery_id
      {:ok, signals, next_cursor}
    else
      false -> {:error, :receive_not_supported}
      {:ok, _} -> {:error, :invalid_receive_result}
      {:error, _} = error -> error
      _ -> {:error, :invalid_receive_result}
    end
  end

  # signal-cli removes messages once it returns them, so a batch that exceeds a
  # delivery limit is split and normalized in smaller deliveries instead of
  # being lost. One message always fits these limits.
  defp normalize(client, messages) do
    case Jido.Chat.normalize(client, messages) do
      {:ok, delivery} ->
        {:ok, delivery.signals, delivery.id}

      {:error, %Jido.Chat.Errors.Contract{code: code}} when code in @split_limits and length(messages) > 1 ->
        {first, rest} = Enum.split(messages, div(length(messages), 2))

        with {:ok, signals, _} <- normalize(client, first),
             {:ok, more, delivery_id} <- normalize(client, rest),
             do: {:ok, signals ++ more, delivery_id}

      error ->
        error
    end
  end

  defp positive_integer(value, _) when is_integer(value) and value > 0, do: value
  defp positive_integer(_, default), do: default
end
