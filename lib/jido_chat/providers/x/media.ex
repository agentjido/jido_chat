defmodule Jido.Chat.X.Media do
  @moduledoc false

  import Jido.Chat.X.Fields

  @media_type_pattern ~r/^[a-z0-9!#$&^_.+-]+\/[a-z0-9!#$&^_.+-]+$/
  @image_media_types %{
    ".avif" => "image/avif",
    ".gif" => "image/gif",
    ".jpeg" => "image/jpeg",
    ".jpg" => "image/jpeg",
    ".png" => "image/png",
    ".webp" => "image/webp"
  }

  @doc "Indexes a response's `includes.media` by media key."
  @spec includes(term()) :: %{optional(String.t()) => map()}
  def includes(payload) do
    case path(payload, ["includes", "media"]) do
      media when is_list(media) ->
        for item <- media, is_map(item), key = identifier(field(item, "media_key") || field(item, "id")), into: %{} do
          {key, item}
        end

      _ ->
        %{}
    end
  end

  @doc """
  Returns portable media for an event: the Account Activity
  `message_create.message_data.attachment.media` object and the X API v2
  `attachments.media_keys` joined with `includes`. Media without a URL is
  skipped.
  """
  @spec items(String.t(), term(), map()) :: [map()]
  def items(client_id, event, includes) do
    direct =
      case path(event, ["message_create", "message_data", "attachment", "media"]) do
        media when is_map(media) -> [media]
        _ -> []
      end

    included =
      case path(event, ["attachments", "media_keys"]) do
        keys when is_list(keys) -> Enum.flat_map(keys, &List.wrap(Map.get(includes, identifier(&1))))
        _ -> []
      end

    Enum.flat_map(direct ++ included, &item(client_id, &1))
  end

  defp item(client_id, media) do
    kind = kind(field(media, "type") || field(media, "media_type"))
    primary_url = first_present([field(media, "url"), field(media, "media_url_https")])

    case first_present([primary_url, field(media, "preview_image_url")]) do
      nil ->
        []

      url ->
        [
          %{"kind" => kind, "resource_ref" => %{"client_id" => client_id, "kind" => "url", "id" => url}}
          |> optional("media_type", media_type(field(media, "mime_type")) || url_media_type(kind, primary_url))
          |> optional("width", non_negative(field(media, "width")))
          |> optional("height", non_negative(field(media, "height")))
          |> optional("duration", duration(field(media, "duration_ms")))
          |> optional("metadata", metadata(media))
        ]
    end
  end

  defp kind(type) when type in ["photo", "animated_gif", "image"], do: "image"
  defp kind("video"), do: "video"
  defp kind("audio"), do: "audio"
  defp kind(_type), do: "file"

  defp media_type(value) when is_binary(value) do
    value = value |> String.split(";", parts: 2) |> hd() |> String.trim() |> String.downcase()
    if Regex.match?(@media_type_pattern, value), do: value
  end

  defp media_type(_value), do: nil

  defp url_media_type("image", url) when is_binary(url) do
    case URI.parse(url).path do
      path when is_binary(path) -> Map.get(@image_media_types, path |> Path.extname() |> String.downcase())
      _ -> nil
    end
  end

  defp url_media_type(_kind, _url), do: nil

  # X reports duration in milliseconds; portable media uses seconds.
  defp duration(ms) when is_integer(ms) and ms >= 0, do: ms / 1000
  defp duration(_ms), do: nil

  defp non_negative(value) when is_integer(value) and value >= 0, do: value
  defp non_negative(_value), do: nil

  defp metadata(media) do
    x =
      %{}
      |> optional("media_key", identifier(field(media, "media_key")))
      |> optional("id", identifier(field(media, "id")))

    if x == %{}, do: nil, else: %{"x" => x}
  end

  defp first_present(values), do: Enum.find(values, &(is_binary(&1) and String.trim(&1) != ""))
end
