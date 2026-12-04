defmodule AoC.Puzzle.Markdown do
  @moduledoc false

  def from_html(page_html) do
    document = page_html |> encode_blank_text_between_tags() |> Floki.parse_document!()

    if logged_out?(document) do
      {:error, :invalid_cookie}
    else
      convert_articles(Floki.find(document, "article.day-desc"))
    end
  end

  # Floki's default parser drops whitespace-only text nodes, such as the space in
  # `</code> <em>`. Numeric entities survive parsing and are decoded back to text.
  defp encode_blank_text_between_tags(html) do
    Regex.replace(~r/(?<=>)\s+(?=<)/, html, fn blank ->
      Regex.replace(~r/\s/, blank, fn <<char>> -> "&##{char};" end)
    end)
  end

  defp logged_out?(document) do
    document |> Floki.find("header a") |> Enum.any?(&(Floki.text(&1) == "[Log In]"))
  end

  defp convert_articles([]) do
    {:error, :puzzle_description_not_found}
  end

  defp convert_articles(articles) do
    {:ok, Enum.map_join(articles, "\n\n", &article/1) <> "\n"}
  end

  defp article({_, _, children}) do
    blocks = for {_, _, _} = element <- children, do: block(element)
    Enum.join(blocks, "\n\n")
  end

  defp block({"h2", _, children}), do: "## " <> trimmed_inline(children)

  defp block({"pre", _, _} = pre) do
    "```\n" <> String.replace_suffix(Floki.text(pre), "\n", "") <> "\n```"
  end

  defp block({list, _, items}) when list in ["ul", "ol"] do
    lines = for {"li", _, children} <- items, do: list_item(children)
    Enum.join(lines, "\n")
  end

  defp block({_, _, children}), do: trimmed_inline(children)

  defp list_item(children) do
    {nested, content} =
      Enum.split_with(children, &match?({list, _, _} when list in ["ul", "ol"], &1))

    nested_lines = for list <- nested, do: "\n" <> indent(block(list))
    "- " <> trimmed_inline(content) <> Enum.join(nested_lines)
  end

  defp indent(text), do: "  " <> String.replace(text, "\n", "\n  ")

  defp trimmed_inline(nodes), do: nodes |> inline() |> String.trim()

  defp inline(nodes), do: Enum.map_join(nodes, &inline_node/1)

  defp inline_node(text) when is_binary(text), do: text
  defp inline_node({"code", _, children}), do: "`" <> inline(children) <> "`"
  defp inline_node({"em", _, children}), do: "*" <> inline(children) <> "*"
  defp inline_node({_, _, children}), do: inline(children)
  defp inline_node(_comment), do: ""
end
