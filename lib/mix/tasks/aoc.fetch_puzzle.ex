defmodule Mix.Tasks.Aoc.FetchPuzzle do
  alias AoC.CLI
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
    case AoC.Puzzle.ensure_local(year, day) do
      {:ok, path} ->
        CLI.writeln(Path.relative_to_cwd(path))
        notice_unless_part_two(path)

      {:not_refreshed, path, reason} ->
        CLI.writeln(Path.relative_to_cwd(path))
        CLI.warn("The description could not be refreshed.")
        CLI.warn(AoC.API.error_message(reason, :puzzle, year, day))
        notice_unless_part_two(path)

      {:error, reason} ->
        CLI.halt_error(AoC.API.error_message(reason, :puzzle, year, day))
    end
  end

  defp notice_unless_part_two(path) do
    unless path |> File.read!() |> AoC.Puzzle.part_two?() do
      CLI.writeln("The description does not contain Part Two yet.")
    end
  end
end
