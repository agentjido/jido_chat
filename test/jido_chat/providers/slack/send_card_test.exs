defmodule Jido.Chat.Slack.SendCardTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Card
  alias Jido.Chat.Slack.{Adapter, TestTransport}

  defp client(id \\ "slack-card", token \\ "xoxb-card") do
    Jido.Chat.Client.new!(Adapter,
      id: id,
      credentials: %{bot_token: token},
      config: [test_pid: self()],
      transport: TestTransport
    )
  end

  defp card(components \\ nil) do
    components = components || [Card.text("Ready to ship"), Card.actions([Card.button("Approve", "approve")])]
    %{title: "Deploy", components: components} |> Card.new() |> Card.to_map() |> Jason.encode!() |> Jason.decode!()
  end

  defp request(client, data) do
    Jido.Chat.Slack.Signal.SendCard.new!(
      Map.merge(%{"client_id" => client.id, "request_id" => "card-1", "room_id" => "C1"}, data)
    )
  end

  test "the card Action is the one Slack extension and its pairs are derived from it" do
    assert Jido.Chat.Slack.actions() == [Jido.Chat.Slack.SendCard]
    assert Jido.Chat.Slack.operations() == [{Jido.Chat.Slack.Signal.SendCard, Jido.Chat.Slack.SendCard}]
    assert Jido.Chat.Adapter.operations(Adapter) == Jido.Chat.Slack.operations()

    assert Enum.map(Jido.Chat.Slack.signal_definitions(), & &1.type()) == [
             "jido.chat.slack.command.send_card",
             "jido.chat.slack.command.send_card.completed",
             "jido.chat.slack.command.send_card.failed"
           ]

    assert Jido.Chat.Slack.SendCard.type() == "jido.chat.slack.command.send_card"
    assert Jido.Chat.Slack.SendCard.dataschema() == "urn:jido:chat:slack:send_card:2"
    assert %Jido.Signal.Catalog{} = Jido.Chat.Slack.catalog()
  end

  test "a card is sent as Block Kit with fallback text and an optional thread" do
    value = client()
    signal = request(value, %{"card" => card(), "thread_id" => "1700000000.000100"})

    assert {:ok, completed} = Jido.Chat.execute(value, signal)
    assert completed.type == "jido.chat.slack.command.send_card.completed"
    assert completed.data["result"]["id"] == "1700000000.000001"
    assert completed.extensions["jidocausationid"] == signal.id
    assert {:ok, _} = Jido.Signal.Catalog.validate(Jido.Chat.catalog(value), completed)

    assert_receive {:send_message, "xoxb-card", "C1", text, options}
    assert text =~ "Deploy"
    assert options[:thread_ts] == "1700000000.000100"
    assert [%{"type" => "header"} | _] = options[:blocks]
    assert Enum.any?(options[:blocks], &(&1["type"] == "actions"))
    refute Jason.encode!(Jido.Signal.Codec.to_map(completed)) =~ "xoxb-card"
  end

  test "the Action runs through Jido.Exec with the client in private context" do
    value = client()
    signal = request(value, %{"card" => card()})

    assert {:ok, result} =
             Jido.Exec.run(Jido.Chat.Slack.SendCard, signal.data, %{client: value, signal: signal, options: []},
               max_attempts: 1
             )

    assert result["result"]["room_id"] == "C1"
    assert_receive {:send_message, "xoxb-card", "C1", _, options}
    refute Keyword.has_key?(options, :thread_ts)
  end

  test "unknown fields and unrenderable cards fail before transport I/O" do
    value = client()

    assert {:error, _} =
             Jido.Chat.Slack.Signal.SendCard.new(%{
               "client_id" => value.id,
               "request_id" => "r",
               "room_id" => "C1",
               "card" => card(),
               "token" => "blocked"
             })

    too_many = card(List.duplicate(Card.divider(), 51))
    assert {:error, %Jido.Chat.Error{signal: failed}} = Jido.Chat.execute(value, request(value, %{"card" => too_many}))
    assert failed.data["outcome"] == "not_attempted"

    no_token = client("slack-card-none", nil)
    assert {:error, _} = Jido.Chat.execute(no_token, request(no_token, %{"card" => card()}))
    refute_received {:send_message, _, _, _, _}
  end
end
