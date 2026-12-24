defmodule Jido.Chat.WhatsAppTest do
  use ExUnit.Case, async: false

  alias Jido.Chat.WhatsApp
  alias Jido.Chat.WhatsApp.Adapter
  alias Jido.Chat.WhatsApp.Storage.Mnesia
  alias Jido.Chat.WhatsApp.Storage.Runtime, as: StorageRuntime
  alias Jido.Chat.WhatsApp.Transport.{AmarulaClient, AmarulaRuntime}

  test "discovery is local and explicit" do
    # Jido.Chat.Adapter.event_definitions/1 checks exports, so the module must be loaded.
    Code.ensure_loaded!(Adapter)
    assert WhatsApp.adapter() == Adapter
    assert WhatsApp.source() == Jido.Chat.WhatsApp.Source
    assert WhatsApp.operations() == []
    assert Jido.Chat.Adapter.operations(Adapter) == []
    assert Jido.Chat.Adapter.event_definitions(Adapter) == WhatsApp.event_definitions()
    assert Adapter.channel_type() == :whatsapp
    assert Adapter.default_transport() == AmarulaClient
    assert :ok = Jido.Chat.Adapter.validate_capabilities(Adapter)
    assert Jido.Chat.Adapter.capabilities(Adapter).send_message == :native
    assert Jido.Chat.Adapter.capabilities(Adapter).fetch_messages == :unsupported
  end

  test "the host starts the shared runtime and the optional session store" do
    spec = WhatsApp.child_spec(mnesia: [max_value_bytes: 64])
    assert spec.id == Jido.Chat.WhatsApp.Supervisor
    assert spec.type == :supervisor

    supervisor = start_supervised!(spec)
    children = Enum.map(Supervisor.which_children(supervisor), &elem(&1, 0))
    assert Enum.sort(children) == Enum.sort([AmarulaRuntime, StorageRuntime])
    assert {:ok, _} = AmarulaRuntime.ready()
    assert {:ok, _} = Mnesia.ready()
    assert :ok = AmarulaClient.ensure_started([])
  end

  test "without :mnesia only the Amarula runtime starts" do
    supervisor = start_supervised!({WhatsApp, name: :whatsapp_runtime_only})
    assert [{AmarulaRuntime, _, :supervisor, _}] = Supervisor.which_children(supervisor)
    assert Process.whereis(StorageRuntime) == nil
  end

  test "authentication goes through the optional adapter callback" do
    assert {:error, :invalid_request} = Jido.Chat.Adapter.authenticate(Adapter, %{op: :status}, "owner")
    assert {:error, :pairing_unavailable} = Jido.Chat.Adapter.authenticate(Adapter, %{op: :begin}, "owner", [])

    session = spawn(fn -> :ok end)
    ref = Process.monitor(session)
    assert_receive {:DOWN, ^ref, :process, ^session, _}

    assert {:error, :pairing_expired} =
             Jido.Chat.Adapter.authenticate(Adapter, %{op: :status, session: session}, "owner")

    assert {:error, :invalid_request} = WhatsApp.authenticate(%{op: :status, session: session}, nil, [])
  end

  test "connection helpers validate profiles and bindings before any I/O" do
    assert %{profile: "support"} = WhatsApp.connection_options(nil, profile: "support")
    assert {:error, :missing_linked_device_profile} = WhatsApp.connection_options(nil, [])
    assert {:error, :invalid_linked_device_binding} = WhatsApp.connection_options(:binding, sink_mfa: :bad)
    assert {:error, :invalid_cleanup_request} = WhatsApp.cleanup_connection(nil, :bad)
  end
end
