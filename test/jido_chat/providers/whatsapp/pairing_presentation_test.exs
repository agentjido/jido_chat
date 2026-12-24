defmodule Jido.Chat.WhatsApp.PairingPresentationTest do
  use ExUnit.Case, async: true
  alias Jido.Chat.WhatsApp.Pairing

  test "shared receipts and account projection never carry arbitrary host or provider fields" do
    for {secret, id} <- [{"s", 0}, {"secretValue1", -7}, {"z9", 123_456_789}] do
      saved = %{id: id, name: "Account", credentials: secret, context: %{secret: secret}, runtime_pending: true}

      assert Pairing.authentication_presentation(%{phase: :saved, saved: saved}, :opaque) ==
               %{phase: :saved, session: :opaque, receipt: %{id: id, name: "Account"}, runtime_pending: true}

      assert Pairing.account(%{phone_number: "+15550001", display_name: %{secret: secret}, raw: secret}) ==
               %{external_id: "+15550001", display_name: nil}

      assert Pairing.public_receipt(%{id: %{secret: secret}, name: [secret]}) == %{}
    end
  end

  test "only pairing snapshots expose QR material; provider details never escape" do
    for qr <- ["q", "2@abcDEF123"],
        status <- [
          :connecting,
          :authenticating,
          :reconnecting,
          :pairing,
          :connected,
          :expired,
          :failed,
          :disconnected,
          :logged_out
        ] do
      snapshot =
        Pairing.presentation(%{
          status: status,
          attempt_id: make_ref(),
          qr: qr,
          secret: "never"
        })

      assert snapshot.mode == "linked_device"
      assert snapshot.qr == if(status == :pairing, do: qr, else: nil)
      refute Map.has_key?(snapshot, :secret)
      if status == :expired, do: assert(snapshot.phase == :expired)
      if status == :connected, do: assert(snapshot.phase == :connected)

      if status in [:authenticating, :reconnecting], do: assert(snapshot.phase == :pending)
    end
  end
end
