defmodule Mix.Tasks.Aoc.FetchPuzzle do
  alias AoC.CLI
  alias AoC.Puzzle.Report
  use Mix.Task

  @requirements ["app.config"]

  @command CLI.year_day_command(__MODULE__)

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
