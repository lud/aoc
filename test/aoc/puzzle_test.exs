defmodule AoC.PuzzleTest do
  use ExUnit.Case, async: false

  alias AoC.Puzzle
  alias AoC.Puzzle.Markdown
  alias AoC.Test.FakeHTTP

  @fixtures Path.expand("../support/fixtures/puzzle", __DIR__)

  @page_without_description """
  <!DOCTYPE html>
  <html lang="en-us">
  <body>
  <header><div><p class="user">Some User</p></div></header>
  <main>
  <p>Nothing to see here.</p>
  </main>
  </body>
  </html>
  """

  @old_part_one """
  ## --- Day 1: Old Title ---

  Old description of Part One.
  """

  setup do
    tmp_dir =
      Path.join([
        File.cwd!(),
        "tmp",
        inspect(__MODULE__),
        "#{System.unique_integer([:positive])}"
      ])

    File.rm_rf!(tmp_dir)
    File.mkdir_p!(tmp_dir)

    previous_cookie_path = Application.fetch_env!(:aoc, :cookie_path)
    previous_cwd = File.cwd!()

    cookie_path = Path.join(tmp_dir, ".adventofcode.session")
    Application.put_env(:aoc, :cookie_path, cookie_path)

    project_dir = Path.join(tmp_dir, "project")
    File.mkdir_p!(project_dir)
    File.cd!(project_dir)

    on_exit(fn ->
      File.cd!(previous_cwd)
      Application.put_env(:aoc, :cookie_path, previous_cookie_path)
      FakeHTTP.reset()
      File.rm_rf!(tmp_dir)
    end)

    %{cookie_path: cookie_path}
  end

  defp write_cookie(ctx) do
    File.write!(ctx.cookie_path, "test-session-cookie")
  end

  defp fixture(name) do
    File.read!(Path.join(@fixtures, name))
  end

  defp fixture_markdown(name) do
    {:ok, markdown} = Markdown.from_html(fixture(name))
    markdown
  end

  defp expected_path(year, day_padded) do
    Path.join([File.cwd!(), "priv", "puzzles", Integer.to_string(year), "day-#{day_padded}.md"])
  end

  defp write_local_description(content) do
    path = expected_path(2023, "01")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
    path
  end

  defp get_description(year, day) do
    {result, _output} = ExUnit.CaptureIO.with_io(fn -> Puzzle.ensure_local(year, day) end)
    result
  end

  defp assert_path(path, year, day_padded) do
    assert is_binary(path), "expected a path, got: #{inspect(path)}"
    assert Path.expand(path) == expected_path(year, day_padded)
  end

  defp assert_single_request do
    assert_received {FakeHTTP, :request, request}
    refute_received {FakeHTTP, :request, _}, "expected a single request"
    request
  end

  defp refute_request do
    refute_received {FakeHTTP, :request, _}
  end

  defp stored_descriptions do
    Path.wildcard(Path.join([File.cwd!(), "priv", "puzzles", "**", "*"]), match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.reject(&(Path.basename(&1) == ".gitignore"))
  end

  defp gitignore_lines(path) do
    path
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
  end

  @refresh_failures [
    {"on a connection error", :connection_error, :offline},
    {"on an HTTP error status", :http_error, {:http_status, 500}},
    {"on a missing cookie (no request)", :missing_cookie, :missing_cookie},
    {"on a page without article.day-desc", :no_description, :puzzle_description_not_found}
  ]

  defp stub_failure(ctx, :connection_error) do
    write_cookie(ctx)
    FakeHTTP.stub_transport_error(:econnrefused)
  end

  defp stub_failure(ctx, :http_error) do
    write_cookie(ctx)
    FakeHTTP.stub_response(500, "<html>server error</html>")
  end

  defp stub_failure(_ctx, :missing_cookie) do
    FakeHTTP.stub_response(200, fixture("both-parts.html"))
  end

  defp stub_failure(ctx, :no_description) do
    write_cookie(ctx)
    FakeHTTP.stub_response(200, @page_without_description)
  end

  defp assert_requests_for_failure(:missing_cookie), do: refute_request()
  defp assert_requests_for_failure(_), do: assert_single_request()

  describe "detecting Part Two" do
    test "a description containing the `--- Part Two ---` heading has Part Two" do
      assert Puzzle.part_two?(fixture_markdown("both-parts.html"))

      assert Puzzle.part_two?("""
             ## --- Day 3: Something ---

             First part.

             ## --- Part Two ---

             Second part.
             """)
    end

    test "a description without that heading does not have Part Two" do
      refute Puzzle.part_two?(fixture_markdown("part-one.html"))

      refute Puzzle.part_two?("""
             ## --- Day 3: Something ---

             Solve this to unlock Part Two.
             """)
    end

    test "a description written from a page with both parts is detected as having Part Two on the next run: no request is made",
         ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(200, fixture("both-parts.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_single_request()
      assert Puzzle.part_two?(File.read!(path))

      assert {:ok, ^path} = get_description(2023, 1)
      refute_request()
    end
  end

  describe "getting the puzzle description for a year and day" do
    test "the file is priv/puzzles/<year>/day-<DD>.md, day zero-padded", ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(200, fixture("part-one.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_path(path, 2023, "01")
      assert File.regular?(expected_path(2023, "01"))

      assert {:ok, path} = get_description(2015, 9)
      assert_path(path, 2015, "09")
      assert File.regular?(expected_path(2015, "09"))

      assert {:ok, path} = get_description(2024, 25)
      assert_path(path, 2024, "25")
      assert File.regular?(expected_path(2024, "25"))
    end
  end

  describe "getting the puzzle description, a local file with Part Two" do
    test "is used without any request, the cookie file is not needed" do
      content = fixture_markdown("both-parts.html")
      local = write_local_description(content)
      FakeHTTP.stub_response(200, fixture("both-parts.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_path(path, 2023, "01")
      assert File.read!(local) == content
      refute_request()
    end

    test "is used without any request when a cookie file is present", ctx do
      write_cookie(ctx)
      content = "## --- Day 1: Local ---\n\nLocal.\n\n## --- Part Two ---\n\nLocal two.\n"
      local = write_local_description(content)
      FakeHTTP.stub_response(200, fixture("both-parts.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_path(path, 2023, "01")
      assert File.read!(local) == content
      refute_request()
    end
  end

  describe "getting the puzzle description, a local file without Part Two" do
    test "is downloaded again, with one request only", ctx do
      write_cookie(ctx)
      write_local_description(fixture_markdown("part-one.html"))
      FakeHTTP.stub_response(200, fixture("part-one.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_path(path, 2023, "01")

      request = assert_single_request()
      assert request.url == "https://adventofcode.com/2023/day/1"
    end

    test "is replaced with the new description when the download succeeds, Part Two included once unlocked",
         ctx do
      write_cookie(ctx)
      local = write_local_description(fixture_markdown("part-one.html"))
      FakeHTTP.stub_response(200, fixture("both-parts.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_path(path, 2023, "01")
      assert File.read!(local) == fixture_markdown("both-parts.html")
      assert File.read!(local) =~ "## --- Part Two ---"
    end

    test "is replaced with the new description when the download succeeds, still with Part One only",
         ctx do
      write_cookie(ctx)
      local = write_local_description(@old_part_one)
      FakeHTTP.stub_response(200, fixture("part-one.html"))

      assert {:ok, _path} = get_description(2023, 1)
      assert File.read!(local) == fixture_markdown("part-one.html")
    end

    for {situation, failure, reason} <- @refresh_failures do
      test "is kept unchanged when the download fails, and the result gives its path and the reason it could not be refreshed: #{situation}",
           ctx do
        local = write_local_description(@old_part_one)
        stub_failure(ctx, unquote(failure))

        assert {:not_refreshed, path, unquote(Macro.escape(reason))} = get_description(2023, 1)
        assert_path(path, 2023, "01")
        assert File.read!(local) == @old_part_one
        assert stored_descriptions() == [local]
        assert_requests_for_failure(unquote(failure))
      end
    end

    for page <- ["logged-out-part-one.html", "logged-out-both-parts.html"] do
      test "is kept unchanged when the download fails, and the result gives its path and the reason it could not be refreshed: on a logged-out page (:invalid_cookie), nothing from that page is written (#{page})",
           ctx do
        write_cookie(ctx)
        local = write_local_description(@old_part_one)
        FakeHTTP.stub_response(200, fixture(unquote(page)))

        assert {:not_refreshed, path, :invalid_cookie} = get_description(2023, 1)
        assert_path(path, 2023, "01")
        assert File.read!(local) == @old_part_one
        assert stored_descriptions() == [local]
        assert_single_request()
      end
    end
  end

  describe "getting the puzzle description, no local file" do
    test "the description is downloaded and written, and the path returned", ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(200, fixture("part-one.html"))

      assert {:ok, path} = get_description(2023, 1)
      assert_path(path, 2023, "01")
      assert File.read!(expected_path(2023, "01")) == fixture_markdown("part-one.html")

      request = assert_single_request()
      assert request.url == "https://adventofcode.com/2023/day/1"
    end

    for {situation, failure, reason} <- @refresh_failures do
      test "a failed download returns the error and writes no file: #{situation}", ctx do
        stub_failure(ctx, unquote(failure))

        assert {:error, unquote(Macro.escape(reason))} = get_description(2023, 1)
        refute File.exists?(expected_path(2023, "01"))
        assert stored_descriptions() == []
        assert_requests_for_failure(unquote(failure))
      end
    end

    for page <- ["logged-out-part-one.html", "logged-out-both-parts.html"] do
      test "a logged-out page returns {:error, :invalid_cookie} and writes no file, even with Part One shown (#{page})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(200, fixture(unquote(page)))

        assert {:error, :invalid_cookie} = get_description(2023, 1)
        refute File.exists?(expected_path(2023, "01"))
        assert stored_descriptions() == []
        assert_single_request()
      end
    end
  end

  describe "the gitignore files of the priv directories" do
    test "writing a description creates priv/puzzles/.gitignore with * and !.gitignore when missing",
         ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(200, fixture("part-one.html"))

      assert {:ok, _path} = get_description(2023, 1)

      gitignore = Path.join([File.cwd!(), "priv", "puzzles", ".gitignore"])
      assert gitignore_lines(gitignore) == ["*", "!.gitignore"]
    end

    test "an existing priv/puzzles/.gitignore is not overwritten", ctx do
      write_cookie(ctx)
      gitignore = Path.join([File.cwd!(), "priv", "puzzles", ".gitignore"])
      File.mkdir_p!(Path.dirname(gitignore))
      File.write!(gitignore, "# my own rules\n*.md\n")
      FakeHTTP.stub_response(200, fixture("part-one.html"))

      assert {:ok, _path} = get_description(2023, 1)

      assert File.read!(gitignore) == "# my own rules\n*.md\n"
    end

    test "downloading an input still creates priv/input/.gitignore with * and !.gitignore when missing",
         ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(200, "1\n2\n3\n")

      {result, _output} = ExUnit.CaptureIO.with_io(fn -> AoC.Input.ensure_local(2023, 1) end)
      assert {:ok, _path} = result

      gitignore = Path.join([File.cwd!(), "priv", "input", ".gitignore"])
      assert gitignore_lines(gitignore) == ["*", "!.gitignore"]
    end
  end
end
