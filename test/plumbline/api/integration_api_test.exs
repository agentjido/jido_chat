defmodule Jido.Chat.PublicAPI.IntegrationTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Plugin do
    @function decode_authoring_data: 2
    @function derive_routes: 1
    @function encode_authoring_data: 2
    @function endpoint_kinds: 0
    @function endpoints: 1
    @function id: 0
    @function verify_connection: 2
    @function vsn: 0
    @macro chat: 1
    @spec connections(pid()) :: [map()]
    @spec ingest(pid(), atom(), Jido.Signal.t()) :: term()
    @spec status(pid()) :: %{optional(atom()) => map()}
  end

  internal(Jido.Chat.Plugin.Chat.Connection)

  internal(Jido.Chat.Plugin.Chat.Connection.Client)

  internal(Jido.Chat.Plugin.Chat.Connection.Client.Options)

  internal(Jido.Chat.Plugin.Chat.Connection.Options)

  internal(Jido.Chat.Plugin.Chat.Connection.Source)

  internal(Jido.Chat.Plugin.Chat.Connection.Source.Options)

  internal(Jido.Chat.Plugin.Chat.Options)

  internal(Jido.Chat.Plugin.ClientSpec)

  internal(Jido.Chat.Plugin.Connection)

  public_api Jido.Chat.Plugin.Deliver do
    @struct signal: :required
    @type t() :: %Jido.Chat.Plugin.Deliver{signal: Jido.Signal.t()}
  end

  public_api Jido.Chat.Plugin.Execute do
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

  public_api Jido.Chat.Plugin.Ingress do
  end

  internal(Jido.Chat.Plugin.Patterns)

  internal(Jido.Chat.Plugin.SourceSpec)

  public_api Jido.Chat.Sensor do
    @function child_spec: 1
    @function push: 2
    @spec push(GenServer.server(), [Jido.Signal.t()], timeout()) :: :ok | {:error, atom()}
    @spec start_link(keyword()) :: GenServer.on_start()
    @spec status(GenServer.server()) :: map()
    @spec valid_source?(module()) :: boolean()
  end

  public_api Jido.Chat.Sensor.Source do
    @callback key(Jido.Chat.Client.t(), keyword()) :: term()
    @callback mode() :: :poll | :push
    @callback poll_interval(keyword()) :: pos_integer()
    @callback read(Jido.Chat.Client.t(), term(), keyword()) ::
                {:error, term()} | {:ok, [Jido.Signal.t()], term()}
    @callback signal_types() :: [String.t()]
    @callback start_link(Jido.Chat.Client.t(), pid(), keyword()) :: {:error, term()} | {:ok, pid()}
    @optional_callbacks key: 2
    @optional_callbacks poll_interval: 1
    @optional_callbacks read: 3
    @optional_callbacks start_link: 3
  end
end
