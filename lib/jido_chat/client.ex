defmodule Jido.Chat.Client do
  @moduledoc """
  Immutable provider configuration. Construction starts no process and performs no I/O.

  Credentials and transport options stay in this local value. They never enter
  request or result Signals. The host loads credentials and selects transport policy.
  """
  alias Jido.Chat.Signal.{Identity, Policy}

  @schema Jido.Joi.struct(
            __MODULE__,
            %{
              id: Jido.Joi.string() |> Jido.Joi.refine({__MODULE__, :client_id, []}),
              adapter: Jido.Joi.atom(),
              source: Jido.Joi.string() |> Jido.Joi.min(1),
              credentials: Jido.Joi.map() |> Jido.Joi.default(%{}),
              config: Jido.Joi.any() |> Jido.Joi.refine({__MODULE__, :keyword_config, []}) |> Jido.Joi.default([]),
              transport: Jido.Joi.atom() |> Jido.Joi.nullable() |> Jido.Joi.default(nil)
            },
            coerce: true
          )
  @type t :: unquote(Jido.Joi.type_spec(@schema))
  @enforce_keys Jido.Joi.enforce_keys(@schema)
  defstruct Jido.Joi.struct_fields(@schema)

  @doc "Builds an immutable client from explicit configuration."
  @spec new(module(), keyword()) :: {:ok, t()} | {:error, Jido.Chat.Errors.Contract.t()}
  def new(adapter, opts) when is_atom(adapter) and is_list(opts) do
    with true <- Keyword.keyword?(opts),
         true <- length(Keyword.keys(opts)) == length(Enum.uniq(Keyword.keys(opts))),
         true <- Keyword.keys(opts) -- [:id, :credentials, :config, :transport] == [],
         true <- Enum.all?([:credentials, :config], &(not Keyword.has_key?(opts, &1) or not is_nil(opts[&1]))),
         true <- Code.ensure_loaded?(adapter),
         true <-
           Enum.all?([channel_type: 0, capabilities: 0, invoke: 3, normalize: 3], fn {name, arity} ->
             function_exported?(adapter, name, arity)
           end),
         channel_type when is_atom(channel_type) and not is_nil(channel_type) <- adapter.channel_type(),
         :ok <- Jido.Chat.Adapter.validate_capabilities(adapter),
         attrs = opts |> Map.new() |> Map.put(:adapter, adapter) |> Map.put(:source, Identity.client_source(opts[:id])),
         attrs = Map.put_new_lazy(attrs, :transport, fn -> default_transport(adapter) end),
         {:ok, client} <- Jido.Joi.parse(@schema, attrs) do
      {:ok, client}
    else
      _ -> Policy.error(:invalid_client)
    end
  rescue
    _ -> Policy.error(:invalid_client)
  end

  def new(_, _), do: Policy.error(:invalid_client)

  @doc false
  @spec client_id(term(), keyword()) :: :ok | {:error, String.t()}
  def client_id(value, _opts) do
    Identity.client_source(value)
    :ok
  rescue
    _ -> {:error, "expected a non-empty UTF-8 client ID of at most 128 bytes"}
  end

  @doc false
  @spec keyword_config(term(), keyword()) :: :ok | {:error, String.t()}
  def keyword_config(value, _opts) do
    if is_list(value) and Keyword.keyword?(value), do: :ok, else: {:error, "expected keyword configuration"}
  end

  @doc "Builds a client or raises a contract error."
  @spec new!(module(), keyword()) :: t()
  def new!(adapter, opts) do
    case new(adapter, opts) do
      {:ok, client} -> client
      {:error, error} -> raise error
    end
  end

  defp default_transport(adapter) do
    if function_exported?(adapter, :default_transport, 0), do: adapter.default_transport(), else: nil
  end
end

defimpl Inspect, for: Jido.Chat.Client do
  import Inspect.Algebra

  def inspect(client, opts) do
    concat(["#Jido.Chat.Client<", to_doc(%{id: client.id, adapter: client.adapter, source: client.source}, opts), ">"])
  end
end
