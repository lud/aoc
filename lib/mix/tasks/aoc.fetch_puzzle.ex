defmodule Mix.Tasks.Aoc.FetchPuzzle do
  alias AoC.CLI
  use Mix.Task

  @shortdoc "Fetch the Advent of Code puzzle description"
  @requirements ["app.config"]

  @command CLI.year_day_command(__MODULE__)

  @moduledoc """
  This task will fetch the puzzle description into `priv/puzzles` as markdown.

  The puzzle is downloaded again until it contains its second part.

  #{CLI.format_usage(@command, format: :moduledoc)}
  """

  def run(argv) do
    CLI.init_env()

    %{options: options} = CLI.parse_or_halt!(argv, @command)
    %{year: year, day: day} = CLI.validate_options!(options)

    case AoC.Puzzle.ensure_local(year, day) do
      {:ok, path} -> IO.puts("Puzzle #{year}--#{day}: #{path}")
      {:error, reason} -> IO.puts("Error: #{CLI.errmsg(reason)}")
    end
  end
end
