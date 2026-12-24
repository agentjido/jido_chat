defmodule Jido.Chat.SignalPolicyCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Errors.Contract
  alias Jido.Chat.Signal.{Policy, SendMessage}

  defp data, do: %{"client_id" => "bot", "request_id" => "r", "room_id" => "123", "text" => "Hello"}

  defp nested(0), do: "leaf"
  defp nested(depth), do: %{"next" => nested(depth - 1)}

  test "option maps whose keys cannot be named are invalid options" do
    assert {:error, %Contract{code: :invalid_options}} = Policy.new(SendMessage, data(), %{{:not, :a_key} => 1})
    assert {:error, %Contract{code: :invalid_options}} = Policy.new(SendMessage, data(), %{"unknown" => 1})
    assert {:ok, _signal} = Policy.new(SendMessage, data(), %{"subject" => "room"})
  end

  test "data nested deeper than the JSON depth bound is unsafe" do
    assert Policy.validate_json(nested(31), []) == :ok
    assert {:error, _message} = Policy.validate_json(nested(40), [])

    assert {:error, %Contract{code: :unsafe_data}} =
             Policy.new(SendMessage, Map.put(data(), "metadata", nested(40)))
  end

  test "new! raises the contract error instead of returning it" do
    error = assert_raise Contract, fn -> Policy.new!(SendMessage, %{data() | "text" => 42}) end
    assert error.code == :invalid_request
    assert %Jido.Signal{type: "jido.chat.command.send_message"} = Policy.new!(SendMessage, data())
  end

  test "validation rejects non-Signals, a missing source and non-JSON envelope attributes" do
    catalog = Jido.Chat.catalog()
    signal = Policy.new!(SendMessage, data())

    assert {:ok, ^signal} = Policy.validate(catalog, signal)
    assert {:error, %Contract{code: :invalid_request}} = Policy.validate(catalog, %{type: signal.type})
    assert {:error, %Contract{code: :invalid_context}} = Policy.validate(catalog, %{signal | source: nil})
    assert {:error, %Contract{code: :unsafe_data}} = Policy.validate(catalog, %{signal | subject: :not_json})
  end

  test "reply without options keeps the parent trace and causation" do
    request = Policy.new!(SendMessage, data())

    completion = %{
      "client_id" => "bot",
      "request_id" => "r",
      "operation" => request.type,
      "result" => %{"id" => "m1", "room_id" => "123", "text" => "Hello"}
    }

    assert {:ok, reply} = Policy.reply(Jido.Chat.SendMessage.Completed, completion, request)
    assert reply.type == "jido.chat.command.send_message.completed"
    assert reply.extensions["jidocausationid"] == request.id

    assert Jido.Trace.to_traceparent(Jido.Signal.Context.get_trace(reply)) |> String.slice(3, 32) ==
             request.extensions["traceparent"] |> String.slice(3, 32)
  end
end
