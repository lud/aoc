defmodule Mix.Tasks.Aoc.Fetch do
  @moduledoc false
  use Mix.Task

  defdelegate run(argv), to: Mix.Tasks.Aoc.FetchInput
end
