defmodule AoC.Puzzle do
  @moduledoc false

  alias AoC.API

  @part_two_marker "--- Part Two ---"
  @block_tags ["h2", "p", "pre", "ul", "ol"]

  @spec ensure_local(pos_integer, pos_integer, keyword) :: {:ok, Path.t()} | {:error, term}
  def ensure_local(year, day, opts \\ []) do
    dir = Keyword.get_lazy(opts, :dir, fn -> Path.join([File.cwd!(), "priv", "puzzles"]) end)
    path = Path.join([dir, Integer.to_string(year), "day-#{AoC.CodeGen.pad_day(day)}.md"])

    if complete?(path) do
      {:ok, path}
    else
      download(year, day, dir, path, opts)
    end
  end

  defp complete?(path) do
    case File.read(path) do
      {:ok, content} -> String.contains?(content, @part_two_marker)
      {:error, :enoent} -> false
    end
  end

  defp download(year, day, dir, path, opts) do
    session_path = Keyword.get_lazy(opts, :session_path, &API.cookie_path/0)
    req_options = Keyword.get(opts, :req_options, [])

    with {:ok, session} <- API.read_session(session_path),
         client = API.new(session: session, req_options: req_options),
         {:ok, html} <- API.fetch_puzzle(client, year, day),
         {:ok, markdown} <- to_markdown(html),
         :ok <- ensure_gitignore(dir),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, markdown) do
      {:ok, path}
    end
  end

  defp ensure_gitignore(dir) do
    path = Path.join(dir, ".gitignore")

    if File.regular?(path) do
      :ok
    else
      with :ok <- File.mkdir_p(dir) do
        File.write(path, "*\n!.gitignore\n")
      end
    end
  end

  @spec to_markdown(binary) :: {:ok, binary} | {:error, term}
  def to_markdown(html) do
    with {:ok, document} <- Floki.parse_document(html) do
      render_articles(Floki.find(document, "article.day-desc"))
    end
  end

  defp render_articles([]), do: {:error, :no_description}

  defp render_articles(articles) do
    blocks = Enum.flat_map(articles, fn {"article", _, children} -> blocks(children) end)
    {:ok, Enum.join(blocks, "\n\n") <> "\n"}
  end

  defp blocks(nodes) do
    {blocks, inline_nodes} = Enum.reduce(nodes, {[], []}, &collect_block/2)
    Enum.reverse(flush(blocks, inline_nodes))
  end

  defp collect_block({tag, _, children} = node, {blocks, inline_nodes}) when tag in @block_tags do
    blocks = flush(blocks, inline_nodes)
    {Enum.reverse(block(node, children), blocks), []}
  end

  defp collect_block(node, {blocks, inline_nodes}) do
    {blocks, [node | inline_nodes]}
  end

  defp flush(blocks, inline_nodes) do
    case inline_nodes |> Enum.reverse() |> inline() |> String.trim() do
      "" -> blocks
      paragraph -> [paragraph | blocks]
    end
  end

  defp block({"h2", _, _}, children), do: ["## " <> String.trim(inline(children))]
  defp block({"p", _, _}, children), do: blocks(children)

  defp block({"pre", _, _}, children) do
    ["```\n" <> String.trim_trailing(Floki.text(children), "\n") <> "\n```"]
  end

  defp block({"ul", _, _}, items), do: [Enum.join(list_lines("ul", items), "\n")]
  defp block({"ol", _, _}, items), do: [Enum.join(list_lines("ol", items), "\n")]

  defp list_lines(type, items) do
    items
    |> Enum.reject(&blank_text?/1)
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {{"li", _, children}, index} ->
      {lists, content} =
        Enum.split_with(children, &match?({tag, _, _} when tag in ["ul", "ol"], &1))

      marker = if type == "ul", do: "- ", else: "#{index}. "
      nested = Enum.flat_map(lists, fn {tag, _, items} -> list_lines(tag, items) end)
      [marker <> String.trim(inline(content)) | Enum.map(nested, &("  " <> &1))]
    end)
  end

  defp blank_text?(node), do: is_binary(node) and String.trim(node) == ""

  defp inline(nodes) when is_list(nodes), do: Enum.map_join(nodes, &inline/1)
  defp inline(text) when is_binary(text), do: text
  defp inline({"em", _, children}), do: "**" <> inline(children) <> "**"
  defp inline({"code", _, children}), do: "`" <> Floki.text(children) <> "`"
  defp inline({tag, _, children}) when is_binary(tag), do: inline(children)
end
