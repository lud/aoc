defmodule Mix.Tasks.Aoc.Fetch do
  alias AoC.CLI
  alias Mix.Tasks.Aoc.FetchInput
  use Mix.Task

  @shortdoc "Fetch the Advent of Code puzzle input"
  @requirements ["app.config"]

  @command CLI.year_day_command(__MODULE__)

  @moduledoc """
  This task will fetch the puzzle into `priv/inputs`.

  It will not overwrite an existing input file.

  #{CLI.format_usage(@command, format: :moduledoc)}
  """

  def run(argv) do
    FetchInput.run_command(argv, @command)
  end
end
