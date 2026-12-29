defmodule Jido.Chat.WhatsApp.Transport.AmarulaRuntime do
  @moduledoc """
  Owns Amarula's shared tree and rebuilds it as one generation on infrastructure loss.

  Amarula's registries and connections supervisor must belong to the same generation.
  The sentinel detects child loss even when Amarula restarts that child internally.
  Listeners monitor the sentinel so they reacquire connections after a rebuild.

  Starting and readiness checks retry for five seconds. Set
  `config :jido_chat, Jido.Chat.WhatsApp.Transport.AmarulaRuntime, wait_ms: ms` to change that budget.
  """

  use Supervisor

  alias Jido.Chat.WhatsApp.Transport.RuntimeHealth

  unless Code.ensure_loaded?(Amarula.Supervisor), do: @compile({:no_warn_undefined, Amarula.Supervisor})

  @doc "Starts the package-owned transport supervisor."
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    infrastructure =
      Supervisor.child_spec(Amarula.Supervisor,
        start: {__MODULE__, :start_infrastructure, []}
      )

    Supervisor.init([infrastructure, RuntimeHealth], strategy: :one_for_all)
  end

  @doc false
  @spec start_infrastructure() :: Supervisor.on_start()
  def start_infrastructure do
    start_infrastructure(deadline())
  end

  # An untrappable kill lets descendants shut down asynchronously. Give the old
  # registered processes time to leave before retrying, without spending the
  # supervisor's restart budget on name collisions or adopting another owner.
  defp start_infrastructure(deadline) do
    case Amarula.Supervisor.start_link() do
      {:ok, _} = started ->
        started

      {:error, _} = error ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(10)
          start_infrastructure(deadline)
        else
          error
        end
    end
  end

  @doc "Waits up to five seconds for a complete runtime generation without starting an application."
  @spec ready() :: {:ok, pid()} | {:error, :runtime_unavailable}
  def ready do
    await_ready(deadline())
  end

  defp deadline do
    wait_ms = :jido_chat |> Application.get_env(__MODULE__, []) |> Keyword.get(:wait_ms, 5_000)
    System.monotonic_time(:millisecond) + wait_ms
  end

  defp await_ready(deadline) do
    case current_generation() do
      {:ok, _pid} = ready ->
        ready

      :unavailable ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(10)
          await_ready(deadline)
        else
          {:error, :runtime_unavailable}
        end
    end
  end

  defp current_generation do
    GenServer.call(RuntimeHealth, :ready, 100)
  catch
    :exit, _ -> :unavailable
  end
end
