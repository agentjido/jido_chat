defmodule Jido.Chat.PublicAPI.RuntimeTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Plugin.Runtime do
    @function child_spec: 1
    @spec connections(pid()) :: [map()]
  end

  public_api Jido.Chat.Runtime do
    @macro __using__: 1
  end

  public_api Jido.Chat.Runtime.Actions.BridgeInbound do
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Runtime.Actions.BridgeOutbound do
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Runtime.Actions.BridgeResult do
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Runtime.Actions.ReceiveMessage do
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Runtime.Actions.RoomCommand do
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Runtime.Bridge do
    @function decode_authoring_data: 2
    @function derive_routes: 1
    @function encode_authoring_data: 2
    @function endpoint_kinds: 0
    @function endpoints: 1
    @function id: 0
    @function verify_connection: 2
    @function vsn: 0
    @macro bridge: 1
    @spec link(module(), String.t(), String.t()) :: {:error, term()} | {:ok, map() | nil}
    @spec links(module(), String.t(), String.t()) :: {:error, term()} | {:ok, [map()]}
    @spec recover(module(), String.t()) :: :ok | {:error, term()}
    @spec status(module(), String.t()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Runtime.Bridge.Binding do
    @spec directions() :: [direction()]
    @spec from_map(map()) :: {:error, term()} | {:ok, t()}
    @spec mapping_name(t()) :: String.t()
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @spec set_enabled(t(), boolean()) :: {:error, term()} | {:ok, t()}
    @spec to_map(t()) :: map()
    @spec update(t(), map()) :: {:error, term()} | {:ok, t()}
    @struct account_id: :required,
            direction: :required,
            enabled: :required,
            external_room_id: :required,
            inserted_at: :required,
            metadata: :required,
            revision: :required,
            room_id: :required,
            schema_version: :required,
            updated_at: :required
    @type direction() :: :both | :inbound | :outbound
    @type t() :: %Jido.Chat.Runtime.Bridge.Binding{
            account_id: String.t(),
            direction: direction(),
            enabled: boolean(),
            external_room_id: String.t(),
            inserted_at: DateTime.t(),
            metadata: map(),
            revision: pos_integer(),
            room_id: String.t(),
            schema_version: 1,
            updated_at: DateTime.t()
          }
  end

  internal(Jido.Chat.Runtime.Bridge.Bindings)

  internal(Jido.Chat.Runtime.Bridge.Mapping)

  internal(Jido.Chat.Runtime.Bridge.Worker)

  public_api Jido.Chat.Runtime.Bus do
    @function subscribe: 2
    @function unsubscribe: 2
    @spec subscribe(module(), Jido.Signal.Router.path(), keyword()) ::
            {:error, term()} | {:ok, String.t()}
    @spec unsubscribe(module(), String.t(), keyword()) :: :ok | {:error, term()}
    @spec whereis(module()) :: {:error, :runtime_not_started} | {:ok, pid()}
  end

  public_api Jido.Chat.Runtime.Connection do
    @spec ref(module(), String.t()) :: {:error, term()} | {:ok, Jido.Agent.Address.t()}
    @spec start(module(), String.t(), Jido.Agent.t() | module()) ::
            {:error, term()} | {:ok, Jido.Agent.Address.t(), pid()}
    @spec status(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec stop(module(), String.t()) :: :ok | {:error, term()}
  end

  public_api Jido.Chat.Runtime.Connection.Declaration do
    @spec from_map(map()) :: {:error, term()} | {:ok, t()}
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @spec set_desired(t(), desired()) :: {:error, term()} | {:ok, t()}
    @spec to_map(t()) :: map()
    @spec update(t(), map()) :: {:error, term()} | {:ok, t()}
    @struct account_id: :required,
            definition_key: :required,
            desired: :required,
            inserted_at: :required,
            metadata: :required,
            revision: :required,
            schema_version: :required,
            secret_refs: :required,
            settings: :required,
            updated_at: :required
    @type desired() :: :running | :stopped
    @type t() :: %Jido.Chat.Runtime.Connection.Declaration{
            account_id: String.t(),
            definition_key: String.t(),
            desired: desired(),
            inserted_at: DateTime.t(),
            metadata: map(),
            revision: pos_integer(),
            schema_version: 1,
            secret_refs: %{optional(String.t()) => String.t()},
            settings: map(),
            updated_at: DateTime.t()
          }
  end

  internal(Jido.Chat.Runtime.Connection.Durable)

  internal(Jido.Chat.Runtime.Connection.Provisioning)

  internal(Jido.Chat.Runtime.Data)

  internal(Jido.Chat.Runtime.Directives.CompleteOutbound)

  internal(Jido.Chat.Runtime.Directives.Publish)

  internal(Jido.Chat.Runtime.Directives.Receive)

  internal(Jido.Chat.Runtime.Directives.RelayInbound)

  internal(Jido.Chat.Runtime.Directives.RelayOutbound)

  internal(Jido.Chat.Runtime.Manager)

  public_api Jido.Chat.Runtime.Participant do
    @function decode_authoring_data: 2
    @function derive_routes: 1
    @function encode_authoring_data: 2
    @function endpoint_kinds: 0
    @function endpoints: 1
    @function id: 0
    @function normalize: 1
    @function verify: 2
    @function verify_connection: 2
    @function vsn: 0
    @macro participant: 1
  end

  internal(Jido.Chat.Runtime.Resources)

  public_api Jido.Chat.Runtime.Room do
    @function check_member: 3
    @spec bus_name(Jido.Agent.Address.t()) :: String.t()
    @spec check_member(atom(), Jido.Agent.Address.t(), term(), Jido.Signal.t() | nil) ::
            :ok | {:error, term()}
    @spec member_schema() :: Jido.Joi.schema()
    @spec start_agent(atom(), Jido.Agent.Address.t(), Jido.Agent.t() | module()) ::
            {:error, term()} | {:ok, pid()}
    @spec stop_agent(atom(), Jido.Agent.Address.t()) :: :ok | {:error, term()}
  end

  public_api Jido.Chat.Runtime.Room.Declaration do
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @spec set_desired(t(), desired()) :: {:error, term()} | {:ok, t()}
    @struct definition_key: :required,
            desired: :required,
            inserted_at: :required,
            revision: :required,
            room_id: :required,
            schema_version: :required,
            updated_at: :required
    @type desired() :: :running | :stopped
    @type t() :: %Jido.Chat.Runtime.Room.Declaration{
            definition_key: String.t(),
            desired: desired(),
            inserted_at: DateTime.t(),
            revision: pos_integer(),
            room_id: String.t(),
            schema_version: 1,
            updated_at: DateTime.t()
          }
  end

  internal(Jido.Chat.Runtime.Room.Durable)

  public_api Jido.Chat.Runtime.Room.HistoryRecord do
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @struct inserted_at: :required,
            message_id: :required,
            room_id: :required,
            schema_version: :required,
            sequence: :required,
            signal: :required,
            thread_id: :required
    @type t() :: %Jido.Chat.Runtime.Room.HistoryRecord{
            inserted_at: term(),
            message_id: term(),
            room_id: term(),
            schema_version: term(),
            sequence: term(),
            signal: term(),
            thread_id: term()
          }
  end

  public_api Jido.Chat.Runtime.Room.Membership do
    @spec key(term()) :: String.t()
    @spec member(t()) :: Jido.Agent.Address.t() | String.t()
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @spec statuses() :: [status()]
    @spec transition(t(), status(), term()) :: {:error, term()} | {:ok, t()}
    @struct ended_at: :required,
            inserted_at: :required,
            issuer: :required,
            joined_at: :required,
            member: :required,
            member_key: :required,
            metadata: :required,
            revision: :required,
            room_id: :required,
            schema_version: :required,
            status: :required,
            updated_at: :required
    @type status() :: :active | :revoked | :suspended
    @type t() :: %Jido.Chat.Runtime.Room.Membership{
            ended_at: term(),
            inserted_at: term(),
            issuer: term(),
            joined_at: term(),
            member: term(),
            member_key: term(),
            metadata: term(),
            revision: term(),
            room_id: term(),
            schema_version: term(),
            status: term(),
            updated_at: term()
          }
  end

  public_api Jido.Chat.Runtime.Room.Plugin do
    @function decode_authoring_data: 2
    @function derive_routes: 1
    @function encode_authoring_data: 2
    @function endpoint_kinds: 0
    @function endpoints: 1
    @function id: 0
    @function normalize: 1
    @function verify: 2
    @function verify_connection: 2
    @function vsn: 0
    @macro room: 1
  end

  internal(Jido.Chat.Runtime.Room.Provisioning)

  public_api Jido.Chat.Runtime.Room.Reaction do
    @spec actor(t()) :: Jido.Agent.Address.t() | String.t()
    @spec from_map(map()) :: {:error, term()} | {:ok, t()}
    @spec key(String.t(), String.t(), String.t(), term()) ::
            {:error, :invalid_reaction} | {:ok, {String.t(), String.t(), String.t(), String.t()}}
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @spec statuses() :: [status()]
    @spec to_map(t()) :: map()
    @spec transition(t(), status()) :: {:error, term()} | {:ok, t()}
    @struct actor: :required,
            actor_key: :required,
            id: :required,
            inserted_at: :required,
            message_id: :required,
            reaction: :required,
            revision: :required,
            room_id: :required,
            schema_version: :required,
            status: :required,
            updated_at: :required
    @type actor() :: String.t() | map()
    @type status() :: :active | :removed
    @type t() :: %Jido.Chat.Runtime.Room.Reaction{
            actor: actor(),
            actor_key: String.t(),
            id: String.t(),
            inserted_at: DateTime.t(),
            message_id: String.t(),
            reaction: String.t(),
            revision: pos_integer(),
            room_id: String.t(),
            schema_version: 1,
            status: status(),
            updated_at: DateTime.t()
          }
  end

  public_api Jido.Chat.Runtime.Room.Record do
    @spec from_map(map()) :: {:error, term()} | {:ok, t()}
    @spec kinds() :: [kind()]
    @spec new!(map() | t()) :: t()
    @spec new(map() | t()) :: {:error, term()} | {:ok, t()}
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @spec update(t(), map()) :: {:error, term()} | {:ok, t()}
    @struct id: :required,
            inserted_at: :required,
            kind: :required,
            metadata: :optional,
            name: :optional,
            revision: :optional,
            schema_version: :optional,
            updated_at: :required
    @type kind() :: :channel | :direct | :group | :thread
    @type t() :: %Jido.Chat.Runtime.Room.Record{
            id: binary(),
            inserted_at: %DateTime{
              calendar: term(),
              day: term(),
              hour: term(),
              microsecond: term(),
              minute: term(),
              month: term(),
              second: term(),
              std_offset: term(),
              time_zone: term(),
              utc_offset: term(),
              year: term(),
              zone_abbr: term()
            },
            kind: :channel | :direct | :group | :thread,
            metadata: map(),
            name: binary() | nil | nil,
            revision: integer(),
            schema_version: integer(),
            updated_at: %DateTime{
              calendar: term(),
              day: term(),
              hour: term(),
              microsecond: term(),
              minute: term(),
              month: term(),
              second: term(),
              std_offset: term(),
              time_zone: term(),
              utc_offset: term(),
              year: term(),
              zone_abbr: term()
            }
          }
  end

  internal(Jido.Chat.Runtime.Room.Records)

  public_api Jido.Chat.Runtime.SecretResolver do
    @callback resolve(secret_refs :: map(), context()) :: {:error, term()} | {:ok, map()}
    @type context() :: %{
            account_id: String.t(),
            definition_key: String.t(),
            settings: map(),
            metadata: map()
          }
  end

  internal(Jido.Chat.Runtime.Signal.Room)

  public_api Jido.Chat.Runtime.Signal.Room.AddReaction do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.CheckMember do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.Join do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.Leave do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.MemberChecked do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.Message do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.Post do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.Posted do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.ReactionChanged do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Signal.Room.RemoveReaction do
    @function new!: 0
    @function new!: 1
    @function new: 0
    @function new: 1
    @spec datacontenttype() :: String.t() | nil
    @spec dataschema() :: String.t() | nil
    @spec default_source() :: String.t() | nil
    @spec new!(term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(term(), keyword() | map()) ::
            {:error, String.t() | [Jido.Joi.error()]} | {:ok, Jido.Signal.t()}
    @spec schema() :: Jido.Joi.schema()
    @spec type() :: String.t()
    @spec validate_data(term()) :: Jido.Joi.result()
  end

  public_api Jido.Chat.Runtime.Storage do
    @spec capabilities(module()) :: [module()]
    @spec supports?(module(), module()) :: boolean()
    @spec validate(selection(), [module()]) :: :ok | {:error, term()}
    @type selection() :: {module(), term()}
  end

  public_api Jido.Chat.Runtime.Storage.Adapter do
    @macro __using__(keyword()) :: Macro.t()
    @spec capabilities() :: [module()]
  end

  public_api Jido.Chat.Runtime.Storage.Bindings do
    @callback get_binding(term(), String.t(), String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Bridge.Binding.t() | nil}
    @callback insert_binding(term(), Jido.Chat.Runtime.Bridge.Binding.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Bridge.Binding.t()}
    @callback list_bindings(term(), String.t(), [query_option()]) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Bridge.Binding.t()]}
    @callback update_binding(
                term(),
                String.t(),
                String.t(),
                pos_integer(),
                Jido.Chat.Runtime.Bridge.Binding.t()
              ) :: {:error, term()} | {:ok, Jido.Chat.Runtime.Bridge.Binding.t()}
    @type query_option() ::
            {:after, String.t()}
            | {:direction, Jido.Chat.Runtime.Bridge.Binding.direction()}
            | {:enabled, boolean()}
            | {:limit, pos_integer()}
  end

  public_api Jido.Chat.Runtime.Storage.Commit do
    @callback commit(resource :: term(), [command()]) :: {:error, term()} | {:ok, [term()]}
    @type command() ::
            {:delete_room, String.t(), pos_integer()}
            | {:delete_room_declaration, String.t(), pos_integer()}
            | {:insert_binding, Jido.Chat.Runtime.Bridge.Binding.t()}
            | {:insert_connection, Jido.Chat.Runtime.Connection.Declaration.t()}
            | {:insert_history, Jido.Chat.Runtime.Room.HistoryRecord.t()}
            | {:insert_membership, Jido.Chat.Runtime.Room.Membership.t()}
            | {:insert_reaction, Jido.Chat.Runtime.Room.Reaction.t()}
            | {:insert_room, Jido.Chat.Runtime.Room.Record.t()}
            | {:insert_room_declaration, Jido.Chat.Runtime.Room.Declaration.t()}
            | {:put_link, map()}
            | {:put_work, map()}
            | {:update_binding, String.t(), String.t(), pos_integer(), Jido.Chat.Runtime.Bridge.Binding.t()}
            | {:update_connection, String.t(), pos_integer(), Jido.Chat.Runtime.Connection.Declaration.t()}
            | {:update_membership, String.t(), String.t(), pos_integer(), Jido.Chat.Runtime.Room.Membership.t()}
            | {:update_reaction, String.t(), String.t(), String.t(), String.t(), pos_integer(),
               Jido.Chat.Runtime.Room.Reaction.t()}
            | {:update_room, String.t(), pos_integer(), Jido.Chat.Runtime.Room.Record.t()}
            | {:update_room_declaration, String.t(), pos_integer(), Jido.Chat.Runtime.Room.Declaration.t()}
            | {:update_work, String.t(), Jido.Chat.Runtime.Storage.Outbox.status(), map()}
  end

  public_api Jido.Chat.Runtime.Storage.Connections do
    @callback get_connection(term(), String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Connection.Declaration.t() | nil}
    @callback insert_connection(term(), Jido.Chat.Runtime.Connection.Declaration.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Connection.Declaration.t()}
    @callback list_connections(term()) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Connection.Declaration.t()]}
    @callback update_connection(
                term(),
                String.t(),
                pos_integer(),
                Jido.Chat.Runtime.Connection.Declaration.t()
              ) :: {:error, term()} | {:ok, Jido.Chat.Runtime.Connection.Declaration.t()}
  end

  public_api Jido.Chat.Runtime.Storage.Dets do
    @spec format_version() :: pos_integer()
    @spec start_link([option()]) :: GenServer.on_start()
    @type option() :: {:id, term()} | {:name, GenServer.name()} | {:path, Path.t()} | {:table, atom()}
  end

  internal(Jido.Chat.Runtime.Storage.Engine)

  public_api Jido.Chat.Runtime.Storage.History do
    @callback get_history(term(), String.t(), String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.HistoryRecord.t() | nil}
    @callback insert_history(term(), Jido.Chat.Runtime.Room.HistoryRecord.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.HistoryRecord.t()}
    @callback last_history_sequence(term(), String.t()) :: {:error, term()} | {:ok, non_neg_integer()}
    @callback list_history(term(), String.t(), keyword()) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Room.HistoryRecord.t()]}
  end

  public_api Jido.Chat.Runtime.Storage.Links do
    @callback link_for_external(
                resource :: term(),
                account_id :: String.t(),
                external_room_id :: String.t(),
                external_message_id :: String.t()
              ) :: {:error, term()} | {:ok, link() | nil}
    @callback link_for_local(
                resource :: term(),
                account_id :: String.t(),
                local_message_id :: String.t()
              ) :: {:error, term()} | {:ok, link() | nil}
    @callback links_for_local(
                resource :: term(),
                account_id :: String.t(),
                local_message_id :: String.t()
              ) :: {:error, term()} | {:ok, [link()]}
    @callback put_link(resource :: term(), link()) :: {:error, term()} | {:ok, link()}
    @type link() :: %{
            :account_id => String.t(),
            :local_message_id => String.t(),
            :external_room_id => String.t(),
            :external_message_id => String.t(),
            optional(atom()) => term()
          }
  end

  public_api Jido.Chat.Runtime.Storage.Memberships do
    @callback get_membership(term(), String.t(), String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Membership.t() | nil}
    @callback insert_membership(term(), Jido.Chat.Runtime.Room.Membership.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Membership.t()}
    @callback list_memberships(term(), String.t(), keyword()) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Room.Membership.t()]}
    @callback update_membership(
                term(),
                String.t(),
                String.t(),
                pos_integer(),
                Jido.Chat.Runtime.Room.Membership.t()
              ) :: {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Membership.t()}
  end

  public_api Jido.Chat.Runtime.Storage.Memory do
    @function child_spec: 1
    @function start_link: 0
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Jido.Chat.Runtime.Storage.Outbox do
    @callback get_work(resource :: term(), id :: String.t()) :: {:error, term()} | {:ok, nil | work()}
    @callback list_work(resource :: term(), account_id :: String.t(), keyword()) ::
                {:error, term()} | {:ok, [work()]}
    @callback put_work(resource :: term(), work()) :: {:error, term()} | {:ok, work()}
    @callback update_work(resource :: term(), id :: String.t(), status(), map()) ::
                {:error, term()} | {:ok, work()}
    @spec statuses() :: [status()]
    @spec valid_transition?(status(), status()) :: boolean()
    @type status() :: :claimed | :completed | :failed | :pending | :submitted | :unknown
    @type work() :: %{
            :id => String.t(),
            :account_id => String.t(),
            :status => status(),
            optional(atom()) => term()
          }
  end

  public_api Jido.Chat.Runtime.Storage.Reactions do
    @callback get_reaction(term(), String.t(), String.t(), String.t(), String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Reaction.t() | nil}
    @callback insert_reaction(term(), Jido.Chat.Runtime.Room.Reaction.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Reaction.t()}
    @callback list_reactions(term(), String.t(), [query_option()]) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Room.Reaction.t()]}
    @callback update_reaction(
                term(),
                String.t(),
                String.t(),
                String.t(),
                String.t(),
                pos_integer(),
                Jido.Chat.Runtime.Room.Reaction.t()
              ) :: {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Reaction.t()}
    @type query_option() ::
            {:after, String.t()}
            | {:limit, pos_integer()}
            | {:message_id, String.t()}
            | {:message_ids, [String.t()]}
            | {:status, Jido.Chat.Runtime.Room.Reaction.status()}
  end

  public_api Jido.Chat.Runtime.Storage.RoomDeclarations do
    @callback delete_room_declaration(term(), String.t(), pos_integer()) ::
                {:error, term()} | {:ok, :ok}
    @callback get_room_declaration(term(), String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Declaration.t() | nil}
    @callback insert_room_declaration(term(), Jido.Chat.Runtime.Room.Declaration.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Declaration.t()}
    @callback list_room_declarations(term()) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Room.Declaration.t()]}
    @callback update_room_declaration(
                term(),
                String.t(),
                pos_integer(),
                Jido.Chat.Runtime.Room.Declaration.t()
              ) :: {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Declaration.t()}
  end

  public_api Jido.Chat.Runtime.Storage.Rooms do
    @callback delete_room(resource :: term(), String.t(), pos_integer()) ::
                {:error, term()} | {:ok, :ok}
    @callback get_room(resource :: term(), id :: String.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Record.t() | nil}
    @callback insert_room(resource :: term(), Jido.Chat.Runtime.Room.Record.t()) ::
                {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Record.t()}
    @callback list_rooms(resource :: term(), [query_option()]) ::
                {:error, term()} | {:ok, [Jido.Chat.Runtime.Room.Record.t()]}
    @callback update_room(
                resource :: term(),
                String.t(),
                pos_integer(),
                Jido.Chat.Runtime.Room.Record.t()
              ) :: {:error, term()} | {:ok, Jido.Chat.Runtime.Room.Record.t()}
    @type query_option() ::
            {:after, String.t()}
            | {:kind, Jido.Chat.Runtime.Room.Record.kind()}
            | {:limit, pos_integer()}
  end

  public_api Jido.Chat.Runtime.Supervisor do
    @function start_link: 1
    @spec connection_status(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec list_connections(module()) :: {:error, term()} | {:ok, [map()]}
    @spec list_rooms(module()) :: {:error, term()} | {:ok, [map()]}
    @spec reconcile(module()) :: {:error, term()} | {:ok, map()}
    @spec restart_connection(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec restart_room(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec room_status(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec start_connection(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec start_link(module(), keyword()) :: Supervisor.on_start()
    @spec start_room(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec status(module()) :: {:error, term()} | {:ok, map()}
    @spec stop_connection(module(), String.t()) :: {:error, term()} | {:ok, map()}
    @spec stop_room(module(), String.t()) :: {:error, term()} | {:ok, map()}
  end
end
