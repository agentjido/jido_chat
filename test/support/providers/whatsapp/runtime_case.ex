defmodule Jido.Chat.WhatsApp.RuntimeCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  using do
    quote do
      import Jido.Chat.WhatsApp.RuntimeCase, only: [start_runtime: 0, stop_runtime: 0, short_runtime_wait: 0]
    end
  end

  setup do
    # The host owns the shared Amarula runtime. Each test gets a fresh tree that
    # outlives the test's own on_exit callbacks, which may still stop connections.
    start_runtime()
    on_exit(&stop_runtime/0)
    :ok
  end

  @doc "Starts the shared WhatsApp runtime as a host would, unlinked from the caller."
  def start_runtime do
    case Jido.Chat.WhatsApp.start_link() do
      {:ok, pid} ->
        Process.unlink(pid)
        pid

      # A tree linked to a finished test may still be shutting down.
      {:error, {:already_started, previous}} ->
        ref = Process.monitor(previous)

        receive do
          {:DOWN, ^ref, :process, ^previous, _} -> start_runtime()
        after
          5_000 -> raise "the previous WhatsApp runtime is still running"
        end
    end
  end

  @doc "Shortens the runtime's start and readiness retries for tests that expect them to fail."
  def short_runtime_wait do
    key = Jido.Chat.WhatsApp.Transport.AmarulaRuntime
    previous = Application.fetch_env(:jido_chat, key)
    Application.put_env(:jido_chat, key, wait_ms: 50)

    ExUnit.Callbacks.on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:jido_chat, key, value)
        :error -> Application.delete_env(:jido_chat, key)
      end
    end)
  end

  @doc "Stops the shared WhatsApp runtime when it is running."
  def stop_runtime do
    case Process.whereis(Jido.Chat.WhatsApp.Supervisor) do
      nil -> :ok
      pid -> Supervisor.stop(pid)
    end
  catch
    :exit, _ -> :ok
  end
end
