defmodule Jido.Chat.AccessCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.{Actor, Authorizer, IdentitySource, Message, Principal}
  alias Jido.Chat.IdentityProvider.TrustedAgent

  defmodule RaisingAuthorizer do
    @behaviour Jido.Chat.Authorizer
    @impl true
    def authorize(_principal, _action, _resource, _context), do: raise("policy store unavailable")
  end

  defp principal, do: Principal.new(%{id: "operator", kind: :human})

  test "an authorizer that raises fails closed" do
    assert {:error, :authorizer_failed} =
             Authorizer.authorize(RaisingAuthorizer, principal(), :message_post, %{type: :room, id: "r"}, %{})
  end

  test "the Room authorizer denies an action outside its policy even to the administrator" do
    context = %{admin: "operator", members: ["operator"], member: "operator", actor_active?: true}
    resource = %{type: :room, id: "room-a"}

    assert :ok = Authorizer.authorize(Authorizer.Room, principal(), :room_join, resource, context)

    assert {:error, :not_authorized} =
             Authorizer.authorize(Authorizer.Room, principal(), :room_delete, resource, context)
  end

  test "the trusted agent provider requires a matching Agent Address in caller context" do
    source = IdentitySource.new(%{provider: "test", account_id: "client", external_id: "agent-1"})

    for context <- [%{}, %{caller_context: %{actor: "agent-1"}}, %{caller_context: %{actor: principal()}}] do
      assert {:error, :trusted_agent_required} = TrustedAgent.resolve(source, context)
    end
  end

  test "unknown enum strings are not coerced into known values" do
    assert Actor.new(%{id: "u1", kind: "bot"}).kind == :bot
    assert_raise Jido.Chat.Errors.Validation, fn -> Actor.new(%{id: "u1", kind: "wizard"}) end
  end

  test "message metadata whose list entries collide after key normalization is rejected" do
    base = %{id: "m1", room_id: "r1", actor: %{id: "u1"}, content: "hello"}
    assert %Message{} = Message.new(Map.put(base, :metadata, %{"items" => [%{"a" => 1}]}))

    assert_raise Jido.Chat.Errors.Validation, fn ->
      Message.new(Map.put(base, :metadata, %{"items" => [%{"a" => 1}, %{:a => 1, "a" => 2}]}))
    end
  end

  test "media requires a file source" do
    assert_raise Jido.Chat.Errors.Validation, fn -> Jido.Chat.Media.new(%{kind: :image}) end
  end

  test "an Action run with a request that is not a Signal is rejected before provider I/O" do
    client =
      Jido.Chat.Client.new!(Jido.Chat.PluginFixture.Adapter, id: "access", config: [observer: self()])

    data = %{"client_id" => "access", "request_id" => "r", "room_id" => "room", "text" => "hello"}

    signal = %{type: "jido.chat.command.send_message", data: data}

    assert {:error, %Jido.Chat.Errors.Contract{code: :invalid_request}} =
             Jido.Exec.run(Jido.Chat.SendMessage, data, %{client: client, signal: signal})

    refute_received {:mock_send, _, _}
  end
end
