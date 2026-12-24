defmodule Jido.Chat.PublicAPI.CoreTest do
  use Plumbline.APICase, async: true

  internal(Inspect.Jido.Chat.Client)

  public_api Jido.Chat do
    @function add_reaction: 4
    @function create_thread: 3
    @function delete_message: 3
    @function download_file: 2
    @function edit_message: 4
    @function emoji: 1
    @function execute: 2
    @function fetch_metadata: 2
    @function normalize: 2
    @function remove_reaction: 4
    @function send_file: 3
    @function send_message: 2
    @function send_text: 3
    @function start_typing: 2
    @function stream_text: 3
    @spec actions() :: [module()]
    @spec actions(Jido.Chat.Client.t()) :: [module()]
    @spec add_reaction(Jido.Chat.Client.t(), String.t(), String.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec capabilities(Jido.Chat.Client.t()) :: Jido.Chat.Adapter.capabilities()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec catalog(Jido.Chat.Client.t()) :: Jido.Signal.Catalog.t()
    @spec create_thread(Jido.Chat.Client.t(), String.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec delete_message(Jido.Chat.Client.t(), String.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec download_file(Jido.Chat.Client.t(), map(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec edit_message(Jido.Chat.Client.t(), String.t(), String.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec emoji(String.t(), keyword()) :: String.t()
    @spec event_definitions() :: [module()]
    @spec event_definitions(Jido.Chat.Client.t()) :: [module()]
    @spec execute(Jido.Chat.Client.t(), Jido.Signal.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec fetch_metadata(Jido.Chat.Client.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec normalize(Jido.Chat.Client.t(), term(), keyword()) ::
            {:error, term()} | {:ok, Jido.Chat.Delivery.t()}
    @spec operations() :: [{module(), module()}]
    @spec operations(Jido.Chat.Client.t()) :: [{module(), module()}]
    @spec remove_reaction(Jido.Chat.Client.t(), String.t(), String.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec send_file(Jido.Chat.Client.t(), String.t(), map(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec send_message(Jido.Chat.Client.t(), map(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec send_text(Jido.Chat.Client.t(), String.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec signal_definitions() :: [module()]
    @spec signal_definitions(Jido.Chat.Client.t()) :: [module()]
    @spec start_typing(Jido.Chat.Client.t(), String.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec stream_text(Jido.Chat.Client.t(), String.t(), Enumerable.t(), keyword()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
  end

  public_api Jido.Chat.AI do
    @spec to_messages([Jido.Chat.Message.t()]) :: [map()]
  end

  public_api Jido.Chat.Actor do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct avatar_url: :optional,
            display_name: :optional,
            id: :required,
            is_self: :optional,
            kind: :optional,
            metadata: :optional,
            username: :optional
    @type t() :: %Jido.Chat.Actor{
            avatar_url: binary() | nil | nil,
            display_name: binary() | nil | nil,
            id: binary(),
            is_self: boolean(),
            kind: :agent | :bot | :human | :system | :unknown,
            metadata: map(),
            username: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Adapter do
    @callback authenticate(authentication_request(), owner_id :: term(), keyword()) ::
                authentication_result()
    @callback capabilities() :: capabilities()
    @callback channel_type() :: atom()
    @callback default_transport() :: module()
    @callback event_definitions() :: [module()]
    @callback invoke(Jido.Chat.Client.t(), Jido.Signal.t(), keyword()) ::
                {:error, term()} | {:ok, map()}
    @callback normalize(Jido.Chat.Client.t(), term(), keyword()) ::
                {:error, term()} | {:ok, Jido.Chat.Delivery.t()}
    @callback operation_definitions() :: [Jido.Chat.Operations.Definition.t()]
    @function authenticate: 3
    @function render_card: 1
    @function render_markdown: 1
    @function render_modal: 1
    @macro __using__(keyword()) :: Macro.t()
    @optional_callbacks authenticate: 3
    @optional_callbacks default_transport: 0
    @optional_callbacks event_definitions: 0
    @optional_callbacks operation_definitions: 0
    @spec authenticate(module(), authentication_request(), term(), keyword()) ::
            authentication_result()
    @spec capabilities(module()) :: capabilities()
    @spec core_operation(String.t()) :: atom() | nil
    @spec event_definitions(module()) :: [module()]
    @spec native_capabilities([atom()]) :: capabilities()
    @spec operations(module()) :: [{module(), module()}]
    @spec render_card(term(), keyword()) :: map()
    @spec render_markdown(term(), keyword()) :: String.t()
    @spec render_modal(term(), keyword()) :: map()
    @spec render_stream(Enumerable.t()) :: String.t() | nil
    @spec validate_capabilities(module()) :: :ok | {:error, Jido.Chat.Errors.Contract.t()}
    @type authentication_request() ::
            %{op: :begin}
            | %{op: :cancel | :retry | :status, session: term()}
            | %{op: :confirm, session: term(), account_id: String.t()}
    @type authentication_response() :: %{
            :phase => :authenticated | :cancelled | :challenge | :failed | :pending | :saved,
            :session => term(),
            optional(:challenge) => %{type: :qr, value: String.t(), expires_at: term()},
            optional(:account) => %{external_id: String.t(), display_name: String.t() | nil},
            optional(:receipt) => map(),
            optional(:runtime_pending) => boolean(),
            optional(:summary) => String.t()
          }
    @type authentication_result() :: {:error, atom()} | {:ok, authentication_response()}
    @type capabilities() :: %{optional(atom()) => :native | :unsupported}
  end

  public_api Jido.Chat.AdapterTestKit do
    @macro __using__(keyword()) :: Macro.t()
    @spec supported?(module(), atom()) :: boolean()
  end

  public_api Jido.Chat.AdapterTestKit.Assertions do
    @function assert_json_round_trip: 1
    @function assert_operation_failure: 1
    @function assert_operation_success: 1
    @spec assert_capability_coherence(module()) :: :ok
    @spec assert_delivery(Jido.Chat.Client.t(), term()) :: Jido.Chat.Delivery.t()
    @spec assert_json_round_trip(Jido.Signal.t(), Jido.Signal.Catalog.t()) :: :ok
    @spec assert_operation_failure(term(), Jido.Signal.Catalog.t()) :: Jido.Signal.t()
    @spec assert_operation_success(term(), Jido.Signal.Catalog.t()) :: Jido.Signal.t()
    @spec assert_unsupported_operations(Jido.Chat.Client.t() | module()) :: :ok
  end

  public_api Jido.Chat.AdapterTestKit.Factories do
    @function message_received: 1
    @function operation_request: 2
    @spec message_received(Jido.Chat.Client.t(), map()) :: Jido.Signal.t()
    @spec operation_request(Jido.Chat.Client.t(), atom(), map()) :: Jido.Signal.t()
    @spec request(module(), map()) :: Jido.Signal.t()
  end

  public_api Jido.Chat.Authorizer do
    @callback authorize(Jido.Chat.Principal.t(), atom(), map(), map()) :: :ok | {:error, atom()}
    @spec authorize(module(), Jido.Chat.Principal.t(), atom(), map(), map()) :: :ok | {:error, term()}
    @spec valid?(term()) :: boolean()
  end

  public_api Jido.Chat.Authorizer.DenyAll do
  end

  public_api Jido.Chat.Authorizer.Room do
  end

  public_api Jido.Chat.Authorizer.RoomRoles do
  end

  public_api Jido.Chat.Client do
    @spec new!(module(), keyword()) :: t()
    @spec new(module(), keyword()) :: {:error, Jido.Chat.Errors.Contract.t()} | {:ok, t()}
    @struct adapter: :required,
            config: :optional,
            credentials: :optional,
            id: :required,
            source: :required,
            transport: :optional
    @type t() :: %Jido.Chat.Client{
            adapter: atom(),
            config: any(),
            credentials: map(),
            id: binary(),
            source: binary(),
            transport: atom() | nil | nil
          }
  end

  public_api Jido.Chat.Content do
    @function tool_result: 2
    @function tool_use: 2
    @spec card(Jido.Chat.Card.t() | map()) :: t()
    @spec fallback_text(t()) :: String.t()
    @spec file(Jido.Chat.FileSource.t() | map()) :: t()
    @spec from_map(map()) :: t()
    @spec markdown(Jido.Chat.Markdown.t() | String.t() | map()) :: t()
    @spec media(Jido.Chat.Media.t() | map()) :: t()
    @spec new(String.t() | map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec text(String.t()) :: t()
    @spec to_map(t()) :: map()
    @spec tool_result(String.t(), term(), boolean()) :: t()
    @spec tool_use(String.t(), String.t(), map()) :: t()
    @struct card: :optional,
            file: :optional,
            kind: :required,
            markdown: :optional,
            media: :optional,
            metadata: :optional,
            text: :optional,
            tool_call_id: :optional,
            tool_error: :optional,
            tool_input: :optional,
            tool_name: :optional,
            tool_result: :optional
    @type t() :: %Jido.Chat.Content{
            card:
              %Jido.Chat.Card{
                components: term(),
                id: term(),
                markdown: term(),
                metadata: term(),
                summary: term(),
                title: term()
              }
              | nil
              | nil,
            file:
              %Jido.Chat.FileSource{
                content_base64: term(),
                filename: term(),
                kind: term(),
                media_type: term(),
                metadata: term(),
                reference: term(),
                url: term()
              }
              | nil
              | nil,
            kind: :card | :file | :markdown | :media | :text | :tool_result | :tool_use,
            markdown: %Jido.Chat.Markdown{metadata: term(), root: term()} | nil | nil,
            media:
              %Jido.Chat.Media{
                alt_text: term(),
                audio_role: term(),
                caption: term(),
                duration: term(),
                height: term(),
                kind: term(),
                media_type: term(),
                metadata: term(),
                name: term(),
                source: term(),
                width: term()
              }
              | nil
              | nil,
            metadata: map(),
            text: binary() | nil | nil,
            tool_call_id: binary() | nil | nil,
            tool_error: boolean(),
            tool_input: map() | nil | nil,
            tool_name: binary() | nil | nil,
            tool_result: any() | nil | nil
          }
  end

  public_api Jido.Chat.Delivery do
    @spec new(Jido.Chat.Client.t(), String.t(), [Jido.Signal.t()]) ::
            {:error, Jido.Chat.Errors.Contract.t()} | {:ok, t()}
    @spec validate(Jido.Chat.Client.t(), t()) :: {:error, Jido.Chat.Errors.Contract.t()} | {:ok, t()}
    @struct id: :required, signals: :required
    @type t() :: %Jido.Chat.Delivery{
            id: binary(),
            signals: [
              %Jido.Signal{
                data: term(),
                data_base64?: term(),
                data_present?: term(),
                datacontenttype: term(),
                dataschema: term(),
                extensions: term(),
                id: term(),
                source: term(),
                specversion: term(),
                subject: term(),
                time: term(),
                type: term()
              }
            ]
          }
  end

  public_api Jido.Chat.Error do
    @function exception: 0
    @spec exception(opts :: Keyword.t()) :: %Jido.Chat.Error{
            __exception__: term(),
            bread_crumbs: term(),
            class: term(),
            code: term(),
            path: term(),
            signal: term(),
            splode: term(),
            stacktrace: term(),
            vars: term()
          }
    @struct __exception__: :optional,
            bread_crumbs: :optional,
            class: :optional,
            code: :optional,
            path: :optional,
            signal: :optional,
            splode: :optional,
            stacktrace: :optional,
            vars: :optional
    @type t() :: %Jido.Chat.Error{
            __exception__: term(),
            bread_crumbs: term(),
            class: term(),
            code: atom(),
            path: term(),
            signal: Jido.Signal.t(),
            splode: term(),
            stacktrace: term(),
            vars: term()
          }
  end

  public_api Jido.Chat.Errors do
    @function splode_error?: 2
    @function traverse_errors: 2
    @function unwrap!: 1
    @function unwrap!: 2
    @type class() :: %{
            :__struct__ => class_module(),
            :__exception__ => true,
            :errors => [t()],
            :class => error_class(),
            :bread_crumbs => [String.t()],
            :vars => Keyword.t(),
            :stacktrace => Splode.Stacktrace.t() | nil,
            :context => map(),
            optional(atom()) => any()
          }
    @type class_module() :: Jido.Chat.Errors.Validation | Splode.Error.Unknown
    @type error_class() :: :unknown | :validation
    @type t() :: %{
            :__struct__ => module(),
            :__exception__ => true,
            :class => error_class(),
            :bread_crumbs => [String.t()],
            :vars => Keyword.t(),
            :stacktrace => Splode.Stacktrace.t() | nil,
            :context => map(),
            optional(atom()) => any()
          }
  end

  public_api Jido.Chat.Errors.Contract do
    @function exception: 0
    @spec exception(opts :: Keyword.t()) :: %Jido.Chat.Errors.Contract{
            __exception__: term(),
            bread_crumbs: term(),
            class: term(),
            code: term(),
            field: term(),
            path: term(),
            splode: term(),
            stacktrace: term(),
            vars: term()
          }
    @struct __exception__: :optional,
            bread_crumbs: :optional,
            class: :optional,
            code: :optional,
            field: :optional,
            path: :optional,
            splode: :optional,
            stacktrace: :optional,
            vars: :optional
    @type t() :: %Jido.Chat.Errors.Contract{
            __exception__: term(),
            bread_crumbs: term(),
            class: term(),
            code: atom() | nil,
            field: atom() | nil,
            path: term(),
            splode: term(),
            stacktrace: term(),
            vars: term()
          }
  end

  internal(Jido.Chat.Errors.Unknown)

  public_api Jido.Chat.Errors.Validation do
    @function exception: 0
    @spec exception(opts :: Keyword.t()) :: %Jido.Chat.Errors.Validation{
            __exception__: term(),
            bread_crumbs: term(),
            class: term(),
            errors: term(),
            path: term(),
            splode: term(),
            stacktrace: term(),
            subject: term(),
            vars: term()
          }
    @struct __exception__: :optional,
            bread_crumbs: :optional,
            class: :optional,
            errors: :optional,
            path: :optional,
            splode: :optional,
            stacktrace: :optional,
            subject: :optional,
            vars: :optional
  end

  public_api Jido.Chat.FileSource do
    @function base64: 2
    @function reference: 1
    @function url: 1
    @spec base64(String.t(), String.t(), keyword()) :: t()
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec reference(Jido.Chat.ResourceRef.t() | map(), keyword()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @spec url(String.t(), keyword()) :: t()
    @struct content_base64: :optional,
            filename: :optional,
            kind: :required,
            media_type: :optional,
            metadata: :optional,
            reference: :optional,
            url: :optional
    @type t() :: %Jido.Chat.FileSource{
            content_base64: binary() | nil | nil,
            filename: binary() | nil | nil,
            kind: :base64 | :reference | :url,
            media_type: binary() | nil | nil,
            metadata: map(),
            reference:
              %Jido.Chat.ResourceRef{client_id: term(), id: term(), kind: term(), metadata: term()}
              | nil
              | nil,
            url: binary() | nil | nil
          }
  end

  public_api Jido.Chat.IdentityProvider do
    @callback resolve(Jido.Chat.IdentitySource.t(), map()) ::
                {:error, atom()} | {:ok, Jido.Chat.Principal.t() | map()}
    @spec resolve(module(), Jido.Chat.IdentitySource.t(), map()) ::
            {:error, term()} | {:ok, Jido.Chat.Principal.t()}
    @spec valid?(term()) :: boolean()
  end

  public_api Jido.Chat.IdentityProvider.Function do
  end

  public_api Jido.Chat.IdentityProvider.Static do
  end

  public_api Jido.Chat.IdentityProvider.TrustedAgent do
  end

  public_api Jido.Chat.IdentityProvider.TrustedCaller do
  end

  public_api Jido.Chat.IdentitySource do
    @spec from_map(map()) :: t()
    @spec key(t()) :: {String.t(), String.t(), String.t()}
    @spec new(map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct account_id: :required,
            external_id: :required,
            metadata: :optional,
            provider: :required,
            room_id: :optional
    @type t() :: %Jido.Chat.IdentitySource{
            account_id: binary(),
            external_id: binary(),
            metadata: map(),
            provider: binary(),
            room_id: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Media do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct alt_text: :optional,
            audio_role: :optional,
            caption: :optional,
            duration: :optional,
            height: :optional,
            kind: :required,
            media_type: :optional,
            metadata: :optional,
            name: :optional,
            source: :required,
            width: :optional
    @type t() :: %Jido.Chat.Media{
            alt_text: binary() | nil | nil,
            audio_role: :audio_file | :voice_note | nil | nil,
            caption: binary() | nil | nil,
            duration: nil | nil | number(),
            height: integer() | nil | nil,
            kind: :audio | :file | :image | :video,
            media_type: binary() | nil | nil,
            metadata: map(),
            name: binary() | nil | nil,
            source: %Jido.Chat.FileSource{
              content_base64: term(),
              filename: term(),
              kind: term(),
              media_type: term(),
              metadata: term(),
              reference: term(),
              url: term()
            },
            width: integer() | nil | nil
          }
  end

  public_api Jido.Chat.Message do
    @spec fallback_text(t()) :: String.t()
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct actor: :required,
            client_id: :optional,
            content: :required,
            edited_at: :optional,
            id: :required,
            metadata: :optional,
            provider_message_id: :optional,
            reply_to_id: :optional,
            role: :optional,
            room_id: :required,
            thread_id: :optional,
            timestamp: :optional
    @type t() :: %Jido.Chat.Message{
            actor: %Jido.Chat.Actor{
              avatar_url: term(),
              display_name: term(),
              id: term(),
              is_self: term(),
              kind: term(),
              metadata: term(),
              username: term()
            },
            client_id: binary() | nil | nil,
            content: [
              %Jido.Chat.Content{
                card: term(),
                file: term(),
                kind: term(),
                markdown: term(),
                media: term(),
                metadata: term(),
                text: term(),
                tool_call_id: term(),
                tool_error: term(),
                tool_input: term(),
                tool_name: term(),
                tool_result: term()
              }
            ],
            edited_at: binary() | nil | nil,
            id: binary(),
            metadata: map(),
            provider_message_id: binary() | nil | nil,
            reply_to_id: binary() | nil | nil,
            role: :assistant | :system | :tool | :user,
            room_id: binary(),
            thread_id: binary() | nil | nil,
            timestamp: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Post do
    @function text: 1
    @spec fallback_text(t()) :: String.t()
    @spec from_map(map()) :: t()
    @spec new(String.t() | map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec text(String.t(), keyword()) :: t()
    @spec to_map(t()) :: map()
    @struct content: :required,
            mentions: :optional,
            metadata: :optional,
            reply_to_id: :optional,
            thread_id: :optional
    @type t() :: %Jido.Chat.Post{
            content: [
              %Jido.Chat.Content{
                card: term(),
                file: term(),
                kind: term(),
                markdown: term(),
                media: term(),
                metadata: term(),
                text: term(),
                tool_call_id: term(),
                tool_error: term(),
                tool_input: term(),
                tool_name: term(),
                tool_result: term()
              }
            ],
            mentions: [binary()],
            metadata: map(),
            reply_to_id: binary() | nil | nil,
            thread_id: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Principal do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct agent_address: :optional,
            assurance: :optional,
            attributes: :optional,
            display_name: :optional,
            id: :required,
            kind: :required,
            roles: :optional
    @type t() :: %Jido.Chat.Principal{
            agent_address:
              %Jido.Agent.Address{id: binary(), namespace: binary(), partition: binary() | nil | nil}
              | nil
              | nil,
            assurance: :asserted | :verified,
            attributes: map(),
            display_name: binary() | nil | nil,
            id: binary(),
            kind: :agent | :human | :service | :system,
            roles: [binary()]
          }
  end

  public_api Jido.Chat.ResourceRef do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct client_id: :required, id: :required, kind: :required, metadata: :optional
    @type t() :: %Jido.Chat.ResourceRef{
            client_id: binary(),
            id: binary(),
            kind: :file | :media | :url,
            metadata: map()
          }
  end

  internal(Jido.Chat.Runtime.Bridge.Bridge.Mapping)

  internal(Jido.Chat.Runtime.Bridge.Bridge.Mapping.Options)

  internal(Jido.Chat.Runtime.Participant.Participant.Options)

  internal(Jido.Chat.Runtime.Room.Plugin.Room.Options)

  internal(Jido.Chat.Schema)

  internal(Jido.Chat.Value)

  internal(Jido.Chat.Wire)

  public_api Mix.Tasks.JidoChat.Whatsapp.Pair do
  end
end
