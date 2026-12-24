defmodule Jido.Chat.AdapterCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Adapter
  alias Jido.Chat.Errors.Contract

  defmodule ListCapabilities do
    use Jido.Chat.Adapter
    def channel_type, do: :test
    def capabilities, do: [send_message: :native]
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  defmodule UnknownStatus do
    use Jido.Chat.Adapter
    def channel_type, do: :test
    def capabilities, do: %{send_message: :partial}
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  defmodule RaisingCapabilities do
    use Jido.Chat.Adapter
    def channel_type, do: :test
    def capabilities, do: raise("capabilities unavailable")
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  defmodule NotAFact do
    def type, do: "test.not.a.fact"
  end

  defmodule OpenFact do
    use Jido.Signal,
      type: "test.adapter.open_fact",
      default_source: "urn:test:adapter",
      schema: Jido.Joi.map()
  end

  defmodule OpenFactEvent do
    use Jido.Chat.Adapter
    def channel_type, do: :test
    def capabilities, do: %{send_message: :native}
    def event_definitions, do: Jido.Chat.event_definitions() ++ [OpenFact]
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  defmodule NonSignalEvent do
    use Jido.Chat.Adapter
    def channel_type, do: :test
    def capabilities, do: %{send_message: :native}
    def event_definitions, do: Jido.Chat.event_definitions() ++ [NotAFact]
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  defmodule Valid do
    use Jido.Chat.Adapter
    def channel_type, do: :test
    def capabilities, do: %{send_message: :native, edit_message: :unsupported}
    def invoke(_, _, _), do: {:error, :unused}
    def normalize(_, _, _), do: {:error, :unused}
  end

  test "capability declarations must be a map of :native or :unsupported statuses" do
    assert :ok = Adapter.validate_capabilities(Valid)

    for adapter <- [ListCapabilities, UnknownStatus, RaisingCapabilities] do
      assert {:error, %Contract{code: :invalid_capabilities}} = Adapter.validate_capabilities(adapter)
    end
  end

  test "an event definition that is not a native Signal definition makes capabilities invalid" do
    assert {:error, %Contract{code: :invalid_capabilities}} = Adapter.validate_capabilities(NonSignalEvent)
    assert_raise Contract, fn -> Adapter.capabilities(NonSignalEvent) end
  end

  test "an event definition without declared item and delivery fields makes capabilities invalid" do
    assert {:error, %Contract{code: :invalid_capabilities}} = Adapter.validate_capabilities(OpenFactEvent)
  end
end
