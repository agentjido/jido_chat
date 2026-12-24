defmodule Jido.Chat.Slack.AdapterContractTest do
  use Covenant.Case, component: "jido_chat_slack.adapter", async: true
  @moduletag capture_log: true

  import Jido.Chat.Slack.ContractFixtures
  alias Jido.Chat
  alias Jido.Chat.Slack

  @facts ~w(
    jido.chat.message.received jido.chat.message.updated jido.chat.message.deleted
    jido.chat.reaction.added jido.chat.reaction.removed jido.chat.action.received
    jido.chat.modal.submitted jido.chat.modal.closed jido.chat.options.requested
    jido.chat.slash_command.received jido.chat.assistant.thread_started
    jido.chat.assistant.context_changed jido.chat.membership.changed jido.chat.normalization.failed
  )

  defp drain(acc \\ []) do
    receive do
      message -> drain([message | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp slack_processes do
    Enum.filter(Process.list(), fn pid ->
      case Process.info(pid, :dictionary) do
        {:dictionary, dictionary} ->
          inspect(dictionary[:"$initial_call"]) =~ "Jido.Chat.Slack"

        nil ->
          false
      end
    end)
  end

  @tag obligation: "jido_chat_slack.adapter.I1"
  test "discovery declares 21 native and 2 unsupported operations, one card Action and 14 facts" do
    before = slack_processes()
    c = client()
    capabilities = Slack.Adapter.capabilities()

    assert map_size(capabilities) == 24

    assert capabilities |> Enum.filter(fn {_, v} -> v == :native end) |> Enum.map(&elem(&1, 0)) |> Enum.sort() ==
             Enum.sort(native())

    assert capabilities |> Enum.filter(fn {_, v} -> v == :unsupported end) |> Enum.map(&elem(&1, 0)) |> Enum.sort() ==
             [:create_thread, :edit_attachments, :start_typing]

    assert :ok = Chat.AdapterTestKit.Assertions.assert_capability_coherence(Slack.Adapter)
    assert Chat.capabilities(c) == capabilities

    assert Slack.actions() == Enum.map(Slack.Adapter.operation_definitions(), & &1.action)
    assert Slack.actions() == [Slack.SendCard]
    assert Slack.operations() == [{Slack.Signal.SendCard, Slack.SendCard}]
    assert Chat.Adapter.operations(Slack.Adapter) == Slack.operations()
    assert length(Chat.actions(c)) == length(Chat.actions()) + 1
    assert Chat.signal_definitions(c) == Chat.signal_definitions() ++ Slack.signal_definitions()
    assert Enum.map(Chat.event_definitions(c), & &1.type()) == @facts
    assert %Jido.Signal.Catalog{} = Slack.catalog()

    for {name, arity} <- [
          adapter: 0,
          source: 0,
          webhook: 0,
          actions: 0,
          operations: 0,
          signal_definitions: 0,
          event_definitions: 0,
          catalog: 0
        ] do
      assert function_exported?(Slack, name, arity)
    end

    assert slack_processes() == before
    assert drain() == []
  end

  @tag obligation: "jido_chat_slack.adapter.I2"
  test "every native operation calls its Slack method with the requesting Client's credentials" do
    for {id, token} <- [{"slack-a", "xoxb-a"}, {"slack-b", "xoxb-b"}] do
      c = client(id, token)

      for operation <- native() do
        {request, options, tag} = native_case(c, operation)
        assert {:ok, completed} = Chat.execute(c, request, options: options)
        assert completed.data["client_id"] == id
        assert completed.data["request_id"] == request.data["request_id"]
        assert completed.extensions["jidocausationid"] == request.id
        assert {:ok, _} = Jido.Signal.Catalog.validate(Chat.catalog(c), completed)
        refute Jason.encode!(Jido.Signal.Codec.to_map(completed)) =~ token

        calls = drain()
        assert Enum.all?(calls, &(elem(&1, 1) == token)), "#{operation} used another credential"
        if tag, do: assert(Enum.any?(calls, &(elem(&1, 0) == tag)), "#{operation} did not call #{tag}")
        if is_nil(tag), do: assert(calls == [])
      end
    end
  end

  @tag obligation: "jido_chat_slack.adapter.I3"
  test "facade helpers run their shared Actions and unsupported helpers make no request" do
    c = client()

    for {function, args, tag} <- [
          {:send_text, ["C1", "hello"], :send_message},
          {:stream_text, ["C1", Stream.map(["he", "llo"], & &1)], :send_message},
          {:send_file, ["C1", %{"content_base64" => Base.encode64(<<0, 255, 1>>), "filename" => "a.bin"}], :send_file},
          {:edit_message, ["C1", "1700000000.000001", "new"], :edit_message},
          {:delete_message, ["C1", "1700000000.000001"], :delete_message},
          {:add_reaction, ["C1", "1700000000.000001", "thumbsup"], :add_reaction},
          {:remove_reaction, ["C1", "1700000000.000001", "thumbsup"], :remove_reaction},
          {:fetch_metadata, ["C1"], :fetch_metadata}
        ] do
      request_id = "facade:#{function}"
      assert {:ok, signal} = apply(Chat, function, [c | args] ++ [[request_id: request_id]])
      assert signal.data["request_id"] == request_id
      assert {:ok, _} = Jido.Signal.Catalog.validate(Chat.catalog(c), signal)
      assert [call] = drain()
      assert elem(call, 0) == tag
      assert elem(call, 2) == "C1"

      case function do
        :stream_text -> assert elem(call, 3) == "hello"
        :send_file -> assert %{body: <<0, 255, 1>>, filename: "a.bin"} = elem(call, 3)
        :edit_message -> assert elem(call, 3) == "1700000000.000001"
        _ -> :ok
      end
    end

    for {function, args} <- [{:start_typing, ["C1"]}, {:create_thread, ["C1", "thread"]}] do
      assert {:error, %Chat.Error{code: :unsupported, signal: failed}} = apply(Chat, function, [c | args])
      assert failed.data["outcome"] == "not_attempted"
    end

    assert :ok = Chat.AdapterTestKit.Assertions.assert_unsupported_operations(c)
    assert drain() == []
  end

  @tag obligation: "jido_chat_slack.adapter.I4"
  test "mistyped options, foreign or untrusted resources and URL files make no request" do
    c = client()
    other = client("slack-other")

    rejected = [
      {Chat.send_text(c, "C1", "hello", options: [unfurl_links: "no"]), :invalid_option},
      {Chat.send_text(client("slack-cfg", "xoxb-contract", mrkdwn: 1), "C1", "hello"), :invalid_option},
      {Chat.download_file(c, %{"client_id" => other.id, "kind" => "media", "id" => "https://files.slack.com/F1"}),
       :foreign},
      {Chat.download_file(c, %{"client_id" => c.id, "kind" => "media", "id" => "https://evil.example/F1"}), :untrusted},
      {Chat.download_file(c, %{"client_id" => c.id, "kind" => "media", "id" => "https://files.slack-edge.com/F1"}),
       :untrusted},
      {Chat.send_file(c, "C1", %{"client_id" => c.id, "kind" => "url", "id" => "https://example.com/a.txt"}),
       :url_file},
      {Chat.send_file(c, "C1", %{"client_id" => other.id, "kind" => "file", "id" => "F1"}), :foreign}
    ]

    for {result, reason} <- rejected do
      case result do
        # Core rejects a foreign reference before the adapter runs.
        {:error, %Jido.Chat.Errors.Contract{code: :context_mismatch}} -> assert reason == :foreign
        {:error, %Chat.Error{signal: failed}} -> assert failed.data["outcome"] == "not_attempted"
        other -> flunk("#{reason} returned #{inspect(other)}")
      end
    end

    assert drain() == []
  end
end
