defmodule Jido.Chat.Slack.OptionsTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Slack.{Adapter, TestTransport}

  defp client(config \\ []) do
    Jido.Chat.Client.new!(Adapter,
      id: "slack-options",
      credentials: %{bot_token: "xoxb-options"},
      config: [test_pid: self()] ++ config,
      transport: TestTransport
    )
  end

  test "thread replies keep Slack send options from the client and the call" do
    value = client(icon_emoji: ":robot_face:")

    assert {:ok, completed} =
             Jido.Chat.send_text(value, "C123", "Reply",
               thread_id: "1706745600.000100",
               options: [unfurl_links: false, reply_broadcast: true, username: "Jido"]
             )

    assert completed.data["result"]["id"] == "1700000000.000001"
    assert_receive {:send_message, "xoxb-options", "C123", "Reply", opts}
    assert opts[:thread_ts] == "1706745600.000100"
    assert opts[:unfurl_links] == false
    assert opts[:reply_broadcast] == true
    assert opts[:username] == "Jido"
    assert opts[:icon_emoji] == ":robot_face:"
  end

  test "a mistyped Slack option is rejected before transport I/O" do
    for {key, bad} <- [
          unfurl_links: "false",
          mrkdwn: 1,
          username: "",
          icon_url: :url,
          blocks: %{"type" => "divider"},
          limit: 0,
          include_num_members: "yes"
        ] do
      assert {:error, %Jido.Chat.Error{signal: failed}} =
               Jido.Chat.send_text(client(), "C1", "hello", options: [{key, bad}])

      assert failed.data["outcome"] == "not_attempted"
      refute_received {:send_message, _, _, _, _}

      assert {:error, %Jido.Chat.Error{}} = Jido.Chat.send_text(client([{key, bad}]), "C1", "hello")
      refute_received {:send_message, _, _, _, _}
    end
  end

  test "valid typed options and unrelated host keys pass through" do
    options = [blocks: [%{"type" => "divider"}], mrkdwn: false, limit: 5, unfurl_media: nil, marker: {:any, "value"}]
    assert {:ok, _} = Jido.Chat.send_text(client(), "C1", "hello", options: options)
    assert_receive {:send_message, _, "C1", "hello", opts}
    assert opts[:blocks] == [%{"type" => "divider"}]
    assert opts[:marker] == {:any, "value"}
  end

  test "dynamic option loading validates options too" do
    value = %{client(mrkdwn: "no") | credentials: %{}}

    request =
      Jido.Chat.Signal.LoadOptions.new!(%{
        "client_id" => value.id,
        "request_id" => "load",
        "room_id" => "C1",
        "interaction_id" => "I1",
        "action_id" => "pick",
        "query" => ""
      })

    assert {:error, %Jido.Chat.Error{}} =
             Jido.Chat.execute(value, request, options: [options_loader: fn _ -> [{"One", "1"}] end])
  end
end
