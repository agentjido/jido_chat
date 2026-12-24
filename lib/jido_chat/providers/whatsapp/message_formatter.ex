defmodule Jido.Chat.WhatsApp.MessageFormatter do
  @moduledoc """
  Prepares canonical Markdown for WhatsApp at the outbound adapter boundary.

  Only `:markdown` and `"markdown"` enable conversion. Absent, `:plain_text`,
  `:html`, and unknown formats pass through unchanged; HTML rendering is not
  supported. Sends, edits, and selected media captions use this same policy.

  Markdown is parsed with MDEx (CommonMark with GFM tables and strikethrough).
  Code content is literal; fenced code loses its language hint because WhatsApp
  has no language-aware code blocks. Tables become labeled bullet rows, and
  images become alt text plus their URL. Unknown containers retain their
  children. Parser errors, unclosed code fences, or embedded raw HTML preserve
  the entire source rather than risk dropping unsupported content. Unmatched
  inline delimiters remain literal according to the parser.
  """

  @parse_options [extension: [table: true, strikethrough: true]]

  @doc "Normalizes canonical format values without creating atoms from input."
  @spec normalize_format(term()) :: :markdown | :plain_text
  def normalize_format(format) when format in [:markdown, "markdown"], do: :markdown
  def normalize_format(_format), do: :plain_text

  @doc "Renders Markdown, or preserves source text for every other format."
  @spec render(String.t() | nil, term()) :: String.t() | nil
  def render(text, format) when is_binary(text) and format in [:markdown, "markdown"] do
    with false <- unclosed_fence?(text),
         {:ok, %MDEx.Document{nodes: nodes}} <- MDEx.parse_document(text, @parse_options),
         false <- raw_html?(nodes) do
      blocks(nodes)
    else
      _ -> text
    end
  rescue
    _ -> text
  end

  def render(text, _format), do: text

  # CommonMark closes an unterminated fence at the end of the document. Treat it
  # as malformed input instead, so a truncated message keeps its exact source.
  defp unclosed_fence?(text) do
    text
    |> String.split("\n")
    |> Enum.reduce(nil, fn line, open ->
      case Regex.run(~r/^ {0,3}(`{3,}|~{3,})/, line) do
        [_, fence] when is_nil(open) -> fence
        [_, fence] -> if close_fence?(fence, open, line), do: nil, else: open
        _ -> open
      end
    end)
    |> is_binary()
  end

  defp close_fence?(fence, open, line) do
    String.first(fence) == String.first(open) and String.length(fence) >= String.length(open) and
      String.trim(line) == fence
  end

  defp raw_html?(nodes) when is_list(nodes) do
    Enum.any?(nodes, fn
      %MDEx.HtmlBlock{} -> true
      %MDEx.HtmlInline{} -> true
      %{nodes: children} -> raw_html?(children)
      _ -> false
    end)
  end

  defp blocks(nodes), do: Enum.map_join(nodes, "\n\n", &render_node/1)
  defp inline(nodes), do: Enum.map_join(nodes, "", &render_node/1)

  defp render_node(%MDEx.Text{literal: text}), do: text
  defp render_node(%MDEx.SoftBreak{}), do: "\n"
  defp render_node(%MDEx.LineBreak{}), do: "\n"
  defp render_node(%MDEx.Strong{nodes: children}), do: "*" <> inline(children) <> "*"
  defp render_node(%MDEx.Emph{nodes: children}), do: "_" <> inline(children) <> "_"
  defp render_node(%MDEx.Strikethrough{nodes: children}), do: "~" <> inline(children) <> "~"
  defp render_node(%MDEx.Paragraph{nodes: children}), do: inline(children)
  defp render_node(%MDEx.Heading{nodes: children}), do: "*" <> inline(children) <> "*"
  defp render_node(%MDEx.Link{url: url, nodes: children}), do: link(inline(children), url)
  defp render_node(%MDEx.Image{url: url, nodes: children}), do: link(inline(children), url)

  defp render_node(%MDEx.Code{literal: content}) do
    delimiter = if String.contains?(content, "`"), do: "```", else: "`"
    delimiter <> content <> delimiter
  end

  defp render_node(%MDEx.CodeBlock{literal: content}),
    do: "```\n" <> String.replace_suffix(content, "\n", "") <> "\n```"

  defp render_node(%MDEx.List{list_type: type, start: start, nodes: items}) do
    items
    |> Enum.with_index(start || 1)
    |> Enum.map_join("\n", fn {item, index} ->
      marker = if type == :ordered, do: "#{index}. ", else: "- "
      marker <> String.replace(render_node(item), "\n", "\n" <> String.duplicate(" ", String.length(marker)))
    end)
  end

  defp render_node(%MDEx.ListItem{nodes: children}), do: Enum.map_join(children, "\n", &render_node/1)

  defp render_node(%MDEx.BlockQuote{nodes: children}) do
    children |> blocks() |> String.split("\n") |> Enum.map_join("\n", &("> " <> &1))
  end

  defp render_node(%MDEx.Table{nodes: rows}) do
    case Enum.map(rows, fn %{nodes: cells} -> Enum.map(cells, &render_node/1) end) do
      [] -> ""
      [header | rows] -> render_table(header, rows)
    end
  end

  defp render_node(%MDEx.TableCell{nodes: children}), do: inline(children)
  defp render_node(%MDEx.ThematicBreak{}), do: "---"
  defp render_node(%{nodes: children}) when is_list(children), do: inline(children)
  defp render_node(_node), do: ""

  defp link(label, url) when label == url or label == "", do: url
  defp link(label, ""), do: label
  defp link(label, url), do: label <> " (" <> url <> ")"

  defp render_table(header, []), do: Enum.join(header, " | ")

  defp render_table(header, rows) do
    Enum.map_join(rows, "\n", fn cells ->
      cells
      |> Enum.with_index()
      |> Enum.map_join("; ", fn {value, index} ->
        label = Enum.at(header, index, "")
        label = if label == "", do: "Column #{index + 1}", else: label
        label <> ": " <> value
      end)
      |> then(&("- " <> &1))
    end)
  end
end
