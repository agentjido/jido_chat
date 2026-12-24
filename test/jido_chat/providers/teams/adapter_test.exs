defmodule Jido.Chat.Teams.AdapterTest do
  use Jido.Chat.AdapterTestKit, adapter: Jido.Chat.Teams.Adapter

  alias Jido.Chat.Client
  alias Jido.Chat.Signal.{MessageReceived, MessageUpdated, NormalizationFailed}
  alias Jido.Chat.Teams
  alias Jido.Chat.Teams.{Adapter, ConversationRef}

  defmodule FakeTransport do
    @behaviour Jido.Chat.Teams.Transport

    def send_activity(_, activity, opts) do
      if pid = opts[:test_pid], do: send(pid, {:transport_opts, opts})
      if pid = opts[:test_pid], do: send(pid, {:sent, activity})
      opts[:send_result] || {:ok, %{"id" => "a1"}}
    end

    def reply_to_activity(_, id, _, opts) do
      if pid = opts[:test_pid], do: send(pid, {:reply_to, id})
      opts[:reply_result] || {:ok, %{"id" => "reply-1"}}
    end

    def update_activity(reference, id, activity, opts) do
      if pid = opts[:test_pid], do: send(pid, {:updated, reference.conversation_id, id, activity})
      {:ok, %{"id" => id}}
    end

    def delete_activity(reference, id, opts) do
      if pid = opts[:test_pid], do: send(pid, {:deleted, reference.conversation_id, id})
      opts[:delete_result] || {:ok, %{"acknowledged" => true}}
    end

    def download_media(url, opts) do
      if pid = opts[:test_pid], do: send(pid, {:download, url, opts[:max_media_bytes]})
      opts[:download_result] || {:ok, "bytes"}
    end
  end

  setup do
    reference =
      ConversationRef.encode(%{
        conversation_id: "conversation-1",
        service_url: "https://smba.trafficmanager.net/amer",
        scope: :personal,
        user_id: "u1",
        bot_id: "b1"
      })

    %{
      client: Client.new!(Adapter, id: "teams-test", transport: FakeTransport),
      room: reference
    }
  end

  test "runs activity operations through public Chat Actions", %{room: room} do
    client =
      Client.new!(Adapter, id: "teams-ops", transport: FakeTransport, config: [test_pid: self()])

    assert {:ok, sent} = Jido.Chat.send_text(client, room, "hello")
    assert sent.data["result"]["id"] == "a1"
    assert_received {:sent, %{"type" => "message", "text" => "hello", "textFormat" => "plain"}}

    assert {:ok, edited} = Jido.Chat.edit_message(client, room, "a1", "edited")
    assert edited.data["result"]["id"] == "a1"

    assert_received {:updated, "conversation-1", "a1",
                     %{"type" => "message", "text" => "edited", "textFormat" => "plain"}}

    assert {:ok, deleted} = Jido.Chat.delete_message(client, room, "a1")
    assert deleted.data["result"] == %{"acknowledged" => true}
    assert_received {:deleted, "conversation-1", "a1"}
  end

  test "keeps credentials private and gives request options priority", %{room: room} do
    client =
      Client.new!(Adapter,
        id: "teams-options",
        transport: FakeTransport,
        config: [test_pid: self(), app_id: "default", scope: "default"],
        credentials: %{
          "ignored" => "unused",
          app_id: "fixture-app",
          app_password: "fixture-password"
        }
      )

    assert {:ok, sent} = Jido.Chat.send_text(client, room, "hello", options: [scope: "request"])
    assert_received {:transport_opts, opts}
    assert Keyword.keyword?(opts)
    assert opts[:app_id] == "fixture-app"
    assert opts[:app_password] == "fixture-password"
    assert opts[:scope] == "request"
    assert opts[:transport] == FakeTransport
    refute inspect(sent.data) =~ "fixture-password"
  end

  test "keeps client credentials from being replaced by per-call options or aliases", %{room: room} do
    client =
      Client.new!(Adapter,
        id: "teams-credentials",
        transport: FakeTransport,
        config: [test_pid: self(), microsoft_app_id: "config-app"],
        credentials: %{microsoft_app_password: "fixture-password", app_id: "fixture-app"}
      )

    overrides = [
      app_id: "call-app",
      client_id: "call-app",
      app_password: "call-password",
      scope: "request",
      token_url: "https://attacker.example/token",
      allowed_service_hosts: ["attacker.example"],
      allowed_file_hosts: ["attacker.example"]
    ]

    assert {:ok, _} = Jido.Chat.send_text(client, room, "hello", options: overrides)
    assert_received {:transport_opts, opts}
    assert Teams.Auth.credential(opts, :app_id) == {:ok, "fixture-app"}
    assert Teams.Auth.credential(opts, :app_password) == {:ok, "fixture-password"}

    # Where credentials go is Client config only.
    for key <- [:token_url, :allowed_service_hosts, :allowed_file_hosts],
        do: refute(Keyword.has_key?(opts, key))

    # Without a client credential, per-call options still supply it.
    client = Client.new!(Adapter, id: "teams-call-credentials", transport: FakeTransport, config: [test_pid: self()])
    assert {:ok, _} = Jido.Chat.send_text(client, room, "hello", options: [app_id: "call-app"])
    assert_received {:transport_opts, opts}
    assert Teams.Auth.credential(opts, :app_id) == {:ok, "call-app"}
  end

  test "exposes the adapter and the Teams operation support" do
    assert Teams.adapter() == Adapter
    assert Teams.operations() == []
    assert Adapter.event_definitions() == Teams.event_definitions()

    native =
      Adapter.capabilities() |> Enum.filter(&(elem(&1, 1) == :native)) |> Keyword.keys()

    assert Enum.sort(native) ==
             [:delete_message, :download_file, :edit_message, :fetch_metadata, :send_message, :start_typing]
  end

  test "sends typing and replies to a parent activity", %{room: room} do
    client =
      Client.new!(Adapter,
        id: "teams-reply",
        transport: FakeTransport,
        config: [test_pid: self()]
      )

    assert {:ok, typing} = Jido.Chat.start_typing(client, room)
    assert typing.data["result"] == %{"acknowledged" => true}
    assert_received {:sent, %{"type" => "typing"}}

    assert {:ok, reply} = Jido.Chat.send_text(client, room, "hi", reply_to_id: "parent-1")
    assert_received {:reply_to, "parent-1"}
    assert reply.data["result"]["id"] == "reply-1"
    assert reply.data["result"]["status"] == "sent"
  end

  test "does not report the parent ID when a reply response has no ID", %{room: room} do
    client =
      Client.new!(Adapter,
        id: "teams-reply-no-id",
        transport: FakeTransport,
        config: [reply_result: {:ok, %{}}]
      )

    assert {:error, %{code: :invalid_provider_result}} =
             Jido.Chat.send_text(client, room, "hi", reply_to_id: "parent-1")
  end

  test "fetches conversation metadata that matches the conversation result schema" do
    client = Client.new!(Adapter, id: "teams-meta", transport: FakeTransport)

    for {scope, kind} <- [
          personal: "direct",
          group_chat: "group",
          channel: "channel",
          nil: "unknown"
        ] do
      room =
        ConversationRef.encode(%{
          conversation_id: "conversation-#{kind}",
          service_url: "https://smba.trafficmanager.net/amer",
          scope: scope,
          team_id: "team-1",
          channel_id: "channel-1"
        })

      assert {:ok, signal} = Jido.Chat.fetch_metadata(client, room)
      assert signal.type == "jido.chat.query.fetch_metadata.completed"
      assert signal.data["result"] == %{"id" => "conversation-#{kind}", "kind" => kind}
    end
  end

  test "reports unsupported operations, bad rooms and invalid provider results", %{room: room} do
    client =
      Client.new!(Adapter,
        id: "teams-errors",
        transport: FakeTransport,
        config: [send_result: {:ok, %{}}]
      )

    assert {:error, %{code: :unsupported}} = Jido.Chat.add_reaction(client, room, "a1", "👍")
    assert {:error, %{code: :invalid_provider_result}} = Jido.Chat.send_text(client, room, "x")

    client = Client.new!(Adapter, id: "teams-bad-room", transport: FakeTransport)

    assert {:error, %{code: :provider_failure}} =
             Jido.Chat.send_text(client, "conversation-1", "x")
  end

  test "downloads an inbound attachment through its media reference" do
    client =
      Client.new!(Adapter,
        id: "teams-media",
        transport: FakeTransport,
        config: [test_pid: self(), max_media_bytes: 10]
      )

    url = "https://contoso.sharepoint.com/download/report"
    ref = %{"client_id" => client.id, "kind" => "media", "id" => url}

    assert {:ok, signal} = Jido.Chat.download_file(client, ref)
    assert signal.data["result"] == %{"content_base64" => Base.encode64("bytes")}
    assert_received {:download, ^url, 10}

    assert {:error, %{code: :provider_failure} = error} =
             Jido.Chat.download_file(client, %{ref | "kind" => "url"})

    assert error.signal.data["outcome"] == "not_attempted"
    refute_received {:download, _, _}

    for {result, outcome} <- [
          {{:error, :media_too_large}, "rejected"},
          {{:error, :untrusted_media_url}, "not_attempted"},
          {{:ok, :not_bytes}, "unknown"}
        ] do
      client = %{client | config: [download_result: result]}
      assert {:error, error} = Jido.Chat.download_file(client, ref)
      assert error.signal.data["outcome"] == outcome
    end
  end

  test "reports outbound reactions as unsupported because the Bot Connector has none", %{room: room} do
    client = Client.new!(Adapter, id: "teams-reactions", transport: FakeTransport)

    assert {:error, %{code: :unsupported}} = Jido.Chat.add_reaction(client, room, "a1", "like")
    assert {:error, %{code: :unsupported}} = Jido.Chat.remove_reaction(client, room, "a1", "like")
  end

  test "classifies Bot Connector failures by outcome", %{room: room} do
    cases = [
      {{:error, {:http_error, 401, "denied"}}, :unauthorized, "rejected"},
      {{:error, {:http_error, 403, %{}}}, :forbidden, "rejected"},
      {{:error, {:http_error, 404, %{}}}, :not_found, "rejected"},
      {{:error, {:http_error, 400, %{}}}, :provider_failure, "rejected"},
      {{:error, {:http_error, 429}}, :rate_limited, "rejected"},
      {{:error, {:rate_limited, 2_000}}, :rate_limited, "rejected"},
      {{:error, {:http_error, 503}}, :provider_failure, "unknown"},
      {{:error, %Req.TransportError{reason: :timeout}}, :timeout, "unknown"},
      {{:error, :timeout}, :timeout, "unknown"},
      {{:error, :econnrefused}, :provider_failure, "unknown"},
      {{:error, %Req.TransportError{reason: :econnrefused}}, :provider_failure, "not_attempted"},
      {{:error, %Req.TransportError{reason: :nxdomain}}, :provider_failure, "not_attempted"},
      {{:error, :untrusted_service_url}, :provider_failure, "not_attempted"},
      {{:error, {:not_attempted, {:missing_credential, :app_id}}}, :provider_failure, "not_attempted"}
    ]

    for {result, code, outcome} <- cases do
      client =
        Client.new!(Adapter, id: "teams-failures", transport: FakeTransport, config: [send_result: result])

      assert {:error, error} = Jido.Chat.send_text(client, room, "x")
      assert {error.code, error.signal.data["outcome"]} == {code, outcome}, inspect(result)
    end

    client =
      Client.new!(Adapter,
        id: "teams-rate",
        transport: FakeTransport,
        config: [delete_result: {:error, {:rate_limited, 2_000}}]
      )

    assert {:error, error} = Jido.Chat.delete_message(client, room, "a1")
    assert error.code == :rate_limited
    assert error.signal.data["retry_after_ms"] == 2_000
  end

  test "rejects requests for another adapter or an unknown operation", %{client: client} do
    request = %{type: "jido.chat.command.send_message", data: %{}}

    assert {:error, {:not_attempted, :unsupported}} =
             Adapter.invoke(%{client | adapter: Jido.Chat.Adapter}, request, [])

    assert {:error, {:not_attempted, :unsupported}} =
             Adapter.invoke(client, %{request | type: "jido.chat.command.unknown"}, [])
  end

  test "normalizes edits, group and channel messages with optional fields", %{client: client} do
    base = %{
      "id" => 7,
      "serviceUrl" => "https://smba.trafficmanager.net/amer",
      "from" => %{"id" => "29:u1", "aadObjectId" => "aad-1"},
      "recipient" => %{"id" => "b1"}
    }

    edit =
      Map.merge(base, %{
        "type" => "messageUpdate",
        "conversation" => %{"id" => "c1", "conversationType" => "groupChat"},
        "replyToId" => 3,
        "localTimestamp" => "2026-12-24T10:00:00Z"
      })

    channel = %{
      type: "message",
      id: "m2",
      serviceUrl: "https://smba.trafficmanager.net/amer",
      from: %{id: "u2", name: "Ada"},
      conversation: %{"id" => "c2", "conversationType" => "channel"},
      channelData: %{"team" => %{"id" => "t1"}, "channel" => %{"id" => "ch1"}},
      replyToId: "parent-1",
      text: "hello"
    }

    assert {:ok, delivery} = Jido.Chat.normalize(client, [edit, channel])
    assert [updated, received] = delivery.signals

    assert updated.type == MessageUpdated.type()
    assert updated.data["message_id"] == "7"
    assert updated.data["sender"] == %{"id" => "aad-1"}
    refute Map.has_key?(updated.data, "reply_to_id")
    assert updated.data["timestamp"] == "2026-12-24T10:00:00Z"
    assert updated.data["text"] == ""
    refute Map.has_key?(updated.data, "conversation_kind")

    assert received.data["conversation_kind"] == "channel"
    assert received.data["reply_to_id"] == "parent-1"
    assert received.data["sender"] == %{"id" => "u2", "display_name" => "Ada"}

    assert {:ok, %ConversationRef{team_id: "t1", channel_id: "ch1", scope: :channel}} =
             ConversationRef.decode(received.data["room_id"])
  end

  test "records item failures without dropping the rest of the delivery", %{client: client} do
    no_sender = %{
      "type" => "message",
      "id" => "a1",
      "serviceUrl" => "https://smba.trafficmanager.net/amer",
      "conversation" => %{"id" => "c1"}
    }

    assert {:ok, delivery} =
             Jido.Chat.normalize(client, [%{"type" => "installationUpdate"}, no_sender, "x"])

    assert Enum.map(delivery.signals, &{&1.data["item_index"], &1.data["code"]}) ==
             [{0, "unsupported_item"}, {1, "invalid_item"}, {2, "invalid_item"}]

    assert Enum.all?(delivery.signals, &(&1.type == NormalizationFailed.type()))
  end

  test "rejects input that is not an activity", %{client: client} do
    assert {:error, _} = Jido.Chat.normalize(client, "not an activity")
  end

  test "keeps valid activities when another activity in the delivery cannot be read",
       %{client: client} do
    valid = %{
      "type" => "message",
      "id" => "a2",
      "serviceUrl" => "https://smba.trafficmanager.net/amer",
      "conversation" => %{"id" => "c1"},
      "from" => %{"id" => "u1"}
    }

    malformed = %{
      "type" => "message",
      "id" => "a1",
      "serviceUrl" => "https://smba.trafficmanager.net/amer",
      "conversation" => %{"id" => "c1"},
      "from" => %{"id" => "u1"},
      "channelData" => %{"tenant" => "not-a-map"}
    }

    numeric_text = Map.merge(valid, %{"id" => "a3", "text" => 42})

    assert {:ok, delivery} = Jido.Chat.normalize(client, [malformed, valid, numeric_text])

    assert Enum.map(delivery.signals, &{&1.type, &1.data["item_index"], &1.data["code"]}) == [
             {NormalizationFailed.type(), 0, "invalid_item"},
             {MessageReceived.type(), nil, nil},
             {NormalizationFailed.type(), 2, "invalid_item"}
           ]
  end

  test "marks an activity with a non-text conversation ID as an invalid item", %{client: client} do
    activity = %{
      "type" => "message",
      "id" => "a1",
      "serviceUrl" => "https://smba.trafficmanager.net/amer",
      "conversation" => %{"id" => %{"nested" => true}},
      "from" => %{"id" => "u1"}
    }

    assert {:ok, %{signals: [failed]}} = Jido.Chat.normalize(client, activity)
    assert failed.data["code"] == "invalid_item"
  end

  test "normalizes Bot Connector activities into routable messages", %{client: client} do
    activity = %{
      "type" => "message",
      "id" => "a1",
      "serviceUrl" => "https://smba.trafficmanager.net/amer",
      "conversation" => %{"id" => "conversation-1", "conversationType" => "personal"},
      "from" => %{"id" => "u1", "name" => "User"},
      "recipient" => %{"id" => "b1"},
      "text" => "hello"
    }

    assert {:ok, first} = Jido.Chat.normalize(client, activity)
    assert {:ok, second} = Jido.Chat.normalize(client, activity)
    assert first.id == second.id

    assert Enum.map(first.signals, &{&1.type, &1.data}) ==
             Enum.map(second.signals, &{&1.type, &1.data})

    assert [signal] = first.signals
    assert signal.data["message_id"] == "a1"
    assert signal.data["conversation_kind"] == "direct"

    assert {:ok, %ConversationRef{conversation_id: "conversation-1"}} =
             ConversationRef.decode(signal.data["room_id"])
  end
end
