defmodule Jido.Chat.GitHub.AdapterTest do
  use Jido.Chat.AdapterTestKit, adapter: Jido.Chat.GitHub.Adapter

  alias Jido.Chat.Client
  alias Jido.Chat.GitHub
  alias Jido.Chat.GitHub.{Adapter, FakeTransport}
  alias Jido.Chat.Signal.{MessageReceived, MessageUpdated, NormalizationFailed}

  setup do
    %{client: Client.new!(Adapter, id: "github-test", credentials: %{token: "test-secret"}, transport: FakeTransport)}
  end

  test "exposes the adapter, events, and unsupported boundary", %{client: client} do
    assert GitHub.adapter() == Adapter
    assert GitHub.operations() == [{GitHub.Signal.OpenIssue, GitHub.OpenIssue}]
    assert GitHub.actions() == [GitHub.OpenIssue]
    assert GitHub.OpenIssue.Completed in GitHub.signal_definitions()
    assert %Jido.Signal.Catalog{} = GitHub.catalog()
    assert Adapter.channel_type() == :github
    assert Adapter.default_transport() == GitHub.Transport.ReqClient
    assert Adapter.event_definitions() == GitHub.event_definitions()
    assert MessageReceived in GitHub.event_definitions()
    assert MessageUpdated in GitHub.event_definitions()
    assert NormalizationFailed in GitHub.event_definitions()

    assert {:error, {:not_attempted, :unsupported}} = Adapter.invoke(client, %{type: "unknown"}, [])
  end

  # Issue #30: capabilities and dispatch come from the public Jido.Chat.Adapter
  # helpers, so every core operation is listed and the native ones dispatch.
  test "declares a status for every core operation through the Adapter helpers" do
    capabilities = Adapter.capabilities()
    core = Jido.Chat.Operations.Definitions.definitions() |> Enum.map(& &1.capability) |> Enum.sort()

    assert capabilities |> Map.keys() |> Enum.sort() == Enum.sort([:edit_attachments | core])

    for operation <-
          ~w(send_message edit_message delete_message fetch_message fetch_messages get_user send_file add_reaction remove_reaction fetch_thread list_threads create_thread fetch_subject get_thread_participants)a do
      assert capabilities[operation] == :native
    end

    assert capabilities[:start_typing] == :unsupported
    assert capabilities[:edit_attachments] == :unsupported
    assert Jido.Chat.Adapter.capabilities(Adapter) == capabilities
  end

  test "dispatches a core request Signal to its operation", %{client: client} do
    client = %{client | config: [observer: self()]}

    assert {:ok, _} = Jido.Chat.send_text(client, "agentjido/chat#1", "hello")

    assert_receive {:github_request, "test-secret", :post, ["repos", "agentjido", "chat", "issues", 1, "comments"], _,
                    _}
  end

  test "opens an issue with a body through the native OpenIssue Action", %{client: client} do
    client = %{client | config: [observer: self()]}

    request =
      Jido.Chat.Signal.Policy.new!(GitHub.Signal.OpenIssue, %{
        "client_id" => client.id,
        "request_id" => "github:open",
        "room_id" => "agentjido/chat",
        "title" => "Bug",
        "text" => "Steps"
      })

    assert {:ok, completed} = Jido.Chat.execute(client, request)
    assert completed.type == GitHub.OpenIssue.Completed.type()

    assert completed.data["result"] == %{
             "id" => "agentjido/chat#3",
             "room_id" => "agentjido/chat",
             "name" => "Bug",
             "delivery_room_ref" => "agentjido/chat#3"
           }

    assert_receive {:github_request, _, :post, ["repos", "agentjido", "chat", "issues"],
                    [json: %{title: "Bug", body: "Steps"}], _}

    assert %{"input_schema" => _, "output_schema" => _} = GitHub.OpenIssue.authoring_contract()
  end
end
