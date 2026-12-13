defmodule AoC.APITest do
  use ExUnit.Case, async: true
  use AoC.Test.HTTPMock

  alias AoC.API
  alias AoC.API.Errors.HTTPError
  alias AoC.API.Errors.MissingSessionError
  alias AoC.Test.Fixtures.APIResponseFixtures
  alias AoC.Test.Fixtures.PuzzlePageFixtures

  @endpoint "http://adventofcode.com:443"
  @moduletag :capture_log

  defp client(opts \\ []) do
    defaults = [
      session: "some-session",
      req_options: [plugins: [AoC.Test.HTTPMock], retry: false]
    ]

    API.new(Keyword.merge(defaults, opts))
  end

  describe "new/1 TLS options" do
    test "sets the :ssl default partial_chain" do
      %API{req: req} = API.new(session: "s")
      partial_chain = req.options.connect_options[:transport_opts][:partial_chain]

      assert :unknown_ca = partial_chain.([])
    end

    test "keeps the user's connect options and partial_chain" do
      user_partial_chain = fn _ -> :unknown_ca end

      %API{req: req} =
        API.new(
          session: "s",
          req_options: [
            connect_options: [timeout: 1234, transport_opts: [partial_chain: user_partial_chain]]
          ]
        )

      assert 1234 = req.options.connect_options[:timeout]
      assert ^user_partial_chain = req.options.connect_options[:transport_opts][:partial_chain]
    end

    test "leaves a user's Finch pool untouched" do
      %API{req: req} = API.new(session: "s", req_options: [finch: MyFinch])

      refute Map.has_key?(req.options, :connect_options)
    end
  end

  describe "fetch_input/3" do
    test "returns the puzzle input" do
      http_expect(@endpoint, fn "GET", "/2023/day/1/input", conn ->
        assert ["session=some-session"] = get_req_header(conn, "cookie")
        assert ["github.com/lud/aoc " <> _] = get_req_header(conn, "user-agent")
        text(conn, "1\n2\n3\n")
      end)

      assert {:ok, "1\n2\n3\n"} = API.fetch_input(client(), 2023, 1)
    end

    test "returns an HTTP error with AoC's text when the session is empty" do
      http_expect(@endpoint, fn "GET", "/2023/day/1/input", conn ->
        conn
        |> put_resp_content_type("text/plain", nil)
        |> send_resp(400, APIResponseFixtures.missing_session_body())
      end)

      assert {:error, %HTTPError{year: 2023, day: 1, cause: %Req.Response{status: 400}} = e} =
               API.fetch_input(client(), 2023, 1)

      assert "fetching input 2023--1 returned HTTP 400: " <>
               "Puzzle inputs differ by user.  Please log in to get your puzzle input." =
               Exception.message(e)
    end

    test "returns an HTTP error with AoC's text when the puzzle is locked" do
      http_expect(@endpoint, fn "GET", "/2026/day/25/input", conn ->
        conn
        |> put_resp_content_type("text/plain", nil)
        |> send_resp(404, APIResponseFixtures.locked_puzzle_body())
      end)

      assert {:error, %HTTPError{cause: %Req.Response{status: 404}} = e} =
               API.fetch_input(client(), 2026, 25)

      assert "fetching input 2026--25 returned HTTP 404: " <>
               "Please don't repeatedly request this endpoint before it unlocks!" <> _ =
               Exception.message(e)
    end

    test "tells the session is probably invalid on HTTP 500" do
      http_expect(@endpoint, fn "GET", "/2023/day/1/input", conn ->
        conn
        |> put_resp_content_type("text/html", "iso-8859-1")
        |> send_resp(500, APIResponseFixtures.invalid_session_body())
      end)

      assert {:error, %HTTPError{cause: %Req.Response{status: 500}} = e} =
               API.fetch_input(client(), 2023, 1)

      assert "fetching input 2023--1 returned HTTP 500, " <>
               "the session cookie is probably invalid or expired" = Exception.message(e)
    end

    test "leaves non-text bodies out of the error message" do
      http_expect(@endpoint, fn "GET", "/2023/day/1/input", conn ->
        conn
        |> put_status(503)
        |> html("<html><body>Service Unavailable</body></html>")
      end)

      assert {:error, %HTTPError{} = e} = API.fetch_input(client(), 2023, 1)
      assert "fetching input 2023--1 returned HTTP 503" = Exception.message(e)
    end

    test "leaves decoded JSON bodies out of the error message" do
      http_expect(@endpoint, fn "GET", "/2023/day/1/input", conn ->
        json_resp(conn, 502, %{error: "bad gateway"})
      end)

      assert {:error, %HTTPError{} = e} = API.fetch_input(client(), 2023, 1)
      assert "fetching input 2023--1 returned HTTP 502" = Exception.message(e)
    end

    test "returns an HTTP error on transport error" do
      http_expect(@endpoint, fn "GET", "/2023/day/1/input", conn ->
        transport_error(conn, :timeout)
      end)

      assert {:error, %HTTPError{cause: %Req.TransportError{reason: :timeout}} = e} =
               API.fetch_input(client(), 2023, 1)

      assert "fetching input 2023--1 failed: timeout" = Exception.message(e)
    end
  end

  describe "fetch_puzzle/3" do
    test "the page answers 200: returns the page body" do
      page = PuzzlePageFixtures.two_parts_page()

      http_expect(@endpoint, fn "GET", "/2026/day/7", conn ->
        assert ["session=some-session"] = get_req_header(conn, "cookie")
        html(conn, page)
      end)

      assert {:ok, ^page} = API.fetch_puzzle(client(), 2026, 7)
    end

    test "the page answers another status: returns an HTTP error" do
      http_expect(@endpoint, fn "GET", "/2026/day/7", conn ->
        conn
        |> put_status(404)
        |> html("<html><body>Not Found</body></html>")
      end)

      assert {:error, %HTTPError{} = e} = API.fetch_puzzle(client(), 2026, 7)
      assert "fetching puzzle 2026--7 returned HTTP 404" <> _ = Exception.message(e)
    end

    test "transport error: returns an HTTP error" do
      http_expect(@endpoint, fn "GET", "/2026/day/7", conn ->
        transport_error(conn, :timeout)
      end)

      assert {:error, %HTTPError{} = e} = API.fetch_puzzle(client(), 2026, 7)
      assert "fetching puzzle 2026--7 failed: timeout" = Exception.message(e)
    end
  end

  describe "read_session/1" do
    @tag :tmp_dir
    test "returns the trimmed content of the cookie file", %{tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "session")
      File.write!(path, "abc123\n")

      assert {:ok, "abc123"} = API.read_session(path)
    end

    @tag :tmp_dir
    test "returns an error when the cookie file is missing", %{tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "missing")

      assert {:error, %MissingSessionError{path: ^path, reason: :enoent} = e} =
               API.read_session(path)

      assert "could not read session cookie file #{path}: no such file or directory" ==
               Exception.message(e)
    end
  end

  test "cookie_path/0 points to the session file in the home directory" do
    assert ".adventofcode.session" = Path.basename(API.cookie_path())
  end
end
