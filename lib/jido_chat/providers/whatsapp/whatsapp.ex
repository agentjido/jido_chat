defmodule Jido.Chat.WhatsApp do
  @moduledoc """
  WhatsApp linked-device Client, push Source, and QR pairing, backed by `Amarula`.

  `amarula` is an optional dependency. Without it, operations return
  `{:error, {:not_attempted, {:missing_dependency, :amarula}}}` before any I/O.

  ## Host-owned processes

  Starting `:jido_chat` starts nothing. The host supervises the shared Amarula
  runtime, and optionally the node-local Mnesia session store, with
  `child_spec/1`:

      children = [{Jido.Chat.WhatsApp, mnesia: [require_ram_schema: true]}]

  Connection workers are started by the Chat Sensor through `source/0`, or by
  the host with `Jido.Chat.WhatsApp.ConnectionWorker`.

  ## Client configuration

  Per-call options are merged over `client.config`.

    * `:profile` - Amarula profile name of a running linked device. Operations
      resolve its connection; they never start one.
    * `:conn` / `:connection` - an explicit connection handle, used instead of
      `:profile`.
    * `:quoted`, `:mentions` - Amarula reply and mention options for text sends.
    * `:caption`, `:seconds`, `:ptt`, `:ptv`, `:view_once`, `:file_name`,
      `:filename`, `:title` - media send options. Options that the selected media
      kind does not use are dropped.
    * `:status` / `:action` - typing state for StartTyping (`composing`,
      `recording`, or `paused`).

  ## Source options

  `source/0` accepts `:profile`, `:config` (a map with `:storage`,
  `:storage_root`, `:sync_history`, `:sync_full_history` and `:qr_timeout`),
  `:connect_opts`, `:lifecycle_mfa`, `:lifecycle_opts`, `:identity_timeout_ms`,
  `:connect_timeout_ms` and `:push_timeout`. See
  `Jido.Chat.WhatsApp.ConnectionWorker`.

  ## Pairing

  `Jido.Chat.Adapter.authenticate/4` runs owner-scoped QR pairing through
  `Jido.Chat.WhatsApp.PairingSession`. For a terminal, use
  `mix jido_chat.whatsapp.pair PROFILE`.
  """

  alias Jido.Chat.Providers.Dependencies
  alias Jido.Chat.WhatsApp.{Adapter, Connection, PairingSession, Source}
  alias Jido.Chat.WhatsApp.Storage.Runtime, as: StorageRuntime
  alias Jido.Chat.WhatsApp.Transport.AmarulaRuntime

  @supervisor Jido.Chat.WhatsApp.Supervisor

  @doc "Returns the WhatsApp adapter module."
  @spec adapter() :: module()
  def adapter, do: Adapter

  @doc "Returns native extension request and Action pairs. WhatsApp has none."
  @spec operations() :: [{module(), module()}]
  def operations, do: []

  @doc "Returns the WhatsApp push Source module."
  @spec source() :: module()
  def source, do: Source

  @doc "Returns native WhatsApp Actions. WhatsApp has none; core Actions are in `Jido.Chat.actions/0`."
  @spec actions() :: [module()]
  def actions, do: []

  @doc "Returns native WhatsApp request, completion, and failure definitions. WhatsApp has none."
  @spec signal_definitions() :: [module()]
  def signal_definitions, do: []

  @doc "Builds a catalog with the core Chat definitions."
  @spec catalog() :: Jido.Signal.Catalog.t()
  def catalog, do: Jido.Signal.Catalog.new!(Jido.Chat.signal_definitions() ++ signal_definitions())

  @doc "Returns the incoming fact definitions."
  @spec event_definitions() :: [module()]
  def event_definitions do
    [
      Jido.Chat.Signal.MessageReceived,
      Jido.Chat.Signal.MessageUpdated,
      Jido.Chat.Signal.MessageDeleted,
      Jido.Chat.Signal.ReactionAdded,
      Jido.Chat.Signal.ReactionRemoved,
      Jido.Chat.Signal.NormalizationFailed
    ]
  end

  @doc "Starts or continues owner-scoped linked-device pairing."
  @spec authenticate(Jido.Chat.Adapter.authentication_request(), term(), keyword()) ::
          Jido.Chat.Adapter.authentication_result()
  def authenticate(request, owner_id, opts), do: PairingSession.authenticate(request, owner_id, opts)

  @doc "Builds connection options for a saved host binding (see `Jido.Chat.WhatsApp.Connection`)."
  @spec connection_options(term(), keyword()) :: map() | {:error, term()}
  def connection_options(binding, opts), do: Connection.options(binding, opts)

  @doc "Clears one linked-device profile through its selected transport."
  @spec cleanup_connection(term(), keyword()) :: :ok | {:error, atom()}
  def cleanup_connection(binding, opts), do: Connection.cleanup(binding, opts)

  @doc """
  Returns a child specification for the shared WhatsApp infrastructure.

  Options: `:name` (default `Jido.Chat.WhatsApp.Supervisor`) and `:mnesia`,
  a keyword list of `Jido.Chat.WhatsApp.Storage.Mnesia` options. Without
  `:mnesia`, no session store is started.
  """
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts \\ []) do
    %{id: Keyword.get(opts, :name, @supervisor), start: {__MODULE__, :start_link, [opts]}, type: :supervisor}
  end

  @doc "Starts the shared Amarula runtime and the optional Mnesia session store."
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []) do
    with :ok <- Dependencies.whatsapp(), do: start_supervisor(opts)
  end

  defp start_supervisor(opts) do
    storage =
      case Keyword.get(opts, :mnesia) do
        nil -> []
        mnesia -> [{StorageRuntime, mnesia}]
      end

    Supervisor.start_link([AmarulaRuntime | storage],
      strategy: :one_for_one,
      name: Keyword.get(opts, :name, @supervisor)
    )
  end
end
