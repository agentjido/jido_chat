defmodule Jido.Chat.PublicAPI.ActionsTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.AddReaction do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.CreateThread do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.DeleteMessage do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Discord.RespondInteraction do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Discord.SendRichMessage do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Discord.StartMessageThread do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.DownloadFile do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.EditMessage do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.FetchMessage do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.FetchMessages do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.FetchMetadata do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.FetchSubject do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.FetchThread do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.GetThreadParticipants do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.GetUser do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.GitHub.OpenIssue do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.ListThreads do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.LoadOptions do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.MarkAsRead do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.OpenDm do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.OpenModal do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  internal(Jido.Chat.Operations.Builtins)

  internal(Jido.Chat.Operations.CoreActions)

  public_api Jido.Chat.Operations.Definition do
    @function reply: 3
    @spec completion_options(module(), Jido.Joi.schema()) :: keyword()
    @spec failure_options(module()) :: keyword()
    @spec reply(t(), Jido.Signal.t(), map(), keyword() | map()) ::
            {:error, term()} | {:ok, Jido.Signal.t()}
    @spec run(t(), map(), map()) :: Jido.Action.result()
    @spec signal_definitions(t()) :: [module()]
    @struct action: :required,
            capability: :optional,
            completed: :required,
            failed: :required,
            request: :required,
            result_schema: :required
    @type t() :: %Jido.Chat.Operations.Definition{
            action: module(),
            capability: atom() | nil,
            completed: module(),
            failed: module(),
            request: module(),
            result_schema: Jido.Joi.schema()
          }
  end

  internal(Jido.Chat.Operations.Definitions)

  internal(Jido.Chat.Operations.Execution)

  public_api Jido.Chat.PostEphemeral do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.RemoveReaction do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.SendFile do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.SendMessage do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Slack.SendCard do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.StartTyping do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.StreamText do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.AnswerCallbackQuery do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.DeleteWebhook do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.FetchUpdates do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.GetFile do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.GetMe do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.GetWebhookInfo do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendAnimation do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendDocument do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendDraft do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendPhoto do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendPoll do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendSticker do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SendVideoNote do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end

  public_api Jido.Chat.Telegram.SetWebhook do
    @function datacontenttype: 0
    @function dataschema: 0
    @function default_source: 0
    @function invoke: 3
    @function new!: 0
    @function new!: 1
    @function new!: 2
    @function new: 0
    @function new: 1
    @function new: 2
    @function reply: 2
    @function reply: 3
    @function result_schema: 0
    @function signal_definition: 0
    @function signal_definitions: 0
    @function type: 0
    @function validate_data: 1
    @function vsn: 0
    @spec authoring_contract() :: map()
    @spec description() :: String.t() | nil
    @spec name() :: String.t()
    @spec output_schema() :: Jido.Action.schema()
    @spec run(map(), map()) :: Jido.Action.result()
    @spec schema() :: Jido.Action.schema()
    @spec validate_output(Jido.Action.Output.t() | map()) ::
            {:error, Jido.Error.ValidationError.t()} | {:ok, Jido.Action.Output.t() | map()}
    @spec validate_params(term()) :: {:error, term()} | {:ok, map()}
  end
end
