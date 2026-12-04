# Test list: fetch the puzzle description

Spec: `~/specs/aoc-fetch-puzzle.md`


## Batch: api-requests (done)

- requests to adventofcode.com
  - the puzzle request goes to `https://adventofcode.com/<year>/day/<day>`, day not padded (e.g. `https://adventofcode.com/2023/day/1`), with the session cookie read from the cookie file
  - a cookie file with a trailing newline sends `session=<value>` without the newline
  - the input request sends the session cookie
  - without a cookie file
    - downloading the input returns `{:error, :missing_cookie}` and makes no request
    - downloading the puzzle returns `{:error, :missing_cookie}` and makes no request
    - the message says the session cookie is missing and gives the cookie path (`AoC.API.cookie_path/0`) and the README to install it
  - an empty or whitespace-only cookie file is treated as a missing cookie: `{:error, :missing_cookie}`, same message, no request
  - an unreadable cookie file (e.g. a directory at the cookie path) returns `{:error, reason}` with a reason other than `:missing_cookie` and an explicit message, makes no request and does not raise
  - a connection refused, a DNS failure (`nxdomain`) and a timeout each return `{:error, :offline}`
    - after a single attempt, no retry, for the input and for the puzzle
    - with the message "Could not reach adventofcode.com, are you offline?"
  - any other transport error (e.g. `:closed`, `:econnreset`) returns `{:error, reason}` with an explicit message, not an `inspect`, after a single attempt, no retry, for the input and for the puzzle
  - an unexpected HTTP status returns `{:error, {:http_status, status}}`, without the body
    - a 404 on the puzzle gives the message "Puzzle <year> day <day> is not available yet (HTTP 404)", day not padded (e.g. `Puzzle 2026 day 5 is not available yet (HTTP 404)`)
    - a 404 on the input gives an explicit message saying the day is not available yet, with the status
    - a 400 or 500 gives an explicit message with the status, and the response body is not in it
    - a 500 or 503 response is requested once, with no retry, for the input and for the puzzle
    - a 429 or 408 response is requested once, with no retry, for the input and for the puzzle
  - an exception raised by the HTTP layer (through the test seam) is returned as an `{:error, reason}` whose message is explicit, not an `inspect`, and is not raised
  - `:invalid_cookie` and `:puzzle_description_not_found` each have an explicit message, not an `inspect` of the term

## Batch: markdown-conversion (done)

- converting the puzzle page to Markdown (from fixture HTML, no network)
  - a page with Part One only gives the content of its single `article.day-desc`
  - a page with both parts gives the two `article.day-desc` contents, in page order, joined with a blank line
  - anything outside `article.day-desc` is left out, such as "Your puzzle answer was …"
  - `h2` becomes `## <text>`, e.g. `## --- Day 1: Trebuchet?! ---`
  - `p` becomes a paragraph of its text
  - each block (`h2`, `p`, `pre`, list) is separated from the next block by one blank line
  - `pre` becomes a fenced code block holding the raw text of the block, lines kept as is
  - a `pre` wrapping `code` (with `em` inside, as on AoC pages) gives a fence holding only the raw text, with no backticks or `*` from the inner tags
  - `ul` items become `- ` lines
  - items of one list are on consecutive lines, with no blank line between them
  - `ol` items become `- ` lines
  - a list nested in an item gives its items as `  - ` lines (indented by two spaces) right under that item
  - inline `code` and `em` inside a list item are converted (`` - `x` ``, `- *y*`)
  - inline `code` becomes `` `text` ``
  - inline `em` becomes `*text*`
  - `code` wrapping `em` (the answer) becomes `` `*42*` ``
  - a link keeps its text only, without the URL
  - any other inline tag (e.g. `span` with a title) keeps its text only
  - HTML entities are decoded, in text and in `pre` blocks (`&lt;` gives `<`, `&gt;` gives `>`, `&amp;` gives `&`)
  - the text is not Markdown-escaped (`*`, `_`, `#` in the text stay as is)
  - a page without any `article.day-desc` gives `{:error, :puzzle_description_not_found}`
  - a logged-out page (a "[Log In]" link in the header) gives `{:error, :invalid_cookie}`
    - with Part One shown
    - with both parts shown
- packaging
  - the HTML parser (e.g. Floki) is a dependency of `mix.exs` with no `only:` and no `optional: true`, so it ships to users' projects

## Batch: puzzle-storage (done)

- detecting Part Two
  - a description containing the `--- Part Two ---` heading has Part Two
  - a description without that heading does not have Part Two
  - a description written from a page with both parts is detected as having Part Two on the next run: no request is made
- getting the puzzle description for a year and day
  - the file is `priv/puzzles/<year>/day-<DD>.md`, day zero-padded (e.g. `priv/puzzles/2023/day-01.md`)
  - a local file with Part Two
    - is used without any request, the cookie file is not needed
  - a local file without Part Two
    - is downloaded again, with one request only
    - is replaced with the new description when the download succeeds, Part Two included once unlocked
    - is kept unchanged when the download fails, and the result gives its path and the reason it could not be refreshed
      - on a connection error
      - on an HTTP error status
      - on a missing cookie (no request)
      - on a logged-out page (`:invalid_cookie`), nothing from that page is written
      - on a page without `article.day-desc`
  - no local file
    - the description is downloaded and written, and the path returned
    - a failed download returns the error and writes no file
    - a logged-out page returns `{:error, :invalid_cookie}` and writes no file, even with Part One shown
  - writing a description creates `priv/puzzles/.gitignore` with `*` and `!.gitignore` when missing
  - an existing `priv/puzzles/.gitignore` is not overwritten
  - downloading an input still creates `priv/input/.gitignore` with `*` and `!.gitignore` when missing

## Batch: fetch-input-task (done)

- `mix aoc.fetch_input`
  - takes `--year`/`-y` and `--day`/`-d`, defaulting to the values set with `mix aoc.set`
  - `--help` prints the usage
  - downloads the input into `priv/input/<year>/day-<DD>.inp` and prints its path
  - with an existing input file, makes no request, keeps the file unchanged and prints its path
  - a failed download writes no file and its explicit message goes through `CLI.halt_error/1` (non-zero exit)
    - for each of: connection error, HTTP error status, missing cookie, unreadable cookie file, exception raised by the HTTP layer
  - in each error case above, no stacktrace, no uncaught exception and no `inspect` of the error term is shown
  - does not request the puzzle
- `mix aoc.fetch` (deprecated)
  - behaves as `mix aoc.fetch_input` in each of the cases above: same file written, same output apart from the command name in the usage, same errors and exit status
  - prints no deprecation warning when run

## Batch: fetch-puzzle-task (done)

- `mix aoc.fetch_puzzle`
  - takes `--year`/`-y` and `--day`/`-d`, defaulting to the values set with `mix aoc.set`
  - `--help` prints the usage
  - order of requests
    - with the input already local, no input request is made
    - with no local input and no description file with Part Two, the input is downloaded first, then the puzzle is requested
    - with no local input and a description file with Part Two, the input is downloaded (one request), the puzzle is not requested, and the description path is printed
    - with no local input, the downloaded input is written to `priv/input/<year>/day-<DD>.inp`, and a second run makes no input request
    - requests are sequential: the puzzle request starts after the input request has returned
    - when getting the input fails, the puzzle is not requested and the input's explicit message goes through `CLI.halt_error/1` (non-zero exit)
      - for each of: connection error, HTTP error status, missing cookie, unreadable cookie file, exception raised by the HTTP layer
      - even when a puzzle file is local, with or without Part Two, and the local description path is not printed
  - with the input local and a description file with Part Two, makes no request, needs no cookie file, and prints the description path
  - on success, nothing about the input is printed (no input path, no input URL, no "Fetching …/input" or "Writing input …" log); the output shows the description path, and the Part Two notice when due (the "Using default year/day" warnings of `mix aoc.set` and a progress line naming the puzzle URL are allowed)
  - prints a short notice when the description file does not contain Part Two yet
    - after a download
    - after a failed refresh that kept the local file
  - prints no such notice when the file contains Part Two
  - with a local file but a failed refresh, prints the path, a warning that it could not be refreshed, and the reason's explicit message, and exits with status 0
    - for each of: connection error, HTTP error status, missing cookie, invalid cookie, unreadable cookie file, exception raised by the HTTP layer
  - with the input local, no local description file and a failed puzzle download, the puzzle's explicit message goes through `CLI.halt_error/1` (non-zero exit)
    - for each of: connection error, HTTP error status, missing cookie, invalid cookie, description not found, unreadable cookie file, exception raised by the HTTP layer
  - in each error case above, no stacktrace, no uncaught exception and no `inspect` of the error term is shown

## Batch: create-task (done)

- `mix aoc.create`
  - with the input downloaded, then fetches the puzzle description as `mix aoc.fetch_puzzle` does, after the input, never at the same time
  - with the input already local, makes no input request and fetches the puzzle description
  - with the input local and a description file with Part Two, makes no request and the cookie file is not needed
  - with no local input and a description file with Part Two, downloads the input (one request) and does not request the puzzle
  - prints the path of the description file along with the solution module, test module and input paths
  - prints the same short notice as `mix aoc.fetch_puzzle` when the description file does not contain Part Two yet, and none when it does
  - when the input download fails
    - the puzzle is not requested
    - it warns with the input's explicit message
      - for each of: connection error, HTTP error status, missing cookie, unreadable cookie file, exception raised by the HTTP layer
    - it still creates the solution module and the test module, formats and compiles, and exits with status 0
    - with a local description file, it prints the description path
      - and, when that file has no Part Two, warns that it could not be refreshed and prints the no-Part-Two notice
      - and, when that file has Part Two, gives no "could not be refreshed" warning and no Part Two notice
    - with no local description file, it prints no description path and only the input's warning (no separate puzzle warning)
  - when the puzzle download fails and no description file is local
    - it warns with the explicit message
      - for each of: connection error, HTTP error status, missing cookie, invalid cookie, description not found, unreadable cookie file, exception raised by the HTTP layer
    - it still completes everything else, prints the other paths, and exits with status 0
  - when a local description file without Part Two could not be refreshed
    - it prints its path, warns that it could not be refreshed with the reason's explicit message, prints the no-Part-Two notice, completes everything else and exits with status 0
      - for each of: connection error, HTTP error status, missing cookie, invalid cookie, unreadable cookie file, exception raised by the HTTP layer
  - with a missing cookie file and a download needed (no local input, or a description without Part Two), it warns with the missing-cookie message, makes no request, and completes everything else
  - with a missing cookie file, the input local and a description file with Part Two, it prints no cookie warning
  - in each error case above, the solution module and the test module are still created, formatted and compiled, the command exits with status 0, and no stacktrace, no crashed `Task` and no `inspect` of an error term is shown

## Batch: docs-and-readme (done)

- task documentation
  - `mix aoc.fetch_puzzle` has a `@shortdoc` and a `@moduledoc` including its usage (options `--year`, `--day`)
  - `mix aoc.fetch_input` has a `@shortdoc` and a `@moduledoc` including its usage
  - the `@shortdoc` and `@moduledoc` of `mix aoc.fetch` say it is deprecated in favor of `mix aoc.fetch_input`
  - the `@moduledoc` of `mix aoc.create` mentions the puzzle description
  - the docs of `aoc.create`, `aoc.run`, `aoc.fetch` and `aoc.fetch_input` say `priv/input`, not `priv/inputs`
- README
  - the generator (`dev/doc_gen/generator.ex`) renders `aoc.fetch_puzzle` and `aoc.fetch_input`, with their usage
  - `README.md` has an `rdmx aoc:task_doc` block and a table-of-contents entry for `aoc.fetch_puzzle` and for `aoc.fetch_input`
  - `README.md` has no `aoc.fetch` task section and no `aoc.fetch` table-of-contents entry, and one line says `aoc.fetch` is still available as a deprecated alias of `aoc.fetch_input`
  - the Quickstart says `mix aoc.create` also downloads the puzzle description, and points to `priv/puzzles/2023/day-01.md` next to `priv/input/2023/day-01.inp`
  - the Quickstart and TL;DR do not mention `mix aoc.fetch`
  - `README.md` says `priv/input`, never `priv/inputs`
  - `mix rdmx.update README.md` leaves `README.md` unchanged (it is up to date)
