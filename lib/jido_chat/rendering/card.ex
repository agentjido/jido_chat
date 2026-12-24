defmodule Jido.Chat.Card do
  @moduledoc """
  Canonical cross-platform card model with fallback rendering helpers.
  """

  alias Jido.Chat.Card.Component
  alias Jido.Chat.Markdown
  alias Jido.Chat.Wire

  @fields %{
    id: Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.optional(),
    title: Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.optional(),
    summary: Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.optional(),
    markdown: Jido.Joi.struct(Markdown) |> Jido.Joi.nullable() |> Jido.Joi.optional(),
    components: Jido.Joi.list(Jido.Joi.struct(Component)) |> Jido.Joi.default([]),
    metadata: Jido.Joi.map() |> Jido.Joi.default(%{})
  }

  @schema Jido.Joi.struct(__MODULE__, @fields, coerce: true)
          |> Jido.Joi.refine({Jido.Chat.Wire, :portable, []})

  @type t :: unquote(Jido.Joi.type_spec(@schema))
  @type component :: Component.t()

  @enforce_keys Jido.Joi.enforce_keys(@schema)
  defstruct Jido.Joi.struct_fields(@schema)

  @doc "Returns the schema for cards."
  @spec schema() :: Jido.Joi.schema()
  def schema, do: @schema

  @doc false
  @spec signal_fields() :: %{String.t() => Jido.Joi.schema()}
  def signal_fields do
    @fields
    |> Map.put(:markdown, Jido.Joi.map() |> Jido.Joi.nullable() |> Jido.Joi.optional())
    |> Map.put(:components, Jido.Joi.array(Jido.Joi.map()) |> Jido.Joi.default([]))
    |> Map.new(fn {key, schema} -> {Atom.to_string(key), schema} end)
  end

  @doc "Creates a canonical card."
  @spec new(t() | map()) :: t()
  def new(%__MODULE__{} = card), do: card |> Map.from_struct() |> new()

  def new(attrs) when is_map(attrs) do
    attrs
    |> Jido.Chat.Value.without_marker()
    |> normalize_markdown()
    |> normalize_components()
    |> then(&Jido.Chat.Schema.parse!(__MODULE__, @schema, &1))
  end

  @doc "Normalizes card input."
  @spec normalize(t() | map()) :: t()
  def normalize(%__MODULE__{} = card), do: new(card)
  def normalize(map) when is_map(map), do: new(map)

  @doc "Adds a component to the end of a card."
  @spec add(t(), component() | map() | String.t()) :: t()
  def add(%__MODULE__{} = card, component) do
    %{card | components: card.components ++ [Component.normalize(component)]}
  end

  @doc "Builds a text component."
  @spec text(String.t(), keyword() | map()) :: component()
  def text(value, opts \\ []) when is_binary(value) do
    opts = normalize_opts(opts)
    Component.new(%{kind: :text, text: value, markdown: opts[:markdown] || opts["markdown"]})
  end

  @doc "Builds a section component."
  @spec section(keyword() | map()) :: component()
  def section(attrs) when is_list(attrs) or is_map(attrs) do
    attrs = normalize_opts(attrs)

    Component.new(%{
      kind: :section,
      title: attrs[:title] || attrs["title"],
      text: attrs[:text] || attrs["text"],
      markdown: attrs[:markdown] || attrs["markdown"],
      items: attrs[:items] || attrs["items"] || []
    })
  end

  @doc "Builds a field component."
  @spec field(String.t(), String.t(), keyword() | map()) :: component()
  def field(label, value, opts \\ []) when is_binary(label) do
    opts = normalize_opts(opts)
    Component.new(%{kind: :field, label: label, text: value, metadata: opts[:metadata] || opts["metadata"] || %{}})
  end

  @doc "Builds a grouped fields component."
  @spec fields([component() | map()], keyword() | map()) :: component()
  def fields(items, opts \\ []) when is_list(items) do
    opts = normalize_opts(opts)
    Component.new(%{kind: :fields, title: opts[:title] || opts["title"], items: items})
  end

  @doc "Builds a button component."
  @spec button(String.t(), String.t(), keyword() | map()) :: component()
  def button(label, action_id, opts \\ []) when is_binary(label) and is_binary(action_id) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :button,
      id: action_id,
      label: label,
      value: opts[:value] || opts["value"],
      style: opts[:style] || opts["style"],
      disabled: opts[:disabled] || opts["disabled"] || false,
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a link button component."
  @spec link_button(String.t(), String.t(), keyword() | map() | String.t()) :: component()
  def link_button(label, url, opts \\ [])

  def link_button(label, url, action_id)
      when is_binary(label) and is_binary(url) and is_binary(action_id) do
    link_button(label, url, %{action_id: action_id})
  end

  def link_button(label, url, opts)
      when is_binary(label) and is_binary(url) and (is_list(opts) or is_map(opts)) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :link_button,
      id:
        opts[:action_id] || opts["action_id"] || opts[:id] || opts["id"] ||
          stable_link_action_id(label, url),
      label: label,
      url: url,
      style: opts[:style] || opts["style"],
      disabled: opts[:disabled] || opts["disabled"] || false,
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a link button with an explicit action ID and options."
  @spec link_button(String.t(), String.t(), String.t(), keyword() | map()) :: component()
  def link_button(label, url, action_id, opts)
      when is_binary(label) and is_binary(url) and is_binary(action_id) do
    opts = normalize_opts(opts) |> Map.put(:action_id, action_id)
    link_button(label, url, opts)
  end

  @doc "Builds a text link component."
  @spec link(String.t(), String.t(), keyword() | map()) :: component()
  def link(label, url, opts \\ []) when is_binary(label) and is_binary(url) do
    opts = normalize_opts(opts)
    Component.new(%{kind: :link, label: label, url: url, metadata: opts[:metadata] || opts["metadata"] || %{}})
  end

  @doc "Builds an actions component."
  @spec actions([component() | map()], keyword() | map()) :: component()
  def actions(items, opts \\ []) when is_list(items) do
    opts = normalize_opts(opts)
    Component.new(%{kind: :actions, title: opts[:title] || opts["title"], items: items})
  end

  @doc "Builds a select option component."
  @spec select_option(String.t(), String.t(), keyword() | map()) :: component()
  def select_option(label, value, opts \\ []) when is_binary(label) and is_binary(value) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :select_option,
      label: label,
      value: value,
      text: opts[:text] || opts["text"],
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a select option group."
  @spec select_option_group(String.t(), [component() | map()], keyword() | map()) :: component()
  def select_option_group(label, options, opts \\ [])
      when is_binary(label) and is_list(options) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :option_group,
      label: label,
      options: options,
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a select component."
  @spec select(String.t(), [component() | map()], keyword() | map()) :: component()
  def select(action_id, options, opts \\ []) when is_binary(action_id) and is_list(options) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :select,
      id: action_id,
      label: opts[:label] || opts["label"],
      title: opts[:title] || opts["title"],
      value: opts[:value] || opts["value"],
      options: options,
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a radio select component."
  @spec radio_select(String.t(), [component() | map()], keyword() | map()) :: component()
  def radio_select(action_id, options, opts \\ [])
      when is_binary(action_id) and is_list(options) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :radio_select,
      id: action_id,
      label: opts[:label] || opts["label"],
      title: opts[:title] || opts["title"],
      value: opts[:value] || opts["value"],
      options: options,
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a select whose options load from an external source."
  @spec external_select(String.t(), keyword() | map()) :: component()
  def external_select(action_id, opts \\ []) when is_binary(action_id) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :external_select,
      id: action_id,
      label: opts[:label] || opts["label"],
      title: opts[:title] || opts["title"],
      value: opts[:value] || opts["value"],
      options: opts[:options] || opts["options"] || [],
      option_groups: opts[:option_groups] || opts["option_groups"] || [],
      options_source: normalize_options_source(opts[:options_source] || opts["options_source"]),
      min_query_length: option(opts, :min_query_length),
      timeout_ms: option(opts, :timeout_ms),
      fallback_text: opts[:fallback_text] || opts["fallback_text"],
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a dynamic select. This is an alias for `external_select/2`."
  @spec dynamic_select(String.t(), keyword() | map()) :: component()
  def dynamic_select(action_id, opts \\ []) do
    opts = normalize_opts(opts) |> Map.put(:options_source, :dynamic)
    external_select(action_id, opts)
  end

  @doc "Builds a table component."
  @spec table([String.t()], [[String.t()]], keyword() | map()) :: component()
  def table(columns, rows, opts \\ []) when is_list(columns) and is_list(rows) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :table,
      title: opts[:title] || opts["title"],
      caption: opts[:caption] || opts["caption"],
      columns: columns,
      rows: rows,
      page_size: option(opts, :page_size),
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a pie chart component."
  @spec pie_chart(list(), keyword() | map()) :: component()
  def pie_chart(data, opts \\ []), do: chart(:pie_chart, data, opts)

  @doc "Builds a bar chart component."
  @spec bar_chart(list(), keyword() | map()) :: component()
  def bar_chart(data, opts \\ []), do: chart(:bar_chart, data, opts)

  @doc "Builds a bar chart component from category labels and named series."
  @spec bar_chart([String.t()], list(), keyword() | map()) :: component()
  def bar_chart(categories, series, opts), do: chart(:bar_chart, categories, series, opts)

  @doc "Builds an area chart component."
  @spec area_chart(list(), keyword() | map()) :: component()
  def area_chart(data, opts \\ []), do: chart(:area_chart, data, opts)

  @doc "Builds a area chart component from category labels and named series."
  @spec area_chart([String.t()], list(), keyword() | map()) :: component()
  def area_chart(categories, series, opts), do: chart(:area_chart, categories, series, opts)

  @doc "Builds a line chart component."
  @spec line_chart(list(), keyword() | map()) :: component()
  def line_chart(data, opts \\ []), do: chart(:line_chart, data, opts)

  @doc "Builds a line chart component from category labels and named series."
  @spec line_chart([String.t()], list(), keyword() | map()) :: component()
  def line_chart(categories, series, opts), do: chart(:line_chart, categories, series, opts)

  @doc "Builds a chart component from a chart type and data points."
  @spec chart(:pie | :bar | :area | :line | atom() | String.t(), list(), keyword() | map()) ::
          component()
  def chart(type, data, opts \\ []) when is_list(data) do
    build_chart(normalize_chart_kind(type), data, opts)
  end

  @doc "Builds a named-series chart with ordered shared categories."
  @spec chart(atom() | String.t(), [String.t()], list(), keyword() | map()) :: component()
  def chart(type, categories, series, opts)
      when is_list(categories) and is_list(series) do
    opts =
      opts
      |> normalize_opts()
      |> Map.put(:categories, categories)
      |> Map.put(:series, series)

    build_chart(normalize_chart_kind(type), [], opts)
  end

  @doc "Builds an image component."
  @spec image(String.t(), keyword() | map()) :: component()
  def image(url, opts \\ []) when is_binary(url) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: :image,
      image_url: url,
      alt_text: opts[:alt_text] || opts["alt_text"],
      title: opts[:title] || opts["title"],
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  @doc "Builds a divider component."
  @spec divider() :: component()
  def divider, do: Component.new(%{kind: :divider})

  @doc "Renders the card to canonical Markdown."
  @spec to_markdown(t()) :: Markdown.t()
  def to_markdown(%__MODULE__{} = card) do
    children =
      []
      |> maybe_prepend_title(card.title)
      |> maybe_append_summary(card.summary)
      |> maybe_append_markdown(card.markdown)
      |> Kernel.++(Enum.flat_map(card.components, &component_to_markdown/1))

    Markdown.root(children)
  end

  @doc "Returns the best text fallback for a card."
  @spec fallback_text(t()) :: String.t()
  def fallback_text(%__MODULE__{} = card) do
    card
    |> to_markdown()
    |> Markdown.plain_text()
    |> String.trim()
  end

  @doc "Returns a plain map suitable for adapter-specific rendering."
  @spec to_adapter_payload(t()) :: map()
  def to_adapter_payload(%__MODULE__{} = card) do
    card
    |> Map.from_struct()
    |> Map.drop([:components, :markdown])
    |> Wire.to_plain()
    |> Map.put("components", Enum.map(card.components, &component_to_plain/1))
    |> Map.put("markdown", markdown_to_plain(card.markdown))
    |> Map.put("fallback_text", fallback_text(card))
  end

  @doc "Serializes a card into a plain map with a type marker."
  @spec to_map(t()) :: map()
  def to_map(%__MODULE__{} = card) do
    card
    |> Map.from_struct()
    |> Map.drop([:components, :markdown])
    |> Wire.to_plain()
    |> Map.put("components", Enum.map(card.components, &Component.to_map/1))
    |> Map.put("markdown", if(card.markdown, do: Markdown.to_map(card.markdown)))
    |> Map.put("__type__", "card")
  end

  @doc "Builds a card from serialized map data."
  @spec from_map(map()) :: t()
  def from_map(map) when is_map(map), do: map |> Jido.Chat.Value.without_marker() |> new()

  defp normalize_markdown(attrs) do
    case attrs[:markdown] || attrs["markdown"] do
      nil ->
        attrs

      %Markdown{} = markdown ->
        attrs |> Map.delete("markdown") |> Map.put(:markdown, Markdown.new(markdown))

      %{} = markdown ->
        attrs |> Map.delete("markdown") |> Map.put(:markdown, Markdown.new(markdown))

      value when is_binary(value) ->
        attrs |> Map.delete("markdown") |> Map.put(:markdown, Markdown.parse(value))
    end
  end

  defp normalize_components(attrs) do
    components = attrs[:components] || attrs["components"] || []

    attrs
    |> Map.delete("components")
    |> Map.put(:components, Enum.map(components, &Component.normalize/1))
  end

  defp maybe_prepend_title(children, nil), do: children
  defp maybe_prepend_title(children, title), do: children ++ [Markdown.heading(2, title)]

  defp maybe_append_summary(children, nil), do: children
  defp maybe_append_summary(children, summary), do: children ++ [Markdown.paragraph(summary)]

  defp maybe_append_markdown(children, nil), do: children
  defp maybe_append_markdown(children, %Markdown{root: root}), do: children ++ root.children

  defp component_to_markdown(%Component{kind: :text} = component) do
    component_markdown_or_text(component)
  end

  defp component_to_markdown(%Component{kind: :section} = component) do
    []
    |> maybe_prepend_component_title(component.title)
    |> maybe_append_component_text(component.text)
    |> maybe_append_component_markdown(component.markdown)
    |> Kernel.++(Enum.flat_map(component.items, &component_to_markdown/1))
  end

  defp component_to_markdown(%Component{kind: :field} = component) do
    label = component.label || component.title || "Field"
    value = component.text || component.value || ""
    [Markdown.paragraph("#{label}: #{value}")]
  end

  defp component_to_markdown(%Component{kind: :fields} = component) do
    heading = if component.title, do: [Markdown.heading(3, component.title)], else: []
    heading ++ Enum.flat_map(component.items, &component_to_markdown/1)
  end

  defp component_to_markdown(%Component{kind: :button} = component) do
    label = component.label || component.title || component.id || "Action"
    [Markdown.list([Markdown.list_item(label)])]
  end

  defp component_to_markdown(%Component{kind: :link_button} = component) do
    [
      Markdown.list([
        Markdown.list_item(Markdown.link(component.label || "Open", component.url || "#"))
      ])
    ]
  end

  defp component_to_markdown(%Component{kind: :link} = component) do
    [
      Markdown.paragraph([
        Markdown.link(component.label || component.url || "Link", component.url || "#")
      ])
    ]
  end

  defp component_to_markdown(%Component{kind: :actions} = component) do
    heading = if component.title, do: [Markdown.heading(3, component.title)], else: []
    heading ++ Enum.flat_map(component.items, &component_to_markdown/1)
  end

  defp component_to_markdown(%Component{kind: :select} = component) do
    label = component.label || component.title || component.id || "Select"
    options = Enum.map(component.options, &select_option_label/1)
    [Markdown.heading(4, label), Markdown.list(options)]
  end

  defp component_to_markdown(%Component{kind: :radio_select} = component) do
    label = component.label || component.title || component.id || "Options"
    options = Enum.map(component.options, &select_option_label/1)
    [Markdown.heading(4, label), Markdown.list(options)]
  end

  defp component_to_markdown(%Component{kind: :external_select} = component) do
    external_select_to_markdown(component)
  end

  defp component_to_markdown(%Component{kind: :table} = component) do
    table_rows = [component.columns | component.rows]

    []
    |> maybe_prepend_component_title(component.title)
    |> maybe_append_component_text(component.caption)
    |> Kernel.++([Markdown.table(table_rows)])
  end

  defp component_to_markdown(%Component{kind: kind} = component)
       when kind in [:pie_chart, :bar_chart, :area_chart, :line_chart] do
    chart_to_markdown(component)
  end

  defp component_to_markdown(%Component{kind: :image} = component) do
    label = component.alt_text || component.title || component.image_url || "image"
    [Markdown.paragraph(label)]
  end

  defp component_to_markdown(%Component{kind: :divider}) do
    [Markdown.divider()]
  end

  defp component_to_markdown(%Component{kind: :select_option} = component) do
    [Markdown.paragraph(select_option_label(component))]
  end

  defp component_to_markdown(%Component{kind: :option_group} = component) do
    [
      Markdown.heading(4, component.label || component.title || "Options"),
      Markdown.list(Enum.map(component.options, &select_option_label/1))
    ]
  end

  defp component_markdown_or_text(%Component{markdown: %Markdown{root: root}}), do: root.children

  defp component_markdown_or_text(%Component{text: text}) when is_binary(text),
    do: [Markdown.paragraph(text)]

  defp component_markdown_or_text(_component), do: [Markdown.paragraph("")]

  defp maybe_prepend_component_title(children, nil), do: children

  defp maybe_prepend_component_title(children, title),
    do: children ++ [Markdown.heading(3, title)]

  defp maybe_append_component_text(children, nil), do: children
  defp maybe_append_component_text(children, text), do: children ++ [Markdown.paragraph(text)]

  defp maybe_append_component_markdown(children, nil), do: children

  defp maybe_append_component_markdown(children, %Markdown{root: root}),
    do: children ++ root.children

  defp select_option_label(%Component{} = option),
    do: option.label || option.text || option.value || "option"

  defp component_to_plain(%Component{} = component) do
    component
    |> Map.from_struct()
    |> Map.drop([:items, :options, :option_groups, :markdown])
    |> Wire.to_plain()
    |> Map.put("items", Enum.map(component.items, &component_to_plain/1))
    |> Map.put("options", Enum.map(component.options, &component_to_plain/1))
    |> Map.put("option_groups", Enum.map(component.option_groups, &component_to_plain/1))
    |> Map.put("markdown", markdown_to_plain(component.markdown))
  end

  defp markdown_to_plain(%Markdown{} = markdown), do: Markdown.stringify(markdown)
  defp markdown_to_plain(other), do: Wire.to_plain(other)

  defp normalize_opts(opts) when is_list(opts), do: Map.new(opts)
  defp normalize_opts(opts) when is_map(opts), do: Jido.Chat.Value.validate_portable!(opts)

  defp build_chart(kind, data, opts) when is_list(data) do
    opts = normalize_opts(opts)

    Component.new(%{
      kind: kind,
      title: opts[:title] || opts["title"],
      caption: opts[:caption] || opts["caption"],
      alt_text: opts[:alt_text] || opts["alt_text"],
      fallback_text: opts[:fallback_text] || opts["fallback_text"],
      data: data,
      categories: opts[:categories] || opts["categories"] || [],
      series: opts[:series] || opts["series"] || [],
      metadata: opts[:metadata] || opts["metadata"] || %{}
    })
  end

  defp chart_to_markdown(component) do
    description =
      component.fallback_text || component.alt_text ||
        "#{chart_kind_label(component.kind)}. #{chart_data_text(component)}."

    []
    |> maybe_prepend_component_title(component.title)
    |> maybe_append_component_text(component.caption)
    |> Kernel.++([Markdown.paragraph(description)])
  end

  defp chart_kind_label(:pie_chart), do: "Pie chart"
  defp chart_kind_label(:bar_chart), do: "Bar chart"
  defp chart_kind_label(:area_chart), do: "Area chart"
  defp chart_kind_label(:line_chart), do: "Line chart"

  defp chart_data_text(%Component{series: [_ | _]} = component) do
    Enum.map_join(component.series, "; ", fn series ->
      "#{series.name} — " <>
        Enum.map_join(Stream.zip(component.categories, series.values), ", ", fn {category, value} ->
          "#{category}: #{format_number(value)}"
        end)
    end)
  end

  defp chart_data_text(%Component{data: data}) do
    Enum.map_join(data, "; ", fn point ->
      prefix = if point.series, do: "#{point.series} — ", else: ""
      "#{prefix}#{point.label}: #{format_number(point.value)}"
    end)
  end

  defp format_number(value) when is_number(value), do: to_string(value)

  defp external_select_to_markdown(component) do
    label = component.label || component.title || component.id || "Select"

    options =
      Stream.concat(component.options, Stream.flat_map(component.option_groups, & &1.options))

    description =
      component.fallback_text ||
        if(Enum.empty?(options),
          do: "Options load as you type.",
          else: "Initial options: #{Enum.map_join(options, ", ", &select_option_label/1)}."
        )

    [Markdown.heading(4, label), Markdown.paragraph(description)]
  end

  defp stable_link_action_id(label, url) do
    digest = :crypto.hash(:sha256, label <> "\0" <> url) |> Base.encode16(case: :lower)
    "link:" <> binary_part(digest, 0, 16)
  end

  defp normalize_options_source(nil), do: :external
  defp normalize_options_source(source) when source in [:external, :dynamic], do: source
  defp normalize_options_source("external"), do: :external
  defp normalize_options_source("dynamic"), do: :dynamic
  defp normalize_options_source(source), do: source

  defp normalize_chart_kind(:pie), do: :pie_chart
  defp normalize_chart_kind(:bar), do: :bar_chart
  defp normalize_chart_kind(:area), do: :area_chart
  defp normalize_chart_kind(:line), do: :line_chart
  defp normalize_chart_kind("pie"), do: :pie_chart
  defp normalize_chart_kind("bar"), do: :bar_chart
  defp normalize_chart_kind("area"), do: :area_chart
  defp normalize_chart_kind("line"), do: :line_chart
  defp normalize_chart_kind(kind), do: kind

  defp option(opts, key) do
    Map.get(opts, key, Map.get(opts, Atom.to_string(key)))
  end
end
