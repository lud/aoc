defmodule Mix.Tasks.Aoc.CreateTest do
  use ExUnit.Case, async: false

  alias AoC.Puzzle.Markdown
  alias AoC.Test.CLITask
  alias AoC.Test.FakeHTTP

  @task Mix.Tasks.Aoc.Create
  @argv ["-y", "2023", "-d", "1"]
  @year 2023
  @day 1
  @input_url "https://adventofcode.com/2023/day/1/input"
  @puzzle_url "https://adventofcode.com/2023/day/1"
  @puzzle_path "priv/puzzles/2023/day-01.md"
  @input_path "priv/input/2023/day-01.inp"
  @solution_path "lib/solutions/y23/day01.ex"
  @test_path "test/2023/day01_test.exs"
  @input_content "1\n2\n3\n"
  @body_marker "secret-body-marker"
  @part_two_notice "The description does not contain Part Two yet."
  @refresh_warning ~r/(could not|couldn't|cannot|can't|failed to|unable to)( be)? refresh|not (be )?refreshed|refresh(ing)? failed/i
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

  @refresh_failures [
    {"a connection error", :connection_error},
    {"an HTTP error status (404)", {:http_error, 404}},
    {"an HTTP error status (500)", {:http_error, 500}},
    {"a missing cookie", :missing_cookie},
    {"an invalid cookie", :invalid_cookie},
    {"an unreadable cookie file", :unreadable_cookie},
    {"an exception raised by the HTTP layer", :exception}
  ]

  # `mix aoc.create` runs the `format` and `compile` Mix tasks of the current
  # project. Each test runs it inside a throwaway Mix project of its own, so
  # those tasks format and compile that project, never this library.
  setup do
    n = System.unique_integer([:positive])
    tmp_dir = Path.join([File.cwd!(), "tmp", inspect(__MODULE__), "#{n}"])

    File.rm_rf!(tmp_dir)
    File.mkdir_p!(tmp_dir)

    project_dir = Path.join(tmp_dir, "project")
    app = :"aoc_create_test_#{n}"
    prefix = Module.concat([AoC.Test.CreateTask, "P#{n}"])
    write_project(project_dir, n, app, prefix)

    previous_cookie_path = Application.fetch_env!(:aoc, :cookie_path)
    previous_prefix = Application.fetch_env(:aoc, :prefix)
    previous_shell = CLITask.setup_shell()

    cookie_path = Path.join(tmp_dir, ".adventofcode.session")
    Application.put_env(:aoc, :cookie_path, cookie_path)
    Application.put_env(:aoc, :prefix, prefix)

    solution_module = AoC.Mod.module_name(@year, @day)
    test_module = AoC.Mod.test_module_name(@year, @day)

    on_exit(fn ->
      CLITask.restore_shell(previous_shell)
      CLITask.new_command_session()
      Application.put_env(:aoc, :cookie_path, previous_cookie_path)

      case previous_prefix do
        {:ok, value} -> Application.put_env(:aoc, :prefix, value)
        :error -> Application.delete_env(:aoc, :prefix)
      end

      FakeHTTP.reset()

      for module <- [solution_module, test_module] do
        :code.purge(module)
        :code.delete(module)
      end

      _ = Application.unload(app)

      for ebin <- Path.wildcard(Path.join([project_dir, "_build", "**", "ebin"])) do
        Code.delete_path(ebin)
      end

      File.rm_rf!(tmp_dir)
    end)

    %{
      cookie_path: cookie_path,
      project_dir: project_dir,
      app: app,
      solution_module: solution_module
    }
  end

  defp write_project(project_dir, n, app, prefix) do
    File.mkdir_p!(project_dir)

    File.write!(Path.join(project_dir, "mix.exs"), """
    defmodule AoC.Test.CreateTask.Project#{n}.MixProject do
      use Mix.Project

      def project do
        [
          app: #{inspect(app)},
          version: "0.1.0",
          deps: [],
          consolidate_protocols: false,
          prune_code_paths: false,
          modkit: [mount: [{#{inspect(prefix)}, "lib/solutions"}]]
        ]
      end
    end
    """)

    File.write!(Path.join(project_dir, ".formatter.exs"), """
    [
      inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]
    ]
    """)
  end

  defp run_create(ctx, argv \\ @argv) do
    Mix.Project.in_project(ctx.app, ctx.project_dir, fn _ -> CLITask.run(@task, argv) end)
  end

  defp in_project_dir(ctx, fun) do
    File.cd!(ctx.project_dir, fun)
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

  defp project_path(ctx, relative_path) do
    Path.join(ctx.project_dir, relative_path)
  end

  defp write_project_file(ctx, relative_path, content) do
    path = project_path(ctx, relative_path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
    path
  end

  defp write_local_input(ctx) do
    write_project_file(ctx, @input_path, "local input\n")
  end

  defp write_part_one_description(ctx) do
    write_project_file(ctx, @puzzle_path, fixture_markdown("part-one.html"))
  end

  defp write_part_two_description(ctx) do
    write_project_file(ctx, @puzzle_path, fixture_markdown("both-parts.html"))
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

  defp stub_success(puzzle_fixture) do
    stub_routes(input: {:ok, @input_content}, puzzle: {:ok, fixture(puzzle_fixture)})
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

  defp warnings(result) do
    shell_warnings = for {kind, text} <- result.shell, kind in [:warn, :error], do: text
    Enum.join([result.stderr, result.log | shell_warnings], "\n")
  end

  defp occurrences(text, part) do
    length(String.split(text, part)) - 1
  end

  defp assert_success(result) do
    assert result.raised == nil, "uncaught exception:\n\n#{result.raised}"
    assert result.status == 0, "expected exit status 0, got: #{inspect(result.status)}"
  end

  defp assert_formatted(path) do
    content = File.read!(path)
    formatted = IO.iodata_to_binary([Code.format_string!(content), "\n"])

    assert content == formatted,
           "expected #{Path.relative_to(path, Path.dirname(path))} to be formatted, got:\n\n#{content}"
  end

  defp assert_compiled(ctx) do
    beam = "#{ctx.solution_module}.beam"
    beams = Path.wildcard(Path.join([ctx.project_dir, "_build", "**", "ebin", beam]))

    assert beams != [],
           "expected the solution module to be compiled in the project build directory"
  end

  defp assert_local_work_done(ctx, result) do
    assert_success(result)

    solution = project_path(ctx, @solution_path)
    test_file = project_path(ctx, @test_path)

    assert File.regular?(solution),
           "expected the solution module in #{@solution_path}, output:\n\n#{result.output}"

    assert File.read!(solution) =~ "defmodule #{inspect(ctx.solution_module)} do"

    assert File.regular?(test_file),
           "expected the test module in #{@test_path}, output:\n\n#{result.output}"

    assert_formatted(solution)
    assert_formatted(test_file)
    assert_compiled(ctx)
  end

  defp assert_prints(result, path) do
    assert result.output =~ path,
           "expected the output to contain #{path}, got:\n\n#{result.output}"
  end

  defp assert_prints_local_paths(result) do
    assert_prints(result, @solution_path)
    assert_prints(result, @test_path)
  end

  defp refute_prints_description_path(result) do
    refute result.output =~ "priv/puzzles",
           "expected the output not to contain the description path, got:\n\n#{result.output}"
  end

  defp assert_warns(result, message) do
    assert String.contains?(warnings(result), message),
           "expected a warning containing:\n\n#{message}\n\nwarnings:\n\n#{warnings(result)}\n\noutput:\n\n#{result.output}"
  end

  defp assert_refresh_warning(result) do
    assert warnings(result) =~ @refresh_warning,
           "expected a warning that the description could not be refreshed, got:\n\n#{result.output}"
  end

  defp refute_refresh_warning(result) do
    refute result.output =~ @refresh_warning,
           "expected no warning that the description could not be refreshed, got:\n\n#{result.output}"
  end

  defp assert_part_two_notice(result) do
    assert String.contains?(result.output, @part_two_notice),
           "expected the notice #{inspect(@part_two_notice)}, got:\n\n#{result.output}"
  end

  defp refute_part_two_notice(result) do
    refute result.output =~ ~r/part (two|2)/i,
           "expected no Part Two notice, got:\n\n#{result.output}"
  end

  defp refute_crash_output(result, reason) do
    output = result.output

    refute output =~ ~r/\*\* \(/, "a stacktrace or exception banner is shown:\n\n#{output}"
    refute output =~ ~r/\.exs?:\d+/, "a stacktrace is shown:\n\n#{output}"
    refute output =~ ~r/stacktrace/i, "a stacktrace is shown:\n\n#{output}"
    refute output =~ ~r/Task #PID|#PID<|terminating/, "a crashed Task is shown:\n\n#{output}"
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

  defp expected_requests(failure, _url) when failure in [:missing_cookie, :unreadable_cookie],
    do: []

  defp expected_requests(_failure, url), do: [url]

  defp expected_puzzle_failure(ctx) do
    in_project_dir(ctx, fn ->
      assert {:error, reason} = AoC.Puzzle.ensure_local(@year, @day)
      _ = requests()
      refute File.exists?(project_path(ctx, @puzzle_path))
      {reason, AoC.API.error_message(reason, :puzzle, @year, @day)}
    end)
  end

  defp expected_refresh_failure(ctx) do
    in_project_dir(ctx, fn ->
      assert {:not_refreshed, _path, reason} = AoC.Puzzle.ensure_local(@year, @day)
      _ = requests()
      {reason, AoC.API.error_message(reason, :puzzle, @year, @day)}
    end)
  end

  describe "`mix aoc.create`" do
    test "with the input downloaded, then fetches the puzzle description as `mix aoc.fetch_puzzle` does, after the input",
         ctx do
      write_cookie(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert request_urls() == [@input_url, @puzzle_url]
      assert File.read!(project_path(ctx, @input_path)) == @input_content
      assert File.read!(project_path(ctx, @puzzle_path)) == fixture_markdown("part-one.html")
    end

    test "with the input downloaded, then fetches the puzzle description as `mix aoc.fetch_puzzle` does, replacing a description file without Part Two",
         ctx do
      write_cookie(ctx)
      write_project_file(ctx, @puzzle_path, "## --- Day 1: Old ---\n\nOld description.\n")
      stub_success("both-parts.html")

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert request_urls() == [@input_url, @puzzle_url]
      assert File.read!(project_path(ctx, @puzzle_path)) == fixture_markdown("both-parts.html")
    end

    test "with the input downloaded, then fetches the puzzle description, never at the same time",
         ctx do
      write_cookie(ctx)
      test_pid = self()
      input_file = project_path(ctx, @input_path)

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

      result = run_create(ctx)

      assert_local_work_done(ctx, result)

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

    test "with the input already local, makes no input request and fetches the puzzle description",
         ctx do
      write_cookie(ctx)
      input = write_local_input(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert request_urls() == [@puzzle_url]
      assert File.read!(input) == "local input\n"
      assert File.read!(project_path(ctx, @puzzle_path)) == fixture_markdown("part-one.html")
    end

    test "with the input local and a description file with Part Two, makes no request and the cookie file is not needed",
         ctx do
      write_local_input(ctx)
      path = write_part_two_description(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert [] == requests()
      assert File.read!(path) == fixture_markdown("both-parts.html")
      refute warnings(result) =~ ~r/cookie/i
    end

    test "with no local input and a description file with Part Two, downloads the input (one request) and does not request the puzzle",
         ctx do
      write_cookie(ctx)
      path = write_part_two_description(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert request_urls() == [@input_url]
      assert File.read!(project_path(ctx, @input_path)) == @input_content
      assert File.read!(path) == fixture_markdown("both-parts.html")
    end

    test "prints the path of the description file along with the solution module, test module and input paths",
         ctx do
      write_cookie(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_success(result)
      assert_prints(result, @puzzle_path)
      assert_prints(result, @solution_path)
      assert_prints(result, @test_path)
      assert_prints(result, @input_path)
    end

    test "prints the path of the description file along with the other paths, when all files are local",
         ctx do
      write_local_input(ctx)
      write_part_two_description(ctx)

      result = run_create(ctx)

      assert_success(result)
      assert_prints(result, @puzzle_path)
      assert_prints(result, @solution_path)
      assert_prints(result, @test_path)
      assert_prints(result, @input_path)
    end

    test "prints the same short notice as `mix aoc.fetch_puzzle` when the description file does not contain Part Two yet",
         ctx do
      write_cookie(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_success(result)
      assert_part_two_notice(result)
    end

    test "prints no Part Two notice when the downloaded description contains Part Two", ctx do
      write_cookie(ctx)
      stub_success("both-parts.html")

      result = run_create(ctx)

      assert_success(result)
      assert_prints(result, @puzzle_path)
      refute_part_two_notice(result)
    end

    test "prints no Part Two notice when the local description contains Part Two", ctx do
      write_local_input(ctx)
      write_part_two_description(ctx)

      result = run_create(ctx)

      assert_success(result)
      assert_prints(result, @puzzle_path)
      refute_part_two_notice(result)
    end
  end

  for {failure_name, failure} <- @input_failures do
    describe "`mix aoc.create`, when the input download fails, on #{failure_name}" do
      @describetag failure: failure

      test "the puzzle is not requested and it warns with the input's explicit message", ctx do
        arrange_input_failure(ctx, ctx.failure)
        {_reason, message} = expected_input_failure()

        result = run_create(ctx)

        assert_success(result)
        assert request_urls() == expected_requests(ctx.failure, @input_url)
        assert_warns(result, message)
        refute File.exists?(project_path(ctx, @puzzle_path))
        refute File.exists?(project_path(ctx, @input_path))
      end

      test "it still creates the solution module and the test module, formats and compiles, and exits with status 0, with no stacktrace, no crashed Task and no inspect of an error term",
           ctx do
        arrange_input_failure(ctx, ctx.failure)
        {reason, _message} = expected_input_failure()

        result = run_create(ctx)

        assert_local_work_done(ctx, result)
        assert_prints_local_paths(result)
        refute_crash_output(result, reason)
      end

      test "with a local description file without Part Two, it prints the description path, warns that it could not be refreshed and prints the no-Part-Two notice",
           ctx do
        path = write_part_one_description(ctx)
        arrange_input_failure(ctx, ctx.failure)
        {reason, message} = expected_input_failure()

        result = run_create(ctx)

        assert_local_work_done(ctx, result)
        assert request_urls() == expected_requests(ctx.failure, @input_url)
        assert_prints(result, @puzzle_path)
        assert_warns(result, message)
        assert_refresh_warning(result)
        assert_part_two_notice(result)
        assert File.read!(path) == fixture_markdown("part-one.html")
        refute_crash_output(result, reason)
      end

      test "with a local description file with Part Two, it prints the description path and gives no \"could not be refreshed\" warning and no Part Two notice",
           ctx do
        path = write_part_two_description(ctx)
        arrange_input_failure(ctx, ctx.failure)
        {reason, message} = expected_input_failure()

        result = run_create(ctx)

        assert_local_work_done(ctx, result)
        assert request_urls() == expected_requests(ctx.failure, @input_url)
        assert_prints(result, @puzzle_path)
        assert_warns(result, message)
        refute_refresh_warning(result)
        refute_part_two_notice(result)
        assert File.read!(path) == fixture_markdown("both-parts.html")
        refute_crash_output(result, reason)
      end

      test "with no local description file, it prints no description path and only the input's warning (no separate puzzle warning)",
           ctx do
        arrange_input_failure(ctx, ctx.failure)
        {_reason, message} = expected_input_failure()

        result = run_create(ctx)

        assert_success(result)
        refute_prints_description_path(result)
        assert_warns(result, message)

        assert occurrences(result.output, message) == 1,
               "expected the input's message once, got:\n\n#{result.output}"

        refute_refresh_warning(result)

        other_warnings = String.replace(warnings(result), ctx.cookie_path, "")

        refute other_warnings =~ ~r/puzzle|description/i,
               "expected no puzzle warning, got:\n\n#{warnings(result)}"
      end
    end
  end

  for {failure_name, failure} <- @puzzle_failures do
    describe "`mix aoc.create`, when the puzzle download fails and no description file is local, on #{failure_name}" do
      @describetag failure: failure

      test "it warns with the explicit message", ctx do
        write_local_input(ctx)
        arrange_puzzle_failure(ctx, ctx.failure)
        {_reason, message} = expected_puzzle_failure(ctx)

        result = run_create(ctx)

        assert_success(result)
        assert_warns(result, message)
        refute File.exists?(project_path(ctx, @puzzle_path))
        assert request_urls() == expected_requests(ctx.failure, @puzzle_url)
      end

      test "it still completes everything else, prints the other paths, and exits with status 0, with no stacktrace, no crashed Task and no inspect of an error term",
           ctx do
        write_local_input(ctx)
        arrange_puzzle_failure(ctx, ctx.failure)
        {reason, _message} = expected_puzzle_failure(ctx)

        result = run_create(ctx)

        assert_local_work_done(ctx, result)
        assert request_urls() == expected_requests(ctx.failure, @puzzle_url)
        assert_prints_local_paths(result)
        assert_prints(result, @input_path)
        refute_prints_description_path(result)
        refute_crash_output(result, reason)
      end
    end
  end

  for {failure_name, failure} <- @refresh_failures do
    describe "`mix aoc.create`, when a local description file without Part Two could not be refreshed, on #{failure_name}" do
      @describetag failure: failure

      test "it prints its path, warns that it could not be refreshed with the reason's explicit message, prints the no-Part-Two notice and exits with status 0",
           ctx do
        write_local_input(ctx)
        path = write_part_one_description(ctx)
        arrange_puzzle_failure(ctx, ctx.failure)
        {_reason, message} = expected_refresh_failure(ctx)

        result = run_create(ctx)

        assert_success(result)
        assert_prints(result, @puzzle_path)
        assert_refresh_warning(result)
        assert_warns(result, message)
        assert_part_two_notice(result)
        assert File.read!(path) == fixture_markdown("part-one.html")
        assert request_urls() == expected_requests(ctx.failure, @puzzle_url)
      end

      test "it completes everything else and exits with status 0, with no stacktrace, no crashed Task and no inspect of an error term",
           ctx do
        write_local_input(ctx)
        write_part_one_description(ctx)
        arrange_puzzle_failure(ctx, ctx.failure)
        {reason, _message} = expected_refresh_failure(ctx)

        result = run_create(ctx)

        assert_local_work_done(ctx, result)
        assert request_urls() == expected_requests(ctx.failure, @puzzle_url)
        assert_prints_local_paths(result)
        assert_prints(result, @input_path)
        refute_crash_output(result, reason)
      end
    end
  end

  describe "`mix aoc.create`, with a missing cookie file and a download needed" do
    test "with no local input, it warns with the missing-cookie message, makes no request, and completes everything else",
         ctx do
      stub_success("part-one.html")
      message = AoC.API.error_message(:missing_cookie, :input, @year, @day)

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert [] == requests()
      assert_warns(result, message)
      refute_crash_output(result, :missing_cookie)
    end

    test "with no local input and a description file with Part Two, it warns with the missing-cookie message, makes no request, and completes everything else",
         ctx do
      write_part_two_description(ctx)
      stub_success("part-one.html")
      message = AoC.API.error_message(:missing_cookie, :input, @year, @day)

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert [] == requests()
      assert_warns(result, message)
      refute_crash_output(result, :missing_cookie)
    end

    test "with the input local and a description file without Part Two, it warns with the missing-cookie message, makes no request, and completes everything else",
         ctx do
      write_local_input(ctx)
      write_part_one_description(ctx)
      stub_success("both-parts.html")
      message = AoC.API.error_message(:missing_cookie, :puzzle, @year, @day)

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert [] == requests()
      assert_warns(result, message)
      refute_crash_output(result, :missing_cookie)
    end

    test "with the input local and no description file, it warns with the missing-cookie message, makes no request, and completes everything else",
         ctx do
      write_local_input(ctx)
      stub_success("both-parts.html")
      message = AoC.API.error_message(:missing_cookie, :puzzle, @year, @day)

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert [] == requests()
      assert_warns(result, message)
      refute_crash_output(result, :missing_cookie)
    end
  end

  describe "`mix aoc.create`, with a missing cookie file, the input local and a description file with Part Two" do
    test "it prints no cookie warning", ctx do
      write_local_input(ctx)
      write_part_two_description(ctx)
      stub_success("part-one.html")

      result = run_create(ctx)

      assert_local_work_done(ctx, result)
      assert [] == requests()
      refute result.output =~ ~r/cookie/i, "expected no cookie warning, got:\n\n#{result.output}"
    end
  end
end
