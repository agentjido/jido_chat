defmodule Jido.Chat.CardCoverageTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Card

  test "builders without options use their documented defaults" do
    button = Card.button("Approve", "approve")
    actions = Card.actions([button])
    assert actions.kind == :actions
    assert actions.title == nil
    assert [%{kind: :button, label: "Approve", id: "approve"}] = actions.items

    select = Card.select("pick", [Card.select_option("One", "1")])
    assert select.kind == :select
    assert select.id == "pick"
    assert select.label == nil
    assert [%{label: "One", value: "1"}] = select.options

    dynamic = Card.dynamic_select("search")
    assert dynamic.kind == :external_select
    assert dynamic.options_source == :dynamic
    assert dynamic.options == []

    image = Card.image("https://example.test/image.png")
    assert image.kind == :image
    assert image.image_url == "https://example.test/image.png"
    assert image.alt_text == nil
  end

  test "chart/2 maps a short chart type to its chart component kind" do
    for {type, kind} <- [pie: :pie_chart, bar: :bar_chart, area: :area_chart, line: :line_chart] do
      component = Card.chart(type, [{"A", 2}])
      assert component.kind == kind
    end
  end

  test "an external select keeps a static options source" do
    assert Card.external_select("source", options_source: :static).options_source == :static
  end
end
