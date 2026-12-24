defmodule Jido.Chat.PublicAPI.ProviderGithubTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.GitHub do
    @spec actions() :: [module()]
    @spec adapter() :: module()
    @spec catalog() :: Jido.Signal.Catalog.t()
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
    @spec signal_definitions() :: [module()]
    @spec webhook() :: module()
  end

  public_api Jido.Chat.GitHub.Adapter do
  end

  internal(Jido.Chat.GitHub.Fields)

  internal(Jido.Chat.GitHub.Normalizer)

  public_api Jido.Chat.GitHub.OpenIssue.Completed do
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

  public_api Jido.Chat.GitHub.OpenIssue.Failed do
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

  internal(Jido.Chat.GitHub.Operations)

  public_api Jido.Chat.GitHub.Signal.OpenIssue do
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

  public_api Jido.Chat.GitHub.Transport do
    @callback request(token :: String.t(), method(), path(), request :: keyword(), opts :: keyword()) ::
                {:error, term()} | {:ok, term()}
    @type method() :: :delete | :get | :patch | :post
    @type path() :: [String.t() | integer()]
  end

  public_api Jido.Chat.GitHub.Transport.ReqClient do
  end

  public_api Jido.Chat.GitHub.Webhook do
    @spec verify(Jido.Chat.Client.t(), binary(), list() | map()) :: :ok | {:error, atom()}
  end
end
