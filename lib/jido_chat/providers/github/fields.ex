defmodule Jido.Chat.GitHub.Fields do
  @moduledoc false

  @doc """
  Returns a GitHub string or integer identifier as a string. Any other value is
  returned unchanged, so the Signal or result schema rejects it.
  """
  @spec identifier(term()) :: term()
  def identifier(value) when is_integer(value), do: Integer.to_string(value)
  def identifier(value), do: value

  @doc "Returns `key` of `map`, or `nil` when `map` is not a map."
  @spec field(term(), String.t()) :: term()
  def field(map, key) when is_map(map), do: Map.get(map, key)
  def field(_, _), do: nil

  @doc "Puts `value` under `key` unless it is `nil`."
  @spec optional(map(), String.t(), term()) :: map()
  def optional(map, _key, nil), do: map
  def optional(map, key, value), do: Map.put(map, key, value)

  @doc "Maps a GitHub user to a Jido Chat actor, or `nil` without a user ID."
  @spec actor(term()) :: map() | nil
  def actor(%{"id" => id} = user),
    do: %{"id" => identifier(id)} |> optional("username", user["login"])

  def actor(_), do: nil
end
