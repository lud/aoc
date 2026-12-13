defmodule Mix.Tasks.Aoc.FetchTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Aoc.Fetch
  alias Mix.Tasks.Aoc.FetchInput

  @tag :tmp_dir
  test "prints what mix aoc.fetch_input prints, and no deprecation warning",
       %{tmp_dir: tmp_dir} do
    argv = ["--year", "2026", "--day", "7"]

    File.cd!(tmp_dir, fn ->
      path = Path.join([File.cwd!(), "priv", "input", "2026", "day-07.inp"])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "1\n2\n")

      {{_, fetch_input_stdout}, _} =
        with_io(:stderr, fn -> with_io(fn -> FetchInput.run(argv) end) end)

      {{_, fetch_stdout}, fetch_stderr} =
        with_io(:stderr, fn -> with_io(fn -> Fetch.run(argv) end) end)

      assert fetch_input_stdout == fetch_stdout
      assert "" == fetch_stderr
    end)
  end

  test "is hidden from mix help: no shortdoc, no moduledoc" do
    assert nil == Mix.Task.shortdoc(Fetch)
    assert false == Mix.Task.moduledoc(Fetch)
  end
end
