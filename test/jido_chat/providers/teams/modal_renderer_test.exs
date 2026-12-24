defmodule Jido.Chat.Teams.ModalRendererTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Modal
  alias Jido.Chat.Teams.ModalRenderer

  test "renders date, number, and external-select inputs as an Adaptive Card" do
    modal =
      Modal.new(%{
        callback_id: "report:create",
        title: "Create report",
        submit_label: "Create",
        elements: [
          Modal.date_input("day", "Day",
            value: "2026-08-20",
            min_date: "2026-01-01",
            max_date: "2026-12-31",
            required: true
          ),
          Modal.number_input("count", "Count", value: 12.5, min_value: 1, max_value: 100),
          Modal.external_select("owner", "Owner", min_query_length: 2)
        ]
      })

    rendered = ModalRenderer.render(modal)

    assert rendered["type"] == "AdaptiveCard"
    assert rendered["version"] == "1.5"

    assert Enum.any?(rendered["body"], fn
             %{"type" => "Input.Date"} = input ->
               input["id"] == "day" and input["value"] == "2026-08-20" and
                 input["min"] == "2026-01-01" and input["max"] == "2026-12-31" and
                 input["isRequired"]

             _other ->
               false
           end)

    assert Enum.any?(rendered["body"], fn
             %{"type" => "Input.Number"} = input ->
               input["id"] == "count" and input["value"] == 12.5 and input["min"] == 1 and
                 input["max"] == 100

             _other ->
               false
           end)

    assert Enum.any?(rendered["body"], fn
             %{"type" => "Input.ChoiceSet", "choices.data" => data} = input ->
               input["id"] == "owner" and input["style"] == "filtered" and
                 data == %{"type" => "Data.Query", "dataset" => "owner"}

             _other ->
               false
           end)

    assert [%{"type" => "Action.Submit", "data" => data}] = rendered["actions"]
    assert data == %{"action_id" => "report:create", "callback_id" => "report:create"}
  end

  test "renders text inputs, choice sets and help text from a plain modal map" do
    options = [Modal.select_option("Low", "low"), Modal.select_option("High", "high")]

    rendered =
      ModalRenderer.render(%{
        id: "ticket",
        title: "Ticket",
        elements: [
          Modal.text_input("summary", "Summary",
            multiline: true,
            max_length: 200,
            help_text: "One line",
            required: true
          ),
          Modal.select("priority", "Priority", options, value: "low"),
          Modal.radio_select("size", "Size", options)
        ]
      })

    assert [_title, text, help, select, radio] = rendered["body"]

    assert text == %{
             "type" => "Input.Text",
             "id" => "summary",
             "label" => "Summary",
             "isRequired" => true,
             "errorMessage" => "Summary is required.",
             "isMultiline" => true,
             "maxLength" => 200
           }

    assert help == %{
             "type" => "TextBlock",
             "text" => "One line",
             "wrap" => true,
             "isSubtle" => true
           }

    assert select["style"] == "compact"
    assert select["value"] == "low"

    assert select["choices"] == [
             %{"title" => "Low", "value" => "low"},
             %{"title" => "High", "value" => "high"}
           ]

    assert radio["style"] == "expanded"

    assert [%{"data" => %{"action_id" => "ticket", "callback_id" => "ticket"}}] =
             rendered["actions"]
  end

  test "parses numeric string values as numbers" do
    values =
      for value <- ["3", "1.5"] do
        modal = Modal.new(%{title: "N", elements: [Modal.number_input("n", "N", value: value)]})
        [_title, input] = ModalRenderer.render(modal)["body"]
        input["value"]
      end

    assert values == [3, 1.5]
  end

  test "uses text when a typeahead has more choices than Teams allows" do
    options = for index <- 1..16, do: Modal.select_option("Option #{index}", "v#{index}")

    modal =
      Modal.new(%{
        title: "Big",
        elements: [Modal.external_select("big", "Big", options: options)]
      })

    assert [_title, %{"type" => "TextBlock", "text" => text}] =
             ModalRenderer.render(modal)["body"]

    assert text =~ "Teams supports at most 15 choices in a typeahead control."
  end

  test "returns deterministic text fallbacks for unsupported option groups and number steps" do
    with_group =
      Modal.external_select("owner", "Owner",
        option_groups: [
          Modal.select_option_group("Teams", [Modal.select_option("Core", "team:core")])
        ]
      )

    stepped = Modal.number_input("amount", "Amount", step: 0.5)

    rendered =
      ModalRenderer.render(Modal.new(%{title: "Fallbacks", elements: [with_group, stepped]}))

    assert Enum.any?(rendered["body"], fn
             %{"type" => "TextBlock", "text" => text} -> text =~ "Owner" and text =~ "Teams"
             _other -> false
           end)

    assert Enum.any?(rendered["body"], fn
             %{"type" => "TextBlock", "text" => text} -> text =~ "Amount" and text =~ "Step: 0.5"
             _other -> false
           end)
  end
end
