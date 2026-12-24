defmodule Jido.Chat.Discord.OperationsTest do
  use ExUnit.Case, async: true
  @moduletag capture_log: true
  import Jido.Chat.Discord.Fixtures
  alias Jido.Chat.Discord.{Adapter, Operations}

  test "private adapter config reaches transport without credentials" do
    c =
      client(fn _, _, _, _ -> {:ok, message()} end,
        config: [transport_observer: self(), marker: :kept]
      )

    assert {:ok, _} = Jido.Chat.send_text(c, "202", "hello")
    assert_receive {:discord_transport_options, options}
    assert options[:marker] == :kept
    assert is_function(options[:handler], 4)
    refute Keyword.has_key?(options, :token)
    refute Keyword.has_key?(options, :credentials)
  end

  test "public send, edit, delete, stream, and reply APIs use canonical Signals" do
    test = self()

    c =
      client(fn token, method, path, body ->
        assert token == "test-secret"
        send(test, {method, path, body})
        {:ok, message(%{"content" => body && body["content"]})}
      end)

    assert {:ok, result} = Jido.Chat.send_text(c, "202", "hello", reply_to_id: "90")
    assert result.data["result"]["id"] == "101"

    assert_receive {:post, "/channels/202/messages",
                    %{"content" => "hello", "message_reference" => %{"message_id" => "90"}}}

    assert {:ok, _} = Jido.Chat.edit_message(c, "202", "101", "edited")
    assert_receive {:patch, "/channels/202/messages/101", %{"content" => "edited"}}
    assert {:ok, _} = Jido.Chat.delete_message(c, "202", "101")
    assert_receive {:delete, "/channels/202/messages/101", nil}
    assert {:ok, _} = Jido.Chat.stream_text(c, "202", ["a", "b"], thread_id: "thread")
    assert_receive {:post, "/channels/thread/messages", %{"content" => "ab"}}
  end

  test "acknowledgements, reactions and DM requests map to the Discord API" do
    test = self()

    c =
      client(fn _, method, path, body ->
        send(test, {method, path, body})
        {:ok, %{"id" => "dm"}}
      end)

    for {definition, data, method, path} <- [
          {Jido.Chat.Signal.StartTyping, %{"room_id" => "202"}, :post, "/channels/202/typing"},
          {Jido.Chat.Signal.AddReaction, %{"room_id" => "202", "message_id" => "101", "reaction" => "👍"}, :put,
           "/channels/202/messages/101/reactions/%F0%9F%91%8D/@me"},
          {Jido.Chat.Signal.RemoveReaction, %{"room_id" => "202", "message_id" => "101", "reaction" => "ok:3"}, :delete,
           "/channels/202/messages/101/reactions/ok%3A3/@me"},
          {Jido.Chat.Signal.OpenDm, %{"user_id" => "404"}, :post, "/users/@me/channels"}
        ] do
      assert {:ok, _} = Jido.Chat.execute(c, request(definition, data))
      assert_receive {^method, ^path, _}
    end
  end

  test "conversation and thread results use core result schemas" do
    for {type, kind} <- [{1, "direct"}, {3, "group"}, {11, "thread"}, {0, "channel"}] do
      c = client(fn _, :get, "/channels/202", nil -> {:ok, %{"id" => "202", "name" => "name", "type" => type}} end)
      assert {:ok, result} = Jido.Chat.execute(c, request(Jido.Chat.Signal.FetchMetadata, %{"room_id" => "202"}))
      assert result.data["result"]["kind"] == kind
    end

    c =
      client(fn _, method, path, _ ->
        assert {method, path} in [{:post, "/channels/202/threads"}, {:get, "/channels/555"}]
        {:ok, %{"id" => "555", "parent_id" => "202", "name" => "thread"}}
      end)

    assert {:ok, _} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.CreateThread, %{"room_id" => "202", "name" => "thread"}))

    assert {:ok, _} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.FetchThread, %{"room_id" => "202", "thread_id" => "555"}))
  end

  test "message and archived thread pages carry a usable cursor" do
    for complete <- [true, false] do
      c =
        client(fn _, :get, path, nil ->
          if String.contains?(path, "archived") do
            {:ok,
             %{
               "threads" => [
                 %{"id" => "555", "name" => "thread", "thread_metadata" => %{"archive_timestamp" => "cursor"}}
               ],
               "has_more" => not complete
             }}
          else
            {:ok, if(complete, do: [], else: [message()])}
          end
        end)

      assert {:ok, result} =
               Jido.Chat.execute(
                 c,
                 request(Jido.Chat.Signal.FetchMessages, %{"room_id" => "202", "limit" => 1, "cursor" => "99"})
               )

      assert result.data["result"]["complete"] == complete
      assert result.data["result"]["next_cursor"] == if(complete, do: nil, else: "101")

      assert {:ok, result} =
               Jido.Chat.execute(c, request(Jido.Chat.Signal.ListThreads, %{"room_id" => "202", "limit" => 1}))

      assert result.data["result"]["complete"] == complete
      assert result.data["result"]["next_cursor"] == if(complete, do: nil, else: "cursor")
    end
  end

  test "query messages validate provider results" do
    c = client(fn _, _, _, _ -> {:ok, message()} end)

    assert {:ok, result} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.FetchMessage, %{"room_id" => "202", "message_id" => "101"}))

    assert result.data["result"]["text"] == "hello"
    c = client(fn _, _, _, _ -> {:ok, [%{}]} end)
    assert {:error, _} = Jido.Chat.execute(c, request(Jido.Chat.Signal.FetchMessages, %{"room_id" => "202"}))
  end

  test "files use inline bytes or explicit file references" do
    test = self()

    c =
      client(fn _, :post, "/channels/202/messages", {:multipart, payload, bytes, filename} ->
        send(test, {:uploaded, payload, bytes, filename})
        {:ok, message(%{"attachments" => [%{"id" => "9", "filename" => filename}]})}
      end)

    data = %{
      "room_id" => "202",
      "caption" => "file",
      "source" => %{"content_base64" => Base.encode64("bytes"), "filename" => "test.txt"}
    }

    assert {:ok, _} = Jido.Chat.execute(c, request(Jido.Chat.Signal.SendFile, data))
    assert_receive {:uploaded, %{"content" => "file"}, "bytes", "test.txt"}
    path = Path.join(System.tmp_dir!(), "discord-upload-#{System.unique_integer([:positive])}.txt")
    File.write!(path, "local")
    on_exit(fn -> File.rm(path) end)
    source = %{"client_id" => c.id, "kind" => "file", "id" => path}
    assert {:ok, _} = Jido.Chat.execute(c, request(Jido.Chat.Signal.SendFile, Map.put(data, "source", source)))
    assert_receive {:uploaded, _, "local", _}
  end

  test "media download refreshes its private signed URL from Discord" do
    c =
      client(fn _, :get, "/channels/202/messages/101", nil ->
        {:ok,
         %{"attachments" => [%{"id" => "9", "filename" => "file.txt", "url" => "https://cdn.discordapp.com/test"}]}}
      end)

    ref = %{"client_id" => c.id, "kind" => "media", "id" => "discord://attachment/202/101/9"}
    adapter = fn req -> {req, Req.Response.new(status: 200, body: "bytes")} end

    assert {:ok, result} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.DownloadFile, %{"resource_ref" => ref}),
               options: [adapter: Jido.Chat.Discord.TestHTTP, finch_private: [discord_test_handler: adapter]]
             )

    assert result.data["result"]["content_base64"] == Base.encode64("bytes")

    assert {:error, _} =
             Jido.Chat.execute(
               c,
               request(Jido.Chat.Signal.DownloadFile, %{
                 "resource_ref" => Map.put(ref, "id", "discord://attachment/missing")
               }),
               options: [adapter: Jido.Chat.Discord.TestHTTP, finch_private: [discord_test_handler: adapter]]
             )
  end

  test "native interaction responses use private execution credentials" do
    test = self()

    c =
      client(fn _, :post, path, body ->
        send(test, {path, body})
        {:ok, ""}
      end)

    s =
      request(Jido.Chat.Discord.Signal.RespondInteraction, %{
        "room_id" => "202",
        "interaction_id" => "123",
        "response_type" => 9,
        "data" => %{"title" => "modal"}
      })

    private = interaction(c, "202", "123")
    assert {:ok, result} = Jido.Chat.execute(c, s, options: [interaction: private])
    assert result.data["result"] == %{"acknowledged" => true}
    path = "/interactions/123/#{private.token}/callback"
    assert_receive {^path, %{"type" => 9}}
    refute Jason.encode!(Jido.Signal.Codec.to_map(result)) =~ private.token
    assert {:error, _} = Jido.Chat.execute(c, s)
  end

  test "missing credentials, unsupported operations, and provider rejection stay safe" do
    c = client()
    s = request(Jido.Chat.Signal.SendMessage, %{"room_id" => "202", "text" => "hello"})
    assert {:error, {:not_attempted, :missing_token}} = Operations.invoke(:send_message, %{c | credentials: %{}}, s, [])
    assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(c, %{s | type: "unknown"}, [])
    assert {:error, {:not_attempted, :unsupported}} = Operations.invoke(:unknown, c, s, [])
    c = client(fn _, _, _, _ -> {:error, {:rejected, :forbidden}} end)
    assert {:error, error} = Jido.Chat.execute(c, s)
    refute inspect(error) =~ "test-secret"
  end

  test "thread sends keep the parent room and the delivery channel" do
    c = client(fn _, :post, "/channels/thread/messages", _ -> {:ok, message(%{"channel_id" => "thread"})} end)
    assert {:ok, result} = Jido.Chat.send_text(c, "202", "hello", thread_id: "thread")
    assert result.data["result"]["room_id"] == "202"
    assert result.data["result"]["thread_id"] == "thread"
  end

  test "unsupported formatting and archive direction fail before I/O" do
    c = client(fn _, _, _, _ -> flunk("unexpected I/O") end)
    assert {:error, _} = Jido.Chat.send_text(c, "202", "<b>hi</b>", format: :html)
    s = request(Jido.Chat.Signal.ListThreads, %{"room_id" => "202", "direction" => "forward"})
    assert {:error, _} = Jido.Chat.execute(c, s)
  end

  test "invalid attachment references and failed CDN downloads stay private" do
    for {attachments, status} <- [
          {[], 200},
          {[%{"id" => "9", "url" => "http://localhost/private"}], 200},
          {[%{"id" => "9", "url" => "https://cdn.discordapp.com/private"}], 404}
        ] do
      c = client(fn _, _, _, _ -> {:ok, %{"attachments" => attachments}} end)
      ref = %{"client_id" => c.id, "kind" => "media", "id" => "discord://attachment/202/101/9"}
      adapter = fn req -> {req, Req.Response.new(status: status, body: "private")} end

      assert {:error, error} =
               Jido.Chat.download_file(c, ref,
                 options: [adapter: Jido.Chat.Discord.TestHTTP, finch_private: [discord_test_handler: adapter]]
               )

      refute inspect(error) =~ "private"
    end

    ref = %{"client_id" => "discord-test", "kind" => "url", "id" => "https://example.com/file"}
    assert {:error, _} = Jido.Chat.download_file(client(), ref)
  end

  test "a CDN download timeout keeps the timeout code and an unknown outcome" do
    c =
      client(fn _, _, _, _ -> {:ok, %{"attachments" => [%{"id" => "9", "url" => "https://cdn.discordapp.com/f"}]}} end)

    ref = %{"client_id" => c.id, "kind" => "media", "id" => "discord://attachment/202/101/9"}
    adapter = fn req -> {req, %Req.TransportError{reason: :timeout}} end

    assert {:error, %Jido.Chat.Error{code: :timeout, signal: failed}} =
             Jido.Chat.download_file(c, ref,
               options: [adapter: Jido.Chat.Discord.TestHTTP, finch_private: [discord_test_handler: adapter]]
             )

    assert failed.data["outcome"] == "unknown"
  end

  defp observed(response) do
    test = self()

    client(fn _, method, path, body ->
      send(test, {method, path, body})
      {:ok, response}
    end)
  end

  test "post_ephemeral answers the private interaction with an ephemeral message" do
    c = observed(%{"resource" => %{"message" => message(%{"id" => "777", "content" => "only you"})}})
    control = %{interaction(c, "202", "909") | user_id: "404"}
    data = %{"room_id" => "202", "user_id" => "404", "text" => "only you"}

    assert {:ok, done} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.PostEphemeral, data), options: [interaction: control])

    assert done.data["result"]["id"] == "777"
    path = "/interactions/909/#{control.token}/callback?with_response=true"

    assert_receive {:post, ^path,
                    %{"type" => 4, "data" => %{"content" => "only you", "flags" => 64, "allowed_mentions" => _}}}

    # A control for another user, room, or an expired control is rejected before I/O.
    for bad <- [
          %{control | user_id: "other"},
          %{control | room_id: "other"},
          %{control | received_at: control.received_at - 3_000},
          :not_a_control
        ] do
      assert {:error, %Jido.Chat.Error{signal: failed}} =
               Jido.Chat.execute(c, request(Jido.Chat.Signal.PostEphemeral, data), options: [interaction: bad])

      assert failed.data["outcome"] == "not_attempted"
      refute_received {:post, _, _}
    end

    assert {:error, %Jido.Chat.Error{signal: failed}} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.PostEphemeral, data))

    assert failed.data["outcome"] == "not_attempted"
    refute_received {:post, _, _}

    respond = %{"room_id" => "202", "interaction_id" => "909", "response_type" => 4}

    assert {:error, %Jido.Chat.Error{signal: failed}} =
             Jido.Chat.execute(c, request(Jido.Chat.Discord.Signal.RespondInteraction, respond),
               options: [interaction: :not_a_control]
             )

    assert failed.data["outcome"] == "not_attempted"
    refute_received {:post, _, _}

    c = observed(%{"resource" => %{}})

    assert {:error, %Jido.Chat.Error{}} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.PostEphemeral, data), options: [interaction: control])
  end

  @doc false
  def keep_interaction(private, target) do
    send(target, {:kept, private})
    :ok
  end

  test "an interaction in a known thread answers through the fact's room" do
    test = self()
    c = observed(%{"resource" => %{"message" => message(%{"id" => "777", "channel_id" => "thread-1"})}})

    # GatewayWorker adds parent_id for a known thread before capture and normalize.
    event = %{
      "type" => 3,
      "id" => "909",
      "application_id" => "bot",
      "channel_id" => "thread-1",
      "parent_id" => "202",
      "token" => "tok",
      "member" => %{"user" => %{"id" => "404"}},
      "data" => %{"custom_id" => "x"}
    }

    assert :ok = Jido.Chat.Discord.Interaction.capture(c, event, {__MODULE__, :keep_interaction, [test]})
    assert_receive {:kept, control}
    assert {:ok, %{signals: [fact]}} = Jido.Chat.normalize(c, {"INTERACTION_CREATE", event})
    assert {fact.data["room_id"], fact.data["thread_id"], control.room_id} == {"202", "thread-1", "202"}

    ephemeral = %{"room_id" => "202", "thread_id" => "thread-1", "user_id" => "404", "text" => "hi"}

    assert {:ok, _} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.PostEphemeral, ephemeral), options: [interaction: control])

    assert_receive {:post, "/interactions/909/tok/callback?with_response=true", %{"type" => 4}}

    modal = %{"id" => "m", "title" => "T", "elements" => [%{"kind" => "text_input", "id" => "a", "label" => "A"}]}

    assert {:ok, _} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.OpenModal, %{"room_id" => "202", "modal" => modal}),
               options: [interaction: control]
             )

    assert_receive {:post, "/interactions/909/tok/callback", %{"type" => 9}}

    respond = %{"room_id" => "202", "interaction_id" => "909", "response_type" => 6}

    assert {:ok, _} =
             Jido.Chat.execute(c, request(Jido.Chat.Discord.Signal.RespondInteraction, respond),
               options: [interaction: control]
             )

    assert_receive {:post, "/interactions/909/tok/callback", %{"type" => 6}}
  end

  test "post_ephemeral does not fall back to a direct message" do
    c = observed(message())
    data = %{"room_id" => "202", "user_id" => "404", "text" => "private"}

    assert {:error, %Jido.Chat.Error{signal: failed}} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.PostEphemeral, data), options: [fallback_to_dm: true])

    assert failed.data["outcome"] == "not_attempted"
    refute_received {:post, _, _}
  end

  test "open_modal opens a Discord modal through the private interaction" do
    c = observed(nil)
    control = interaction(c, "202", "909")

    modal = %{
      "id" => "feedback",
      "title" => "Feedback",
      "elements" => [
        %{"kind" => "text_input", "id" => "answer", "label" => "Answer", "required" => true, "max_length" => 100},
        %{"kind" => "text_input", "id" => "notes", "multiline" => true, "placeholder" => "More"}
      ]
    }

    signal = request(Jido.Chat.Signal.OpenModal, %{"room_id" => "202", "modal" => modal})
    assert {:ok, done} = Jido.Chat.execute(c, signal, options: [interaction: control])
    assert done.data["result"] == %{"opened" => true, "id" => "909"}
    path = "/interactions/909/#{control.token}/callback"

    assert_receive {:post, ^path,
                    %{
                      "type" => 9,
                      "data" => %{
                        "custom_id" => "feedback",
                        "title" => "Feedback",
                        "components" => [
                          %{
                            "type" => 1,
                            "components" => [
                              %{
                                "type" => 4,
                                "custom_id" => "answer",
                                "label" => "Answer",
                                "style" => 1,
                                "required" => true,
                                "max_length" => 100
                              }
                            ]
                          },
                          %{
                            "type" => 1,
                            "components" => [
                              %{
                                "type" => 4,
                                "custom_id" => "notes",
                                "label" => "notes",
                                "style" => 2,
                                "required" => false,
                                "placeholder" => "More"
                              }
                            ]
                          }
                        ]
                      }
                    }}

    # Discord modals hold only one to five text inputs.
    for elements <- [
          [],
          [%{"kind" => "date_input", "id" => "when", "label" => "When"}],
          for(i <- 1..6, do: %{"kind" => "text_input", "id" => "f#{i}", "label" => "F"})
        ] do
      signal = request(Jido.Chat.Signal.OpenModal, %{"room_id" => "202", "modal" => %{modal | "elements" => elements}})
      assert {:error, %Jido.Chat.Error{signal: failed}} = Jido.Chat.execute(c, signal, options: [interaction: control])
      assert failed.data["outcome"] == "not_attempted"
    end

    assert {:error, %Jido.Chat.Error{}} =
             Jido.Chat.execute(c, request(Jido.Chat.Signal.OpenModal, %{"room_id" => "202", "modal" => modal}))

    refute_received {:post, _, _}
  end
end
