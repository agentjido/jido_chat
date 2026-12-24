defmodule Jido.Chat.PublicAPI.ProviderSignalTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Signal do
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
    @spec signal_definitions() :: [module()]
    @spec source() :: module()
  end

  public_api Jido.Chat.Signal.Adapter do
  end

  internal(Jido.Chat.Signal.AttachmentRef)

  internal(Jido.Chat.Signal.Normalizer)

  internal(Jido.Chat.Signal.Operations)

  public_api Jido.Chat.Signal.Source do
  end

  public_api Jido.Chat.Signal.Transport do
    @callback list_groups(String.t() | nil, keyword()) :: {:error, term()} | {:ok, [map()]}
    @callback receive_messages(String.t() | nil, keyword()) :: {:error, term()} | {:ok, [map()]}
    @callback send_message(String.t() | nil, String.t(), String.t(), keyword()) ::
                {:error, term()} | {:ok, map()}
    @optional_callbacks list_groups: 2
    @optional_callbacks receive_messages: 2
  end

  public_api Jido.Chat.Signal.Transport.CliClient do
    @function list_groups: 1
    @function receive_messages: 1
    @spec list_groups(String.t() | nil, keyword()) :: {:error, term()} | {:ok, [map()]}
    @spec receive_messages(String.t() | nil, keyword()) :: {:error, term()} | {:ok, [map()]}
  end

  public_api Jido.Chat.Signal.Transport.JsonRpcClient do
    @function list_groups: 1
    @spec list_groups(String.t() | nil, keyword()) :: {:error, term()} | {:ok, [map()]}
  end
end
