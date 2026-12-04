defmodule AoC.APITest do
  use ExUnit.Case, async: false

  alias AoC.API
  alias AoC.Test.FakeHTTP

  @moduletag :tmp_dir

  @offline_message "Could not reach adventofcode.com, are you offline?"

  @puzzle_page """
  <!DOCTYPE html>
  <html lang="en-us">
  <body>
  <header><div><p class="user">Some User</p></div></header>
  <main>
  <article class="day-desc"><h2>--- Day 1: Test ---</h2><p>Hello.</p></article>
  </main>
  </body>
  </html>
  """

  @body_marker "secret-body-marker"

  setup %{tmp_dir: tmp_dir} do
    previous_cookie_path = Application.fetch_env!(:aoc, :cookie_path)
    cookie_path = Path.join(tmp_dir, ".adventofcode.session")
    Application.put_env(:aoc, :cookie_path, cookie_path)

    on_exit(fn ->
      Application.put_env(:aoc, :cookie_path, previous_cookie_path)
      FakeHTTP.reset()
    end)

    %{cookie_path: cookie_path}
  end

  defp write_cookie(ctx, content \\ "test-session-cookie") do
    File.write!(ctx.cookie_path, content)
  end

  defp fetch(:input, year, day), do: API.fetch_input(year, day)
  defp fetch(:puzzle, year, day), do: API.fetch_puzzle(year, day)

  defp assert_single_request do
    assert_received {FakeHTTP, :request, request}
    refute_received {FakeHTTP, :request, _}, "expected a single request, got a retry"
    request
  end

  defp refute_request do
    refute_received {FakeHTTP, :request, _}
  end

  defp assert_explicit_message(message, reason) do
    assert is_binary(message), "expected a string message, got: #{inspect(message)}"
    assert String.trim(message) != ""
    refute message =~ inspect(reason)
    refute message =~ ~r/%[A-Z][\w.]*\{/
    refute message =~ ~r/\{:\w/
    refute message =~ ~r/(^|\s):\w/

    if is_atom(reason) and String.contains?(Atom.to_string(reason), "_") do
      refute message =~ Atom.to_string(reason)
    end

    message
  end

  describe "requests to adventofcode.com" do
    test "the puzzle request goes to https://adventofcode.com/<year>/day/<day>, day not padded, with the session cookie read from the cookie file",
         ctx do
      write_cookie(ctx, "abc123")
      FakeHTTP.stub_response(200, @puzzle_page)

      API.fetch_puzzle(2023, 1)

      request = assert_single_request()
      assert request.method == :get
      assert request.url == "https://adventofcode.com/2023/day/1"
      assert request.cookie == ["session=abc123"]
    end

    for kind <- [:input, :puzzle] do
      test "a cookie file with a trailing newline sends session=<value> without the newline (#{kind})",
           ctx do
        write_cookie(ctx, "abc123\n")
        FakeHTTP.stub_response(200, @puzzle_page)

        fetch(unquote(kind), 2023, 1)

        request = assert_single_request()
        assert request.cookie == ["session=abc123"]
      end
    end

    test "the input request sends the session cookie", ctx do
      write_cookie(ctx, "abc123")
      FakeHTTP.stub_response(200, "1\n2\n3\n")

      assert {:ok, "1\n2\n3\n"} = API.fetch_input(2023, 1)

      request = assert_single_request()
      assert request.url == "https://adventofcode.com/2023/day/1/input"
      assert request.cookie == ["session=abc123"]
    end
  end

  describe "requests to adventofcode.com without a cookie file" do
    test "downloading the input returns {:error, :missing_cookie} and makes no request" do
      FakeHTTP.stub_response(200, "1\n2\n3\n")

      assert {:error, :missing_cookie} = API.fetch_input(2023, 1)
      refute_request()
    end

    test "downloading the puzzle returns {:error, :missing_cookie} and makes no request" do
      FakeHTTP.stub_response(200, @puzzle_page)

      assert {:error, :missing_cookie} = API.fetch_puzzle(2023, 1)
      refute_request()
    end

    for kind <- [:input, :puzzle] do
      test "the message says the session cookie is missing and gives the cookie path and the README to install it (#{kind})",
           ctx do
        FakeHTTP.stub_response(200, @puzzle_page)

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        message = API.error_message(reason, unquote(kind), 2023, 1)

        assert_explicit_message(message, reason)
        assert message =~ ~r/cookie/i
        assert message =~ ~r/missing/i
        assert ctx.cookie_path == API.cookie_path()
        assert message =~ API.cookie_path()
        assert message =~ "README"
      end
    end
  end

  describe "requests to adventofcode.com with an empty or whitespace-only cookie file" do
    for kind <- [:input, :puzzle], {label, content} <- [empty: "", whitespace: "  \n\t \n"] do
      test "is treated as a missing cookie: {:error, :missing_cookie}, same message, no request (#{kind}, #{label})",
           ctx do
        write_cookie(ctx, unquote(content))
        FakeHTTP.stub_response(200, @puzzle_page)

        assert {:error, :missing_cookie} = fetch(unquote(kind), 2023, 1)
        refute_request()

        message = API.error_message(:missing_cookie, unquote(kind), 2023, 1)
        assert message =~ API.cookie_path()
        assert message =~ "README"
      end
    end
  end

  describe "requests to adventofcode.com with an unreadable cookie file" do
    for kind <- [:input, :puzzle] do
      test "returns {:error, reason} with a reason other than :missing_cookie and an explicit message, makes no request and does not raise (#{kind})",
           ctx do
        File.mkdir_p!(ctx.cookie_path)
        FakeHTTP.stub_response(200, @puzzle_page)

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        assert reason != :missing_cookie
        refute_request()

        message = API.error_message(reason, unquote(kind), 2023, 1)
        assert_explicit_message(message, reason)
        assert message =~ ctx.cookie_path
      end
    end
  end

  describe "requests to adventofcode.com on a connection refused, a DNS failure or a timeout" do
    for kind <- [:input, :puzzle], transport_reason <- [:econnrefused, :nxdomain, :timeout] do
      test "returns {:error, :offline} after a single attempt, no retry (#{kind}, #{transport_reason})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub_transport_error(unquote(transport_reason))

        assert {:error, :offline} = fetch(unquote(kind), 2023, 1)
        assert_single_request()
      end
    end

    for kind <- [:input, :puzzle] do
      test "gives the message \"#{@offline_message}\" (#{kind})", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_transport_error(:econnrefused)

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        assert @offline_message == API.error_message(reason, unquote(kind), 2023, 1)
      end
    end
  end

  describe "requests to adventofcode.com on any other transport error" do
    for kind <- [:input, :puzzle], transport_reason <- [:closed, :econnreset, :eproto] do
      test "returns {:error, reason} with an explicit message, not an inspect, after a single attempt, no retry (#{kind}, #{transport_reason})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub_transport_error(unquote(transport_reason))

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        assert_single_request()

        message = API.error_message(reason, unquote(kind), 2023, 1)
        assert_explicit_message(message, reason)
        refute message =~ inspect(unquote(transport_reason))
      end
    end
  end

  describe "requests to adventofcode.com on an unexpected HTTP status" do
    for kind <- [:input, :puzzle], status <- [404, 400, 500] do
      test "returns {:error, {:http_status, status}}, without the body (#{kind}, #{status})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(unquote(status), "<html>#{@body_marker}</html>")

        assert {:error, {:http_status, unquote(status)}} == fetch(unquote(kind), 2023, 1)
      end
    end

    test "a 404 on the puzzle gives the message \"Puzzle <year> day <day> is not available yet (HTTP 404)\", day not padded",
         ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(404, "<html>#{@body_marker}</html>")

      assert {:error, reason} = API.fetch_puzzle(2026, 5)

      assert "Puzzle 2026 day 5 is not available yet (HTTP 404)" ==
               API.error_message(reason, :puzzle, 2026, 5)
    end

    test "a 404 on the input gives an explicit message saying the day is not available yet, with the status",
         ctx do
      write_cookie(ctx)
      FakeHTTP.stub_response(404, "<html>#{@body_marker}</html>")

      assert {:error, reason} = API.fetch_input(2026, 5)
      message = API.error_message(reason, :input, 2026, 5)

      assert_explicit_message(message, reason)
      assert message =~ "not available yet"
      assert message =~ "2026"
      assert message =~ ~r/\bday 0?5\b/i
      assert message =~ "404"
      refute message =~ @body_marker
    end

    for kind <- [:input, :puzzle], status <- [400, 500] do
      test "a #{status} gives an explicit message with the status, and the response body is not in it (#{kind})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(unquote(status), "<html>#{@body_marker}</html>")

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        message = API.error_message(reason, unquote(kind), 2023, 1)

        assert_explicit_message(message, reason)
        assert message =~ Integer.to_string(unquote(status))
        refute message =~ @body_marker
        refute message =~ "<html>"
      end
    end

    for kind <- [:input, :puzzle], status <- [503, 429] do
      test "a #{status} gives an explicit message with the status, and the response body is not in it (#{kind})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(unquote(status), "<html>#{@body_marker}</html>")

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        message = API.error_message(reason, unquote(kind), 2023, 1)

        assert_explicit_message(message, reason)
        assert message =~ Integer.to_string(unquote(status))
        refute message =~ @body_marker
      end
    end

    for kind <- [:input, :puzzle], status <- [500, 503, 429, 408] do
      test "a #{status} response is requested once, with no retry (#{kind})", ctx do
        write_cookie(ctx)
        FakeHTTP.stub_response(unquote(status), "<html>#{@body_marker}</html>")

        assert {:error, {:http_status, unquote(status)}} == fetch(unquote(kind), 2023, 1)
        assert_single_request()
      end
    end
  end

  describe "requests to adventofcode.com with an exception raised by the HTTP layer" do
    for kind <- [:input, :puzzle] do
      test "is returned as an {:error, reason} whose message is explicit, not an inspect, and is not raised (#{kind})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub(fn _ -> raise "boom in the HTTP layer" end)

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        message = API.error_message(reason, unquote(kind), 2023, 1)

        assert_explicit_message(message, reason)
        assert message =~ "boom in the HTTP layer"
      end

      test "an exception returned (not raised) by the HTTP layer is returned as an {:error, reason} whose message is explicit, not an inspect (#{kind})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub(fn _ -> RuntimeError.exception("returned by the HTTP layer") end)

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        message = API.error_message(reason, unquote(kind), 2023, 1)

        assert_explicit_message(message, reason)
        assert message =~ "returned by the HTTP layer"
      end

      test "an exit in the HTTP layer is returned as an {:error, reason} whose message is explicit, not an inspect, and does not escape (#{kind})",
           ctx do
        write_cookie(ctx)
        FakeHTTP.stub(fn _ -> exit(:boom_exit) end)

        assert {:error, reason} = fetch(unquote(kind), 2023, 1)
        message = API.error_message(reason, unquote(kind), 2023, 1)

        assert_explicit_message(message, reason)
      end
    end
  end

  describe "error messages" do
    test "the invalid cookie reason has an explicit message, not an inspect of the term" do
      message = API.error_message(:invalid_cookie, :puzzle, 2023, 1)

      assert_explicit_message(message, :invalid_cookie)
      assert message =~ ~r/cookie/i
    end

    test "the description not found reason has an explicit message, not an inspect of the term" do
      message = API.error_message(:puzzle_description_not_found, :puzzle, 2023, 1)

      assert_explicit_message(message, :puzzle_description_not_found)
    end
  end
end
