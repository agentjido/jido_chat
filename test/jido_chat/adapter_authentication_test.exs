defmodule Jido.Chat.AdapterAuthenticationTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Adapter

  defmodule Linking do
    @moduledoc false
    use Jido.Chat.Adapter

    @impl true
    def channel_type, do: :linking
    @impl true
    def capabilities, do: Jido.Chat.Adapter.native_capabilities([])
    @impl true
    def invoke(_client, _request, _opts), do: {:error, {:not_attempted, :unsupported}}
    @impl true
    def normalize(_client, _input, _opts), do: {:error, :unsupported}
    @impl true
    def authenticate(request, owner_id, opts), do: {:ok, %{phase: :pending, session: {request, owner_id, opts}}}
  end

  defmodule Plain do
    @moduledoc false
    use Jido.Chat.Adapter

    @impl true
    def channel_type, do: :plain
    @impl true
    def capabilities, do: Jido.Chat.Adapter.native_capabilities([])
    @impl true
    def invoke(_client, _request, _opts), do: {:error, {:not_attempted, :unsupported}}
    @impl true
    def normalize(_client, _input, _opts), do: {:error, :unsupported}
  end

  test "forwards valid requests and their result unchanged" do
    request = %{op: :confirm, session: :handle, account_id: "+15550001"}

    assert {:ok, %{phase: :pending, session: {^request, "owner", [context: 1]}}} =
             Adapter.authenticate(Linking, request, "owner", context: 1)

    requests = [%{op: :begin}, %{op: :status, session: :s}, %{op: :retry, session: :s}, %{op: :cancel, session: :s}]

    for request <- requests do
      assert {:ok, %{session: {^request, "owner", []}}} = Adapter.authenticate(Linking, request, "owner")
    end
  end

  test "rejects malformed requests, nil owners and invalid options before the adapter" do
    for request <- [
          %{op: :status},
          %{op: :status, session: nil},
          %{op: :confirm, session: :s},
          %{op: :confirm, session: :s, account_id: ""},
          %{op: :unknown},
          :begin
        ] do
      assert Adapter.authenticate(Linking, request, "owner") == {:error, :invalid_request}
    end

    assert Adapter.authenticate(Linking, %{op: :begin}, nil) == {:error, :invalid_request}
    assert Adapter.authenticate(Linking, %{op: :begin}, "owner", [:bad]) == {:error, :invalid_request}
    assert Adapter.authenticate(Linking, %{op: :begin}, "owner", %{}) == {:error, :invalid_request}
    assert Adapter.authenticate("Linking", %{op: :begin}, "owner") == {:error, :invalid_request}
  end

  test "reports unsupported for adapters without the callback" do
    assert Adapter.authenticate(Plain, %{op: :begin}, "owner") == {:error, :unsupported}
    assert Adapter.authenticate(Jido.Chat.Missing.Adapter, %{op: :begin}, "owner") == {:error, :unsupported}
  end
end
