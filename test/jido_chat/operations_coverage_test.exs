defmodule Jido.Chat.OperationsCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Errors.Contract
  alias Jido.Chat.Operations.{Definition, Definitions}
  alias Jido.Chat.Signal

  defp data, do: %{"client_id" => "bot", "request_id" => "r", "room_id" => "123", "text" => "Hello"}

  test "every shipped Action forwards the request Signal metadata of its request definition" do
    for %Definition{action: action, request: request} <- Definitions.definitions() do
      assert action.signal_definition() == request
      assert action.type() == request.type()
      assert action.default_source() == request.default_source()
      assert action.datacontenttype() == request.datacontenttype()
      assert action.dataschema() == request.dataschema()
      assert action.__signal_definition__() == request.__signal_definition__()
      assert action.vsn() == 1
    end
  end

  test "an Action names its request, completion and failure definitions and the provider result schema" do
    assert Jido.Chat.SendMessage.signal_definitions() ==
             [Signal.SendMessage, Jido.Chat.SendMessage.Completed, Jido.Chat.SendMessage.Failed]

    assert Jido.Chat.SendMessage.type() == "jido.chat.command.send_message"
    assert Jido.Chat.SendMessage.Completed.type() == "jido.chat.command.send_message.completed"
    assert Jido.Chat.SendMessage.Failed.type() == "jido.chat.command.send_message.failed"
    assert Jido.Chat.SendMessage.result_schema() == Signal.Schemas.result(:message)
    assert Jido.Chat.DeleteMessage.result_schema() == Signal.Schemas.result(:acknowledgement)
  end

  test "Action constructors build and validate the same request Signal as the request definition" do
    assert {:ok, signal} = Jido.Chat.SendMessage.new(data())
    assert signal.type == "jido.chat.command.send_message"
    assert signal.data == data()

    assert %Jido.Signal{type: "jido.chat.command.send_message"} = Jido.Chat.SendMessage.new!(data())
    assert {:ok, _} = Jido.Chat.SendMessage.validate_data(data())

    assert {:error, _} = Jido.Chat.SendMessage.validate_data(Map.delete(data(), "room_id"))
    assert {:error, _} = Jido.Chat.SendMessage.new(%{data() | "text" => 42})
    assert_raise Jido.Joi.ParseError, fn -> Jido.Chat.SendMessage.new!(%{data() | "text" => 42}) end
  end

  test "reply rejects a parent that is not a Signal and a different request whose data is invalid" do
    operation = Enum.find(Definitions.definitions(), &(&1.action == Jido.Chat.SendMessage))
    completion = %{"client_id" => "bot", "request_id" => "other", "operation" => "jido.chat.command.send_message"}

    assert {:error, %Contract{code: :invalid_request}} = Definition.reply(operation, %{data: data()}, completion)

    assert {:error, %Contract{code: :invalid_request}} =
             Definition.reply(operation, Signal.SendMessage.new!(data()), nil)

    request = Signal.SendMessage.new!(data())
    invalid = %{request | data: Map.delete(data(), "text")}
    assert {:error, %Contract{code: :context_mismatch}} = Definition.reply(operation, invalid, completion)
  end
end
