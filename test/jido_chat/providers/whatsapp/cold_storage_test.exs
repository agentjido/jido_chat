defmodule Jido.Chat.WhatsApp.ColdStorageTest do
  import Jido.Chat.WhatsApp.TestHelpers
  use ExUnit.Case, async: true

  alias Amarula.Protocol.Auth.AuthUtils
  alias Amarula.Protocol.Signal.Group.{SenderKeyRecord, SenderKeyState}
  alias Amarula.Protocol.Signal.SessionRecord

  test "a fresh VM can safely restore protocol records at the first storage read" do
    sender_state = SenderKeyState.new(1, 0, <<0::256>>, %{public: <<1::256>>, private: nil})

    records = [
      AuthUtils.init_auth_creds(),
      SessionRecord.new(),
      SenderKeyRecord.add_sender_key_state(SenderKeyRecord.new(), sender_state)
    ]

    records
    |> Task.async_stream(&probe(:erlang.term_to_binary(&1)), timeout: :infinity)
    |> Enum.each(fn {:ok, result} ->
      assert {output, 0} = result
      assert output =~ "storage_read=ok"
    end)
  end

  test "initialization does not allow unknown persisted atoms" do
    name = "untrusted_persisted_atom_#{System.unique_integer([:positive])}"
    bytes = <<131, 119, byte_size(name), name::binary>>

    assert {output, 0} = probe(bytes)
    assert output =~ "storage_read=invalid"
  end

  # Managed Mnesia and upstream defaults are checked in fresh VMs, so these run
  # concurrently with tests that own this VM's Mnesia and Amarula runtime.
  test "an unavailable store fails closed and Mnesia restart loses state without writing files" do
    directory = Path.join(System.tmp_dir!(), "zaq-mnesia-#{Base.encode16(:crypto.strong_rand_bytes(16))}")
    on_exit(fn -> File.rm_rf!(directory) end)

    script = """
    alias Jido.Chat.WhatsApp.Storage.Mnesia, as: Store
    Application.put_env(:mnesia, :schema_location, :ram)
    Application.put_env(:mnesia, :dir, String.to_charlist(#{inspect(directory)}))
    {:ok, _} = Application.ensure_all_started(:mnesia)
    {:ok, owner} = Store.start_link(require_ram_schema: true)
    state = Store.new(scope: {1, 2})
    :ok = Store.put(state, "account", "session", "peer", "state")
    {:ok, token} = Store.watch()
    GenServer.stop(owner)
    false = Store.current?(token)
    {:ok, _owner} = Store.start_link(require_ram_schema: true)
    fresh = Store.new(scope: {1, 2})
    {:ok, "state"} = Store.get(fresh, "account", "session", "peer")
    {:error, :storage_unavailable} = Store.get(state, "account", "session", "peer")
    :stopped = :mnesia.stop()
    {:error, :storage_unavailable} = Store.get(fresh, "account", "session", "peer")
    wait = fn recur, n ->
      case Store.ready() do
        {:ok, new_token} when new_token != fresh.generation -> :ok
        _ when n > 0 -> Process.sleep(10); recur.(recur, n - 1)
        _ -> raise "storage did not recover"
      end
    end
    wait.(wait, 200)
    recovered = Store.new(scope: {1, 2})
    :error = Store.get(recovered, "account", "session", "peer")
    {:error, :storage_unavailable} = Store.get(fresh, "account", "session", "peer")
    false = :mnesia.system_info(:use_dir)
    false = File.exists?(#{inspect(directory)})
    IO.puts("RAM_RESTART_OK")
    """

    {output, status} = fresh_vm(script, [], paths: [Application.app_dir(:jido_chat, "ebin")])

    assert status == 0, output
    assert output =~ "RAM_RESTART_OK"
  end

  test "strict RAM policy rejects host disk schema while coexistence preserves host data" do
    directory = Path.join(System.tmp_dir!(), "whatsapp-schema-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(directory) end)

    script = """
    Process.flag(:trap_exit, true)
    alias Jido.Chat.WhatsApp.Storage.Mnesia, as: Store
    Application.put_env(:mnesia, :dir, String.to_charlist(#{inspect(directory)}))
    :ok = :mnesia.create_schema([node()])
    {:ok, _} = Application.ensure_all_started(:mnesia)
    {:atomic, :ok} = :mnesia.create_table(:host_records, attributes: [:key, :value], disc_copies: [node()])
    :ok = :mnesia.dirty_write({:host_records, :key, "host"})
    {:error, :invalid_storage_configuration} = Store.start_link(require_ram_schema: true)
    false = :jido_chat_whatsapp_sessions in :mnesia.system_info(:tables)
    {:ok, owner} = Store.start_link(require_ram_schema: false)
    {:ok, _} = Store.ready()
    :ram_copies = :mnesia.table_info(:jido_chat_whatsapp_sessions, :storage_type)
    [] = :mnesia.table_info(:jido_chat_whatsapp_sessions, :disc_copies)
    GenServer.stop(owner)
    [{:host_records, :key, "host"}] = :mnesia.dirty_read(:host_records, :key)
    :yes = :mnesia.system_info(:is_running)
    IO.puts("HOST_SCHEMA_PRESERVED")
    """

    {output, status} = fresh_vm(script, [], paths: [Application.app_dir(:jido_chat, "ebin")])
    assert status == 0, output
    assert output =~ "HOST_SCHEMA_PRESERVED"
  end

  test "upstream storage defaults work in a fresh VM without managed Mnesia" do
    root = Path.join(System.tmp_dir!(), "offline_cleanup_#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(root) end)

    script = ~S"""
    [root] = System.argv()
    System.put_env("AMARULA_DATA_DIR", root)
    Application.put_env(:amarula, :default_storage_adapter, Amarula.Storage.File)
    config = %{profile: "selected"}
    storage = Amarula.new(config).storage
    :ok = Amarula.Storage.put(storage, "selected", :creds, :self, "data")
    :ok = Jido.Chat.WhatsApp.Transport.AmarulaClient.cleanup(config, [])
    nil = Process.whereis(Jido.Chat.WhatsApp.Storage.Mnesia)
    false = File.exists?(Path.join(root, "selected"))

    defmodule ConfiguredDefault do
      defdelegate new(opts), to: Amarula.Storage.File
      def clear(state, profile) do
        send(self(), :configured_default_clear)
        Amarula.Storage.File.clear(state, profile)
      end
    end

    Application.put_env(:amarula, :default_storage_adapter, ConfiguredDefault)
    :ok = Jido.Chat.WhatsApp.Transport.AmarulaClient.cleanup(%{profile: "absent"}, [])
    receive do
      :configured_default_clear -> :ok
    after
      0 -> raise "configured storage default ignored"
    end
    IO.puts("default_cleanup=ok")
    """

    assert {output, 0} = fresh_vm(script, [root])

    assert output =~ "default_cleanup=ok"
  end

  defp probe(bytes) do
    script = ~S"""
    defmodule ColdStorage do
      def new(opts), do: Keyword.fetch!(opts, :bytes)

      def get(bytes, _, _, _) do
        result =
          try do
            :erlang.binary_to_term(bytes, [:safe])
            :ok
          rescue
            ArgumentError -> :invalid
          end

        IO.puts("storage_read=#{result}")
        throw(:stop_before_network)
      end
    end

    [encoded] = System.argv()
    {:ok, _apps} = Application.ensure_all_started(:amarula)
    {:ok, _runtime} = Jido.Chat.WhatsApp.start_link()
    config = %{profile: "cold_storage_test", storage: {ColdStorage, bytes: Base.decode64!(encoded)}}
    {:error, :connection_failed} = Jido.Chat.WhatsApp.Transport.AmarulaClient.connect(config, [])
    """

    fresh_vm(script, [Base.encode64(bytes)])
  end
end
