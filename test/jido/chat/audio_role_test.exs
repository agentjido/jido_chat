defmodule Jido.Chat.AudioRoleTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.{Attachment, FileUpload, Incoming, Media, PostPayload}
  alias Jido.Chat.Content.Audio

  test "incoming audio with the same MIME type preserves each explicit role in outbound attachments" do
    incoming =
      Incoming.new(%{
        "external_room_id" => "room",
        "media" => [
          %{"mime_type" => "audio/ogg", "audio_role" => "voice_note"},
          %{mime_type: "audio/ogg", audio_role: :audio_file}
        ]
      })

    assert [
             %Media{kind: :audio, media_type: "audio/ogg", audio_role: :voice_note},
             %Media{kind: :audio, media_type: "audio/ogg", audio_role: :audio_file}
           ] = incoming.media

    payload = PostPayload.new(%{kind: :text, text: "Audio", attachments: incoming.media})

    assert [
             %Attachment{kind: :audio, media_type: "audio/ogg", audio_role: :voice_note},
             %Attachment{kind: :audio, media_type: "audio/ogg", audio_role: :audio_file}
           ] = payload.attachments
  end

  test "URL and base64 audio preserve their roles through both content conversions" do
    voice = Audio.new("https://example.com/voice.ogg", media_type: "audio/ogg", audio_role: :voice_note)
    file = Audio.from_base64("YXVkaW8=", "audio/ogg", audio_role: :audio_file)

    assert %Audio{audio_role: :voice_note} = voice
    assert %Audio{audio_role: :audio_file} = file

    assert %Media{kind: :audio, audio_role: :voice_note} = Media.normalize(voice)
    assert %Media{kind: :audio, audio_role: :audio_file} = Media.normalize(file)
    assert %Attachment{kind: :audio, audio_role: :voice_note} = Attachment.normalize(voice)
    assert %Attachment{kind: :audio, audio_role: :audio_file} = Attachment.normalize(file)
  end

  test "post payload files preserve the role through upload normalization and JSON" do
    voice = Audio.from_base64("YXVkaW8=", "audio/ogg", audio_role: :voice_note)
    payload = PostPayload.new(%{kind: :text, text: "Voice", files: [voice]})

    assert [%FileUpload{kind: :audio, audio_role: :voice_note}] = PostPayload.upload_candidates(payload)

    restored = payload |> PostPayload.to_map() |> Jason.encode!() |> Jason.decode!() |> PostPayload.from_map()

    assert [%Attachment{kind: :audio, audio_role: :voice_note}] = PostPayload.outbound_attachments(restored)
  end

  test "file uploads normalize string, unknown, and legacy roles" do
    assert %FileUpload{audio_role: :audio_file} =
             FileUpload.from_map(%{"kind" => "audio", "audio_role" => "audio_file"})

    assert %FileUpload{audio_role: nil} = FileUpload.new(%{kind: :audio, audio_role: "recorded_audio"})

    assert %FileUpload{audio_role: nil} =
             FileUpload.normalize(%Attachment{kind: :image, audio_role: :voice_note})

    legacy = Map.delete(%FileUpload{kind: :audio}, :audio_role)
    assert %FileUpload{kind: :audio, audio_role: nil} = FileUpload.normalize(legacy)
  end

  test "string-keyed attachment maps accept string roles" do
    assert %Attachment{kind: :audio, audio_role: :audio_file} =
             Attachment.normalize(%{"media_type" => "audio/ogg", "audio_role" => "audio_file"})
  end

  test "legacy audio has no role even with a MIME type, filename and duration" do
    legacy = %{"mime_type" => "audio/ogg", "filename" => "voice.ogg", "duration" => 6}

    assert [%Media{kind: :audio, audio_role: nil} = media] =
             Incoming.from_map(%{"external_room_id" => "room", "media" => [legacy]}).media

    assert %Attachment{kind: :audio, audio_role: nil} = Attachment.normalize(media)
    assert %Attachment{kind: :audio, audio_role: nil} = Attachment.normalize(legacy)
    assert %Audio{audio_role: nil} = Audio.new("https://example.com/voice.ogg")
  end

  test "unrecognized source roles are treated as unknown" do
    assert %Media{kind: :audio, audio_role: nil} =
             Media.normalize(%{media_type: "audio/ogg", audio_role: "recorded_audio"})
  end

  test "legacy Media structs gain a nil role and keep their other fields" do
    media = Media.new(%{media_type: "audio/ogg", filename: "voice.ogg", metadata: %{source: "provider"}})
    legacy = Map.delete(media, :audio_role)

    assert Media.new(legacy) === media
    assert Media.normalize(legacy) === media

    assert [%Media{audio_role: nil} = restored] =
             Incoming.new(%{external_room_id: "room", media: [legacy]}).media

    assert restored === media
  end

  test "legacy Attachment structs gain a nil role and keep their other fields" do
    attachment = Attachment.new(%{media_type: "audio/ogg", filename: "voice.ogg", data: "YXVkaW8="})
    legacy = Map.delete(attachment, :audio_role)

    assert Attachment.new(legacy) === attachment
    assert Attachment.normalize(legacy) === attachment
  end

  test "an explicit image kind clears the role even when the MIME type is audio" do
    attrs = %{kind: :image, media_type: "audio/ogg", audio_role: :voice_note}
    typed = %Media{kind: :image, media_type: "audio/ogg", audio_role: :voice_note}

    assert %Media{kind: :image, audio_role: nil} = Media.new(typed)
    assert %Media{kind: :image, audio_role: nil} = Media.normalize(typed)

    assert [%Media{kind: :image, audio_role: nil} = from_map, %Media{kind: :image, audio_role: nil}] =
             Incoming.new(%{external_room_id: "room", media: [attrs, typed]}).media

    assert %Attachment{kind: :image, audio_role: nil} = Attachment.normalize(from_map)
    assert %Attachment{kind: :image, audio_role: nil} = Attachment.normalize(typed)
    assert %Attachment{kind: :image, audio_role: nil} = Attachment.normalize(attrs)

    attachment = %Attachment{kind: :image, media_type: "audio/ogg", audio_role: :voice_note}
    assert %Attachment{kind: :image, audio_role: nil} = Attachment.new(attachment)
    assert %Attachment{kind: :image, audio_role: nil} = Attachment.normalize(attachment)
  end

  test "valid audio structs retain their explicit roles" do
    media = %Media{kind: :audio, audio_role: :voice_note}
    attachment = %Attachment{kind: :audio, audio_role: :audio_file}

    assert Media.new(media) === media
    assert Media.normalize(media) === media
    assert Attachment.new(attachment) === attachment
    assert Attachment.normalize(attachment) === attachment
  end
end
