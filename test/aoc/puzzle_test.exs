defmodule AoC.PuzzleTest do
  use ExUnit.Case, async: true
  use AoC.Test.HTTPMock

  alias AoC.API.Errors.HTTPError
  alias AoC.API.Errors.MissingSessionError
  alias AoC.Puzzle
  alias AoC.Test.Fixtures.PuzzlePageFixtures

  @endpoint "http://adventofcode.com:443"
  @moduletag :capture_log

  defp description(inner_html) do
    """
    <html><body><main>
    <article class="day-desc">#{inner_html}</article>
    </main></body></html>
    """
  end

  describe "to_markdown/1" do
    test "the anonymized page with both parts solved: returns the two descriptions in order" do
      assert {:ok, PuzzlePageFixtures.two_parts_markdown()} ==
               Puzzle.to_markdown(PuzzlePageFixtures.two_parts_page())
    end

    test "the anonymized page with only the first part: returns the first description only" do
      assert {:ok, markdown} = Puzzle.to_markdown(PuzzlePageFixtures.part_one_page())
      assert PuzzlePageFixtures.part_one_markdown() == markdown
      refute markdown =~ "--- Part Two ---"
    end

    test "the page around the descriptions is not in the markdown" do
      assert {:ok, two_parts} = Puzzle.to_markdown(PuzzlePageFixtures.two_parts_page())
      assert {:ok, part_one} = Puzzle.to_markdown(PuzzlePageFixtures.part_one_page())

      for markdown <- [two_parts, part_one],
          absent <- [
            "fixture-user-name",
            "12*",
            "14*",
            "Your puzzle answer was",
            "1234",
            "5678",
            "Fixture Sponsor",
            "sponsors",
            "Both parts of this puzzle are complete",
            "Share",
            "Bluesky",
            "Mastodon",
            "get your puzzle input",
            "Answer:",
            "[Submit]"
          ] do
        refute markdown =~ absent
      end
    end

    test "<em> in text: **text**" do
      assert {:ok, "The lantern is **very** bright.\n"} =
               Puzzle.to_markdown(description("<p>The lantern is <em>very</em> bright.</p>"))
    end

    test "<em> around <code>: **`code`**" do
      assert {:ok, "The answer is **`17`**.\n"} =
               Puzzle.to_markdown(description("<p>The answer is <em><code>17</code></em>.</p>"))
    end

    test "inline <code> holding <em>: backticks around the plain code, no **" do
      assert {:ok, "The value `x = 42` is an example.\n"} =
               Puzzle.to_markdown(
                 description("<p>The value <code>x = <em>42</em></code> is an example.</p>")
               )
    end

    test "pre > code holding <em> and &lt;/&gt;: a fenced block with the plain code" do
      html = description("<pre><code>a &lt; b\n<em>c</em> &gt; d\ne = <em>f</em>\n</code></pre>")

      assert {:ok, "```\na < b\nc > d\ne = f\n```\n"} = Puzzle.to_markdown(html)
    end

    test "&lt; in inline code: decoded inside the backticks" do
      assert {:ok, "Marked with `<` first.\n"} =
               Puzzle.to_markdown(description("<p>Marked with <code>&lt;</code> first.</p>"))
    end

    test "a link: its text only, no URL" do
      assert {:ok, "Read the previous day first.\n"} =
               Puzzle.to_markdown(
                 description(~S|<p>Read the <a href="/2026/day/6">previous day</a> first.</p>|)
               )
    end

    test "a span with a title: its content rendered as usual, the title's text absent" do
      html =
        description(~S|<p>Before the <span title="A hover joke."><em>evening</em></span>.</p>|)

      assert {:ok, "Before the **evening**.\n"} = Puzzle.to_markdown(html)
    end

    test "a list: one `- ` line per item" do
      assert {:ok, "- `a` is first.\n- b is **second**.\n"} =
               Puzzle.to_markdown(
                 description(
                   "<ul>\n<li><code>a</code> is first.</li>\n<li>b is <em>second</em>.</li>\n</ul>"
                 )
               )
    end

    test "a list nested in an item: its items indented under that item" do
      html =
        description("""
        <ul>
        <li>Grouped:
        <ul>
        <li>b</li>
        <li>c</li>
        </ul>
        </li>
        <li>d</li>
        </ul>
        """)

      assert {:ok, "- Grouped:\n  - b\n  - c\n- d\n"} = Puzzle.to_markdown(html)
    end

    test "an ordered list: one numbered line per item" do
      assert {:ok, "1. a\n2. b\n3. c\n"} =
               Puzzle.to_markdown(description("<ol><li>a</li><li>b</li><li>c</li></ol>"))
    end

    test "a list item whose content is a <p>: the paragraph's content as the item's text" do
      assert {:ok, "- a **b**\n- c\n"} =
               Puzzle.to_markdown(
                 description("<ul><li><p>a <em>b</em></p></li><li><p>c</p></li></ul>")
               )
    end

    test "a tag not named above, inside a paragraph: its content rendered inline" do
      assert {:ok, "Press the **red** button now.\n"} =
               Puzzle.to_markdown(
                 description("<p>Press the <kbd><em>red</em> button</kbd> now.</p>")
               )
    end

    test "a tag not named above, beside the paragraphs: its content as a paragraph of its own" do
      html = description("<p>First.</p><div>Second <em>part</em>.</div><p>Third.</p>")

      assert {:ok, "First.\n\nSecond **part**.\n\nThird.\n"} = Puzzle.to_markdown(html)
    end

    test "an unclosed <p> followed by another paragraph: two paragraphs, in order" do
      html = description("<p>The Elves are <em>very</em> grateful.\n<p>Then they leave.</p>")

      assert {:ok, "The Elves are **very** grateful.\n\nThen they leave.\n"} =
               Puzzle.to_markdown(html)
    end

    test "no article.day-desc in the page: returns an error" do
      html = "<html><body><main><p>Nothing to see.</p></main></body></html>"

      assert {:error, _} = Puzzle.to_markdown(html)
    end
  end

  describe "ensure_local/3, no stored puzzle" do
    @describetag :tmp_dir

    test "the download succeeds: writes the markdown and returns its path", %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir, session: "secret-session\n")
      page = PuzzlePageFixtures.part_one_page()

      http_expect(@endpoint, fn "GET", "/2026/day/7", conn ->
        assert ["session=secret-session"] = get_req_header(conn, "cookie")
        html(conn, page)
      end)

      expected_path = Path.join([opts[:dir], "2026", "day-07.md"])

      assert {:ok, ^expected_path} = Puzzle.ensure_local(2026, 7, opts)
      assert PuzzlePageFixtures.part_one_markdown() == File.read!(expected_path)
      assert ["day-07.md"] == File.ls!(Path.join(opts[:dir], "2026"))
    end

    test "no .gitignore in the puzzles directory: writes one", %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir, session: "secret-session")
      expect_page(PuzzlePageFixtures.part_one_page())

      assert {:ok, _} = Puzzle.ensure_local(2026, 7, opts)
      assert "*\n!.gitignore\n" == File.read!(Path.join(opts[:dir], ".gitignore"))
    end

    test "a .gitignore already there: leaves it unchanged", %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir, session: "secret-session")
      gitignore = Path.join(opts[:dir], ".gitignore")
      File.mkdir_p!(opts[:dir])
      File.write!(gitignore, "custom\n")
      expect_page(PuzzlePageFixtures.part_one_page())

      assert {:ok, _} = Puzzle.ensure_local(2026, 7, opts)
      assert "custom\n" == File.read!(gitignore)
    end

    test "no session file: returns the error, sends no request, writes nothing",
         %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir)
      session_path = opts[:session_path]
      stub_any_request()

      assert {:error, %MissingSessionError{path: ^session_path}} =
               Puzzle.ensure_local(2026, 7, opts)

      refute_received :request_sent
      assert [] == files_under(opts[:dir])
    end
  end

  describe "ensure_local/3, a stored puzzle containing --- Part Two ---" do
    @describetag :tmp_dir

    test "no session file: returns its path, sends no request, leaves the file unchanged",
         %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir)
      path = store_puzzle(opts, "## --- Day 7: A ---\n\nOne.\n\n## --- Part Two ---\n\nTwo.\n")
      stub_any_request()

      assert {:ok, ^path} = Puzzle.ensure_local(2026, 7, opts)
      refute_received :request_sent
      assert "## --- Day 7: A ---\n\nOne.\n\n## --- Part Two ---\n\nTwo.\n" == File.read!(path)
    end
  end

  describe "ensure_local/3, a stored puzzle without --- Part Two ---" do
    @describetag :tmp_dir

    test "the download succeeds: overwrites the file, returns its path", %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir, session: "secret-session")
      path = store_puzzle(opts, "## --- Day 7: A ---\n\nOne.\n")
      expect_page(PuzzlePageFixtures.two_parts_page())

      assert {:ok, ^path} = Puzzle.ensure_local(2026, 7, opts)
      assert PuzzlePageFixtures.two_parts_markdown() == File.read!(path)
    end

    test "the download fails: returns its error, leaves the file unchanged",
         %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir, session: "secret-session")
      path = store_puzzle(opts, "## --- Day 7: A ---\n\nOne.\n")

      http_expect(@endpoint, fn "GET", "/2026/day/7", conn ->
        conn
        |> put_status(404)
        |> html("<html><body>Not Found</body></html>")
      end)

      assert {:error, %HTTPError{cause: %Req.Response{status: 404}}} =
               Puzzle.ensure_local(2026, 7, opts)

      assert "## --- Day 7: A ---\n\nOne.\n" == File.read!(path)
    end

    test "the page holds no description: returns its error, leaves the file unchanged",
         %{tmp_dir: tmp_dir} do
      opts = opts(tmp_dir, session: "secret-session")
      path = store_puzzle(opts, "## --- Day 7: A ---\n\nOne.\n")
      expect_page("<html><body><main><p>Nothing</p></main></body></html>")

      assert {:error, _} = Puzzle.ensure_local(2026, 7, opts)
      assert "## --- Day 7: A ---\n\nOne.\n" == File.read!(path)
    end
  end

  defp opts(tmp_dir, session_opts \\ []) do
    session_path = Path.join(tmp_dir, "session")

    case Keyword.fetch(session_opts, :session) do
      {:ok, session} -> File.write!(session_path, session)
      :error -> :ok
    end

    [
      dir: Path.join(tmp_dir, "puzzles"),
      session_path: session_path,
      req_options: [plugins: [AoC.Test.HTTPMock], retry: false]
    ]
  end

  defp expect_page(page) do
    http_expect(@endpoint, fn "GET", "/2026/day/7", conn -> html(conn, page) end)
  end

  defp stub_any_request do
    http_stub(@endpoint, fn conn ->
      send_parent(conn, :request_sent)
      html(conn, PuzzlePageFixtures.two_parts_page())
    end)
  end

  defp store_puzzle(opts, content) do
    path = Path.join([opts[:dir], "2026", "day-07.md"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
    path
  end

  defp files_under(dir) do
    dir
    |> Path.join("**")
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
  end
end
