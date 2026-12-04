defmodule AoC.Puzzle.Report do
  @moduledoc false
  alias AoC.CLI

  @not_refreshed "The description could not be refreshed."
  @part_two_notice "The description does not contain Part Two yet."

  def run(year, day, print_path, on_error) do
    case AoC.Puzzle.ensure_local(year, day) do
      {:ok, path} ->
        print_path.(path)
        notice_unless_part_two(path)

      {:not_refreshed, path, reason} ->
        print_path.(path)
        CLI.warn(@not_refreshed)
        CLI.warn(AoC.API.error_message(reason, :puzzle, year, day))
        notice_unless_part_two(path)

      {:error, reason} ->
        on_error.(AoC.API.error_message(reason, :puzzle, year, day))
    end
  end

  def local(year, day, print_path) do
    path = AoC.Puzzle.puzzle_path(year, day)

    case File.read(path) do
      {:ok, content} ->
        print_path.(path)

        unless AoC.Puzzle.part_two?(content) do
          CLI.warn(@not_refreshed)
          CLI.writeln(@part_two_notice)
        end

      {:error, _} ->
        :ok
    end
  end

  defp notice_unless_part_two(path) do
    unless path |> File.read!() |> AoC.Puzzle.part_two?() do
      CLI.writeln(@part_two_notice)
    end
  end
end
