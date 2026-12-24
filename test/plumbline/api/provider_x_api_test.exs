defmodule Jido.Chat.PublicAPI.ProviderXTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.X do
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
    @spec signal_definitions() :: [module()]
    @spec webhook() :: module()
  end

  public_api Jido.Chat.X.Adapter do
  end

  internal(Jido.Chat.X.Fields)

  internal(Jido.Chat.X.Media)

  internal(Jido.Chat.X.Normalizer)

  internal(Jido.Chat.X.Operations)

  public_api Jido.Chat.X.Transport do
    @callback delete_dm_event(String.t(), keyword()) :: :ok | {:error, term()}
    @callback fetch_conversation_messages(String.t(), keyword()) ::
                {:error, term()} | {:ok, [map()] | map()}
    @callback fetch_dm_event(String.t(), keyword()) :: {:error, term()} | {:ok, map()}
    @callback fetch_participant_messages(String.t(), keyword()) ::
                {:error, term()} | {:ok, [map()] | map()}
    @callback send_conversation_message(String.t(), String.t(), keyword()) ::
                {:error, term()} | {:ok, map()}
    @callback send_dm(String.t(), String.t(), keyword()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.X.Transport.XdkClient do
  end

  public_api Jido.Chat.X.Webhook do
    @spec crc_response(Jido.Chat.Client.t(), String.t() | nil) ::
            {:error, :missing_consumer_secret | :missing_crc_token}
            | {:ok, %{required(String.t()) => String.t()}}
    @spec verify(Jido.Chat.Client.t(), list() | map(), binary()) ::
            :ok | {:error, :invalid_signature | :missing_consumer_secret}
  end
end
