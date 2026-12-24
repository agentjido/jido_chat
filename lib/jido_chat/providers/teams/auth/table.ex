defmodule Jido.Chat.Teams.Auth.Table do
  @moduledoc false
  use GenServer

  # Owns one named public ETS table for as long as the host supervises it.

  @doc false
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    %{id: Keyword.fetch!(opts, :id), start: {__MODULE__, :start_link, [opts]}, type: :worker}
  end

  @doc false
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, Keyword.fetch!(opts, :table))

  @doc false
  @spec lookup(atom(), term()) :: [tuple()]
  def lookup(table, key) do
    :ets.lookup(table, key)
  rescue
    ArgumentError -> []
  end

  @doc false
  @spec insert(atom(), tuple()) :: :ok
  def insert(table, entry) do
    :ets.insert(table, entry)
    :ok
  rescue
    ArgumentError -> :ok
  end

  @doc false
  @spec delete(atom(), term()) :: :ok
  def delete(table, key) do
    :ets.delete(table, key)
    :ok
  rescue
    ArgumentError -> :ok
  end

  @doc false
  @spec clear(atom()) :: :ok
  def clear(table) do
    :ets.delete_all_objects(table)
    :ok
  rescue
    ArgumentError -> :ok
  end

  @impl true
  def init(table) do
    :ets.new(table, [:named_table, :public, :set, read_concurrency: true])
    {:ok, table}
  end
end
