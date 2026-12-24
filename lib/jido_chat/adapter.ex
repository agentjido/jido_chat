defmodule Jido.Chat.Adapter do
  @moduledoc """
  Stateless provider contract. An adapter maps one validated request Signal to
  one canonical result value. The SDK wraps that value in a result Signal.

  `normalize/3` maps private provider input to an immutable Delivery of facts.
  The host owns webhook verification, acknowledgements, listeners, storage,
  retries, and publication. Client construction and capability reads perform no I/O.

  An adapter that declares `stream_text: :native` handles the StreamText request
  in `invoke/3`. Its source Enumerable is `opts[:stream]`. The adapter selects its
  delivery method and consumes the source in the Action execution task. Return the final
  canonical message, as for SendMessage. Do not put the source in a Signal.

  An adapter that links an account interactively, such as by QR code, implements
  the optional `c:authenticate/3` callback. Hosts call it through `authenticate/4`.
  Core validates the request and delegates; the adapter owns challenges and
  session state, and the authorized host owns persistence and activation.

  An adapter that can replace a message's attachments declares
  `edit_attachments: :native` in addition to `edit_message: :native`, for
  example with `native_capabilities([:edit_message, :edit_attachments])`. Text
  edit support does not imply it. Core rejects an EditMessage request with
  `files` before `invoke/3` unless both are native. A declaring adapter reads the
  file sources from the request's `data["files"]`, as SendFile carries
  `data["source"]`, and owns attachment limits and upload delivery. When it knows
  the attachments after the edit, it reports them in the message result's
  `media`; `media: []` confirms that every attachment was removed.
  """
  alias Jido.Chat.{Client, Delivery}
  alias Jido.Chat.Operations.Definition, as: Operation
  alias Jido.Chat.Operations.Definitions
  # Core features refine an operation and have no request of their own.
  @features [:edit_attachments]
  @type capabilities :: %{optional(atom()) => :native | :unsupported}

  @typedoc "An interactive authentication command for one opaque session."
  @type authentication_request ::
          %{op: :begin}
          | %{op: :status | :retry | :cancel, session: term()}
          | %{op: :confirm, session: term(), account_id: String.t()}

  @typedoc "A sanitized authentication phase. It never carries credentials."
  @type authentication_response :: %{
          :phase => :pending | :challenge | :authenticated | :saved | :failed | :cancelled,
          :session => term(),
          optional(:challenge) => %{type: :qr, value: String.t(), expires_at: term()},
          optional(:account) => %{external_id: String.t(), display_name: String.t() | nil},
          optional(:receipt) => map(),
          optional(:runtime_pending) => boolean(),
          optional(:summary) => String.t()
        }

  @typedoc "The result of an authentication command."
  @type authentication_result :: {:ok, authentication_response()} | {:error, atom()}

  @callback channel_type() :: atom()
  @callback capabilities() :: capabilities()
  @callback default_transport() :: module()
  @callback invoke(Client.t(), Jido.Signal.t(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback normalize(Client.t(), term(), keyword()) :: {:ok, Delivery.t()} | {:error, term()}
  @doc "Declares provider operations for discovery and execution."
  @callback operation_definitions() :: [Operation.t()]
  @callback event_definitions() :: [module()]

  @doc """
  Handles begin, status, retry, confirm, and cancel for an authorized, non-nil owner.

  Options are trusted host configuration. Session handles stay opaque. Responses
  must not contain credentials, raw provider errors, or host context.
  """
  @callback authenticate(authentication_request(), owner_id :: term(), keyword()) ::
              authentication_result()
  @optional_callbacks default_transport: 0,
                      operation_definitions: 0,
                      event_definitions: 0,
                      authenticate: 3

  @doc "Declares a stateless provider adapter."
  @spec __using__(keyword()) :: Macro.t()
  defmacro __using__(_opts) do
    quote do
      @behaviour Jido.Chat.Adapter
    end
  end

  @doc "Returns provider extension request/Action pairs; core operations are separate."
  @spec operations(module()) :: [{module(), module()}]
  def operations(adapter) do
    adapter |> Definitions.for_adapter() |> Enum.map(&Operation.pair/1) |> Enum.sort()
  end

  @doc "Returns admitted incoming facts; older adapters admit the core fact set."
  @spec event_definitions(module()) :: [module()]
  def event_definitions(adapter) do
    if function_exported?(adapter, :event_definitions, 0),
      do: adapter.event_definitions(),
      else: Jido.Chat.event_definitions()
  end

  @doc """
  Returns a capability map for every core operation and core feature: those in
  `native` are `:native` and the rest `:unsupported`. Adapters use it in
  `capabilities/0`.

  The only core feature is `:edit_attachments`. It is declared separately from
  `:edit_message`: an EditMessage request with `files` needs both. Raises
  `ArgumentError` for a name that is neither a core operation nor a core
  feature, so a typo cannot silently mark an operation unsupported.
  """
  @spec native_capabilities([atom()]) :: capabilities()
  def native_capabilities(native) when is_list(native) do
    names = Enum.map(Definitions.definitions(), & &1.capability) ++ @features

    case native -- names do
      [] -> Map.new(names, &{&1, if(&1 in native, do: :native, else: :unsupported)})
      unknown -> raise ArgumentError, "unknown core operations or features: #{inspect(unknown)}"
    end
  end

  @doc """
  Returns the core operation that a request Signal type names, or `nil` for a
  type that is not a core request. Adapters use it to dispatch in `invoke/3`.
  """
  @spec core_operation(String.t()) :: atom() | nil
  def core_operation(type) do
    case Definitions.lookup(type) do
      {_, operation, _, _, _} -> operation
      nil -> nil
    end
  end

  @doc """
  Runs optional interactive authentication.

  Returns `{:error, :invalid_request}` for a malformed request, nil owner, or
  invalid options, and `{:error, :unsupported}` when the adapter has no
  `c:authenticate/3`. Otherwise it returns the callback result unchanged. The
  host must authorize the owner before every call.
  """
  @spec authenticate(module(), authentication_request(), term(), keyword()) :: authentication_result()
  def authenticate(adapter, request, owner_id, opts \\ []) do
    cond do
      not is_atom(adapter) or is_nil(owner_id) or not (is_list(opts) and Keyword.keyword?(opts)) or
          not valid_authentication_request?(request) ->
        {:error, :invalid_request}

      not (Code.ensure_loaded?(adapter) and function_exported?(adapter, :authenticate, 3)) ->
        {:error, :unsupported}

      true ->
        adapter.authenticate(request, owner_id, opts)
    end
  end

  defp valid_authentication_request?(%{op: :begin}), do: true

  defp valid_authentication_request?(%{op: op, session: session}) when op in [:status, :retry, :cancel],
    do: not is_nil(session)

  defp valid_authentication_request?(%{op: :confirm, session: session, account_id: id}),
    do: not is_nil(session) and is_binary(id) and byte_size(id) > 0

  defp valid_authentication_request?(_), do: false

  @doc """
  Returns explicit operation and feature support. No fallback is inferred.

  Every core operation and the `:edit_attachments` feature has a status; a
  missing declaration is `:unsupported`.
  """
  @spec capabilities(module()) :: capabilities()
  def capabilities(adapter) do
    case validate_capabilities(adapter) do
      :ok ->
        declared = adapter.capabilities()
        names = Enum.map(Definitions.definitions(), & &1.capability) ++ @features
        operations = Map.new(names, &{&1, Map.get(declared, &1, :unsupported)})

        Map.merge(declared, operations)

      {:error, error} ->
        raise error
    end
  end

  @doc "Validates explicit operation statuses without calling a provider."
  @spec validate_capabilities(module()) :: :ok | {:error, Jido.Chat.Errors.Contract.t()}
  def validate_capabilities(adapter) do
    true = Code.ensure_loaded?(adapter)
    declared = adapter.capabilities()

    valid =
      is_map(declared) and
        Enum.all?(declared, fn {key, status} -> is_atom(key) and status in [:native, :unsupported] end) and
        (declared[:edit_attachments] != :native or declared[:edit_message] == :native) and
        valid_extensions?(adapter)

    if valid, do: :ok, else: Jido.Chat.Signal.Policy.error(:invalid_capabilities)
  rescue
    _ -> Jido.Chat.Signal.Policy.error(:invalid_capabilities)
  end

  defp valid_extensions?(adapter) do
    extensions = Definitions.for_adapter(adapter)
    events = event_definitions(adapter)
    operations = Definitions.definitions() ++ extensions
    types = Enum.map(operations, & &1.request.type())

    definitions =
      (Enum.flat_map(operations, &Operation.signal_definitions/1) ++ Jido.Chat.event_definitions() ++ events)
      |> Enum.uniq()

    _catalog = Jido.Signal.Catalog.new!(definitions)

    length(types) == length(Enum.uniq(types)) and
      Enum.all?(extensions, &valid_operation?/1) and Enum.all?(events, &fact_definition?/1)
  end

  defp valid_operation?(%Operation{} = operation) do
    instruction = Jido.Instruction.template(:action, operation.action)

    match?({:ok, _}, Jido.Instruction.bind(instruction, %{}, %{})) and
      Jido.Joi.Schema.schema?(operation.result_schema) and
      operation.action.schema() == operation.request.schema() and
      operation.action.output_schema() == operation.completed.schema()
  end

  defp fact_definition?(definition) do
    if Jido.Signal.defined?(definition) do
      case definition.schema() do
        %{fields: fields} when is_map(fields) or is_list(fields) ->
          fields = Map.new(fields)
          Enum.all?(["item_id", "delivery_id"], &match?(%{meta: %{required: true}}, fields[&1]))

        _ ->
          false
      end
    else
      false
    end
  end

  @doc "Renders a Markdown value."
  @spec render_markdown(term(), keyword()) :: String.t()
  def render_markdown(value, _opts \\ []), do: value |> Jido.Chat.Markdown.new() |> Jido.Chat.Markdown.stringify()
  @doc "Renders a card value."
  @spec render_card(term(), keyword()) :: map()
  def render_card(value, _opts \\ []), do: value |> Jido.Chat.Card.normalize() |> Jido.Chat.Card.to_adapter_payload()
  @doc "Renders a modal value."
  @spec render_modal(term(), keyword()) :: map()
  def render_modal(value, _opts \\ []), do: value |> Jido.Chat.Modal.new() |> Jido.Chat.Modal.to_adapter_payload()
  @doc "Renders a finite stream value."
  @spec render_stream(Enumerable.t()) :: String.t() | nil
  def render_stream(value), do: Jido.Chat.Markdown.StreamRenderer.render(value)
end
