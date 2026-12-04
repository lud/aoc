defmodule Mix.Tasks.Aoc.FetchInput do
  alias AoC.CLI
  use Mix.Task

  @shortdoc "Fetches the Advent of Code puzzle input"
  @requirements ["app.config"]

  @command CLI.year_day_command(__MODULE__)

  @moduledoc """
  Downloads the puzzle input into `priv/input/<year>/day-<DD>.inp` and prints
  its path.

  An existing input file is not overwritten.

  #{CLI.format_usage(@command, format: :moduledoc)}
  """

  def run(argv) do
    run_command(argv, @command)
  end

  @doc false
  def run_command(argv, command) do
    CLI.init_env()

    %{options: options} = CLI.parse_or_halt!(argv, command)
    %{year: year, day: day} = CLI.validate_options!(options)

    case AoC.Input.ensure_local(year, day) do
      {:ok, path} -> CLI.writeln(Path.relative_to_cwd(path))
      {:error, reason} -> CLI.halt_error(AoC.API.error_message(reason, :input, year, day))
    end
  end
end
