defmodule Mix.Tasks.Aoc.FetchPuzzleTest do
  use ExUnit.Case, async: false

  alias AoC.Puzzle.Markdown
  alias AoC.Test.CLITask
  alias AoC.Test.FakeHTTP

  @task Mix.Tasks.Aoc.FetchPuzzle
  @argv ["-y", "2023", "-d", "1"]
  @year 2023
  @day 1
  @input_url "https://adventofcode.com/2023/day/1/input"
  @puzzle_url "https://adventofcode.com/2023/day/1"
  @relative_puzzle_path "priv/puzzles/2023/day-01.md"
  @input_content "1\n2\n3\n"
  @body_marker "secret-body-marker"
  @part_two_notice ~r/part (two|2)/i
  @fixtures Path.expand("../../support/fixtures/puzzle", __DIR__)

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

  @input_failures [
    {"a connection error", :connection_error},
    {"an HTTP error status (404)", {:http_error, 404}},
    {"an HTTP error status (500)", {:http_error, 500}},
    {"a missing cookie", :missing_cookie},
    {"an unreadable cookie file", :unreadable_cookie},
    {"an exception raised by the HTTP layer", :exception}
  ]

  @refresh_failures [
    {"a connection error", :connection_error},
    {"an HTTP error status (404)", {:http_error, 404}},
    {"an HTTP error status (500)", {:http_error, 500}},
    {"a missing cookie", :missing_cookie},
    {"an invalid cookie", :invalid_cookie},
    {"an unreadable cookie file", :unreadable_cookie},
    {"an exception raised by the HTTP layer", :exception}
  ]

  @puzzle_failures [
    {"a connection error", :connection_error},
    {"an HTTP error status (404)", {:http_error, 404}},
    {"an HTTP error status (500)", {:http_error, 500}},
    {"a missing cookie", :missing_cookie},
    {"an invalid cookie", :invalid_cookie},
    {"a description not found", :description_not_found},
    {"an unreadable cookie file", :unreadable_cookie},
    {"an exception raised by the HTTP layer", :exception}
  ]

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
    previous_shell = CLITask.setup_shell()

    cookie_path = Path.join(tmp_dir, ".adventofcode.session")
    Application.put_env(:aoc, :cookie_path, cookie_path)

    project_dir = Path.join(tmp_dir, "project")
    File.mkdir_p!(project_dir)
    File.cd!(project_dir)

    on_exit(fn ->
      File.cd!(previous_cwd)
      CLITask.restore_shell(previous_shell)
      CLITask.new_command_session()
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

  defp input_path(year, day_padded) do
    Path.join([File.cwd!(), "priv", "input", Integer.to_string(year), "day-#{day_padded}.inp"])
  end

  defp puzzle_path(year, day_padded) do
    Path.join([File.cwd!(), "priv", "puzzles", Integer.to_string(year), "day-#{day_padded}.md"])
  end

  defp relative_puzzle_path(year, day_padded) do
    Path.join(["priv", "puzzles", Integer.to_string(year), "day-#{day_padded}.md"])
  end

  defp write_local_input do
    path = input_path(2023, "01")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "local input\n")
    path
  end

  defp write_local_description(content) do
    path = puzzle_path(2023, "01")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
    path
  end

  defp write_part_one_description do
    write_local_description(fixture_markdown("part-one.html"))
  end

  defp write_part_two_description do
    write_local_description(fixture_markdown("both-parts.html"))
  end

  defp stub_routes(routes) do
    FakeHTTP.stub(fn request ->
      url = URI.to_string(request.url)
      kind = if String.ends_with?(url, "/input"), do: :input, else: :puzzle
      respond(Keyword.fetch!(routes, kind))
    end)
  end

  defp respond({:ok, body}), do: Req.Response.new(status: 200, body: body)

  defp respond({:status, status}),
    do: Req.Response.new(status: status, body: "<html><body>#{@body_marker}</body></html>")

  defp respond({:transport, reason}), do: Req.TransportError.exception(reason: reason)
  defp respond(:raise), do: raise("boom in the HTTP layer")
  defp respond(fun) when is_function(fun, 0), do: fun.()

  defp stub_success(puzzle_fixture \\ "part-one.html") do
    stub_routes(input: {:ok, @input_content}, puzzle: {:ok, fixture(puzzle_fixture)})
  end

  defp set_defaults(argv) do
    result = CLITask.run(Mix.Tasks.Aoc.Set, argv)
    assert_no_crash(result)
    assert result.status == 0
  end

  defp requests do
    receive do
      {FakeHTTP, :request, request} -> [request | requests()]
    after
      0 -> []
    end
  end

  defp request_urls do
    Enum.map(requests(), & &1.url)
  end

  defp assert_no_crash(result) do
    assert result.raised == nil, "uncaught exception:\n\n#{result.raised}"
  end

  defp assert_success(result) do
    assert_no_crash(result)
    assert result.status == 0, "expected exit status 0, got: #{inspect(result.status)}"
  end

  defp assert_prints_description_path(result, year \\ 2023, day_padded \\ "01") do
    assert result.output =~ relative_puzzle_path(year, day_padded),
           "expected the output to contain the description path, got:\n\n#{result.output}"
  end

  defp refute_prints_description_path(result) do
    refute result.output =~ "priv/puzzles",
           "expected the output not to contain the description path, got:\n\n#{result.output}"
  end

  defp assert_part_two_notice(result) do
    assert result.output =~ @part_two_notice,
           "expected a notice that the description does not contain Part Two yet, got:\n\n#{result.output}"
  end

  defp refute_part_two_notice(result) do
    refute result.output =~ @part_two_notice,
           "expected no Part Two notice, got:\n\n#{result.output}"
  end

  defp refute_input_output(result) do
    output = result.output

    refute output =~ "priv/input", "the input path is printed:\n\n#{output}"
    refute output =~ ".inp", "the input path is printed:\n\n#{output}"
    refute output =~ @input_url, "the input URL is printed:\n\n#{output}"
    refute output =~ "/input", "the input URL is printed:\n\n#{output}"
    refute output =~ ~r/fetching.*input/i, "a Fetching log for the input is printed:\n\n#{output}"
    refute output =~ ~r/writing input/i, "a Writing input log is printed:\n\n#{output}"
  end

  defp assert_only_allowed_lines(result, opts \\ []) do
    notice? = Keyword.get(opts, :notice, false)

    unexpected =
      result.output
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(fn line ->
        line == "" or
          String.contains?(line, @relative_puzzle_path) or
          String.starts_with?(line, "Using default ") or
          (String.contains?(line, @puzzle_url) and not String.contains?(line, "/input")) or
          (notice? and line =~ @part_two_notice)
      end)

    assert unexpected == [],
           "expected only the description path, the `mix aoc.set` default warnings and a progress line naming the puzzle URL, got unexpected lines:\n\n#{Enum.join(unexpected, "\n")}\n\nfull output:\n\n#{result.output}"
  end

  defp assert_halt_error(result, message) do
    assert_no_crash(result)

    assert is_integer(result.status) and result.status != 0,
           "expected a non-zero exit status, got: #{inspect(result.status)}"

    errors = for {:error, text} <- result.shell, do: text

    assert Enum.any?(errors, &String.contains?(&1, message)),
           "expected an error through CLI.halt_error/1 containing:\n\n#{message}\n\ngot errors: #{inspect(errors)}\n\noutput:\n\n#{result.output}"
  end

  defp refute_crash_output(result, reason) do
    output = result.output

    refute output =~ ~r/\*\* \(/, "a stacktrace or exception banner is shown:\n\n#{output}"
    refute output =~ ~r/\.exs?:\d+/, "a stacktrace is shown:\n\n#{output}"
    refute output =~ ~r/stacktrace/i, "a stacktrace is shown:\n\n#{output}"
    refute String.contains?(output, inspect(reason)), "the error term is inspected:\n\n#{output}"

    refute String.contains?(output, inspect({:error, reason})),
           "the error term is inspected:\n\n#{output}"

    refute output =~ ~r/\{:\w/, "an inspected tuple is shown:\n\n#{output}"
    refute output =~ ~r/%[A-Z][\w.]*\{/, "an inspected struct is shown:\n\n#{output}"
    refute output =~ ~r/(^|[\s(\[{,]):[a-z_]+/, "an inspected atom is shown:\n\n#{output}"
    refute output =~ @body_marker, "the response body is shown:\n\n#{output}"
  end

  defp arrange_input_failure(ctx, :connection_error) do
    write_cookie(ctx)
    stub_routes(input: {:transport, :econnrefused}, puzzle: {:ok, fixture("both-parts.html")})
  end

  defp arrange_input_failure(ctx, {:http_error, status}) do
    write_cookie(ctx)
    stub_routes(input: {:status, status}, puzzle: {:ok, fixture("both-parts.html")})
  end

  defp arrange_input_failure(_ctx, :missing_cookie) do
    stub_success("both-parts.html")
  end

  defp arrange_input_failure(ctx, :unreadable_cookie) do
    File.mkdir_p!(ctx.cookie_path)
    stub_success("both-parts.html")
  end

  defp arrange_input_failure(ctx, :exception) do
    write_cookie(ctx)
    stub_routes(input: :raise, puzzle: {:ok, fixture("both-parts.html")})
  end

  defp expected_input_failure do
    assert {:error, reason} = AoC.API.fetch_input(@year, @day)
    _ = requests()
    {reason, AoC.API.error_message(reason, :input, @year, @day)}
  end

  defp arrange_puzzle_failure(ctx, :connection_error) do
    write_cookie(ctx)
    stub_routes(input: {:ok, @input_content}, puzzle: {:transport, :econnrefused})
  end

  defp arrange_puzzle_failure(ctx, {:http_error, status}) do
    write_cookie(ctx)
    stub_routes(input: {:ok, @input_content}, puzzle: {:status, status})
  end

  defp arrange_puzzle_failure(_ctx, :missing_cookie) do
    stub_success("both-parts.html")
  end

  defp arrange_puzzle_failure(ctx, :invalid_cookie) do
    write_cookie(ctx)

    stub_routes(
      input: {:ok, @input_content},
      puzzle: {:ok, fixture("logged-out-part-one.html")}
    )
  end

  defp arrange_puzzle_failure(ctx, :description_not_found) do
    write_cookie(ctx)
    stub_routes(input: {:ok, @input_content}, puzzle: {:ok, @page_without_description})
  end

  defp arrange_puzzle_failure(ctx, :unreadable_cookie) do
    File.mkdir_p!(ctx.cookie_path)
    stub_success("both-parts.html")
  end

  defp arrange_puzzle_failure(ctx, :exception) do
    write_cookie(ctx)
    stub_routes(input: {:ok, @input_content}, puzzle: :raise)
  end

  defp expected_refresh_failure do
    assert {:not_refreshed, _path, reason} = AoC.Puzzle.ensure_local(@year, @day)
    _ = requests()
    {reason, AoC.API.error_message(reason, :puzzle, @year, @day)}
  end

  defp expected_puzzle_failure do
    assert {:error, reason} = AoC.Puzzle.ensure_local(@year, @day)
    _ = requests()
    refute File.exists?(puzzle_path(2023, "01"))
    {reason, AoC.API.error_message(reason, :puzzle, @year, @day)}
  end

  describe "`mix aoc.fetch_puzzle`" do
    test "takes --year and --day", ctx do
      write_cookie(ctx)
      stub_success()

      result = CLITask.run(@task, ["--year", "2023", "--day", "5"])

      assert_success(result)

      assert request_urls() == [
               "https://adventofcode.com/2023/day/5/input",
               "https://adventofcode.com/2023/day/5"
             ]

      assert File.regular?(puzzle_path(2023, "05"))
      assert_prints_description_path(result, 2023, "05")
    end

    test "takes -y and -d", ctx do
      write_cookie(ctx)
      stub_success()

      result = CLITask.run(@task, ["-y", "2022", "-d", "12"])

      assert_success(result)

      assert request_urls() == [
               "https://adventofcode.com/2022/day/12/input",
               "https://adventofcode.com/2022/day/12"
             ]

      assert File.regular?(puzzle_path(2022, "12"))
      assert_prints_description_path(result, 2022, "12")
    end

    test "defaults --year and --day to the values set with `mix aoc.set`", ctx do
      set_defaults(["-y", "2023", "-d", "5"])
      write_cookie(ctx)
      stub_success()

      result = CLITask.run(@task, [])

      assert_success(result)

      assert request_urls() == [
               "https://adventofcode.com/2023/day/5/input",
               "https://adventofcode.com/2023/day/5"
             ]

      assert File.regular?(puzzle_path(2023, "05"))
      assert_prints_description_path(result, 2023, "05")
    end

    test "uses the `mix aoc.set` default only for the option not given", ctx do
      set_defaults(["-y", "2023", "-d", "5"])
      write_cookie(ctx)
      stub_success()

      assert_success(CLITask.run(@task, ["-d", "7"]))

      assert request_urls() == [
               "https://adventofcode.com/2023/day/7/input",
               "https://adventofcode.com/2023/day/7"
             ]

      assert File.regular?(puzzle_path(2023, "07"))

      assert_success(CLITask.run(@task, ["--year", "2022"]))

      assert request_urls() == [
               "https://adventofcode.com/2022/day/5/input",
               "https://adventofcode.com/2022/day/5"
             ]

      assert File.regular?(puzzle_path(2022, "05"))
    end

    test "--help prints the usage", ctx do
      write_cookie(ctx)
      stub_success()

      result = CLITask.run(@task, ["--help"])

      assert_success(result)
      assert result.output =~ "mix aoc.fetch_puzzle [options]"
      assert result.output =~ "--year"
      assert result.output =~ ~r/(^|\s)-y\b/
      assert result.output =~ "--day"
      assert result.output =~ ~r/(^|\s)-d\b/
      assert result.output =~ "--help"
      assert [] == requests()
      refute File.exists?(Path.join(File.cwd!(), "priv"))
    end

    test "with the input local and a description file with Part Two, makes no request, needs no cookie file, and prints the description path" do
      write_local_input()
      content = fixture_markdown("both-parts.html")
      path = write_local_description(content)
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert [] == requests()
      assert File.read!(path) == content
      assert_prints_description_path(result)
      refute result.output =~ ~r/cookie/i
      refute_input_output(result)
      assert_only_allowed_lines(result)
    end

    test "with the input local and a description file with Part Two, makes no request even with a cookie file, and prints the description path",
         ctx do
      write_cookie(ctx)
      write_local_input()
      content = fixture_markdown("both-parts.html")
      path = write_local_description(content)
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert [] == requests()
      assert File.read!(path) == content
      assert_prints_description_path(result)
      refute_input_output(result)
      assert_only_allowed_lines(result)
    end

    test "on success with no local input and a description file with Part Two, nothing about the input is printed and the output shows the description path",
         ctx do
      write_cookie(ctx)
      write_part_two_description()
      stub_success("part-one.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@input_url]
      assert File.read!(input_path(2023, "01")) == @input_content
      refute_input_output(result)
      assert_prints_description_path(result)
      assert_only_allowed_lines(result)
    end

    test "on success, nothing about the input is printed and the output shows the description path",
         ctx do
      write_cookie(ctx)
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@input_url, @puzzle_url]
      refute_input_output(result)
      assert_prints_description_path(result)
      assert_only_allowed_lines(result)
    end

    test "on success with the defaults of `mix aoc.set`, nothing about the input is printed and the output shows the description path",
         ctx do
      set_defaults(["-y", "2023", "-d", "1"])
      write_cookie(ctx)
      stub_success("both-parts.html")

      result = CLITask.run(@task, [])

      assert_success(result)
      assert request_urls() == [@input_url, @puzzle_url]
      refute_input_output(result)
      assert_prints_description_path(result)
      assert_only_allowed_lines(result)
    end

    test "on success with the input already local, nothing about the input is printed and the output shows the description path",
         ctx do
      write_cookie(ctx)
      write_local_input()
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@puzzle_url]
      refute_input_output(result)
      assert_prints_description_path(result)
      assert_only_allowed_lines(result)
    end

    test "on success with the Part Two notice due, nothing about the input is printed and the output shows the description path and the notice",
         ctx do
      write_cookie(ctx)
      stub_success("part-one.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@input_url, @puzzle_url]
      refute_input_output(result)
      assert_prints_description_path(result)
      assert_part_two_notice(result)
      assert_only_allowed_lines(result, notice: true)
    end

    test "prints no such notice when the file contains Part Two, after a download", ctx do
      write_cookie(ctx)
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert_prints_description_path(result)
      refute_part_two_notice(result)
    end

    test "prints no such notice when the file contains Part Two, with a local file" do
      write_local_input()
      write_part_two_description()
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert [] == requests()
      assert_prints_description_path(result)
      refute_part_two_notice(result)
    end

    test "prints no such notice when the file contains Part Two, with a local file and a cookie file",
         ctx do
      write_cookie(ctx)
      write_local_input()
      write_part_two_description()
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert [] == requests()
      assert_prints_description_path(result)
      refute_part_two_notice(result)
    end
  end

  describe "`mix aoc.fetch_puzzle`, prints a short notice when the description file does not contain Part Two yet" do
    test "after a download", ctx do
      write_cookie(ctx)
      write_local_input()
      stub_success("part-one.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@puzzle_url]
      assert File.read!(puzzle_path(2023, "01")) == fixture_markdown("part-one.html")
      assert_prints_description_path(result)
      assert_part_two_notice(result)
    end

    test "after a download that replaced a local file without Part Two", ctx do
      write_cookie(ctx)
      write_local_input()
      write_local_description("## --- Day 1: Old ---\n\nOld description.\n")
      stub_success("part-one.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@puzzle_url]
      assert File.read!(puzzle_path(2023, "01")) == fixture_markdown("part-one.html")
      assert_prints_description_path(result)
      assert_part_two_notice(result)
    end

    test "after a failed refresh that kept the local file", ctx do
      write_cookie(ctx)
      write_local_input()
      path = write_part_one_description()
      stub_routes(input: {:ok, @input_content}, puzzle: {:transport, :econnrefused})

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@puzzle_url]
      assert File.read!(path) == fixture_markdown("part-one.html")
      assert_prints_description_path(result)
      assert_part_two_notice(result)
    end
  end

  describe "`mix aoc.fetch_puzzle`, order of requests" do
    test "with the input already local, no input request is made", ctx do
      write_cookie(ctx)
      input = write_local_input()
      stub_success()

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@puzzle_url]
      assert File.read!(input) == "local input\n"
      assert File.regular?(puzzle_path(2023, "01"))
    end

    test "with no local input and no description file, the input is downloaded first, then the puzzle is requested",
         ctx do
      write_cookie(ctx)
      stub_success()

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@input_url, @puzzle_url]
      assert File.read!(input_path(2023, "01")) == @input_content
      assert File.read!(puzzle_path(2023, "01")) == fixture_markdown("part-one.html")
    end

    test "with no local input and a description file without Part Two, the input is downloaded first, then the puzzle is requested",
         ctx do
      write_cookie(ctx)
      write_local_description("## --- Day 1: Old ---\n\nOld description.\n")
      stub_success("both-parts.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@input_url, @puzzle_url]
      assert File.read!(input_path(2023, "01")) == @input_content
      assert File.read!(puzzle_path(2023, "01")) == fixture_markdown("both-parts.html")
    end

    test "with no local input and a description file with Part Two, the input is downloaded (one request), the puzzle is not requested, and the description path is printed",
         ctx do
      write_cookie(ctx)
      path = write_part_two_description()
      stub_success("part-one.html")

      result = CLITask.run(@task, @argv)

      assert_success(result)
      assert request_urls() == [@input_url]
      assert File.read!(input_path(2023, "01")) == @input_content
      assert File.read!(path) == fixture_markdown("both-parts.html")
      assert_prints_description_path(result)
    end

    test "with no local input, the downloaded input is written to priv/input/<year>/day-<DD>.inp, and a second run makes no input request",
         ctx do
      write_cookie(ctx)
      stub_success("part-one.html")

      assert_success(CLITask.run(@task, @argv))
      assert request_urls() == [@input_url, @puzzle_url]
      assert File.read!(input_path(2023, "01")) == @input_content

      assert_success(CLITask.run(@task, @argv))
      assert request_urls() == [@puzzle_url]
      assert File.read!(input_path(2023, "01")) == @input_content
    end

    test "with no local input, the downloaded input is written with the day zero-padded", ctx do
      write_cookie(ctx)
      stub_success("part-one.html")

      assert_success(CLITask.run(@task, ["-y", "2015", "-d", "9"]))
      assert File.read!(input_path(2015, "09")) == @input_content
      assert File.regular?(puzzle_path(2015, "09"))
    end

    test "requests are sequential: the puzzle request starts after the input request has returned",
         ctx do
      write_cookie(ctx)
      test_pid = self()
      input_file = input_path(2023, "01")

      stub_routes(
        input: fn ->
          send(test_pid, {:event, :input_started})
          Process.sleep(100)
          send(test_pid, {:event, :input_returned})
          Req.Response.new(status: 200, body: @input_content)
        end,
        puzzle: fn ->
          send(test_pid, {:event, {:puzzle_started, input_available: File.regular?(input_file)}})
          Req.Response.new(status: 200, body: fixture("part-one.html"))
        end
      )

      result = CLITask.run(@task, @argv)

      assert_success(result)

      events =
        Stream.repeatedly(fn ->
          receive do
            {:event, event} -> event
          after
            0 -> nil
          end
        end)
        |> Enum.take_while(&(&1 != nil))

      assert events == [
               :input_started,
               :input_returned,
               {:puzzle_started, input_available: true}
             ]
    end
  end

  for {failure_name, failure} <- @input_failures do
    describe "`mix aoc.fetch_puzzle`, order of requests, when getting the input fails, on #{failure_name}" do
      @describetag failure: failure

      test "the puzzle is not requested and the input's explicit message goes through CLI.halt_error/1 (non-zero exit)",
           ctx do
        arrange_input_failure(ctx, ctx.failure)
        {_reason, message} = expected_input_failure()

        result = CLITask.run(@task, @argv)

        assert_halt_error(result, message)
        refute @puzzle_url in request_urls()
        refute File.exists?(puzzle_path(2023, "01"))
        refute File.exists?(input_path(2023, "01"))
      end

      test "the puzzle is not requested, even when a puzzle file without Part Two is local, and the local description path is not printed",
           ctx do
        path = write_part_one_description()
        arrange_input_failure(ctx, ctx.failure)
        {_reason, message} = expected_input_failure()

        result = CLITask.run(@task, @argv)

        assert_halt_error(result, message)
        refute @puzzle_url in request_urls()
        refute_prints_description_path(result)
        assert File.read!(path) == fixture_markdown("part-one.html")
      end

      test "the puzzle is not requested, even when a puzzle file with Part Two is local, and the local description path is not printed",
           ctx do
        path = write_part_two_description()
        arrange_input_failure(ctx, ctx.failure)
        {_reason, message} = expected_input_failure()

        result = CLITask.run(@task, @argv)

        assert_halt_error(result, message)
        refute @puzzle_url in request_urls()
        refute_prints_description_path(result)
        assert File.read!(path) == fixture_markdown("both-parts.html")
      end

      test "no stacktrace, no uncaught exception and no `inspect` of the error term is shown",
           ctx do
        arrange_input_failure(ctx, ctx.failure)
        {reason, _message} = expected_input_failure()

        result = CLITask.run(@task, @argv)

        assert_no_crash(result)
        refute_crash_output(result, reason)
      end

      test "no stacktrace, no uncaught exception and no `inspect` of the error term is shown, with a local puzzle file",
           ctx do
        write_part_one_description()
        arrange_input_failure(ctx, ctx.failure)
        {reason, _message} = expected_input_failure()

        result = CLITask.run(@task, @argv)

        assert_no_crash(result)
        refute_crash_output(result, reason)
      end
    end
  end

  for {failure_name, failure} <- @refresh_failures do
    describe "`mix aoc.fetch_puzzle`, with a local file but a failed refresh, on #{failure_name}" do
      @describetag failure: failure

      test "prints the path, a warning that it could not be refreshed, and the reason's explicit message, and exits with status 0",
           ctx do
        write_local_input()
        path = write_part_one_description()
        arrange_puzzle_failure(ctx, ctx.failure)
        {_reason, message} = expected_refresh_failure()

        result = CLITask.run(@task, @argv)

        assert_success(result)
        assert_prints_description_path(result)

        assert result.output =~
                 ~r/(could not|couldn't|cannot|can't|failed to|unable to)( be)? refresh|not (be )?refreshed|refresh(ing)? failed/i,
               "expected a warning that the description could not be refreshed, got:\n\n#{result.output}"

        assert String.contains?(result.output, message),
               "expected the explicit message:\n\n#{message}\n\ngot:\n\n#{result.output}"

        assert File.read!(path) == fixture_markdown("part-one.html")
        refute @input_url in request_urls()
      end

      test "prints the Part Two notice", ctx do
        write_local_input()
        write_part_one_description()
        arrange_puzzle_failure(ctx, ctx.failure)
        _ = expected_refresh_failure()

        result = CLITask.run(@task, @argv)

        assert_success(result)
        assert_part_two_notice(result)
      end

      test "no stacktrace, no uncaught exception and no `inspect` of the error term is shown",
           ctx do
        write_local_input()
        write_part_one_description()
        arrange_puzzle_failure(ctx, ctx.failure)
        {reason, _message} = expected_refresh_failure()

        result = CLITask.run(@task, @argv)

        assert_no_crash(result)
        refute_crash_output(result, reason)
      end
    end
  end

  for {failure_name, failure} <- @puzzle_failures do
    describe "`mix aoc.fetch_puzzle`, with the input local, no local description file and a failed puzzle download, on #{failure_name}" do
      @describetag failure: failure

      test "the puzzle's explicit message goes through CLI.halt_error/1 (non-zero exit)", ctx do
        write_local_input()
        arrange_puzzle_failure(ctx, ctx.failure)
        {_reason, message} = expected_puzzle_failure()

        result = CLITask.run(@task, @argv)

        assert_halt_error(result, message)
        refute File.exists?(puzzle_path(2023, "01"))
        refute @input_url in request_urls()
      end

      test "no stacktrace, no uncaught exception and no `inspect` of the error term is shown",
           ctx do
        write_local_input()
        arrange_puzzle_failure(ctx, ctx.failure)
        {reason, _message} = expected_puzzle_failure()

        result = CLITask.run(@task, @argv)

        assert_no_crash(result)
        refute_crash_output(result, reason)
      end
    end
  end
end
