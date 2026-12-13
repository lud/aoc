defmodule AoC.Test.Fixtures.APIResponseFixtures do
  def missing_session_body do
    "Puzzle inputs differ by user.  Please log in to get your puzzle input.\n"
  end

  def locked_puzzle_body do
    "Please don't repeatedly request this endpoint before it unlocks! " <>
      "The calendar countdown is synchronized with the server time; " <>
      "the link will be enabled on the calendar the instant this puzzle becomes available.\n"
  end

  def invalid_session_body do
    """
    <!DOCTYPE HTML PUBLIC "-//IETF//DTD HTML 2.0//EN">
    <html><head>
    <title>500 Internal Server Error</title>
    </head><body>
    <h1>Internal Server Error</h1>
    <p>The server encountered an internal error or
    misconfiguration and was unable to complete
    your request.</p>
    </body></html>
    """
  end
end
