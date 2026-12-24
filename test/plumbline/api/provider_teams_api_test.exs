defmodule Jido.Chat.PublicAPI.ProviderTeamsTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Teams do
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec event_definitions() :: [module()]
    @spec operations() :: []
    @spec signal_definitions() :: [module()]
  end

  public_api Jido.Chat.Teams.Adapter do
  end

  public_api Jido.Chat.Teams.Auth do
    @spec credential(keyword(), atom()) :: {:error, term()} | {:ok, String.t()}
    @spec fetch_token(keyword()) :: {:error, term()} | {:ok, map()}
    @spec token_url(keyword()) :: {:error, term()} | {:ok, String.t()}
  end

  public_api Jido.Chat.Teams.Auth.JwtVerifier do
    @function child_spec: 0
    @function start_link: 0
    @function verify: 1
    @function verify_with_claims: 1
    @spec child_spec(keyword()) :: Supervisor.child_spec()
    @spec start_link(keyword()) :: GenServer.on_start()
    @spec verify(map(), keyword()) :: :ok | {:error, term()}
    @spec verify_with_claims(map(), keyword()) :: {:error, term()} | {:ok, map()}
  end

  internal(Jido.Chat.Teams.Auth.Table)

  public_api Jido.Chat.Teams.Auth.TokenCache do
    @function child_spec: 0
    @function start_link: 0
    @spec child_spec(keyword()) :: Supervisor.child_spec()
    @spec explicit?(keyword()) :: boolean()
    @spec fetch(keyword()) :: {:error, term()} | {:ok, String.t()}
    @spec invalidate(keyword()) :: :ok
    @spec start_link(keyword()) :: GenServer.on_start()
  end

  public_api Jido.Chat.Teams.CardRenderer do
    @spec content_type() :: String.t()
    @spec max_choices() :: pos_integer()
    @spec render(Jido.Chat.Card.t() | map()) :: map()
  end

  public_api Jido.Chat.Teams.ConversationRef do
    @function cast: 1
    @spec cast(String.t() | map() | t(), keyword()) :: {:error, term()} | {:ok, t()}
    @spec decode(String.t()) :: {:error, term()} | {:ok, t()}
    @spec encode(keyword() | map() | t()) :: String.t()
    @spec kind(t()) :: String.t()
    @spec new(keyword() | map()) :: t()
    @spec to_map(t()) :: map()
    @struct bot_id: :optional,
            channel_id: :optional,
            conversation_id: :required,
            scope: :optional,
            service_url: :required,
            team_id: :optional,
            tenant_id: :optional,
            user_id: :optional
    @type scope() :: :channel | :group_chat | :personal | nil
    @type t() :: %Jido.Chat.Teams.ConversationRef{
            bot_id: String.t() | nil,
            channel_id: String.t() | nil,
            conversation_id: String.t(),
            scope: scope(),
            service_url: String.t(),
            team_id: String.t() | nil,
            tenant_id: String.t() | nil,
            user_id: String.t() | nil
          }
  end

  public_api Jido.Chat.Teams.ModalRenderer do
    @spec render(Jido.Chat.Modal.t() | map()) :: map()
  end

  internal(Jido.Chat.Teams.Normalizer)

  internal(Jido.Chat.Teams.Operations)

  public_api Jido.Chat.Teams.Transport do
    @callback delete_activity(Jido.Chat.Teams.ConversationRef.t(), String.t(), keyword()) ::
                api_result()
    @callback download_media(String.t(), keyword()) :: {:error, term()} | {:ok, binary()}
    @callback reply_to_activity(Jido.Chat.Teams.ConversationRef.t(), String.t(), map(), keyword()) ::
                api_result()
    @callback send_activity(Jido.Chat.Teams.ConversationRef.t(), map(), keyword()) :: api_result()
    @callback update_activity(Jido.Chat.Teams.ConversationRef.t(), String.t(), map(), keyword()) ::
                api_result()
    @type api_result() :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Teams.Transport.ReqClient do
    @function download_media: 2
  end
end
