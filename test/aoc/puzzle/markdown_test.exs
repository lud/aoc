defmodule AoC.Puzzle.MarkdownTest do
  use ExUnit.Case, async: true

  alias AoC.Puzzle.Markdown

  @fixtures Path.expand("../../support/fixtures/puzzle", __DIR__)

  @part_one_markdown ~S"""
  ## --- Day 1: Trebuchet?! ---

  Something is wrong with global snow production, and you've been selected to take a look. The Elves have even given you a map; on it, they've used stars to mark the top fifty locations that are likely to be having problems.

  You've been doing this long enough to know that to restore snow operations, you need to check all *fifty stars* by December 25th.

  You try to ask why they can't just use a weather machine ("not powerful enough") and where they're even sending you ("the sky") and why your map looks mostly blank ("you sure ask a lot of questions") and hang on did you just say the sky ("of course, where do you think snow comes from") when you realize that the Elves are already loading you into a trebuchet ("please hold still, we need to strap you in").

  The newly-improved calibration document consists of lines of text; each line originally contained a specific *calibration value* that the Elves now need to recover. On each line, the calibration value can be found by combining the *first digit* and the *last digit* (in that order) to form a single *two-digit number*.

  For example:

  ```
  1abc2
  pqr3stu8vwx
  a1b2c3d4e5f
  treb7uchet
  ```

  In this example, the calibration values of these four lines are `12`, `38`, `15`, and `77`. Adding these together produces `*142*`.

  Consider your entire calibration document. *What is the sum of all of the calibration values?*
  """

  @part_two_markdown ~S"""
  ## --- Part Two ---

  Your calculation isn't quite right. It looks like some of the digits are actually *spelled out with letters*: `one`, `two`, `three`, `four`, `five`, `six`, `seven`, `eight`, and `nine` *also* count as valid "digits".

  Equipped with this new information, you now need to find the real first and last digit on each line. For example:

  ```
  two1nine
  eightwothree
  abcone2threexyz
  xtwone3four
  4nineeightseven2
  zoneight234
  7pqrstsixteen
  ```

  In this example, the calibration values are `29`, `83`, `13`, `24`, `42`, `14`, and `76`. Adding these together produces `*281*`.

  *What is the sum of all of the calibration values?*
  """

  defp fixture(name) do
    File.read!(Path.join(@fixtures, name))
  end

  defp page(main_html) do
    """
    <!DOCTYPE html>
    <html lang="en-us">
    <head>
    <meta charset="utf-8"/>
    <title>Day 9 - Advent of Code 2023</title>
    </head>
    <body>
    <header><div><h1 class="title-global"><a href="/">Advent of Code</a></h1><nav><ul><li><a href="/2023/about">[About]</a></li><li><a href="/2023/settings">[Settings]</a></li><li><a href="/2023/auth/logout">[Log Out]</a></li></ul></nav><div class="user">Some User <span class="star-count">2*</span></div></div></header>
    <main>
    #{main_html}
    </main>
    </body>
    </html>
    """
  end

  defp article(body_html) do
    ~s(<article class="day-desc">#{body_html}</article>)
  end

  defp convert(html) do
    assert {:ok, markdown} = Markdown.from_html(html)
    assert is_binary(markdown)
    String.trim(markdown)
  end

  defp convert_article(body_html) do
    body_html |> article() |> page() |> convert()
  end

  describe "converting the puzzle page to Markdown" do
    test "a page with Part One only gives the content of its single article.day-desc" do
      assert convert(fixture("part-one.html")) == String.trim(@part_one_markdown)
    end

    test "a page with both parts gives the two article.day-desc contents, in page order, joined with a blank line" do
      assert convert(fixture("both-parts.html")) ==
               String.trim(@part_one_markdown) <> "\n\n" <> String.trim(@part_two_markdown)
    end

    test "anything outside article.day-desc is left out, such as \"Your puzzle answer was …\"" do
      for name <- ["part-one.html", "both-parts.html"] do
        markdown = convert(fixture(name))

        for outside <- [
              "Your puzzle answer was",
              "54644",
              "53348",
              "Both parts of this puzzle are complete",
              "return to your Advent calendar",
              "get your puzzle input",
              "Answer:",
              "Share",
              "Bluesky",
              "Advent of Code",
              "Some User",
              "[Log Out]",
              "[Calendar]",
              "Sponsor",
              "Day 1 - Advent of Code 2023",
              "Oh, hello",
              "window.",
              "GoogleAnalyticsObject"
            ] do
          refute markdown =~ outside, "#{name}: #{inspect(outside)} should be left out"
        end
      end

      html =
        page("""
        <p>Before the puzzle.</p>
        #{article("<p>First part.</p>")}
        <p>Your puzzle answer was <code>123</code>.</p>
        #{article("<p>Second part.</p>")}
        <p>Your puzzle answer was <code>456</code>.</p>
        """)

      assert convert(html) == "First part.\n\nSecond part."
    end

    test "h2 becomes ## <text>, e.g. ## --- Day 1: Trebuchet?! ---" do
      assert convert_article("<h2>--- Day 1: Trebuchet?! ---</h2>") ==
               "## --- Day 1: Trebuchet?! ---"

      assert convert_article(~s(<h2 id="part2">--- Part Two ---</h2>)) == "## --- Part Two ---"
    end

    test "p becomes a paragraph of its text" do
      assert convert_article("<p>The Elves are having trouble reading the values.</p>") ==
               "The Elves are having trouble reading the values."
    end

    test "each block (h2, p, pre, list) is separated from the next block by one blank line" do
      body = """
      <h2>--- Day 9: Blocks ---</h2>
      <p>First paragraph.</p>
      <ul>
      <li>first item</li>
      <li>second item</li>
      </ul>
      <p>Second paragraph.</p>
      <pre><code>abc
      def
      </code></pre>
      <ol>
      <li>ordered item</li>
      </ol>
      <p>Third paragraph.</p>
      <p>Fourth paragraph.</p>
      """

      assert convert_article(body) ==
               String.trim(~S"""
               ## --- Day 9: Blocks ---

               First paragraph.

               - first item
               - second item

               Second paragraph.

               ```
               abc
               def
               ```

               - ordered item

               Third paragraph.

               Fourth paragraph.
               """)
    end

    test "pre becomes a fenced code block holding the raw text of the block, lines kept as is" do
      body = "<pre>..#..\n  .##.\n\n#   #\n    x\n</pre>"

      assert convert_article(body) == "```\n..#..\n  .##.\n\n#   #\n    x\n```"
    end

    test "a pre wrapping code (with em inside, as on AoC pages) gives a fence holding only the raw text, with no backticks or * from the inner tags" do
      body = "<pre><code>..O..\n.<em>O</em>.O.\n<em>OOO</em>..\n</code></pre>"

      assert convert_article(body) == "```\n..O..\n.O.O.\nOOO..\n```"
    end

    test "a pre whose inner tags are separated by whitespace-only lines keeps those lines as is" do
      body = "<pre><code><em>x</em>\n<em>y</em>\n</code></pre>"

      assert convert_article(body) == "```\nx\ny\n```"
    end

    test "a list nested in an item gives its items as indented - lines right under that item" do
      body =
        "<ul>\n<li>parent\n<ul>\n<li>child <code>a</code></li>\n<li>child2</li>\n</ul>\n</li>\n<li>next</li>\n</ul>"

      assert convert_article(body) == "- parent\n  - child `a`\n  - child2\n- next"
    end

    test "an HTML comment inside a block is left out" do
      assert convert_article("<p>a <!-- hidden --> b</p>") =~ ~r/\Aa\s+b\z/
    end

    test "whitespace around the content of a block does not break its Markdown" do
      body =
        "<h2>\n--- Day 1 ---\n</h2><p>\nHello\n</p><p>next</p><ul>\n<li>\n<code>x</code>\n</li>\n</ul>"

      assert convert_article(body) == "## --- Day 1 ---\n\nHello\n\nnext\n\n- `x`"
    end

    test "a pre ending with a blank line keeps it" do
      body = "<pre><code>a\n\n</code></pre>"

      assert convert_article(body) == "```\na\n\n```"
    end

    test "ul items become - lines" do
      body = "<ul>\n<li>apples</li>\n<li>pears</li>\n</ul>"

      assert convert_article(body) == "- apples\n- pears"
    end

    test "items of one list are on consecutive lines, with no blank line between them" do
      body = "<ul>\n<li>apples</li>\n<li>pears</li>\n<li>plums</li>\n</ul>"

      assert convert_article(body) == "- apples\n- pears\n- plums"
    end

    test "ol items become - lines" do
      body = "<ol>\n<li>first step</li>\n<li>second step</li>\n</ol>"

      assert convert_article(body) == "- first step\n- second step"
    end

    test "inline code and em inside a list item are converted (- `x`, - *y*)" do
      body =
        "<ul>\n<li><code>x</code></li>\n<li><em>y</em></li>\n<li>a <code>b</code> and <em>c</em></li>\n</ul>"

      assert convert_article(body) == "- `x`\n- *y*\n- a `b` and *c*"
    end

    test "inline code becomes `text`" do
      assert convert_article("<p>Combine <code>12</code> and <code>38</code>.</p>") ==
               "Combine `12` and `38`."
    end

    test "inline em becomes *text*" do
      assert convert_article(
               ~s(<p>Check all <em class="star">fifty stars</em> by the <em>25th</em>.</p>)
             ) ==
               "Check all *fifty stars* by the *25th*."
    end

    test "code wrapping em (the answer) becomes `*42*`" do
      assert convert_article("<p>This produces <code><em>42</em></code>.</p>") ==
               "This produces `*42*`."
    end

    test "a link keeps its text only, without the URL" do
      markdown =
        convert_article(
          ~s(<p>Loading you into a <a href="https://en.wikipedia.org/wiki/Trebuchet" target="_blank">trebuchet</a> now.</p>)
        )

      assert markdown == "Loading you into a trebuchet now."
      refute markdown =~ "wikipedia"
    end

    test "any other inline tag (e.g. span with a title) keeps its text only" do
      markdown =
        convert_article(
          ~s|<p>Hang on <span title="Some hidden joke.">and</span> wait <span class="quiet">(quietly)</span>.</p>|
        )

      assert markdown == "Hang on and wait (quietly)."
      refute markdown =~ "hidden joke"
    end

    test "HTML entities are decoded, in text and in pre blocks (&lt; gives <, &gt; gives >, &amp; gives &)" do
      body =
        "<p>Compare a &lt; b, c &gt; d, e &amp; f and <code>-&gt;</code>.</p>\n" <>
          "<pre><code>&lt;--&gt;\n&amp;&amp;\n</code></pre>"

      assert convert_article(body) ==
               "Compare a < b, c > d, e & f and `->`.\n\n```\n<-->\n&&\n```"
    end

    test "the text is not Markdown-escaped (*, _, # in the text stay as is)" do
      body =
        "<p>A * B, snake_case_name, #1 and <code>#.#</code> stay.</p>\n" <>
          "<pre><code>#.*_\n_*.#\n</code></pre>"

      assert convert_article(body) ==
               "A * B, snake_case_name, #1 and `#.#` stay.\n\n```\n#.*_\n_*.#\n```"
    end

    test "a page without any article.day-desc gives {:error, :puzzle_description_not_found}" do
      assert {:error, :puzzle_description_not_found} =
               Markdown.from_html(page("<p>Please don't repeatedly request this endpoint.</p>"))

      assert {:error, :puzzle_description_not_found} =
               Markdown.from_html(page("<article><p>Not a puzzle description.</p></article>"))
    end
  end

  describe ~s|converting the puzzle page to Markdown, a logged-out page (a "[Log In]" link in the header) gives {:error, :invalid_cookie}| do
    test "with Part One shown" do
      assert {:error, :invalid_cookie} = Markdown.from_html(fixture("logged-out-part-one.html"))
    end

    test "with both parts shown" do
      assert {:error, :invalid_cookie} = Markdown.from_html(fixture("logged-out-both-parts.html"))
    end

    test "a \"[Log In]\" link outside the header, in the puzzle text of a logged-in page, is converted as text" do
      body = ~s(<p>Press <a href="/auth/login">[Log In]</a> to start.</p>)

      assert convert_article(body) == "Press [Log In] to start."
    end
  end
end
