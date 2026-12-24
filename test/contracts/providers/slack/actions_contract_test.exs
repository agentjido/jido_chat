defmodule Jido.Chat.Slack.ActionsContractTest do
  use Covenant.Case, component: "jido_chat_slack.actions", async: true
  @moduletag capture_log: true

  import Jido.Chat.Slack.ContractFixtures
  alias Jido.Chat

  defmodule MixedFlow do
    use Jido.Flow, name: "slack_contract_flow"

    flow do
      step("core", action: Jido.Chat.SendMessage, params: input(:core))
      step("card", action: Jido.Chat.Slack.SendCard, params: input(:card), needs: ["core"])
      output(%{core: result("core"), card: result("card")})
    end
  end

  @tag obligation: "jido_chat_slack.actions.I1"
  test "all twenty-one native core Actions accept serialized requests through Jido.Exec" do
    c = client()
    catalog = Chat.catalog(c)
    assert length(native()) == 21

    for operation <- native() do
      {request, options, tag} = native_case(c, operation)
      assert {:ok, encoded} = Jido.Signal.Codec.serialize(request)
      assert {:ok, decoded} = Jido.Signal.Catalog.decode(catalog, encoded)
      action = Enum.find(Chat.actions(c), &(&1.type() == decoded.type))
      assert action, "no Action for #{operation}"

      assert {:ok, completed} = exec(action, decoded, c, options)
      assert completed.type == decoded.type <> ".completed"
      assert completed.data["client_id"] == c.id
      assert completed.data["request_id"] == "fixture:#{operation}"
      assert completed.extensions["jidocausationid"] == decoded.id
      assert is_map(completed.data["result"])
      assert {:ok, _} = Jido.Signal.Catalog.validate(catalog, completed)
      assert {:ok, wire} = Jido.Signal.Codec.serialize(completed)
      assert {:ok, ^completed} = Jido.Signal.Catalog.decode(catalog, wire)
      if tag, do: assert_received(call when elem(call, 0) == tag and elem(call, 1) == "xoxb-contract")
    end
  end

  @tag obligation: "jido_chat_slack.actions.I2"
  test "SendCard is one native Action with Block Kit content and per-client authorization" do
    assert Jido.Chat.Slack.actions() == [Jido.Chat.Slack.SendCard]
    assert Jido.Chat.Slack.operations() == [{Jido.Chat.Slack.Signal.SendCard, Jido.Chat.Slack.SendCard}]

    for {id, token} <- [{"slack-card-a", "xoxb-a"}, {"slack-card-b", "xoxb-b"}] do
      c = client(id, token)
      request = card_request(c, %{"thread_id" => "1700000000.000100"})

      assert {:ok, via_chat} = Chat.execute(c, request)
      assert_receive {:send_message, ^token, "C1", text, opts}
      assert text =~ "Deploy"
      assert opts[:thread_ts] == "1700000000.000100"
      assert [%{"type" => "header"} | _] = opts[:blocks]

      assert {:ok, via_exec} = exec(Jido.Chat.Slack.SendCard, request, c)
      assert_receive {:send_message, ^token, "C1", ^text, _}
      assert via_exec.data == via_chat.data
      assert via_chat.type == "jido.chat.slack.command.send_card.completed"
      assert via_chat.data["client_id"] == id
      assert via_chat.data["result"]["room_id"] == "C1"
      assert via_chat.extensions["jidocausationid"] == request.id
      refute Jason.encode!(Jido.Signal.Codec.to_map(via_chat)) =~ token
    end
  end

  @tag obligation: "jido_chat_slack.actions.I3"
  test "foreign, malformed, rejected and network failures are safe and typed" do
    c = client()
    secret = "xoxb-contract"

    foreign = card_request(client("slack-other"))
    assert {:error, _} = Chat.execute(c, foreign)

    malformed = %{card_request(c) | data: Map.put(card_request(c).data, "token", "blocked")}
    assert {:error, _} = Chat.execute(c, malformed)
    assert {:error, _} = exec(Jido.Chat.Slack.SendCard, malformed, c)
    refute_received {:send_message, _, _, _, _}

    for {reply, code, outcome} <- [
          {{:error, {:slack_api_error, "channel_not_found", %{"token" => secret}}}, :not_found, "rejected"},
          {{:error, {:slack_api_error, "invalid_blocks", %{}}}, :provider_failure, "rejected"},
          {{:error, Req.TransportError.exception(reason: :timeout)}, :timeout, "unknown"}
        ] do
      scripted = scripted_client(%{send_message: reply})

      request = card_request(scripted)
      assert {:error, %Chat.Error{code: ^code, signal: failed} = error} = Chat.execute(scripted, request)
      assert failed.data["outcome"] == outcome
      assert failed.extensions["jidocausationid"] == request.id
      refute inspect(error) =~ secret
      refute Jason.encode!(Jido.Signal.Codec.to_map(failed)) =~ "channel_not_found"
    end
  end

  @tag obligation: "jido_chat_slack.actions.I4"
  test "a Flow runs the core message and the Slack card in order and stops after a failed dependency" do
    c = client()

    core =
      Chat.Signal.SendMessage.new!(%{
        "client_id" => c.id,
        "request_id" => "flow-core",
        "room_id" => "C1",
        "text" => "first"
      })

    card = card_request(c, %{"request_id" => "flow-card"})

    assert {:ok, result} =
             Jido.Exec.run(MixedFlow, %{core: core.data, card: card.data}, %{client: c, options: []}, max_attempts: 1)

    assert_receive {:send_message, _, "C1", "first", _}
    assert_receive {:send_message, _, "C1", card_text, _}
    assert card_text =~ "Deploy"
    assert {:ok, first} = Chat.SendMessage.reply(core, result.core, source: c.source)
    assert {:ok, second} = Jido.Chat.Slack.SendCard.reply(card, result.card, source: c.source)
    assert first.extensions["jidocausationid"] == core.id
    assert second.extensions["jidocausationid"] == card.id

    failing = scripted_client(%{send_message: {:error, {:slack_api_error, "not_in_channel", %{}}}}, c.id)

    assert {:error, _} =
             Jido.Exec.run(MixedFlow, %{core: core.data, card: card.data}, %{client: failing, options: []},
               max_attempts: 1
             )

    assert_receive {:send_message, _}
    refute_receive {:send_message, _}, 50
  end
end
