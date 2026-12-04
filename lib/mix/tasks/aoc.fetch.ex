defmodule Mix.Tasks.Aoc.Fetch do
  alias AoC.CLI
  alias Mix.Tasks.Aoc.FetchInput
  use Mix.Task

  @shortdoc "Deprecated, use aoc.fetch_input"
  @requirements ["app.config"]

  @command CLI.year_day_command(__MODULE__)

  @moduledoc """
  Deprecated, use `mix aoc.fetch_input` instead.

  Downloads the puzzle input into `priv/input` and does not overwrite an
  existing input file.

  #{CLI.format_usage(@command, format: :moduledoc)}
  """

  def run(argv) do
    FetchInput.run_command(argv, @command)
  end
end
