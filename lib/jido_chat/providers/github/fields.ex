defmodule Jido.Chat.GitHub.Fields do
  @moduledoc false

  @doc "Returns a GitHub identifier as a string, keeping `nil`."
  @spec identifier(term()) :: String.t() | nil
  def identifier(nil), do: nil
  def identifier(value), do: to_string(value)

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
