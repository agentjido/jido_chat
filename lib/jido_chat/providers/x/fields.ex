defmodule Jido.Chat.X.Fields do
  @moduledoc false

  @doc "Reads a string or atom key from a map. Returns nil for anything else."
  @spec field(term(), String.t()) :: term()
  def field(%_{} = struct, key), do: struct |> Map.from_struct() |> field(key)

  def field(map, key) when is_map(map) do
    Map.get(map, key) ||
      Enum.find_value(map, fn
        {atom, value} when is_atom(atom) -> if Atom.to_string(atom) == key, do: value
        _ -> nil
      end)
  end

  def field(_, _), do: nil

  @doc "Reads nested keys with `field/2`, so non-map values yield nil."
  @spec path(term(), [String.t()]) :: term()
  def path(value, keys), do: Enum.reduce(keys, value, &field(&2, &1))

  @doc "Returns the DM event id from a send result or an event."
  @spec event_id(term()) :: String.t() | nil
  def event_id(event), do: identifier(field(event, "dm_event_id") || field(event, "id"))

  @doc "Returns a provider scalar as a string, or nil when it is not a string or integer."
  @spec identifier(term()) :: String.t() | nil
  def identifier(value) when is_binary(value), do: value
  def identifier(value) when is_integer(value), do: Integer.to_string(value)
  def identifier(_), do: nil

  @doc "Puts `value` under `key` unless it is nil."
  @spec optional(map(), String.t(), term()) :: map()
  def optional(map, _, nil), do: map
  def optional(map, key, value), do: Map.put(map, key, value)
end
