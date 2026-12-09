defmodule Jido.Chat.AudioRole do
  @moduledoc """
  The source's classification of audio as a voice note or an audio file.

  A role of `nil` means the source did not identify a known role.
  """

  @schema Zoi.enum([voice_note: "voice_note", audio_file: "audio_file"], coerce: true)
          |> Zoi.nullish()

  @type t :: unquote(Zoi.type_spec(@schema))

  @doc "Returns the schema for an optional audio role."
  @spec schema() :: Zoi.schema()
  def schema, do: @schema

  @doc "Normalizes a source role, returning nil for missing or unrecognized values."
  @spec normalize(term()) :: t()
  def normalize(value) do
    case Zoi.parse(@schema, value) do
      {:ok, role} -> role
      {:error, _errors} -> nil
    end
  end

  @doc "Normalizes a source role when the resolved kind is audio."
  @spec normalize_for_kind(term(), term()) :: t()
  def normalize_for_kind(:audio, value), do: normalize(value)
  def normalize_for_kind(_kind, _value), do: nil
end
