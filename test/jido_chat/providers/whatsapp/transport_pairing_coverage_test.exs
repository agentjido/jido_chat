defmodule Jido.Chat.WhatsApp.TransportPairingCoverageTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias Jido.Chat.WhatsApp.Pairing
  alias Jido.Chat.WhatsApp.Transport.AmarulaClient

  @secret "SECRET-COVERAGE-SENTINEL"

  defmodule FakeTransport do
    use Jido.Chat.WhatsApp.TransportStub

    def ensure_started(opts), do: Keyword.get(opts, :ensure_result, :ok)

    def connect(_config, opts) do
      Enum.each(Keyword.get(opts, :events, []), &send(Keyword.fetch!(opts, :parent_pid), &1))
      {:ok, {:fake_connection, make_ref()}}
    end

    def stop(conn, opts) do
      send(Keyword.fetch!(opts, :test_pid), {:transport, :stop, conn})

      case Keyword.get(opts, :stop_result, :ok) do
        :raise -> raise "stop failed with SECRET-COVERAGE-SENTINEL"
        :throw -> throw({:stop_failed, "SECRET-COVERAGE-SENTINEL"})
        result -> result
      end
    end

    def render_qr(_qr, opts) do
      case Keyword.get(opts, :render_result, {:ok, "RENDERED-ASCII"}) do
        :throw -> throw({:render_failed, "SECRET-COVERAGE-SENTINEL"})
        result -> result
      end
    end
  end

  defmodule UnhealthyTransport do
    use Jido.Chat.WhatsApp.TransportStub

    def ensure_started(_opts), do: :ok

    def connect(_config, opts) do
      send(Keyword.fetch!(opts, :parent_pid), {:amarula, :connection_update, %{connection: :open}})
      {:ok, :unhealthy_connection}
    end

    def stop(conn, opts) do
      send(Keyword.fetch!(opts, :test_pid), {:transport, :stop, conn})
      :ok
    end

    def health(_conn), do: {:error, :storage_failed}
  end

  defmodule ExitingStorage do
    def new(_opts), do: exit(:storage_unavailable)
  end

  defmodule RaisingStorage do
    def new(_opts), do: raise("storage failed with SECRET-COVERAGE-SENTINEL")
  end

  defmodule ThrowingStorage do
    def new(_opts), do: throw(:storage_unavailable)
  end

  defmodule ExitingDownloadAdapter do
    def run(_request), do: exit(:download_unavailable)
  end

  describe "Pairing presentation and lifecycle" do
    test "a pairing QR is projected as a QR challenge" do
      assert Pairing.authentication_presentation(%{phase: :pairing, qr: "qr-value", summary: "Scan"}, :session) ==
               %{
                 phase: :challenge,
                 summary: "Scan",
                 session: :session,
                 challenge: %{type: :qr, value: "qr-value", expires_at: nil}
               }
    end

    test "lifecycle events are classified without provider data" do
      assert Pairing.lifecycle_status(:connection_update, %{connection: :connecting}) == :connecting
      assert Pairing.lifecycle_status(:pairing_success, %{jid: @secret}) == :authenticating
      assert Pairing.lifecycle_status(:pairing_failure, %{reason: @secret}) == :failed
      assert Pairing.lifecycle_status(:error, @secret) == :failed
      assert Pairing.lifecycle_status(:messages_upsert, %{}) == nil
      assert Pairing.lifecycle_status(:connection_update, %{connection: :unknown}) == nil
    end
  end

  describe "Pairing.render_qr/3" do
    test "prints the rendered QR to the terminal" do
      output = capture_io(fn -> assert :ok = Pairing.render_qr("qr-value", FakeTransport, []) end)
      assert output == "\nRENDERED-ASCII\n\n"
    end

    test "redacts a thrown renderer failure" do
      test_pid = self()

      output =
        capture_io(fn ->
          log =
            capture_log(fn -> assert :ok = Pairing.render_qr(@secret, FakeTransport, render_result: :throw) end)

          send(test_pid, {:log, log})
        end)

      assert_received {:log, log}
      refute output =~ @secret
      refute output =~ "RENDERED-ASCII"
      assert log =~ "QR content was redacted"
      refute log =~ @secret
    end
  end

  describe "Pairing.run/2" do
    test "a transport startup failure is reported as a redacted connection failure" do
      log =
        capture_log(fn ->
          assert {:error, :connection_failed} =
                   Pairing.run("startup-failure",
                     transport: FakeTransport,
                     transport_opts: [test_pid: self(), ensure_result: {:error, @secret}]
                   )
        end)

      assert log =~ "Error data was redacted"
      refute log =~ @secret
      refute_received {:transport, :stop, _}
    end

    test "an unhealthy opened connection fails and is cleaned up" do
      capture_log(fn ->
        assert {:error, :connection_failed} =
                 Pairing.run("unhealthy", transport: UnhealthyTransport, transport_opts: [test_pid: self()], timeout: 1)
      end)

      assert_received {:transport, :stop, :unhealthy_connection}
    end

    test "intermediate events are logged without their data before the connection opens" do
      log =
        capture_log(fn ->
          assert :ok =
                   Pairing.run("events",
                     transport: FakeTransport,
                     transport_opts: [
                       test_pid: self(),
                       success_delay_ms: 0,
                       events: [
                         {:amarula, :pairing_code, %{code: @secret}},
                         {:amarula, :pairing_success, %{jid: @secret}},
                         {:amarula, :error, %{reason: @secret}},
                         {:amarula, :creds_update, %{secret: @secret}},
                         {:amarula, :connection_update, %{connection: :open}}
                       ]
                     ],
                     timeout: 1
                   )
        end)

      assert log =~ "Ignored a phone pairing-code event"
      assert log =~ "Pairing succeeded. Completing login."
      assert log =~ "WhatsApp connection error. Error data was redacted."
      assert log =~ "WhatsApp profile linked"
      refute log =~ @secret
      assert_received {:transport, :stop, {:fake_connection, _}}
    end

    test "waiting without an open event times out and cleans up" do
      capture_log(fn ->
        assert :timeout =
                 Pairing.run("silent", transport: FakeTransport, transport_opts: [test_pid: self()], timeout: 1)
      end)

      assert_received {:transport, :stop, {:fake_connection, _}}
    end

    for {label, stop_result} <- [error: {:error, @secret}, raise: :raise, throw: :throw] do
      test "a cleanup #{label} is logged without its error data" do
        log =
          capture_log(fn ->
            assert :timeout =
                     Pairing.run("cleanup",
                       transport: FakeTransport,
                       transport_opts: [test_pid: self(), stop_result: unquote(Macro.escape(stop_result))],
                       timeout: 0
                     )
          end)

        assert log =~ "Could not stop the pairing connection. Error data was redacted."
        refute log =~ @secret
        assert_received {:transport, :stop, {:fake_connection, _}}
      end
    end
  end

  describe "mix jido_chat.whatsapp.pair" do
    test "rejects the --phone= form without exposing the value" do
      error =
        assert_raise Mix.Error, fn ->
          Mix.Tasks.JidoChat.Whatsapp.Pair.run(["profile", "--phone=15550009999"])
        end

      assert Exception.message(error) =~ "QR-only"
      refute Exception.message(error) =~ "15550009999"
    end

    test "requires exactly one profile" do
      for argv <- [[], ["one", "two"], ["--timeout", "5"]] do
        error = assert_raise Mix.Error, fn -> Mix.Tasks.JidoChat.Whatsapp.Pair.run(argv) end
        assert Exception.message(error) == "usage: mix jido_chat.whatsapp.pair PROFILE [--timeout SECONDS]"
      end
    end

    test "rejects unknown and malformed options" do
      assert_raise OptionParser.ParseError, fn ->
        Mix.Tasks.JidoChat.Whatsapp.Pair.run(["profile", "--timeout", "soon"])
      end

      assert_raise OptionParser.ParseError, fn ->
        Mix.Tasks.JidoChat.Whatsapp.Pair.run(["profile", "--unknown"])
      end
    end

    test "an unusable profile fails to connect without opening a connection" do
      # The task starts the shared runtime itself, linked to this test process.
      on_exit(&Jido.Chat.WhatsApp.RuntimeCase.stop_runtime/0)

      log =
        capture_log(fn ->
          error = assert_raise Mix.Error, fn -> Mix.Tasks.JidoChat.Whatsapp.Pair.run([".", "--timeout", "1"]) end
          assert Exception.message(error) == "Could not start the WhatsApp pairing connection."
        end)

      assert log =~ "Error data was redacted"
    end
  end

  describe "AmarulaClient identity reads" do
    test "a non-process connection reports unavailable results" do
      assert {:error, :media_reference_unavailable} = AmarulaClient.media_reference("not-a-conn", %{})
      assert {:error, :unavailable} = AmarulaClient.user_phone("not-a-conn", "123@lid")
      assert {:error, :unavailable} = AmarulaClient.canonical_user_id("not-a-conn", "1555@s.whatsapp.net")
      assert {:error, :unavailable} = AmarulaClient.account_identity("not-a-conn")
      assert :failed = AmarulaClient.recovery_status("not-a-conn")
    end

    test "a dead connection reports unavailable results" do
      conn = dead_pid()

      assert {:error, :media_reference_unavailable} = AmarulaClient.media_reference(conn, %{})
      assert {:error, :media_reference_unavailable} = AmarulaClient.resolve_media_reference(conn, "ref")
      assert {:error, :unavailable} = AmarulaClient.user_phone(conn, "123@lid")
      assert {:error, :unavailable} = AmarulaClient.account_identity(conn)
    end

    test "invalid user identifiers are rejected" do
      assert {:error, :invalid_user} = AmarulaClient.user_phone(self(), "")
      assert {:error, :invalid_user} = AmarulaClient.user_phone(self(), nil)
      assert {:error, :invalid_user} = AmarulaClient.canonical_user_id(self(), "")
    end

    test "a user without a phone-number JID has no phone" do
      assert {:ok, nil} = AmarulaClient.user_phone(self(), "120363000000000000@g.us")
      assert {:ok, "+15550001111"} = AmarulaClient.user_phone(self(), "15550001111:2@s.whatsapp.net")
    end

    test "an unresponsive connection state read times out" do
      conn = spawn_link(fn -> Process.sleep(:infinity) end)
      assert {:error, :timeout} = AmarulaClient.account_identity(conn)
    end
  end

  describe "AmarulaClient connection lifecycle" do
    setup do
      Jido.Chat.WhatsApp.RuntimeCase.start_runtime()
      on_exit(&Jido.Chat.WhatsApp.RuntimeCase.stop_runtime/0)
      assert :ok = AmarulaClient.ensure_started([])
      :ok
    end

    test "an offline connection with plain storage is healthy and stops" do
      profile = "coverage_offline_#{System.unique_integer([:positive])}"
      {:ok, conn} = Amarula.Testing.start_offline(profile: profile, parent_pid: self(), frame_sink: self())
      on_exit(fn -> if Process.alive?(conn), do: Amarula.stop(conn) end)
      ref = Process.monitor(conn)

      assert :ok = AmarulaClient.health(conn)
      assert :ok = AmarulaClient.stop(conn, [])
      assert_receive {:DOWN, ^ref, :process, ^conn, _}, 1_000
    end

    test "stopping an unregistered or dead connection" do
      assert :ok = AmarulaClient.stop(:"coverage_unregistered_#{System.unique_integer([:positive])}", [])
      assert {:error, :stop_failed} = AmarulaClient.stop(dead_pid(), [])
      assert {:error, :logout_failed} = AmarulaClient.logout(dead_pid(), [])
    end

    test "connect redacts storage startup exits" do
      assert {:error, :connection_failed} =
               AmarulaClient.connect(%{profile: "coverage_exit", storage: {ExitingStorage, []}}, [])
    end

    test "pairing-code requests go through Amarula option validation" do
      assert_raise NimbleOptions.ValidationError, fn ->
        AmarulaClient.request_pairing_code(self(), "15550001111", unsupported: true)
      end
    end

    test "render_qr renders terminal output" do
      assert {:ok, ascii} = AmarulaClient.render_qr("coverage-non-secret-qr", [])
      assert ascii != ""
      refute ascii =~ "coverage-non-secret-qr"
    end
  end

  describe "AmarulaClient.cleanup/2" do
    test "an atom profile clears the default storage root" do
      root = Path.join(System.tmp_dir!(), "jido_whatsapp_cleanup_#{System.unique_integer([:positive])}")
      previous = System.get_env("AMARULA_DATA_DIR")

      on_exit(fn ->
        if previous, do: System.put_env("AMARULA_DATA_DIR", previous), else: System.delete_env("AMARULA_DATA_DIR")
        File.rm_rf(root)
      end)

      System.put_env("AMARULA_DATA_DIR", root)
      profile_dir = Path.join(root, "coverage_atom_profile")
      File.mkdir_p!(profile_dir)
      File.write!(Path.join(profile_dir, "creds.term"), "stale")

      assert :ok = AmarulaClient.cleanup(%{profile: :coverage_atom_profile}, [])
      refute File.exists?(profile_dir)
    end

    test "storage failures are reported without details" do
      log =
        capture_log(fn ->
          assert {:error, :cleanup_failed} =
                   AmarulaClient.cleanup(%{profile: "p", storage: {RaisingStorage, []}}, [])

          assert {:error, :cleanup_failed} =
                   AmarulaClient.cleanup(%{profile: "p", storage: {ThrowingStorage, []}}, [])

          assert {:error, :cleanup_failed} =
                   AmarulaClient.cleanup(%{profile: "p", storage: {ExitingStorage, []}}, [])
        end)

      refute log =~ @secret
    end

    test "requests without a config map are rejected" do
      assert {:error, :invalid_cleanup_request} = AmarulaClient.cleanup(nil, [])
      assert {:error, :invalid_cleanup_request} = AmarulaClient.cleanup(%{profile: "p"}, :bad)
    end
  end

  describe "AmarulaClient sending and media failures" do
    test "invalid send options are logged without message content" do
      log =
        capture_log(fn ->
          assert {:error, {:not_attempted, :invalid_request}} =
                   AmarulaClient.send_text(self(), "15550001111@s.whatsapp.net", @secret, unsupported: true)

          assert {:error, {:not_attempted, :invalid_request}} =
                   AmarulaClient.send_media(self(), "15550001111@s.whatsapp.net", :unsupported, @secret, [])
        end)

      assert log =~ "WhatsApp send_text failed"
      assert log =~ "WhatsApp send_media failed"
      refute log =~ @secret
    end

    test "invalid media descriptors are logged and returned as errors" do
      log =
        capture_log(fn ->
          assert {:error, {:not_attempted, :invalid_request}} = AmarulaClient.download_media(:not_media)
        end)

      assert log =~ "WhatsApp download_media failed. Error data was redacted."
      refute log =~ "not_media"
    end

    test "download exits are returned as errors" do
      previous = Application.fetch_env(:amarula, :req_options)

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:amarula, :req_options, value)
          :error -> Application.delete_env(:amarula, :req_options)
        end
      end)

      Application.put_env(:amarula, :req_options, adapter: ExitingDownloadAdapter, retry: false)

      media = %Amarula.Content.Media{
        kind: :image,
        url: "https://mmg.whatsapp.net/mms/image/exit",
        media_key: String.duplicate("k", 32)
      }

      log =
        capture_log(fn ->
          # The download may have reached WhatsApp, so the outcome is unknown.
          assert {:error, {:unknown, :provider_failure, %{}}} = AmarulaClient.download_media(media)
        end)

      assert log =~ "WhatsApp download_media failed. Error data was redacted."
      refute log =~ "download_unavailable"
      refute log =~ String.duplicate("k", 32)
    end
  end

  defp dead_pid do
    pid = spawn(fn -> :ok end)
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}
    pid
  end
end
