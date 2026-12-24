defmodule Jido.Chat.PublicAPI.SignalsTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Signal.ActionReceived do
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

  public_api Jido.Chat.Signal.AddReaction do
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

  public_api Jido.Chat.Signal.AssistantContextChanged do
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

  public_api Jido.Chat.Signal.AssistantThreadStarted do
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

  public_api Jido.Chat.Signal.CreateThread do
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

  public_api Jido.Chat.Signal.DeleteMessage do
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

  public_api Jido.Chat.Signal.DownloadFile do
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

  public_api Jido.Chat.Signal.EditMessage do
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

  public_api Jido.Chat.Signal.FetchMessage do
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

  public_api Jido.Chat.Signal.FetchMessages do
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

  public_api Jido.Chat.Signal.FetchMetadata do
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

  public_api Jido.Chat.Signal.FetchSubject do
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

  public_api Jido.Chat.Signal.FetchThread do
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

  public_api Jido.Chat.Signal.GetThreadParticipants do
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

  public_api Jido.Chat.Signal.GetUser do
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

  public_api Jido.Chat.Signal.Identity do
    @spec client_source(String.t()) :: String.t()
    @spec conversation_subject(String.t(), String.t()) :: String.t()
  end

  public_api Jido.Chat.Signal.ListThreads do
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

  public_api Jido.Chat.Signal.LoadOptions do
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

  public_api Jido.Chat.Signal.MarkAsRead do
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

  public_api Jido.Chat.Signal.MembershipChanged do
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

  public_api Jido.Chat.Signal.MessageDeleted do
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

  public_api Jido.Chat.Signal.MessageReceived do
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

  public_api Jido.Chat.Signal.MessageUpdated do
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

  public_api Jido.Chat.Signal.ModalClosed do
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

  public_api Jido.Chat.Signal.ModalSubmitted do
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

  public_api Jido.Chat.Signal.NormalizationFailed do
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

  public_api Jido.Chat.Signal.OpenDm do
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

  public_api Jido.Chat.Signal.OpenModal do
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

  public_api Jido.Chat.Signal.OptionsRequested do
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

  public_api Jido.Chat.Signal.Policy do
    @function new!: 2
    @function new: 2
    @function reply: 3
    @spec new!(module(), term(), keyword() | map()) :: Jido.Signal.t() | no_return()
    @spec new(module(), term(), keyword() | map()) ::
            {:error, Jido.Chat.Errors.Contract.t()} | {:ok, Jido.Signal.t()}
    @spec reply(module(), term(), Jido.Signal.t(), keyword() | map()) ::
            {:error, Jido.Chat.Errors.Contract.t()} | {:ok, Jido.Signal.t()}
    @spec validate(Jido.Signal.Catalog.t(), term()) ::
            {:error, Jido.Chat.Errors.Contract.t()} | {:ok, Jido.Signal.t()}
  end

  public_api Jido.Chat.Signal.PostEphemeral do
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

  public_api Jido.Chat.Signal.ReactionAdded do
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

  public_api Jido.Chat.Signal.ReactionRemoved do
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

  public_api Jido.Chat.Signal.ReceiptReceived do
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

  public_api Jido.Chat.Signal.RemoveReaction do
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

  internal(Jido.Chat.Signal.Schemas)

  public_api Jido.Chat.Signal.SendFile do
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

  public_api Jido.Chat.Signal.SendMessage do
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

  public_api Jido.Chat.Signal.SlashCommandReceived do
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

  public_api Jido.Chat.Signal.StartTyping do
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

  public_api Jido.Chat.Signal.StreamText do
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

  public_api Jido.Chat.Signal.ThreadChanged do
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

  public_api Jido.Chat.Signal.ThreadStarted do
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
end
