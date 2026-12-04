defmodule AoC.PackagingTest do
  use ExUnit.Case, async: true

  @html_parsers [:floki, :lazy_html, :fast_html, :html5ever, :meeseeks, :mochiweb]

  defp dep_opts({_name, opts}) when is_list(opts), do: opts
  defp dep_opts({_name, _requirement}), do: []
  defp dep_opts({_name, _requirement, opts}), do: opts

  defp ships_to_users?(dep) do
    opts = dep_opts(dep)
    not Keyword.has_key?(opts, :only) and Keyword.get(opts, :optional, false) != true
  end

  describe "packaging" do
    test "the HTML parser (e.g. Floki) is a dependency of mix.exs with no only: and no optional: true, so it ships to users' projects" do
      deps = Keyword.fetch!(Mix.Project.config(), :deps)
      parser_deps = Enum.filter(deps, &(elem(&1, 0) in @html_parsers))

      assert parser_deps != [],
             "expected an HTML parser among #{inspect(@html_parsers)} in the deps of mix.exs"

      assert Enum.any?(parser_deps, &ships_to_users?/1),
             "expected an HTML parser dependency with no :only and no optional: true, got: #{inspect(parser_deps)}"
    end
  end
end
