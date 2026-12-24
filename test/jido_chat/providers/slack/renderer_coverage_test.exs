defmodule Jido.Chat.Slack.RendererCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.{Card, Modal}
  alias Jido.Chat.Slack.Renderer

  defp load_options(count), do: Enum.map(1..count, &%{"label" => "L#{&1}", "value" => "v#{&1}"})

  describe "options_response/1" do
    test "Slack's 100 option and option-group limit is inclusive" do
      assert Renderer.option_limit() == 100

      assert {:ok, %{"options" => options}} = Renderer.options_response(%{"options" => load_options(100)})
      assert length(options) == 100

      assert {:error, {:provider_limit, :options, 100}} =
               Renderer.options_response(%{"options" => load_options(101)})

      group = %{"label" => "Group", "options" => load_options(1)}

      assert {:error, {:provider_limit, :option_groups, 100}} =
               Renderer.options_response(%{"option_groups" => List.duplicate(group, 101)})
    end

    test "an empty result is an empty option list and a non-map result is invalid" do
      assert {:ok, %{"options" => []}} = Renderer.options_response(%{})
      assert {:error, {:provider_validation, :options}} = Renderer.options_response([])
    end

    test "option text must be a string within Slack's length limits" do
      assert {:error, {:provider_validation, :option_label}} =
               Renderer.options_response(%{"options" => [%{"label" => 1, "value" => "1"}]})

      assert {:error, {:provider_limit, :option_value, 150}} =
               Renderer.options_response(%{"options" => [%{"label" => "One", "value" => String.duplicate("v", 151)}]})

      assert {:error, {:provider_limit, :option_group_label, 75}} =
               Renderer.options_response(%{
                 "option_groups" => [%{"label" => String.duplicate("g", 76), "options" => load_options(1)}]
               })
    end
  end

  describe "card/1" do
    test "standalone select controls render as their own actions blocks" do
      option = Card.select_option("Open", "open")

      card =
        Card.new(%{
          components: [
            Card.select("state", [option]),
            Card.radio_select("radio", [option], value: "missing"),
            Card.external_select("search")
          ]
        })

      assert {:ok, %{blocks: blocks, fallback_used: false}} = Renderer.card(card)

      assert [
               %{"type" => "actions", "elements" => [select]},
               %{"type" => "actions", "elements" => [radio]},
               %{"type" => "actions", "elements" => [external]}
             ] = blocks

      assert select["type"] == "static_select"
      assert select["placeholder"]["text"] == "Select an option"
      refute Map.has_key?(select, "initial_option")
      assert radio["type"] == "radio_buttons"
      refute Map.has_key?(radio, "initial_option")

      assert external == %{
               "type" => "external_select",
               "action_id" => "search",
               "placeholder" => %{"type" => "plain_text", "text" => "Select an option", "emoji" => true}
             }
    end

    test "card markdown renders to a section and an empty summary adds no block" do
      card = Card.new(%{title: "Report", summary: "", markdown: "**Ready**"})

      assert {:ok, %{blocks: [header, %{"type" => "section", "text" => %{"type" => "mrkdwn", "text" => text}}]}} =
               Renderer.card(card)

      assert header["type"] == "header"
      assert text =~ "Ready"
    end

    test "Slack's 100 option limit applies to card selects" do
      options = Enum.map(1..101, &Card.select_option("L#{&1}", "v#{&1}"))

      assert {:error, {:provider_limit, :options, 100}} =
               Renderer.card(%{components: [Card.select("state", options)]})

      assert {:ok, _} = Renderer.card(%{components: [Card.select("state", Enum.take(options, 100))]})
    end

    test "options outside a select cannot be rendered as message blocks" do
      option = Card.select_option("Open", "open")

      assert {:error, {:unsupported_component_position, :select_option}} =
               Renderer.card(%{components: [option]})

      assert {:error, {:unsupported_component_position, :option_group}} =
               Renderer.card(%{components: [Card.select_option_group("Group", [option])]})
    end

    test "an actions block accepts only interactive elements" do
      assert {:error, {:unsupported_action_component, :text}} =
               Renderer.card(%{components: [Card.actions([Card.button("Go", "go"), Card.text("note")])]})
    end

    test "a header longer than Slack's 150 characters is rejected" do
      assert {:error, {:provider_limit, :header_text, 150}} =
               Renderer.card(%{title: String.duplicate("h", 151)})

      assert {:ok, _} = Renderer.card(%{title: String.duplicate("h", 150)})
    end
  end

  describe "modal/1" do
    test "external selects omit an initial option unless the value is a known option" do
      option = Modal.select_option("Open", "open")

      modal =
        Modal.new(%{
          title: "Search",
          elements: [
            Modal.external_select("none", "None", options: [option]),
            Modal.external_select("unknown", "Unknown", value: "closed", options: [option]),
            Modal.number_input("count", "Count")
          ]
        })

      assert {:ok, %{"blocks" => [none, unknown, count]}} = Renderer.modal(modal)
      refute Map.has_key?(none["element"], "initial_option")
      refute Map.has_key?(unknown["element"], "initial_option")
      assert count["element"]["type"] == "number_input"
      refute Map.has_key?(count["element"], "min_value")
      refute Map.has_key?(count["element"], "max_value")
      assert count["optional"] == true
    end

    test "Slack's 100 option limit applies to modal selects" do
      options = Enum.map(1..101, &Modal.select_option("L#{&1}", "v#{&1}"))

      assert {:error, {:provider_limit, :options, 100}} =
               Renderer.modal(%{title: "Pick", elements: [Modal.select("state", "State", options)]})
    end

    test "modal labels are limited to 24 characters" do
      assert {:error, {:provider_limit, :modal_submit_label, 24}} =
               Renderer.modal(%{title: "Pick", submit_label: String.duplicate("s", 25)})

      assert {:error, {:provider_limit, :modal_close_label, 24}} =
               Renderer.modal(%{title: "Pick", close_label: String.duplicate("c", 25)})

      assert {:ok, %{"submit" => %{"text" => submit}}} =
               Renderer.modal(%{title: "Pick", submit_label: String.duplicate("s", 24)})

      assert String.length(submit) == 24
    end

    test "a bare option is not a modal input" do
      assert {:error, {:unsupported_modal_element_position, :select_option}} =
               Renderer.modal(%{title: "Pick", elements: [Modal.select_option("Open", "open")]})
    end

    test "input placeholders are limited to 150 characters" do
      element = Modal.text_input("name", "Name", placeholder: String.duplicate("p", 151))

      assert {:error, {:provider_limit, :input_placeholder, 150}} =
               Renderer.modal(%{title: "Name", elements: [element]})
    end
  end
end
