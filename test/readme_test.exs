if not Code.ensure_loaded?(AoC.DocGen.Generator) do
  Code.require_file("../dev/doc_gen/generator.ex", __DIR__)
end

defmodule AoC.ReadmeTest do
  use ExUnit.Case, async: true

  @readme_path Path.expand("../README.md", __DIR__)

  defp readme do
    File.read!(@readme_path)
  end

  defp readmix do
    Readmix.new(generators: %{aoc: AoC.DocGen.Generator}, backup?: false)
  end

  defp render_task_doc(task) do
    source = """
    <!-- rdmx aoc:task_doc task:"#{task}" -->
    <!-- rdmx /aoc:task_doc -->
    """

    assert {:ok, rendered} = Readmix.transform_string(readmix(), source)
    rendered
  end

  defp paragraphs(text) do
    text
    |> String.split(~r/\n\s*\n/)
    |> Enum.map(&String.replace(&1, ~r/\s+/, " "))
  end

  defp assert_readme(readme, pattern) do
    assert matches?(readme, pattern), "expected README.md to contain #{inspect(pattern)}"
  end

  defp refute_readme(readme, pattern) do
    refute matches?(readme, pattern), "expected README.md not to contain #{inspect(pattern)}"
  end

  defp matches?(text, %Regex{} = pattern), do: Regex.match?(pattern, text)
  defp matches?(text, pattern) when is_binary(pattern), do: String.contains?(text, pattern)

  defp quickstart do
    [_, after_heading] = String.split(readme(), "\n## Quickstart Guide\n", parts: 2)
    [section | _] = String.split(after_heading, "\n## ", parts: 2)
    section
  end

  describe "README" do
    for task <- ["aoc.fetch_puzzle", "aoc.fetch_input"] do
      @task task
      test "the generator (`dev/doc_gen/generator.ex`) renders `#{task}`, with its usage" do
        rendered = render_task_doc(@task)

        assert rendered =~ "### mix #{@task}\n"
        assert rendered =~ "#### Usage"
        assert rendered =~ "mix #{@task} [options]"
        assert rendered =~ "#### Options"
        assert rendered =~ "--year"
        assert rendered =~ "--day"
      end

      test "`README.md` has an `rdmx aoc:task_doc` block and a table-of-contents entry for `#{task}`" do
        readme = readme()
        anchor = "mix-" <> String.replace(@task, ".", "")

        assert_readme(readme, ~s(<!-- rdmx aoc:task_doc task:"#{@task}" -->))
        assert_readme(readme, "\n### mix #{@task}\n")

        assert_readme(
          readme,
          ~r/^\s*- \[mix #{Regex.escape(@task)}\]\(##{Regex.escape(anchor)}\)$/m
        )
      end
    end

    test "`README.md` has no `aoc.fetch` task section and no `aoc.fetch` table-of-contents entry, and one line says `aoc.fetch` is still available as a deprecated alias of `aoc.fetch_input`" do
      readme = readme()

      refute_readme(readme, ~s(<!-- rdmx aoc:task_doc task:"aoc.fetch" -->))
      refute_readme(readme, ~r/^#+ .*mix aoc\.fetch\b/m)
      refute_readme(readme, "[mix aoc.fetch]")
      refute_readme(readme, "(#mix-aocfetch)")

      assert Enum.any?(paragraphs(readme), fn paragraph ->
               paragraph =~ ~r/aoc\.fetch\b/ and paragraph =~ ~r/deprecated/i and
                 paragraph =~ "aoc.fetch_input"
             end),
             "expected a line saying `aoc.fetch` is a deprecated alias of `aoc.fetch_input`"
    end

    test "the Quickstart says `mix aoc.create` also downloads the puzzle description, and points to `priv/puzzles/2023/day-01.md` next to `priv/input/2023/day-01.inp`" do
      quickstart = quickstart()
      paragraphs = paragraphs(quickstart)

      assert Enum.any?(paragraphs, fn paragraph ->
               paragraph =~ "mix aoc.create" and paragraph =~ ~r/puzzle description/i
             end),
             "expected a Quickstart paragraph saying `mix aoc.create` downloads the puzzle description"

      assert Enum.any?(paragraphs, fn paragraph ->
               paragraph =~ "priv/puzzles/2023/day-01.md" and
                 paragraph =~ "priv/input/2023/day-01.inp"
             end),
             "expected a Quickstart paragraph pointing to `priv/puzzles/2023/day-01.md` next to `priv/input/2023/day-01.inp`"
    end

    test "the Quickstart and TL;DR do not mention `mix aoc.fetch`" do
      refute matches?(quickstart(), ~r/mix aoc\.fetch\b/),
             "expected the Quickstart not to mention `mix aoc.fetch`"
    end

    test "`README.md` says `priv/input`, never `priv/inputs`" do
      readme = readme()

      assert_readme(readme, "priv/input")
      refute_readme(readme, "priv/inputs")
    end

    test "`mix rdmx.update README.md` leaves `README.md` unchanged (it is up to date)" do
      readme = readme()

      assert {:ok, updated} =
               Readmix.transform_string(readmix(), readme, source_path: @readme_path)

      assert updated == readme,
             "README.md is not up to date, run `mix rdmx.update README.md`"
    end
  end
end
