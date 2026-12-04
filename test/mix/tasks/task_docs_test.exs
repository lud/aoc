defmodule Mix.Tasks.Aoc.TaskDocsTest do
  use ExUnit.Case, async: true

  alias AoC.CLI

  defp moduledoc(module) do
    case Code.fetch_docs(module) do
      {:docs_v1, _, _, _, %{"en" => doc}, _, _} -> doc
      other -> flunk("expected #{inspect(module)} to have a @moduledoc, got: #{inspect(other)}")
    end
  end

  defp shortdoc(module) do
    case Mix.Task.shortdoc(module) do
      doc when is_binary(doc) and doc != "" -> doc
      other -> flunk("expected #{inspect(module)} to have a @shortdoc, got: #{inspect(other)}")
    end
  end

  defp year_day_usage(module) do
    module
    |> CLI.year_day_command()
    |> CLI.format_usage(format: :moduledoc)
    |> IO.iodata_to_binary()
  end

  defp description(doc) do
    doc
    |> String.split("## Synopsis", parts: 2)
    |> hd()
    |> String.trim()
  end

  describe "task documentation" do
    test "`mix aoc.fetch_puzzle` has a `@shortdoc` and a `@moduledoc` including its usage (options `--year`, `--day`)" do
      module = Mix.Tasks.Aoc.FetchPuzzle

      assert shortdoc(module) =~ ~r/puzzle/i

      doc = moduledoc(module)
      assert description(doc) != "", "expected a description before the usage"
      assert doc =~ year_day_usage(module)
      assert doc =~ "mix aoc.fetch_puzzle [options]"
      assert doc =~ "--year"
      assert doc =~ "--day"
    end

    test "`mix aoc.fetch_input` has a `@shortdoc` and a `@moduledoc` including its usage" do
      module = Mix.Tasks.Aoc.FetchInput

      assert shortdoc(module) =~ ~r/input/i

      doc = moduledoc(module)
      assert description(doc) != "", "expected a description before the usage"
      assert doc =~ year_day_usage(module)
      assert doc =~ "mix aoc.fetch_input [options]"
      assert doc =~ "--year"
      assert doc =~ "--day"
    end

    test "the `@shortdoc` and `@moduledoc` of `mix aoc.fetch` say it is deprecated in favor of `mix aoc.fetch_input`" do
      module = Mix.Tasks.Aoc.Fetch

      short = shortdoc(module)
      assert short =~ ~r/deprecated/i
      assert short =~ "aoc.fetch_input"

      doc = description(moduledoc(module))
      assert doc =~ ~r/deprecated/i
      assert doc =~ "aoc.fetch_input"
    end

    test "the `@moduledoc` of `mix aoc.create` mentions the puzzle description" do
      assert description(moduledoc(Mix.Tasks.Aoc.Create)) =~ ~r/puzzle\s+description/i
    end

    for {task, module} <- [
          {"aoc.create", Mix.Tasks.Aoc.Create},
          {"aoc.run", Mix.Tasks.Aoc.Run},
          {"aoc.fetch", Mix.Tasks.Aoc.Fetch},
          {"aoc.fetch_input", Mix.Tasks.Aoc.FetchInput}
        ] do
      @module module
      test "the docs of `#{task}` say `priv/input`, not `priv/inputs`" do
        doc = moduledoc(@module)
        short = shortdoc(@module)

        assert doc =~ "priv/input"
        refute doc =~ "priv/inputs"
        refute short =~ "priv/inputs"
      end
    end
  end
end
