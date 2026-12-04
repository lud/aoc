defmodule Mix.Tasks.Aoc.FetchPuzzle do
  alias AoC.CLI
  alias AoC.Puzzle.Report
  use Mix.Task

  @shortdoc "Fetches the Advent of Code puzzle description"
  @requirements ["app.config"]

  @command CLI.year_day_command(__MODULE__)

  @moduledoc """
  Saves the puzzle description as Markdown into
  `priv/puzzles/<year>/day-<DD>.md` and prints its path.

  The puzzle input is fetched first, with no request when it is already local.

  A local puzzle file containing Part Two is used as is. A file without Part
  Two is downloaded again on each run, so that Part Two appears once unlocked.
  When that refresh fails, the local file is kept and a warning is printed. A
  short notice is printed when Part Two is not available yet.

  #{CLI.format_usage(@command, format: :moduledoc)}
  """

  def run(argv) do
    CLI.init_env()

    %{options: options} = CLI.parse_or_halt!(argv, @command)
    %{year: year, day: day} = CLI.validate_options!(options)

    case AoC.Input.ensure_local(year, day) do
      {:ok, _} -> fetch_puzzle(year, day)
      {:error, reason} -> CLI.halt_error(AoC.API.error_message(reason, :input, year, day))
    end
  end

  defp fetch_puzzle(year, day) do
    Report.run(year, day, &CLI.writeln(Path.relative_to_cwd(&1)), &CLI.halt_error/1)
  end
end
