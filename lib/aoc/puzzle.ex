defmodule AoC.Puzzle do
  @moduledoc false

  alias AoC.CodeGen
  alias AoC.Puzzle.Markdown

  def ensure_local(year, day) do
    path = puzzle_path(year, day)

    case File.read(path) do
      {:ok, content} -> refresh_unless_complete(content, year, day, path)
      {:error, :enoent} -> download(year, day, path)
    end
  end

  def part_two?(markdown) do
    Regex.match?(~r/^## --- Part Two ---$/m, markdown)
  end

  defp refresh_unless_complete(content, year, day, path) do
    if part_two?(content) do
      {:ok, path}
    else
      case download(year, day, path) do
        {:error, reason} -> {:not_refreshed, path, reason}
        success -> success
      end
    end
  end

  defp download(year, day, path) do
    with {:ok, html} <- AoC.API.fetch_puzzle(year, day),
         {:ok, markdown} <- Markdown.from_html(html),
         :ok <- AoC.Gitignore.ensure(puzzles_root()) do
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, markdown)
      {:ok, path}
    end
  end

  defp puzzles_root, do: Path.join([File.cwd!(), "priv", "puzzles"])

  defp puzzle_path(year, day) do
    Path.join([puzzles_root(), Integer.to_string(year), "day-#{CodeGen.pad_day(day)}.md"])
  end
end
