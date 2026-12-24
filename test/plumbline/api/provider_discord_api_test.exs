defmodule Jido.Chat.PublicAPI.ProviderDiscordTest do
  use Plumbline.APICase, async: true

  internal(Inspect.Jido.Chat.Discord.Interaction)

  public_api Jido.Chat.Discord do
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
    @spec signal_definitions() :: [module()]
    @spec source() :: module()
    @spec webhook() :: module()
  end

  public_api Jido.Chat.Discord.Adapter do
  end

  internal(Jido.Chat.Discord.Gateway)

  internal(Jido.Chat.Discord.GatewayWorker)

  public_api Jido.Chat.Discord.Interaction do
    @struct bot_id: :required,
            client_id: :required,
            interaction_id: :required,
            received_at: :required,
            room_id: :required,
            token: :required,
            user_id: :optional
    @type t() :: %Jido.Chat.Discord.Interaction{
            bot_id: String.t(),
            client_id: String.t(),
            interaction_id: String.t(),
            received_at: integer(),
            room_id: String.t(),
            token: String.t(),
            user_id: String.t() | nil
          }
  end

  internal(Jido.Chat.Discord.Normalizer)

  internal(Jido.Chat.Discord.Operations)

  public_api Jido.Chat.Discord.RespondInteraction.Completed do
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

  public_api Jido.Chat.Discord.RespondInteraction.Failed do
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

  public_api Jido.Chat.Discord.SendRichMessage.Completed do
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

  public_api Jido.Chat.Discord.SendRichMessage.Failed do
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

  public_api Jido.Chat.Discord.Signal.RespondInteraction do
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

  public_api Jido.Chat.Discord.Signal.SendRichMessage do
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

  public_api Jido.Chat.Discord.Signal.StartMessageThread do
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

  public_api Jido.Chat.Discord.Source do
  end

  public_api Jido.Chat.Discord.StartMessageThread.Completed do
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

  public_api Jido.Chat.Discord.StartMessageThread.Failed do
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

  public_api Jido.Chat.Discord.Transport do
    @callback call(
                String.t(),
                atom(),
                String.t(),
                map() | nil | {:multipart, map(), binary(), String.t()},
                keyword()
              ) :: {:error, term()} | {:ok, term()}
  end

  public_api Jido.Chat.Discord.Transport.REST do
  end

  public_api Jido.Chat.Discord.Webhook do
    @function handle: 3
    @spec handle(Jido.Chat.Client.t(), binary(), list() | map(), keyword()) ::
            {:error, :interaction_rejected | :invalid_body | :invalid_signature | :missing_public_key | term()}
            | {:ok, :ping}
            | {:ok, Jido.Chat.Delivery.t()}
    @spec response(term()) :: %{status: 200 | 202 | 400 | 401, body: map() | nil}
    @spec verify(Jido.Chat.Client.t(), binary(), list() | map()) ::
            :ok | {:error, :invalid_signature | :missing_public_key}
  end
end
