defmodule Jido.Chat.PublicAPI.ProviderSlackTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Slack do
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
    @spec signal_definitions() :: [module()]
    @spec source() :: module()
    @spec webhook() :: module()
  end

  public_api Jido.Chat.Slack.Adapter do
  end

  public_api Jido.Chat.Slack.InteractionResponse do
    @function socket_ack_payload: 2
    @function webhook_response: 1
    @spec socket_ack_payload(map(), term(), keyword()) :: map()
    @spec webhook_response(term(), keyword()) :: map() | nil
  end

  internal(Jido.Chat.Slack.Normalizer)

  internal(Jido.Chat.Slack.Operations)

  public_api Jido.Chat.Slack.Renderer do
    @spec card(Jido.Chat.Card.t() | map()) :: {:error, term()} | {:ok, card_render()}
    @spec modal(Jido.Chat.Modal.t() | map()) :: {:error, term()} | {:ok, map()}
    @spec option_limit() :: pos_integer()
    @spec options_response(map()) :: {:error, term()} | {:ok, map()}
    @type card_render() :: %{blocks: [map()], text: String.t(), fallback_used: boolean()}
  end

  public_api Jido.Chat.Slack.SendCard.Completed do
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

  public_api Jido.Chat.Slack.SendCard.Failed do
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

  public_api Jido.Chat.Slack.Signal.SendCard do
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

  public_api Jido.Chat.Slack.SocketMode.Client do
    @callback open_socket(app_token :: String.t(), opts :: keyword()) ::
                {:error, term()} | {:ok, String.t()}
  end

  public_api Jido.Chat.Slack.SocketMode.ReqClient do
  end

  public_api Jido.Chat.Slack.SocketMode.SocketClient do
    @callback close(socket :: term()) :: :ok | {:error, term()}
    @callback connect(url :: String.t(), owner :: pid(), opts :: keyword()) ::
                {:error, term()} | {:ok, term()}
    @callback send_text(socket :: term(), payload :: String.t()) :: :ok | {:error, term()}
  end

  public_api Jido.Chat.Slack.SocketMode.WebSockexClient do
    @function connect: 2
    @function start_link: 2
    @spec child_spec(keyword()) :: Supervisor.child_spec()
    @spec close(term()) :: :ok | {:error, term()}
    @spec connect(String.t(), pid(), keyword()) :: {:error, term()} | {:ok, pid()}
    @spec send_text(term(), String.t()) :: :ok | {:error, term()}
    @spec start_link(String.t(), pid(), keyword()) :: {:error, term()} | {:ok, pid()}
  end

  public_api Jido.Chat.Slack.SocketModeWorker do
    @function child_spec: 1
    @spec start_link(keyword()) :: GenServer.on_start()
    @type sink_mfa() :: {module(), atom(), [term()]}
    @type state() :: %{
            sink_mfa: sink_mfa(),
            sink_opts: keyword(),
            app_token: String.t(),
            open_client: module(),
            open_client_opts: keyword(),
            socket_client: module(),
            socket_client_opts: keyword(),
            response_builder: term(),
            reconnect_interval_ms: pos_integer(),
            max_backoff_ms: pos_integer(),
            backoff_ms: pos_integer(),
            path_prefix: String.t(),
            socket: nil | term(),
            socket_monitor_ref: nil | reference(),
            reconnect_timer_ref: nil | reference()
          }
  end

  public_api Jido.Chat.Slack.Source do
  end

  public_api Jido.Chat.Slack.Transport do
    @callback add_reaction(token(), id(), id(), String.t(), keyword()) :: api_result()
    @callback delete_message(token(), id(), id(), keyword()) :: api_result()
    @callback download_file(token(), String.t(), keyword()) :: {:error, term()} | {:ok, binary()}
    @callback edit_message(token(), id(), id(), String.t(), keyword()) :: api_result()
    @callback fetch_message(token(), id(), id(), keyword()) :: api_result()
    @callback fetch_messages(token(), id(), keyword()) :: api_result()
    @callback fetch_metadata(token(), id(), keyword()) :: api_result()
    @callback fetch_thread(token(), id(), id(), keyword()) :: api_result()
    @callback get_user(token(), id(), keyword()) :: api_result()
    @callback list_threads(token(), id(), keyword()) :: api_result()
    @callback mark_as_read(token(), id(), id(), keyword()) :: api_result()
    @callback open_dm(token(), id(), keyword()) :: api_result()
    @callback open_modal(token(), String.t(), map(), keyword()) :: api_result()
    @callback post_ephemeral(token(), id(), id(), String.t(), keyword()) :: api_result()
    @callback remove_reaction(token(), id(), id(), String.t(), keyword()) :: api_result()
    @callback send_file(token(), id(), map(), keyword()) :: api_result()
    @callback send_message(token(), id(), String.t(), keyword()) :: api_result()
    @type api_result() :: {:error, term()} | {:ok, String.t() | boolean() | map()}
    @type id() :: String.t()
    @type token() :: String.t()
  end

  public_api Jido.Chat.Slack.Transport.ReqClient do
  end

  public_api Jido.Chat.Slack.Webhook do
    @function decode: 1
    @function response: 1
    @function verify: 3
    @spec challenge(map()) :: :error | {:ok, %{status: 200, body: String.t()}}
    @spec decode(binary(), list() | map()) :: {:error, atom()} | {:ok, map()}
    @spec response(term(), keyword()) :: map() | nil
    @spec verify(Jido.Chat.Client.t(), binary(), list() | map(), keyword()) :: :ok | {:error, atom()}
  end
end
