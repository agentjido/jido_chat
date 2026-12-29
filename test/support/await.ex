defmodule Jido.Chat.Await do
  @moduledoc false
  # Event-driven waits for tests. Instead of polling on a timer, a wait re-checks
  # only after a process that owns the state receives a message, and only once
  # that process has handled it.

  import ExUnit.Assertions

  @doc """
  Returns the first truthy result of `check`, re-checking whenever one of the
  `watched` processes (pids or registered names) receives a message.

  Each watched process must be a `:sys`-compliant server, such as a GenServer,
  Agent, or Supervisor, and must not be `:sensitive`.
  """
  def until(watched, check, timeout \\ 3_000) do
    watched = Enum.map(List.wrap(watched), &pid!/1)
    Enum.each(watched, &:erlang.trace(&1, true, [:receive, {:tracer, self()}]))

    try do
      loop(watched, check, System.monotonic_time(:millisecond) + timeout)
    after
      Enum.each(watched, &untrace/1)
    end
  end

  @doc "Waits for `supervisor` to replace its child `id`, which was `previous`, and returns the replacement."
  def restarted(supervisor, id, previous) do
    ref = Process.monitor(previous)
    assert_receive {:DOWN, ^ref, :process, ^previous, _}

    # A supervisor restarts a child while handling its exit, so this call returns
    # after the replacement has started.
    assert {^id, pid, _, _} = List.keyfind(Supervisor.which_children(supervisor), id, 0)
    assert is_pid(pid) and pid != previous
    pid
  end

  @doc """
  Returns once every partition of `registry` has handled the exits it was sent,
  so entries of processes already known to be down are gone.
  """
  def registry_synced(registry) do
    for {_, partition, _, _} <- Supervisor.which_children(registry), do: :sys.get_state(partition)
    :ok
  end

  defp loop(watched, check, deadline) do
    Enum.each(watched, &settle/1)

    if result = check.() do
      result
    else
      await_message(watched, deadline)
      loop(watched, check, deadline)
    end
  end

  # Messages this process sends, such as the check's own calls, are not progress.
  defp await_message(watched, deadline) do
    me = self()

    receive do
      {:trace, pid, :receive, message} ->
        if pid not in watched or sender(message) == me, do: await_message(watched, deadline)
    after
      max(deadline - System.monotonic_time(:millisecond), 0) -> flunk("the awaited state was not reached")
    end
  end

  defp sender({:"$gen_call", {pid, _}, _}), do: pid
  defp sender({:system, {pid, _}, _}), do: pid
  defp sender(_message), do: nil

  defp settle(pid) do
    :sys.get_state(pid)
  catch
    :exit, _ -> :ok
  end

  defp untrace(pid) do
    :erlang.trace(pid, false, [:receive])
    ref = :erlang.trace_delivered(pid)

    receive do
      {:trace_delivered, ^pid, ^ref} -> flush(pid)
    end
  rescue
    ArgumentError -> flush(pid)
  end

  defp flush(pid) do
    receive do
      {:trace, ^pid, :receive, _} -> flush(pid)
    after
      0 -> :ok
    end
  end

  defp pid!(pid) when is_pid(pid), do: pid
  defp pid!(name), do: GenServer.whereis(name) || flunk("#{inspect(name)} is not running")
end
