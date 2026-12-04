defmodule Mix.Tasks.Aoc.FetchInputTest do
  use ExUnit.Case, async: false

  alias AoC.Test.CLITask
  alias AoC.Test.FakeHTTP

  @year 2023
  @day 5
  @input_url "https://adventofcode.com/2023/day/5/input"
  @puzzle_url "https://adventofcode.com/2023/day/5"
  @input_content "1\n2\n3\n"
  @body_marker "secret-body-marker"

  @tasks [
    {"`mix aoc.fetch_input`", Mix.Tasks.Aoc.FetchInput, "mix aoc.fetch_input"},
    {"`mix aoc.fetch` (deprecated), as `mix aoc.fetch_input`", Mix.Tasks.Aoc.Fetch,
     "mix aoc.fetch"}
  ]

  @failures [
    {"a connection error", :connection_error},
    {"an HTTP error status (404)", {:http_error, 404}},
    {"an HTTP error status (500)", {:http_error, 500}},
    {"a missing cookie", :missing_cookie},
    {"an unreadable cookie file", :unreadable_cookie},
    {"an exception raised by the HTTP layer", :exception}
  ]

  @scenarios [
               {"with --help", :help},
               {"when downloading the input", :download},
               {"with the defaults set with `mix aoc.set`", :defaults},
               {"with an existing input file", :existing_input}
             ] ++
               Enum.map(@failures, fn {name, failure} -> {"on #{name}", {:failure, failure}} end)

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

  defp input_path(year, day_padded) do
    Path.join([File.cwd!(), "priv", "input", Integer.to_string(year), "day-#{day_padded}.inp"])
  end

  defp relative_input_path(year, day_padded) do
    Path.join(["priv", "input", Integer.to_string(year), "day-#{day_padded}.inp"])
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

  defp assert_no_crash(result) do
    assert result.raised == nil, "uncaught exception:\n\n#{result.raised}"
  end

  defp assert_success(result) do
    assert_no_crash(result)
    assert result.status == 0, "expected exit status 0, got: #{inspect(result.status)}"
  end

  defp assert_prints_path(result, year, day_padded) do
    assert result.output =~ relative_input_path(year, day_padded),
           "expected the output to contain the input path, got:\n\n#{result.output}"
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

  defp arrange_failure(ctx, :connection_error) do
    write_cookie(ctx)
    FakeHTTP.stub_transport_error(:econnrefused)
  end

  defp arrange_failure(ctx, {:http_error, status}) do
    write_cookie(ctx)
    FakeHTTP.stub_response(status, "<html><body>#{@body_marker}</body></html>")
  end

  defp arrange_failure(_ctx, :missing_cookie) do
    FakeHTTP.stub_response(200, @input_content)
  end

  defp arrange_failure(ctx, :unreadable_cookie) do
    File.mkdir_p!(ctx.cookie_path)
    FakeHTTP.stub_response(200, @input_content)
  end

  defp arrange_failure(ctx, :exception) do
    write_cookie(ctx)
    FakeHTTP.stub(fn _ -> raise "boom in the HTTP layer" end)
  end

  defp expected_failure do
    assert {:error, reason} = AoC.API.fetch_input(@year, @day)
    _ = requests()
    {reason, AoC.API.error_message(reason, :input, @year, @day)}
  end

  for {describe_name, module, command} <- @tasks do
    describe describe_name do
      @describetag task: module
      @describetag command: command

      test "takes --year and --day", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, ["--year", "2023", "--day", "5"])

        assert_success(result)
        assert [%{url: @input_url}] = requests()
        assert File.read!(input_path(2023, "05")) == @input_content
      end

      test "takes -y and -d", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, ["-y", "2022", "-d", "12"])

        assert_success(result)
        assert [%{url: "https://adventofcode.com/2022/day/12/input"}] = requests()
        assert File.read!(input_path(2022, "12")) == @input_content
      end

      test "defaults --year and --day to the values set with `mix aoc.set`", ctx do
        set_defaults(["-y", "2023", "-d", "5"])
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, [])

        assert_success(result)
        assert [%{url: @input_url}] = requests()
        assert File.read!(input_path(2023, "05")) == @input_content
        assert_prints_path(result, 2023, "05")
      end

      test "uses the `mix aoc.set` default only for the option not given", ctx do
        set_defaults(["-y", "2023", "-d", "5"])
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        assert_success(CLITask.run(ctx.task, ["-d", "7"]))
        assert [%{url: "https://adventofcode.com/2023/day/7/input"}] = requests()
        assert File.read!(input_path(2023, "07")) == @input_content

        assert_success(CLITask.run(ctx.task, ["--year", "2022"]))
        assert [%{url: "https://adventofcode.com/2022/day/5/input"}] = requests()
        assert File.read!(input_path(2022, "05")) == @input_content
      end

      test "--help prints the usage", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, ["--help"])

        assert_success(result)
        assert result.output =~ ctx.command <> " [options]"
        assert result.output =~ "--year"
        assert result.output =~ ~r/(^|\s)-y\b/
        assert result.output =~ "--day"
        assert result.output =~ ~r/(^|\s)-d\b/
        assert result.output =~ "--help"
        assert [] == requests()
        refute File.exists?(Path.join(File.cwd!(), "priv"))
      end

      test "downloads the input into priv/input/<year>/day-<DD>.inp and prints its path", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, ["-y", "2023", "-d", "5"])

        assert_success(result)
        assert File.read!(input_path(2023, "05")) == @input_content
        assert_prints_path(result, 2023, "05")
      end

      test "with an existing input file, makes no request, keeps the file unchanged and prints its path",
           ctx do
        path = input_path(2023, "05")
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, "existing input\n")
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, ["-y", "2023", "-d", "5"])

        assert_success(result)
        assert [] == requests()
        assert File.read!(path) == "existing input\n"
        assert_prints_path(result, 2023, "05")
      end

      test "does not request the puzzle", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(200, @input_content)

        result = CLITask.run(ctx.task, ["-y", "2023", "-d", "5"])

        assert_success(result)
        urls = Enum.map(requests(), & &1.url)
        refute @puzzle_url in urls
        assert urls == [@input_url]
        refute File.exists?(Path.join([File.cwd!(), "priv", "puzzles"]))
      end

      for {failure_name, failure} <- @failures do
        test "a failed download writes no file and its explicit message goes through CLI.halt_error/1 (non-zero exit), on #{failure_name}",
             ctx do
          arrange_failure(ctx, unquote(Macro.escape(failure)))
          {_reason, message} = expected_failure()

          result = CLITask.run(ctx.task, ["-y", "2023", "-d", "5"])

          assert_halt_error(result, message)
          refute File.exists?(input_path(2023, "05"))
        end

        test "no stacktrace, no uncaught exception and no `inspect` of the error term is shown, on #{failure_name}",
             ctx do
          arrange_failure(ctx, unquote(Macro.escape(failure)))
          {reason, _message} = expected_failure()

          result = CLITask.run(ctx.task, ["-y", "2023", "-d", "5"])

          assert_no_crash(result)
          refute_crash_output(result, reason)
        end
      end
    end
  end

  defp arrange_scenario(_ctx, :help) do
    ["--help"]
  end

  defp arrange_scenario(ctx, :download) do
    write_cookie(ctx)
    FakeHTTP.stub_response(200, @input_content)
    ["-y", "2023", "-d", "5"]
  end

  defp arrange_scenario(ctx, :defaults) do
    set_defaults(["-y", "2023", "-d", "5"])
    write_cookie(ctx)
    FakeHTTP.stub_response(200, @input_content)
    []
  end

  defp arrange_scenario(ctx, :existing_input) do
    path = input_path(2023, "05")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "existing input\n")
    write_cookie(ctx)
    FakeHTTP.stub_response(200, @input_content)
    ["-y", "2023", "-d", "5"]
  end

  defp arrange_scenario(ctx, {:failure, failure}) do
    arrange_failure(ctx, failure)
    ["-y", "2023", "-d", "5"]
  end

  defp clean_state(ctx) do
    File.rm_rf!(Path.join(File.cwd!(), "priv"))
    File.rm_rf!(Path.join(File.cwd!(), ".aoc.defaults"))
    File.rm_rf!(ctx.cookie_path)
    FakeHTTP.reset()
    _ = requests()
    :ok
  end

  defp stored_files do
    root = File.cwd!()

    Path.join([root, "priv", "**", "*"])
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Map.new(fn path -> {Path.relative_to(path, root), File.read!(path)} end)
  end

  defp run_scenario(ctx, module, scenario) do
    clean_state(ctx)
    argv = arrange_scenario(ctx, scenario)
    result = CLITask.run(module, argv)

    %{
      status: result.status,
      raised: result.raised,
      shell: result.shell,
      stdout: result.stdout,
      stderr: result.stderr,
      log: result.log,
      requests: requests(),
      files: stored_files()
    }
  end

  defp rename_command(run) do
    rename = &String.replace(&1, "aoc.fetch_input", "aoc.fetch")

    %{
      run
      | shell: Enum.map(run.shell, fn {kind, text} -> {kind, rename.(text)} end),
        stdout: rename.(run.stdout),
        stderr: rename.(run.stderr),
        log: rename.(run.log)
    }
  end

  describe "`mix aoc.fetch` (deprecated)" do
    for {scenario_name, scenario} <- @scenarios do
      test "behaves as `mix aoc.fetch_input` #{scenario_name}: same file written, same output apart from the command name in the usage, same errors and exit status",
           ctx do
        scenario = unquote(Macro.escape(scenario))

        fetch_input_run = run_scenario(ctx, Mix.Tasks.Aoc.FetchInput, scenario)
        fetch_run = run_scenario(ctx, Mix.Tasks.Aoc.Fetch, scenario)

        assert fetch_input_run.raised == nil,
               "uncaught exception in `mix aoc.fetch_input`:\n\n#{fetch_input_run.raised}"

        assert fetch_run.raised == nil,
               "uncaught exception in `mix aoc.fetch`:\n\n#{fetch_run.raised}"

        assert fetch_run.status == fetch_input_run.status
        assert fetch_run.files == fetch_input_run.files
        assert fetch_run.requests == fetch_input_run.requests

        assert Map.drop(fetch_run, [:files, :requests]) ==
                 Map.drop(rename_command(fetch_input_run), [:files, :requests])
      end
    end

    for {scenario_name, scenario} <- @scenarios, scenario != :help do
      test "prints no deprecation warning when run, #{scenario_name}", ctx do
        argv = arrange_scenario(ctx, unquote(Macro.escape(scenario)))

        result = CLITask.run(Mix.Tasks.Aoc.Fetch, argv)

        refute result.output =~ ~r/deprecat/i
      end
    end
  end
end
