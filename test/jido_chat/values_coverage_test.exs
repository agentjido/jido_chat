defmodule Jido.Chat.ValuesCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.{Actor, Content, Message, Post, Principal}
  alias Jido.Chat.IdentityProvider.TrustedCaller

  test "a message accepts plain text content and requires an actor and content" do
    message = Message.new(%{id: "m1", room_id: "r1", actor: Actor.new(%{id: "u1"}), content: "hello"})
    assert [%Content{}] = message.content
    assert Message.fallback_text(message) == "hello"

    assert_raise Jido.Chat.Errors.Validation, fn ->
      Message.new(%{id: "m1", room_id: "r1", content: "hello"})
    end

    assert_raise Jido.Chat.Errors.Validation, fn ->
      Message.new(%{id: "m1", room_id: "r1", actor: %{id: "u1"}, content: nil})
    end
  end

  test "a post is built from text, from plain text content, and rejects missing content" do
    assert Post.fallback_text(Post.new("hello")) == "hello"
    assert Post.fallback_text(Post.new(%{content: "from map"})) == "from map"
    assert Post.new("hello") == Post.text("hello")

    assert_raise Jido.Chat.Errors.Validation, fn -> Post.new(%{content: 42}) end
  end

  test "the trusted caller provider accepts only the exact caller Principal" do
    source = Jido.Chat.IdentitySource.new(%{provider: "test", account_id: "client", external_id: "u1"})
    principal = Principal.new(%{id: "u1", kind: :human})
    other = Principal.new(%{id: "u2", kind: :human})

    assert {:ok, ^principal} = TrustedCaller.resolve(source, %{caller_context: %{actor: principal}})

    assert {:error, :caller_identity_mismatch} =
             TrustedCaller.resolve(source, %{caller_context: %{actor: other}})

    assert {:error, :caller_identity_mismatch} = TrustedCaller.resolve(source, %{})
  end
end
