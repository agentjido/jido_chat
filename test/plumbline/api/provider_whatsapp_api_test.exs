defmodule Jido.Chat.PublicAPI.ProviderWhatsappTest do
  use Plumbline.APICase, async: true

  internal(Inspect.Jido.Chat.WhatsApp.Pairing.Request)

  internal(Inspect.Jido.Chat.WhatsApp.Storage.Request)

  public_api Jido.Chat.WhatsApp do
    @function child_spec: 0
    @function start_link: 0
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec authenticate(Jido.Chat.Adapter.authentication_request(), term(), keyword()) ::
            Jido.Chat.Adapter.authentication_result()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec child_spec(keyword()) :: Supervisor.child_spec()
    @spec cleanup_connection(term(), keyword()) :: :ok | {:error, atom()}
    @spec connection_options(term(), keyword()) :: map() | {:error, term()}
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
    @spec signal_definitions() :: [module()]
    @spec source() :: module()
    @spec start_link(keyword()) :: Supervisor.on_start()
  end

  public_api Jido.Chat.WhatsApp.AccountIdentity do
    @spec normalize(term()) :: {:error, :unavailable} | {:ok, t()}
    @type t() :: %{
            phone_number: String.t() | nil,
            display_name: String.t() | nil,
            account_jids: [String.t()]
          }
  end

  public_api Jido.Chat.WhatsApp.Adapter do
  end

  public_api Jido.Chat.WhatsApp.Connection do
    @spec cleanup(term(), keyword()) :: :ok | {:error, atom()}
    @spec options(term(), keyword()) :: map() | {:error, term()}
  end

  public_api Jido.Chat.WhatsApp.ConnectionWorker do
    @spec logout(GenServer.server()) :: :ok | {:error, term()}
    @spec reconnect(GenServer.server()) :: :ok | {:error, term()}
    @spec refresh_identity(GenServer.server()) :: :ok | {:error, :not_connected}
    @spec start_link(keyword() | {Jido.Chat.Client.t(), pid(), keyword()}) :: GenServer.on_start()
    @spec status(GenServer.server()) :: map()
    @type callback_mfa() :: {module(), atom(), [term()]}
  end

  public_api Jido.Chat.WhatsApp.Message do
    @function to_payload: 1
    @spec address_to_jid(term()) :: String.t() | nil
    @spec identity_jid(term()) :: String.t() | nil
    @spec incoming_attrs(Amarula.Msg.t() | map()) :: {:error, term()} | {:ok, map()}
    @spec normalize_jids(term()) :: [String.t()]
    @spec reaction_event(map()) :: {:error, term()} | {:ok, map()}
    @spec thread_id(String.t() | nil) :: String.t() | nil
    @spec thread_id(String.t(), String.t() | nil) :: String.t()
    @spec to_payload(Amarula.Msg.t(), map()) :: map()
  end

  public_api Jido.Chat.WhatsApp.MessageFormatter do
    @spec normalize_format(term()) :: :markdown | :plain_text
    @spec render(String.t() | nil, term()) :: String.t() | nil
  end

  internal(Jido.Chat.WhatsApp.Normalizer)

  internal(Jido.Chat.WhatsApp.Operations)

  internal(Jido.Chat.WhatsApp.Pairing)

  public_api Jido.Chat.WhatsApp.Pairing.Request do
    @spec call(tuple(), term(), map()) :: term()
    @struct context: :required, id: :optional, request: :required, version: :optional
    @type t() :: %Jido.Chat.WhatsApp.Pairing.Request{
            context: term(),
            id: nil | reference(),
            request: map(),
            version: 1
          }
  end

  public_api Jido.Chat.WhatsApp.PairingSession do
    @function child_spec: 1
    @spec authenticate(map(), term(), keyword()) :: term()
    @spec discard_signals([Jido.Signal.t()], keyword()) :: :ok
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Jido.Chat.WhatsApp.SendOptions do
    @spec conn_opts(t()) :: keyword()
    @spec for_media_kind(keyword(), :audio | :document | :image | :sticker | :video) :: keyword()
    @spec media_transport_opts(t()) :: keyword()
    @spec new(keyword() | map() | t()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec text_transport_opts(t()) :: keyword()
    @struct action: :optional,
            caption: :optional,
            conn: :optional,
            connection: :optional,
            file_name: :optional,
            filename: :optional,
            format: :optional,
            mentions: :optional,
            profile: :optional,
            ptt: :optional,
            ptv: :optional,
            quoted: :optional,
            seconds: :optional,
            status: :optional,
            title: :optional,
            transport: :optional,
            view_once: :optional
    @type t() :: %Jido.Chat.WhatsApp.SendOptions{
            action: any() | nil | nil,
            caption: binary() | nil | nil,
            conn: any() | nil | nil,
            connection: any() | nil | nil,
            file_name: binary() | nil | nil,
            filename: binary() | nil | nil,
            format: :markdown | :plain_text,
            mentions: any() | nil | nil,
            profile: any() | nil | nil,
            ptt: boolean() | nil | nil,
            ptv: boolean() | nil | nil,
            quoted: any() | nil | nil,
            seconds: integer() | nil | nil,
            status: any() | nil | nil,
            title: binary() | nil | nil,
            transport: any(),
            view_once: boolean() | nil | nil
          }
  end

  public_api Jido.Chat.WhatsApp.Source do
  end

  public_api Jido.Chat.WhatsApp.Storage.Mnesia do
    @function child_spec: 1
    @spec clear(handle(), term()) :: :ok | {:error, atom()}
    @spec current?(term()) :: boolean()
    @spec delete(handle(), term(), term(), term()) :: :ok | {:error, atom()}
    @spec get(handle(), term(), term(), term()) :: :error | {:error, atom()} | {:ok, term()}
    @spec list_keys(handle(), term(), term()) :: {:error, atom()} | {:ok, list()}
    @spec list_profiles(handle()) :: {:error, atom()} | {:ok, list()}
    @spec new(keyword()) :: handle()
    @spec put(handle(), term(), term(), term(), term()) :: :ok | {:error, atom()}
    @spec ready() :: {:error, :storage_unavailable} | {:ok, term()}
    @spec seed(handle(), term(), map()) :: :ok | {:error, atom()}
    @spec start_link(keyword()) :: GenServer.on_start()
    @spec unwatch() :: :ok | {:error, :storage_unavailable}
    @spec watch() :: {:error, :storage_unavailable} | {:ok, {pid(), reference()}}
    @type handle() :: %{scope: term(), generation: term()}
  end

  public_api Jido.Chat.WhatsApp.Storage.Request do
    @spec call({module(), atom(), list()}, term(), map()) :: term()
    @struct binding: :required, id: :optional, request: :required, version: :optional
    @type t() :: %Jido.Chat.WhatsApp.Storage.Request{
            binding: term(),
            id: nil | reference(),
            request: map(),
            version: 1
          }
  end

  public_api Jido.Chat.WhatsApp.Storage.Runtime do
    @function child_spec: 1
    @spec start_link(keyword()) :: Supervisor.on_start()
  end

  public_api Jido.Chat.WhatsApp.Storage.Split do
    @spec binding_options(term(), keyword()) :: keyword()
    @spec clear(state(), String.t()) :: :ok | {:error, term()}
    @spec delete(state(), String.t(), term(), term()) :: :ok | {:error, term()}
    @spec durable_records(map()) :: map()
    @spec durable_records(map(), [String.t()]) :: map()
    @spec encode_records(map()) :: %{required({String.t(), String.t()}) => String.t()}
    @spec get(state(), String.t(), term(), term()) :: :error | {:error, term()} | {:ok, term()}
    @spec list_keys(state(), String.t(), term()) :: {:error, term()} | {:ok, list()}
    @spec list_profiles(state()) :: {:error, term()} | {:ok, [String.t()]}
    @spec new(keyword()) :: state()
    @spec prepare(state()) :: :ok | {:error, atom()}
    @spec profile(term()) :: String.t()
    @spec put(state(), String.t(), term(), term(), term()) :: :ok | {:error, term()}
    @spec seed(state(), map()) :: :ok | {:error, atom()}
    @type state() :: map()
  end

  public_api Jido.Chat.WhatsApp.Storage.Temporary do
    @function child_spec: 1
    @spec clear(pid(), String.t()) :: :ok | {:error, atom()}
    @spec delete(pid(), String.t(), term(), term()) :: :ok | {:error, atom()}
    @spec discard(pid()) :: :ok
    @spec freeze(pid()) :: map()
    @spec get(pid(), String.t(), term(), term()) :: term()
    @spec list_keys(pid(), String.t(), term()) :: {:error, atom()} | {:ok, list()}
    @spec list_profiles(pid()) :: {:ok, [String.t()]}
    @spec new(keyword()) :: pid()
    @spec put(pid(), String.t(), term(), term(), term()) :: :ok | {:error, atom()}
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Jido.Chat.WhatsApp.Transport do
    @callback account_identity(conn()) ::
                {:error, :timeout | :unavailable} | {:ok, Jido.Chat.WhatsApp.AccountIdentity.t()}
    @callback account_jids(conn()) :: {:error, term()} | {:ok, [String.t()]}
    @callback canonical_user_id(conn(), String.t()) :: {:error, term()} | {:ok, String.t()}
    @callback cleanup(config :: map(), opts :: keyword()) :: :ok | {:error, atom()}
    @callback connect(config :: map(), opts :: keyword()) :: {:error, term()} | {:ok, conn()}
    @callback connection_processes(conn()) :: {:error, term()} | {:ok, [pid()]}
    @callback download_media(Amarula.Content.Media.t()) :: {:error, term()} | {:ok, binary()}
    @callback ensure_started(opts :: keyword()) :: :ok | {:error, term()}
    @callback health(conn()) :: :ok | {:error, term()}
    @callback logout(conn(), keyword()) :: :ok | {:error, term()}
    @callback media_reference(conn(), Amarula.Content.Media.t()) ::
                {:error, term()} | {:ok, String.t()}
    @callback recovery_status(conn()) :: :failed | :reconnecting
    @callback render_qr(qr :: String.t(), opts :: keyword()) :: {:error, term()} | {:ok, String.t()}
    @callback request_pairing_code(conn(), phone :: String.t(), opts :: keyword()) ::
                {:error, term()} | {:ok, String.t()}
    @callback resolve_conn(opts :: keyword()) :: {:error, term()} | {:ok, conn()}
    @callback resolve_media_reference(conn(), String.t()) ::
                {:error, term()} | {:ok, Amarula.Content.Media.t()}
    @callback send_chatstate(conn(), jid :: String.t(), state :: :composing | :paused | :recording) ::
                :ok | {:error, term()}
    @callback send_edit(conn(), message_ref(), text :: String.t()) :: send_result()
    @callback send_media(
                conn(),
                jid :: String.t(),
                media_type :: :audio | :document | :image | :sticker | :video,
                data :: binary(),
                opts :: keyword()
              ) :: send_result()
    @callback send_reaction(conn(), message_ref(), emoji :: String.t()) :: send_result()
    @callback send_revoke(conn(), message_ref()) :: send_result()
    @callback send_text(conn(), jid :: String.t(), text :: String.t(), opts :: keyword()) ::
                send_result()
    @callback stop(conn(), opts :: keyword()) :: :ok | {:error, term()}
    @callback user_phone(conn(), String.t()) :: {:error, term()} | {:ok, String.t() | nil}
    @optional_callbacks account_identity: 1
    @optional_callbacks account_jids: 1
    @optional_callbacks canonical_user_id: 2
    @optional_callbacks cleanup: 2
    @optional_callbacks connection_processes: 1
    @optional_callbacks ensure_started: 1
    @optional_callbacks health: 1
    @optional_callbacks logout: 2
    @optional_callbacks media_reference: 2
    @optional_callbacks recovery_status: 1
    @optional_callbacks render_qr: 2
    @optional_callbacks resolve_media_reference: 2
    @optional_callbacks stop: 2
    @optional_callbacks user_phone: 2
    @type conn() :: GenServer.server()
    @type error() ::
            {:not_attempted, term()}
            | {:rejected, atom(), map()}
            | {:rejected, atom()}
            | {:unknown, atom(), map()}
    @type message_ref() :: {String.t(), String.t(), boolean()}
    @type send_result() :: {:error, error() | term()} | {:ok, String.t()}
  end

  public_api Jido.Chat.WhatsApp.Transport.AmarulaClient do
    @function ensure_started: 1
    @spec classify(term()) :: Jido.Chat.WhatsApp.Transport.error()
    @spec cleanup(map(), keyword()) :: :ok | {:error, atom()}
  end

  public_api Jido.Chat.WhatsApp.Transport.AmarulaRuntime do
    @function child_spec: 1
    @spec ready() :: {:error, :runtime_unavailable} | {:ok, pid()}
    @spec start_link(keyword()) :: Supervisor.on_start()
  end

  internal(Jido.Chat.WhatsApp.Transport.GuardedStorage)

  internal(Jido.Chat.WhatsApp.Transport.MediaReference)

  public_api Jido.Chat.WhatsApp.Transport.RuntimeHealth do
    @function child_spec: 1
    @spec start_link(keyword()) :: GenServer.on_start()
  end
end
