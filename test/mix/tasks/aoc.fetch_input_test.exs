defmodule Mix.Tasks.Aoc.FetchInputTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Aoc.FetchInput

  @moduletag :tmp_dir

  test "the input is stored under priv/input of the current directory: prints its path",
       %{tmp_dir: tmp_dir} do
    File.cd!(tmp_dir, fn ->
      path = Path.join([File.cwd!(), "priv", "input", "2026", "day-07.inp"])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "1\n2\n")

      assert "Input 2026--7: #{path}\n" ==
               capture_io(fn -> FetchInput.run(["--year", "2026", "--day", "7"]) end)
    end)
  end
end
