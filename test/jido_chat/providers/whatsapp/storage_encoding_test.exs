defmodule Jido.Chat.WhatsApp.StorageEncodingTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.WhatsApp.Storage.Split

  test "batch encoding preserves protocol keys and values in the durable format" do
    for records <- [
          %{},
          %{"" => nil},
          %{"self" => %{me: %{id: "1@s.whatsapp.net"}}, <<0, 255>> => [1, 2.5, {:a, "b"}]},
          %{"k" => <<1, 2, 3>>, "list" => [-1, true, :ok, %{"nested" => {1, [2]}}]}
        ] do
      snapshot = Map.new(records, fn {key, value} -> {{:creds, key}, value} end)
      encoded = Split.encode_records(snapshot)

      decoded =
        Map.new(encoded, fn {{"creds", key}, value} ->
          {key |> Base.decode64!() |> :erlang.binary_to_term([:safe]),
           value |> Base.decode64!() |> :erlang.binary_to_term([:safe])}
        end)

      assert decoded === records
    end
  end
end
