defmodule Mix.Tasks.Aoc.FetchPuzzleTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Aoc.FetchPuzzle

  @moduletag :tmp_dir

  test "the puzzle is stored with its second part: prints the path of the puzzle file",
       %{tmp_dir: tmp_dir} do
    home = Path.join(tmp_dir, "home")
    File.mkdir_p!(home)
    with_home(home)

    File.cd!(tmp_dir, fn ->
      path = Path.join([File.cwd!(), "priv", "puzzles", "2026", "day-07.md"])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "## --- Day 7: A ---\n\nOne.\n\n## --- Part Two ---\n\nTwo.\n")

      assert run_task(["--year", "2026", "--day", "7"]) =~ path
    end)
  end

  test "no session file: prints the error's message", %{tmp_dir: tmp_dir} do
    home = Path.join(tmp_dir, "home")
    File.mkdir_p!(home)
    with_home(home)

    File.cd!(tmp_dir, fn ->
      assert run_task(["--year", "2026", "--day", "7"]) =~
               "could not read session cookie file #{home}/.adventofcode.session: " <>
                 "no such file or directory"
    end)
  end

  defp with_home(home) do
    previous = System.fetch_env!("HOME")
    System.put_env("HOME", home)
    on_exit(fn -> System.put_env("HOME", previous) end)
  end

  defp run_task(argv) do
    {{_, stdout}, stderr} = with_io(:stderr, fn -> with_io(fn -> FetchPuzzle.run(argv) end) end)
    stdout <> stderr
  end
end
