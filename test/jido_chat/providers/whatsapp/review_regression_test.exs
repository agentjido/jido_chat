defmodule Jido.Chat.WhatsApp.ReviewRegressionTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Amarula.Address
  alias Jido.Chat
  alias Jido.Chat.Client
  alias Jido.Chat.WhatsApp.{Adapter, Message, TestTransport}
  alias Jido.Chat.WhatsApp.Transport.AmarulaClient

  @room "15551234567@s.whatsapp.net"

  defp client do
    Client.new!(Adapter, id: "whatsapp-regression", config: [profile: "p"], transport: TestTransport)
  end

  test "failed sends never log message bodies, recipients or media bytes" do
    dead = spawn(fn -> :ok end)
    ref = Process.monitor(dead)
    assert_receive {:DOWN, ^ref, :process, ^dead, _}

    log =
      capture_log(fn ->
        assert {:error, _} = AmarulaClient.send_text(dead, "15550001111@s.whatsapp.net", "SECRET-BODY", [])
        assert {:error, _} = AmarulaClient.send_media(dead, "15550001111@s.whatsapp.net", :image, "SECRET-BYTES", [])
      end)

    assert log =~ "WhatsApp send_text failed. Error data was redacted."
    assert log =~ "WhatsApp send_media failed. Error data was redacted."
    refute log =~ "SECRET"
    refute log =~ "15550001111"
  end

  test "an address of an unsupported kind fails only its own item" do
    assert Message.address_to_jid(%Address{user: "123", kind: :unsupported, server: "newsletter"}) == nil

    odd = %Amarula.Msg{
      id: "odd",
      channel: %Address{user: "123", kind: :unsupported, server: "newsletter"},
      type: :text,
      content: "hi",
      raw: nil
    }

    valid = %{id: "ok", channel_jid: @room, from_jid: "15550002222@s.whatsapp.net", type: :text, text: "hello"}

    assert {:ok, %{signals: [received, failed]}} = Chat.normalize(client(), [valid, odd])
    assert received.type == Jido.Chat.Signal.MessageReceived.type()
    assert received.data["text"] == "hello"
    assert failed.type == Jido.Chat.Signal.NormalizationFailed.type()
    assert failed.data["item_index"] == 1
  end

  test "a room that cannot form a conversation subject fails only its own item" do
    valid = %{id: "ok", channel_jid: @room, from_jid: "15550002222@s.whatsapp.net", type: :text, text: "hello"}

    for room <- [String.duplicate("1", 2_049) <> "@s.whatsapp.net", <<0xFF, 0xFE>> <> "@g.us"] do
      bad = %{valid | id: "bad", channel_jid: room}

      assert {:ok, %{signals: [received, failed]}} = Chat.normalize(client(), [valid, bad])
      assert received.type == Jido.Chat.Signal.MessageReceived.type()
      assert failed.type == Jido.Chat.Signal.NormalizationFailed.type()
      assert failed.data["item_index"] == 1
      refute Map.has_key?(failed.data, "room_id")
      assert failed.subject == nil
    end
  end

  test "an Amarula edit keeps its new text" do
    edit = %Amarula.Msg{
      id: "e1",
      type: :edit,
      channel: Address.pn("15551234567"),
      from: Address.pn("15550002222"),
      content: %Amarula.Content.Edit{key: {Address.pn("15551234567"), "m-1", false}, text: "new text"},
      raw: nil
    }

    assert {:ok, %{signals: [updated]}} = Chat.normalize(client(), edit)
    assert updated.type == Jido.Chat.Signal.MessageUpdated.type()
    assert updated.data["text"] == "new text"
  end

  test "requests rejected before any WhatsApp call are reported as not attempted" do
    value = client()

    assert {:error, %Jido.Chat.Error{signal: blank}} = Chat.stream_text(value, @room, [" "], options: [conn: self()])
    assert blank.data["outcome"] == "not_attempted"

    assert {:error, %Jido.Chat.Error{signal: options}} =
             Chat.send_text(value, @room, "hi", options: [conn: self(), seconds: "x"])

    assert options.data["outcome"] == "not_attempted"
    refute_received {:send_text, _, _, _, _}
  end
end
