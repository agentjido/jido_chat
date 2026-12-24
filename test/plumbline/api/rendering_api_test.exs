defmodule Jido.Chat.PublicAPI.RenderingTest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.Card do
    @function actions: 1
    @function area_chart: 1
    @function bar_chart: 1
    @function button: 2
    @function chart: 2
    @function dynamic_select: 1
    @function external_select: 1
    @function field: 2
    @function fields: 1
    @function image: 1
    @function line_chart: 1
    @function link: 2
    @function link_button: 2
    @function pie_chart: 1
    @function radio_select: 2
    @function select: 2
    @function select_option: 2
    @function select_option_group: 2
    @function table: 2
    @function text: 1
    @spec actions([component() | map()], keyword() | map()) :: component()
    @spec add(t(), String.t() | component() | map()) :: t()
    @spec area_chart([String.t()], list(), keyword() | map()) :: component()
    @spec area_chart(list(), keyword() | map()) :: component()
    @spec bar_chart([String.t()], list(), keyword() | map()) :: component()
    @spec bar_chart(list(), keyword() | map()) :: component()
    @spec button(String.t(), String.t(), keyword() | map()) :: component()
    @spec chart(:area | :bar | :line | :pie | String.t() | atom(), list(), keyword() | map()) ::
            component()
    @spec chart(String.t() | atom(), [String.t()], list(), keyword() | map()) :: component()
    @spec divider() :: component()
    @spec dynamic_select(String.t(), keyword() | map()) :: component()
    @spec external_select(String.t(), keyword() | map()) :: component()
    @spec fallback_text(t()) :: String.t()
    @spec field(String.t(), String.t(), keyword() | map()) :: component()
    @spec fields([component() | map()], keyword() | map()) :: component()
    @spec from_map(map()) :: t()
    @spec image(String.t(), keyword() | map()) :: component()
    @spec line_chart([String.t()], list(), keyword() | map()) :: component()
    @spec line_chart(list(), keyword() | map()) :: component()
    @spec link(String.t(), String.t(), keyword() | map()) :: component()
    @spec link_button(String.t(), String.t(), String.t() | keyword() | map()) :: component()
    @spec link_button(String.t(), String.t(), String.t(), keyword() | map()) :: component()
    @spec new(map() | t()) :: t()
    @spec normalize(map() | t()) :: t()
    @spec pie_chart(list(), keyword() | map()) :: component()
    @spec radio_select(String.t(), [component() | map()], keyword() | map()) :: component()
    @spec schema() :: Jido.Joi.schema()
    @spec section(keyword() | map()) :: component()
    @spec select(String.t(), [component() | map()], keyword() | map()) :: component()
    @spec select_option(String.t(), String.t(), keyword() | map()) :: component()
    @spec select_option_group(String.t(), [component() | map()], keyword() | map()) :: component()
    @spec table([String.t()], [[String.t()]], keyword() | map()) :: component()
    @spec text(String.t(), keyword() | map()) :: component()
    @spec to_adapter_payload(t()) :: map()
    @spec to_map(t()) :: map()
    @spec to_markdown(t()) :: Jido.Chat.Markdown.t()
    @struct components: :optional,
            id: :optional,
            markdown: :optional,
            metadata: :optional,
            summary: :optional,
            title: :optional
    @type component() :: Jido.Chat.Card.Component.t()
    @type t() :: %Jido.Chat.Card{
            components: [
              %Jido.Chat.Card.Component{
                alt_text: term(),
                caption: term(),
                categories: term(),
                columns: term(),
                data: term(),
                disabled: term(),
                fallback_text: term(),
                id: term(),
                image_url: term(),
                items: term(),
                kind: term(),
                label: term(),
                markdown: term(),
                metadata: term(),
                min_query_length: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                page_size: term(),
                rows: term(),
                series: term(),
                style: term(),
                text: term(),
                timeout_ms: term(),
                title: term(),
                url: term(),
                value: term()
              }
            ],
            id: binary() | nil | nil,
            markdown: %Jido.Chat.Markdown{metadata: term(), root: term()} | nil | nil,
            metadata: map(),
            summary: binary() | nil | nil,
            title: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Card.ChartData do
    @spec from_map(map()) :: t()
    @spec new(input()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct label: :required, metadata: :optional, series: :optional, value: :required
    @type input() :: map() | t() | {String.t(), number()}
    @type t() :: %Jido.Chat.Card.ChartData{
            label: binary(),
            metadata: map(),
            series: binary() | nil | nil,
            value: number()
          }
  end

  public_api Jido.Chat.Card.ChartSeries do
    @spec from_map(map()) :: t()
    @spec new(map() | t() | {String.t(), [number()]}) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct metadata: :optional, name: :required, values: :required
    @type t() :: %Jido.Chat.Card.ChartSeries{metadata: map(), name: binary(), values: [any()]}
  end

  public_api Jido.Chat.Card.Component do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec normalize(input()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct alt_text: :optional,
            caption: :optional,
            categories: :optional,
            columns: :optional,
            data: :optional,
            disabled: :optional,
            fallback_text: :optional,
            id: :optional,
            image_url: :optional,
            items: :optional,
            kind: :required,
            label: :optional,
            markdown: :optional,
            metadata: :optional,
            min_query_length: :optional,
            option_groups: :optional,
            options: :optional,
            options_source: :optional,
            page_size: :optional,
            rows: :optional,
            series: :optional,
            style: :optional,
            text: :optional,
            timeout_ms: :optional,
            title: :optional,
            url: :optional,
            value: :optional
    @type input() :: String.t() | map() | t()
    @type t() :: %Jido.Chat.Card.Component{
            alt_text: binary() | nil | nil,
            caption: binary() | nil | nil,
            categories: [any()],
            columns: [any()],
            data: [
              %Jido.Chat.Card.ChartData{
                label: term(),
                metadata: term(),
                series: term(),
                value: term()
              }
            ],
            disabled: boolean(),
            fallback_text: binary() | nil | nil,
            id: binary() | nil | nil,
            image_url: binary() | nil | nil,
            items: [
              %Jido.Chat.Card.Component{
                alt_text: term(),
                caption: term(),
                categories: term(),
                columns: term(),
                data: term(),
                disabled: term(),
                fallback_text: term(),
                id: term(),
                image_url: term(),
                items: term(),
                kind: term(),
                label: term(),
                markdown: term(),
                metadata: term(),
                min_query_length: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                page_size: term(),
                rows: term(),
                series: term(),
                style: term(),
                text: term(),
                timeout_ms: term(),
                title: term(),
                url: term(),
                value: term()
              }
            ],
            kind:
              :actions
              | :area_chart
              | :bar_chart
              | :button
              | :divider
              | :external_select
              | :field
              | :fields
              | :image
              | :line_chart
              | :link
              | :link_button
              | :option_group
              | :pie_chart
              | :radio_select
              | :section
              | :select
              | :select_option
              | :table
              | :text,
            label: binary() | nil | nil,
            markdown: %Jido.Chat.Markdown{metadata: term(), root: term()} | nil | nil,
            metadata: map(),
            min_query_length: integer() | nil | nil,
            option_groups: [
              %Jido.Chat.Card.Component{
                alt_text: term(),
                caption: term(),
                categories: term(),
                columns: term(),
                data: term(),
                disabled: term(),
                fallback_text: term(),
                id: term(),
                image_url: term(),
                items: term(),
                kind: term(),
                label: term(),
                markdown: term(),
                metadata: term(),
                min_query_length: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                page_size: term(),
                rows: term(),
                series: term(),
                style: term(),
                text: term(),
                timeout_ms: term(),
                title: term(),
                url: term(),
                value: term()
              }
            ],
            options: [
              %Jido.Chat.Card.Component{
                alt_text: term(),
                caption: term(),
                categories: term(),
                columns: term(),
                data: term(),
                disabled: term(),
                fallback_text: term(),
                id: term(),
                image_url: term(),
                items: term(),
                kind: term(),
                label: term(),
                markdown: term(),
                metadata: term(),
                min_query_length: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                page_size: term(),
                rows: term(),
                series: term(),
                style: term(),
                text: term(),
                timeout_ms: term(),
                title: term(),
                url: term(),
                value: term()
              }
            ],
            options_source: :dynamic | :external | :static | nil | nil,
            page_size: integer() | nil | nil,
            rows: [any()],
            series: [%Jido.Chat.Card.ChartSeries{metadata: term(), name: term(), values: term()}],
            style: binary() | nil | nil,
            text: binary() | nil | nil,
            timeout_ms: integer() | nil | nil,
            title: binary() | nil | nil,
            url: binary() | nil | nil,
            value: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Emoji do
    @function render: 1
    @spec put_custom(registry(), String.t() | atom(), String.t()) :: registry()
    @spec registry() :: registry()
    @spec render(String.t() | atom(), keyword()) :: String.t()
    @type registry() :: %{optional(atom()) => String.t()}
  end

  public_api Jido.Chat.Markdown do
    @function code_block: 1
    @function code_block: 2
    @function link: 2
    @function list: 1
    @function root: 1
    @function table: 1
    @spec blockquote(String.t() | [node_input()]) :: markdown_node()
    @spec cell(String.t() | [node_input()]) :: markdown_node()
    @spec code(String.t()) :: markdown_node()
    @spec code_block(String.t(), String.t() | nil, keyword() | map()) :: markdown_node()
    @spec divider() :: markdown_node()
    @spec emphasis(String.t() | [node_input()]) :: markdown_node()
    @spec from_map(map()) :: t()
    @spec heading(pos_integer(), String.t() | [node_input()]) :: markdown_node()
    @spec link(String.t() | [node_input()], String.t(), keyword() | map()) :: markdown_node()
    @spec list([node_input()], keyword() | map()) :: markdown_node()
    @spec list_item([node_input()] | node_input()) :: markdown_node()
    @spec new(String.t() | [node_input()] | map() | t()) :: t()
    @spec paragraph(String.t() | [node_input()]) :: markdown_node()
    @spec parse(String.t()) :: t()
    @spec plain_text(String.t() | [node_input()] | markdown_node() | nil | t()) :: String.t()
    @spec root([node_input()], keyword() | map()) :: t()
    @spec row([node_input() | number()]) :: markdown_node()
    @spec schema() :: Jido.Joi.schema()
    @spec stringify(String.t() | [node_input()] | markdown_node() | nil | t()) :: String.t()
    @spec strong(String.t() | [node_input()]) :: markdown_node()
    @spec table([node_input()], keyword() | map()) :: markdown_node()
    @spec table_to_ascii(markdown_node() | t()) :: String.t()
    @spec text(String.t()) :: markdown_node()
    @spec to_map(t()) :: map()
    @spec walk(markdown_node() | t(), (markdown_node() -> markdown_node())) :: markdown_node() | t()
    @struct metadata: :optional, root: :required
    @type markdown_node() :: Jido.Chat.Markdown.Node.t()
    @type node_input() :: String.t() | map() | markdown_node()
    @type t() :: %Jido.Chat.Markdown{
            metadata: map(),
            root: %Jido.Chat.Markdown.Node{
              align: term(),
              children: term(),
              language: term(),
              level: term(),
              metadata: term(),
              ordered: term(),
              start: term(),
              text: term(),
              type: term(),
              url: term()
            }
          }
  end

  public_api Jido.Chat.Markdown.Node do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec normalize(String.t() | map() | nil | t()) :: nil | t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct align: :optional,
            children: :optional,
            language: :optional,
            level: :optional,
            metadata: :optional,
            ordered: :optional,
            start: :optional,
            text: :optional,
            type: :required,
            url: :optional
    @type node_type() ::
            :blockquote
            | :code
            | :code_block
            | :divider
            | :emphasis
            | :heading
            | :link
            | :list
            | :list_item
            | :paragraph
            | :root
            | :strong
            | :table
            | :table_cell
            | :table_row
            | :text
    @type t() :: %Jido.Chat.Markdown.Node{
            align: binary() | nil | nil,
            children: [
              %Jido.Chat.Markdown.Node{
                align: term(),
                children: term(),
                language: term(),
                level: term(),
                metadata: term(),
                ordered: term(),
                start: term(),
                text: term(),
                type: term(),
                url: term()
              }
            ],
            language: binary() | nil | nil,
            level: integer() | nil | nil,
            metadata: map(),
            ordered: boolean() | nil | nil,
            start: integer() | nil | nil,
            text: binary() | nil | nil,
            type:
              :blockquote
              | :code
              | :code_block
              | :divider
              | :emphasis
              | :heading
              | :link
              | :list
              | :list_item
              | :paragraph
              | :root
              | :strong
              | :table
              | :table_cell
              | :table_row
              | :text,
            url: binary() | nil | nil
          }
  end

  public_api Jido.Chat.Markdown.StreamRenderer do
    @spec append(t(), term()) :: t()
    @spec flush(t()) :: String.t() | nil
    @spec new() :: t()
    @spec push(t(), term()) :: {t(), String.t() | nil}
    @spec render(Enumerable.t()) :: String.t() | nil
    @spec snapshot(t()) :: String.t() | nil
    @struct parts: :optional, snapshot: :optional
    @type t() :: %Jido.Chat.Markdown.StreamRenderer{parts: [String.t()], snapshot: String.t() | nil}
  end

  public_api Jido.Chat.MediaType do
    @function kind: 1
    @function resolve: 1
    @spec from_filename(term()) :: String.t() | nil
    @spec kind(term(), term()) :: kind()
    @spec normalize(term()) :: String.t() | nil
    @spec resolve(term(), keyword()) :: String.t() | nil
    @spec sniff(term()) :: String.t() | nil
    @type kind() :: :audio | :file | :image | :video
  end

  public_api Jido.Chat.Modal do
    @function date_input: 2
    @function dynamic_select: 2
    @function external_select: 2
    @function number_input: 2
    @function radio_select: 3
    @function select: 3
    @function select_option: 2
    @function select_option_group: 2
    @function text_input: 2
    @spec date_input(String.t(), String.t(), keyword() | map()) :: Jido.Chat.Modal.Element.t()
    @spec dynamic_select(String.t(), String.t(), keyword() | map()) :: Jido.Chat.Modal.Element.t()
    @spec external_select(String.t(), String.t(), keyword() | map()) :: Jido.Chat.Modal.Element.t()
    @spec fallback_text(t()) :: String.t()
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec number_input(String.t(), String.t(), keyword() | map()) :: Jido.Chat.Modal.Element.t()
    @spec radio_select(
            String.t(),
            String.t(),
            [Jido.Chat.Modal.Element.t() | map()],
            keyword() | map()
          ) :: Jido.Chat.Modal.Element.t()
    @spec schema() :: Jido.Joi.schema()
    @spec select(String.t(), String.t(), [Jido.Chat.Modal.Element.t() | map()], keyword() | map()) ::
            Jido.Chat.Modal.Element.t()
    @spec select_option(String.t(), String.t(), keyword() | map()) :: Jido.Chat.Modal.Element.t()
    @spec select_option_group(String.t(), [Jido.Chat.Modal.Element.t() | map()], keyword() | map()) ::
            Jido.Chat.Modal.Element.t()
    @spec text_input(String.t(), String.t(), keyword() | map()) :: Jido.Chat.Modal.Element.t()
    @spec to_adapter_payload(t()) :: map()
    @spec to_map(t()) :: map()
    @struct callback_id: :optional,
            close_label: :optional,
            elements: :optional,
            id: :optional,
            metadata: :optional,
            notify_on_close: :optional,
            private_metadata: :optional,
            submit_label: :optional,
            title: :required
    @type t() :: %Jido.Chat.Modal{
            callback_id: binary() | nil | nil,
            close_label: binary(),
            elements: [
              %Jido.Chat.Modal.Element{
                fallback_text: term(),
                help_text: term(),
                id: term(),
                kind: term(),
                label: term(),
                max_date: term(),
                max_length: term(),
                max_value: term(),
                metadata: term(),
                min_date: term(),
                min_length: term(),
                min_query_length: term(),
                min_value: term(),
                multiline: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                placeholder: term(),
                required: term(),
                step: term(),
                timeout_ms: term(),
                value: term()
              }
            ],
            id: binary() | nil | nil,
            metadata: map(),
            notify_on_close: boolean(),
            private_metadata: binary() | nil | nil,
            submit_label: binary(),
            title: binary()
          }
  end

  public_api Jido.Chat.Modal.Element do
    @spec from_map(map()) :: t()
    @spec new(map() | t()) :: t()
    @spec normalize(input()) :: t()
    @spec schema() :: Jido.Joi.schema()
    @spec to_map(t()) :: map()
    @struct fallback_text: :optional,
            help_text: :optional,
            id: :required,
            kind: :required,
            label: :optional,
            max_date: :optional,
            max_length: :optional,
            max_value: :optional,
            metadata: :optional,
            min_date: :optional,
            min_length: :optional,
            min_query_length: :optional,
            min_value: :optional,
            multiline: :optional,
            option_groups: :optional,
            options: :optional,
            options_source: :optional,
            placeholder: :optional,
            required: :optional,
            step: :optional,
            timeout_ms: :optional,
            value: :optional
    @type input() :: map() | t()
    @type t() :: %Jido.Chat.Modal.Element{
            fallback_text: binary() | nil | nil,
            help_text: binary() | nil | nil,
            id: binary(),
            kind:
              :date_input
              | :external_select
              | :number_input
              | :option_group
              | :radio_select
              | :select
              | :select_option
              | :text_input,
            label: binary() | nil | nil,
            max_date: binary() | nil | nil,
            max_length: integer() | nil | nil,
            max_value: nil | nil | number(),
            metadata: map(),
            min_date: binary() | nil | nil,
            min_length: integer() | nil | nil,
            min_query_length: integer() | nil | nil,
            min_value: nil | nil | number(),
            multiline: boolean(),
            option_groups: [
              %Jido.Chat.Modal.Element{
                fallback_text: term(),
                help_text: term(),
                id: term(),
                kind: term(),
                label: term(),
                max_date: term(),
                max_length: term(),
                max_value: term(),
                metadata: term(),
                min_date: term(),
                min_length: term(),
                min_query_length: term(),
                min_value: term(),
                multiline: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                placeholder: term(),
                required: term(),
                step: term(),
                timeout_ms: term(),
                value: term()
              }
            ],
            options: [
              %Jido.Chat.Modal.Element{
                fallback_text: term(),
                help_text: term(),
                id: term(),
                kind: term(),
                label: term(),
                max_date: term(),
                max_length: term(),
                max_value: term(),
                metadata: term(),
                min_date: term(),
                min_length: term(),
                min_query_length: term(),
                min_value: term(),
                multiline: term(),
                option_groups: term(),
                options: term(),
                options_source: term(),
                placeholder: term(),
                required: term(),
                step: term(),
                timeout_ms: term(),
                value: term()
              }
            ],
            options_source: :dynamic | :external | :static | nil | nil,
            placeholder: binary() | nil | nil,
            required: boolean(),
            step: nil | nil | number(),
            timeout_ms: integer() | nil | nil,
            value: binary() | nil | nil
          }
  end

  public_api Jido.Chat.StreamChunk do
    @function text: 1
    @spec fallback_text(String.t() | t()) :: String.t()
    @spec from_map(map()) :: t()
    @spec markdown_fallback(term()) :: String.t()
    @spec new(map() | t()) :: t()
    @spec normalize(input()) :: String.t() | t()
    @spec normalize_many([input()]) :: [String.t() | t()]
    @spec schema() :: Jido.Joi.schema()
    @spec text(String.t(), keyword() | map()) :: t()
    @spec to_map(t()) :: map()
    @struct kind: :optional, metadata: :optional, payload: :optional, text: :optional
    @type input() :: String.t() | map() | t()
    @type t() :: %Jido.Chat.StreamChunk{
            kind: :data | :markdown | :plan | :status | :step_finish | :step_start | :text | :timeline,
            metadata: map(),
            payload: any() | nil | nil,
            text: binary() | nil | nil
          }
  end
end
