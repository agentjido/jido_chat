defmodule Jido.Chat.Runtime do
  @moduledoc """
  Optional stateful chat services built on a host-owned Jido instance.

  Runtime owns rooms, participants, provider account activation, bridges,
  bounded provider work, and small storage capability contracts. Starting the
  `:jido_chat` application does not start Runtime.
  """

  use Boundary,
    deps: [Jido.Chat],
    exports: [
      Supervisor,
      Bus,
      {Room, []},
      Participant,
      Connection,
      Bridge,
      {SecretResolver, []},
      {Actions, []},
      {Signal, []},
      {Storage, []}
    ]

  # A host that uses Runtime can call its public boundary. Keep the storage and
  # provisioning modules private to this package.

  @doc false
  @spec provision_connection(module(), String.t(), map()) :: {:ok, map()} | {:error, term()}
  defdelegate provision_connection(runtime, definition_key, attrs),
    to: Jido.Chat.Runtime.Connection.Provisioning,
    as: :provision

  @doc false
  @spec get_connection_declaration(module(), String.t()) :: {:ok, map() | nil} | {:error, term()}
  defdelegate get_connection_declaration(runtime, account_id), to: Jido.Chat.Runtime.Connection.Durable, as: :get

  @doc false
  @spec list_connection_declarations(module()) :: {:ok, [map()]} | {:error, term()}
  defdelegate list_connection_declarations(runtime), to: Jido.Chat.Runtime.Connection.Durable, as: :list

  @doc false
  @spec update_connection_declaration(module(), String.t(), non_neg_integer(), map()) :: {:ok, map()} | {:error, term()}
  defdelegate update_connection_declaration(runtime, account_id, expected_revision, attrs),
    to: Jido.Chat.Runtime.Connection.Provisioning,
    as: :update

  @doc false
  @spec deprovision_connection(module(), String.t()) :: :ok | {:error, term()}
  defdelegate deprovision_connection(runtime, account_id),
    to: Jido.Chat.Runtime.Connection.Provisioning,
    as: :deprovision

  @doc false
  @spec create_bridge_binding(module(), map()) :: {:ok, map()} | {:error, term()}
  defdelegate create_bridge_binding(runtime, attrs), to: Jido.Chat.Runtime.Bridge.Bindings, as: :create

  @doc false
  @spec get_bridge_binding(module(), String.t(), String.t()) :: {:ok, map() | nil} | {:error, term()}
  defdelegate get_bridge_binding(runtime, account_id, external_room_id), to: Jido.Chat.Runtime.Bridge.Bindings, as: :get

  @doc false
  @spec list_bridge_bindings(module(), String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  defdelegate list_bridge_bindings(runtime, account_id, opts), to: Jido.Chat.Runtime.Bridge.Bindings, as: :list

  @doc false
  @spec update_bridge_binding(module(), String.t(), String.t(), non_neg_integer(), map()) ::
          {:ok, map()} | {:error, term()}
  defdelegate update_bridge_binding(runtime, account_id, external_room_id, expected_revision, attrs),
    to: Jido.Chat.Runtime.Bridge.Bindings,
    as: :update

  @doc false
  @spec deprovision_bridge_binding(module(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  defdelegate deprovision_bridge_binding(runtime, account_id, external_room_id),
    to: Jido.Chat.Runtime.Bridge.Bindings,
    as: :disable

  @doc "Defines one process-free Runtime facade over a host-owned Jido instance."
  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      opts =
        Keyword.validate!(opts, [
          :jido,
          :storage,
          :room_definitions,
          :room_agent_options,
          :connection_definitions,
          :secret_resolver,
          :provider_work_limit,
          :provider_queue_limit,
          :provider_work_lease_ms
        ])

      @chat_runtime_jido Keyword.fetch!(opts, :jido)
      @chat_runtime_storage Keyword.get(opts, :storage)

      room_agent_options =
        opts
        |> Keyword.get(:room_agent_options, [])
        |> Keyword.validate!([:partition, :persistence])

      @chat_runtime_room_partition Keyword.get(room_agent_options, :partition)
      @chat_runtime_room_start_options Keyword.take(room_agent_options, [:persistence])

      room_definitions = Keyword.get(opts, :room_definitions, %{})
      connection_definitions = Keyword.get(opts, :connection_definitions, %{})

      unless is_map(room_definitions) do
        raise ArgumentError, "room_definitions must be a map"
      end

      unless is_map(connection_definitions) do
        raise ArgumentError, "connection_definitions must be a map"
      end

      @chat_runtime_room_definitions room_definitions
      @chat_runtime_connection_definitions connection_definitions
      @chat_runtime_secret_resolver Keyword.get(opts, :secret_resolver)
      @chat_runtime_provider_work_limit Keyword.get(opts, :provider_work_limit, 4)
      @chat_runtime_provider_queue_limit Keyword.get(opts, :provider_queue_limit, 1_000)
      @chat_runtime_provider_work_lease_ms Keyword.get(opts, :provider_work_lease_ms, 60_000)

      unless is_atom(@chat_runtime_jido) and @chat_runtime_jido not in [nil, true, false] do
        raise ArgumentError, "jido must be a named host Jido instance"
      end

      unless is_nil(@chat_runtime_storage) or
               match?({adapter, _resource} when is_atom(adapter), @chat_runtime_storage) do
        raise ArgumentError, "storage must be {adapter, resource}"
      end

      unless is_nil(@chat_runtime_room_partition) or
               (is_binary(@chat_runtime_room_partition) and byte_size(@chat_runtime_room_partition) > 0) do
        raise ArgumentError, "room_agent_options partition must be a nonempty string or nil"
      end

      unless Keyword.get(@chat_runtime_room_start_options, :persistence, :inherit) in [:inherit, false] do
        raise ArgumentError, "room_agent_options persistence must be :inherit or false"
      end

      unless Enum.all?(@chat_runtime_room_definitions, fn {key, definition} ->
               is_binary(key) and byte_size(key) in 1..256 and is_atom(definition) and
                 definition not in [nil, true, false]
             end) do
        raise ArgumentError, "room_definitions must map nonempty string keys to Room Agent modules"
      end

      unless Enum.all?(@chat_runtime_connection_definitions, fn {key, definition} ->
               is_binary(key) and byte_size(key) in 1..256 and is_atom(definition) and
                 definition not in [nil, true, false]
             end) do
        raise ArgumentError,
              "connection_definitions must map nonempty string keys to provider Agent modules"
      end

      unless is_nil(@chat_runtime_secret_resolver) or
               (is_atom(@chat_runtime_secret_resolver) and
                  @chat_runtime_secret_resolver not in [nil, true, false]) do
        raise ArgumentError, "secret_resolver must be a module"
      end

      unless is_integer(@chat_runtime_provider_work_limit) and
               @chat_runtime_provider_work_limit > 0 do
        raise ArgumentError, "provider_work_limit must be a positive integer"
      end

      unless is_integer(@chat_runtime_provider_queue_limit) and
               @chat_runtime_provider_queue_limit > 0 do
        raise ArgumentError, "provider_queue_limit must be a positive integer"
      end

      unless is_integer(@chat_runtime_provider_work_lease_ms) and
               @chat_runtime_provider_work_lease_ms > 0 do
        raise ArgumentError, "provider_work_lease_ms must be a positive integer"
      end

      @doc "Returns the required host-owned Jido instance."
      @spec jido() :: atom()
      def jido, do: @chat_runtime_jido

      @doc "Returns the selected Runtime storage resource, when configured."
      @spec storage() :: Jido.Chat.Runtime.Storage.selection() | nil
      def storage, do: @chat_runtime_storage

      @doc "Builds a managed Room Address in the configured host instance and partition."
      @spec room_address(String.t()) :: {:ok, Jido.Agent.Address.t()} | {:error, term()}
      def room_address(id), do: Jido.agent_address(jido(), id, partition: @chat_runtime_room_partition)

      @doc false
      @spec room_start_options() :: keyword()
      def room_start_options, do: @chat_runtime_room_start_options

      @doc "Resolves one durable Room definition key through trusted host code."
      @spec room_definition(String.t()) :: {:ok, module()} | {:error, :unknown_room_definition}
      def room_definition(key) when is_binary(key) do
        case Enum.find(@chat_runtime_room_definitions, fn {known, _definition} -> known == key end) do
          {_known, definition} -> {:ok, definition}
          nil -> {:error, :unknown_room_definition}
        end
      end

      def room_definition(_key), do: {:error, :unknown_room_definition}

      @doc false
      @spec room_definitions() :: %{optional(String.t()) => module()}
      def room_definitions, do: @chat_runtime_room_definitions

      @doc "Resolves one durable provider definition key through trusted host code."
      @spec connection_definition(String.t()) ::
              {:ok, module()} | {:error, :unknown_connection_definition}
      def connection_definition(key) when is_binary(key) do
        case Enum.find(@chat_runtime_connection_definitions, fn {known, _definition} -> known == key end) do
          {_known, definition} -> {:ok, definition}
          nil -> {:error, :unknown_connection_definition}
        end
      end

      def connection_definition(_key), do: {:error, :unknown_connection_definition}

      @doc false
      @spec connection_definitions() :: %{optional(String.t()) => module()}
      def connection_definitions, do: @chat_runtime_connection_definitions

      @doc false
      @spec secret_resolver() :: module() | nil
      def secret_resolver, do: @chat_runtime_secret_resolver

      @doc false
      @spec provider_work_limits() :: {pos_integer(), pos_integer()}
      def provider_work_limits do
        {@chat_runtime_provider_work_limit, @chat_runtime_provider_queue_limit}
      end

      @doc false
      @spec provider_work_lease_ms() :: pos_integer()
      def provider_work_lease_ms, do: @chat_runtime_provider_work_lease_ms

      @doc "Returns a child specification for the optional managed Runtime tree."
      @spec child_spec(keyword()) :: Supervisor.child_spec()
      def child_spec(opts \\ []) do
        Jido.Chat.Runtime.Supervisor.child_spec({__MODULE__, opts})
      end

      @doc "Starts the optional managed Runtime tree."
      @spec start_link(keyword()) :: Supervisor.on_start()
      def start_link(opts \\ []) do
        Jido.Chat.Runtime.Supervisor.start_link(__MODULE__, opts)
      end

      @doc "Returns status for the managed Runtime tree."
      @spec runtime_status() :: {:ok, map()} | {:error, term()}
      def runtime_status, do: Jido.Chat.Runtime.Supervisor.status(__MODULE__)

      @doc "Returns the application-wide observation Bus for the managed Runtime."
      @spec runtime_bus() :: {:ok, pid()} | {:error, :runtime_not_started}
      def runtime_bus, do: Jido.Chat.Runtime.Bus.whereis(__MODULE__)

      @doc "Subscribes to native Jido Signal paths on the Runtime Bus."
      @spec subscribe_runtime(Jido.Signal.Router.path(), keyword()) :: {:ok, String.t()} | {:error, term()}
      def subscribe_runtime(path, opts \\ []),
        do: Jido.Chat.Runtime.Bus.subscribe(__MODULE__, path, opts)

      @doc "Unsubscribes one native Runtime Bus subscription."
      @spec unsubscribe_runtime(String.t(), keyword()) :: :ok | {:error, term()}
      def unsubscribe_runtime(subscription_id, opts \\ []),
        do: Jido.Chat.Runtime.Bus.unsubscribe(__MODULE__, subscription_id, opts)

      @doc "Reconciles all managed Runtime declarations now."
      @spec reconcile_runtime() :: {:ok, map()} | {:error, term()}
      def reconcile_runtime, do: Jido.Chat.Runtime.Supervisor.reconcile(__MODULE__)

      @doc "Lists all managed Room Agent declarations."
      @spec list_managed_rooms() :: {:ok, [map()]} | {:error, term()}
      def list_managed_rooms,
        do: Jido.Chat.Runtime.Supervisor.list_rooms(__MODULE__)

      @doc "Returns status for one managed Room declaration."
      @spec room_runtime_status(String.t()) :: {:ok, map()} | {:error, term()}
      def room_runtime_status(id),
        do: Jido.Chat.Runtime.Supervisor.room_status(__MODULE__, id)

      @doc "Starts one managed Room declaration."
      @spec start_managed_room(String.t()) :: {:ok, map()} | {:error, term()}
      def start_managed_room(id),
        do: Jido.Chat.Runtime.Supervisor.start_room(__MODULE__, id)

      @doc "Stops one managed Room declaration."
      @spec stop_managed_room(String.t()) :: {:ok, map()} | {:error, term()}
      def stop_managed_room(id),
        do: Jido.Chat.Runtime.Supervisor.stop_room(__MODULE__, id)

      @doc "Restarts one managed Room declaration."
      @spec restart_managed_room(String.t()) :: {:ok, map()} | {:error, term()}
      def restart_managed_room(id),
        do: Jido.Chat.Runtime.Supervisor.restart_room(__MODULE__, id)

      @doc "Creates one durable Room record."
      @spec create_room(map()) ::
              {:ok, Jido.Chat.Runtime.Room.Record.t()} | {:error, term()}
      def create_room(attrs),
        do: Jido.Chat.Runtime.Room.Records.create(__MODULE__, attrs)

      @doc "Returns one durable Room record."
      @spec get_room(String.t()) ::
              {:ok, Jido.Chat.Runtime.Room.Record.t()} | {:error, term()}
      def get_room(id),
        do: Jido.Chat.Runtime.Room.Records.get(__MODULE__, id)

      @doc "Lists durable Room records with bounded query options."
      @spec list_rooms(keyword()) ::
              {:ok, [Jido.Chat.Runtime.Room.Record.t()]} | {:error, term()}
      def list_rooms(opts \\ []),
        do: Jido.Chat.Runtime.Room.Records.list(__MODULE__, opts)

      @doc "Updates the name or metadata of one durable Room record."
      @spec update_room(String.t(), map()) ::
              {:ok, Jido.Chat.Runtime.Room.Record.t()} | {:error, term()}
      def update_room(id, attrs),
        do: Jido.Chat.Runtime.Room.Records.update(__MODULE__, id, attrs)

      @doc "Updates one durable Room record at the expected revision."
      @spec update_room(String.t(), pos_integer(), map()) ::
              {:ok, Jido.Chat.Runtime.Room.Record.t()} | {:error, term()}
      def update_room(id, expected_revision, attrs),
        do: Jido.Chat.Runtime.Room.Records.update(__MODULE__, id, expected_revision, attrs)

      @doc "Deletes one durable Room record at its current revision."
      @spec delete_room(String.t()) :: :ok | {:error, term()}
      def delete_room(id),
        do: Jido.Chat.Runtime.Room.Records.delete(__MODULE__, id)

      @doc "Deletes one durable Room record at the expected revision."
      @spec delete_room(String.t(), pos_integer()) :: :ok | {:error, term()}
      def delete_room(id, expected_revision),
        do: Jido.Chat.Runtime.Room.Records.delete(__MODULE__, id, expected_revision)

      @doc "Atomically creates one Room record and durable managed declaration."
      @spec provision_room(String.t(), map()) ::
              {:ok,
               %{
                 room: Jido.Chat.Runtime.Room.Record.t(),
                 declaration: Jido.Chat.Runtime.Room.Declaration.t(),
                 activation: {:ok, map()} | {:error, term()} | :not_started
               }}
              | {:error, term()}
      def provision_room(definition_key, attrs),
        do: Jido.Chat.Runtime.Room.Provisioning.provision(__MODULE__, definition_key, attrs)

      @doc "Stops and removes one durable managed declaration without deleting Room data."
      @spec deprovision_room(String.t()) :: :ok | {:error, term()}
      def deprovision_room(id),
        do: Jido.Chat.Runtime.Room.Provisioning.deprovision(__MODULE__, id)

      @doc "Lists durable memberships for one Room."
      @spec list_room_memberships(String.t(), keyword()) ::
              {:ok, [Jido.Chat.Runtime.Room.Membership.t()]} | {:error, term()}
      def list_room_memberships(id, opts \\ []),
        do: Jido.Chat.Runtime.Room.Durable.list_memberships(__MODULE__, id, opts)

      @doc "Returns one durable membership for a Room member."
      @spec get_room_membership(String.t(), String.t() | Jido.Agent.Address.t() | map()) ::
              {:ok, Jido.Chat.Runtime.Room.Membership.t() | nil} | {:error, term()}
      def get_room_membership(id, member),
        do: Jido.Chat.Runtime.Room.Durable.get_membership(__MODULE__, id, member)

      @doc "Lists immutable durable Room message history."
      @spec list_room_history(String.t(), keyword()) ::
              {:ok, [Jido.Chat.Runtime.Room.HistoryRecord.t()]} | {:error, term()}
      def list_room_history(id, opts \\ []),
        do: Jido.Chat.Runtime.Room.Durable.list_history(__MODULE__, id, opts)

      @doc "Returns one durable Room message history record."
      @spec get_room_history(String.t(), String.t()) ::
              {:ok, Jido.Chat.Runtime.Room.HistoryRecord.t() | nil} | {:error, term()}
      def get_room_history(id, message_id),
        do: Jido.Chat.Runtime.Room.Durable.get_message(__MODULE__, id, message_id)

      @doc "Returns current reaction state for one Room message and actor."
      @spec get_room_reaction(String.t(), String.t(), String.t(), String.t() | Jido.Agent.Address.t() | map()) ::
              {:ok, Jido.Chat.Runtime.Room.Reaction.t() | nil} | {:error, term()}
      def get_room_reaction(id, message_id, reaction, actor),
        do:
          Jido.Chat.Runtime.Room.Durable.get_reaction(
            __MODULE__,
            id,
            message_id,
            reaction,
            actor
          )

      @doc "Lists current durable Room reactions with bounded query options."
      @spec list_room_reactions(String.t(), keyword()) ::
              {:ok, [Jido.Chat.Runtime.Room.Reaction.t()]} | {:error, term()}
      def list_room_reactions(id, opts \\ []),
        do: Jido.Chat.Runtime.Room.Durable.list_reactions(__MODULE__, id, opts)

      @doc "Lists all managed provider account declarations."
      @spec list_managed_connections() :: {:ok, [map()]} | {:error, term()}
      def list_managed_connections,
        do: Jido.Chat.Runtime.Supervisor.list_connections(__MODULE__)

      @doc "Returns status for one managed provider account declaration."
      @spec managed_connection_status(String.t()) :: {:ok, map()} | {:error, term()}
      def managed_connection_status(id),
        do: Jido.Chat.Runtime.Supervisor.connection_status(__MODULE__, id)

      @doc "Starts one managed provider account declaration."
      @spec start_managed_connection(String.t()) :: {:ok, map()} | {:error, term()}
      def start_managed_connection(id),
        do: Jido.Chat.Runtime.Supervisor.start_connection(__MODULE__, id)

      @doc "Stops one managed provider account declaration."
      @spec stop_managed_connection(String.t()) :: {:ok, map()} | {:error, term()}
      def stop_managed_connection(id),
        do: Jido.Chat.Runtime.Supervisor.stop_connection(__MODULE__, id)

      @doc "Restarts one managed provider account declaration."
      @spec restart_managed_connection(String.t()) :: {:ok, map()} | {:error, term()}
      def restart_managed_connection(id),
        do: Jido.Chat.Runtime.Supervisor.restart_connection(__MODULE__, id)

      @doc "Creates one durable provider account declaration and requests activation."
      @spec provision_connection(String.t(), map()) :: {:ok, map()} | {:error, term()}
      def provision_connection(definition_key, attrs),
        do: Jido.Chat.Runtime.provision_connection(__MODULE__, definition_key, attrs)

      @doc "Returns one durable provider account declaration."
      @spec get_connection_declaration(String.t()) ::
              {:ok, Jido.Chat.Runtime.Connection.Declaration.t() | nil} | {:error, term()}
      def get_connection_declaration(account_id),
        do: Jido.Chat.Runtime.get_connection_declaration(__MODULE__, account_id)

      @doc "Lists durable provider account declarations."
      @spec list_connection_declarations() ::
              {:ok, [Jido.Chat.Runtime.Connection.Declaration.t()]} | {:error, term()}
      def list_connection_declarations,
        do: Jido.Chat.Runtime.list_connection_declarations(__MODULE__)

      @doc "Updates the credential references, settings, or metadata of one durable provider account."
      @spec update_connection_declaration(String.t(), non_neg_integer(), map()) :: {:ok, map()} | {:error, term()}
      def update_connection_declaration(account_id, expected_revision, attrs),
        do:
          Jido.Chat.Runtime.update_connection_declaration(
            __MODULE__,
            account_id,
            expected_revision,
            attrs
          )

      @doc "Persists a stopped provider account state and stops its matching Agent."
      @spec deprovision_connection(String.t()) :: :ok | {:error, term()}
      def deprovision_connection(account_id),
        do: Jido.Chat.Runtime.deprovision_connection(__MODULE__, account_id)

      @doc "Creates one durable bridge binding."
      @spec create_bridge_binding(map()) :: {:ok, map()} | {:error, term()}
      def create_bridge_binding(attrs),
        do: Jido.Chat.Runtime.create_bridge_binding(__MODULE__, attrs)

      @doc "Returns one durable bridge binding by account and external Room."
      @spec get_bridge_binding(String.t(), String.t()) ::
              {:ok, Jido.Chat.Runtime.Bridge.Binding.t() | nil} | {:error, term()}
      def get_bridge_binding(account_id, external_room_id),
        do: Jido.Chat.Runtime.get_bridge_binding(__MODULE__, account_id, external_room_id)

      @doc "Lists durable bridge bindings for one provider account."
      @spec list_bridge_bindings(String.t(), keyword()) ::
              {:ok, [Jido.Chat.Runtime.Bridge.Binding.t()]} | {:error, term()}
      def list_bridge_bindings(account_id, opts \\ []),
        do: Jido.Chat.Runtime.list_bridge_bindings(__MODULE__, account_id, opts)

      @doc "Updates one durable bridge binding at the expected revision."
      @spec update_bridge_binding(String.t(), String.t(), non_neg_integer(), map()) :: {:ok, map()} | {:error, term()}
      def update_bridge_binding(account_id, external_room_id, expected_revision, attrs),
        do:
          Jido.Chat.Runtime.update_bridge_binding(
            __MODULE__,
            account_id,
            external_room_id,
            expected_revision,
            attrs
          )

      @doc "Disables one durable bridge binding and returns account reconciliation evidence."
      @spec deprovision_bridge_binding(String.t(), String.t()) :: {:ok, map()} | {:error, term()}
      def deprovision_bridge_binding(account_id, external_room_id),
        do: Jido.Chat.Runtime.deprovision_bridge_binding(__MODULE__, account_id, external_room_id)

      @doc "Returns the stable Agent Address for one provider account."
      @spec connection_ref(String.t()) :: {:ok, Jido.Agent.Address.t()} | {:error, term()}
      def connection_ref(account_id),
        do: Jido.Chat.Runtime.Connection.ref(__MODULE__, account_id)

      @doc "Starts one provider account through the host Jido instance."
      @spec start_connection(String.t(), module() | Jido.Agent.t()) ::
              {:ok, Jido.Agent.Address.t(), pid()} | {:error, term()}
      def start_connection(account_id, definition),
        do: Jido.Chat.Runtime.Connection.start(__MODULE__, account_id, definition)

      @doc "Stops one provider account through the host Jido instance."
      @spec stop_connection(String.t()) :: :ok | {:error, term()}
      def stop_connection(account_id),
        do: Jido.Chat.Runtime.Connection.stop(__MODULE__, account_id)

      @doc "Returns safe local status for one provider account."
      @spec connection_status(String.t()) :: {:ok, map()} | {:error, term()}
      def connection_status(account_id),
        do: Jido.Chat.Runtime.Connection.status(__MODULE__, account_id)

      @doc "Returns stored Bridge provider-work status for one account."
      @spec bridge_status(String.t()) :: {:ok, map()} | {:error, term()}
      def bridge_status(account_id),
        do: Jido.Chat.Runtime.Bridge.status(__MODULE__, account_id)

      @doc "Schedules pending Bridge work for one active account."
      @spec recover_bridge(String.t()) :: :ok | {:error, term()}
      def recover_bridge(account_id),
        do: Jido.Chat.Runtime.Bridge.recover(__MODULE__, account_id)

      @doc "Returns the Bridge link for one local message."
      @spec bridge_link(String.t(), String.t()) :: {:ok, map() | nil} | {:error, term()}
      def bridge_link(account_id, local_message_id),
        do: Jido.Chat.Runtime.Bridge.link(__MODULE__, account_id, local_message_id)

      @doc "Returns all Bridge links for one local message."
      @spec bridge_links(String.t(), String.t()) :: {:ok, [map()]} | {:error, term()}
      def bridge_links(account_id, local_message_id),
        do: Jido.Chat.Runtime.Bridge.links(__MODULE__, account_id, local_message_id)
    end
  end
end
