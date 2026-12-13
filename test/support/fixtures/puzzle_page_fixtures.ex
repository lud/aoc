defmodule AoC.Test.Fixtures.PuzzlePageFixtures do
  @two_parts_path Path.join(__DIR__, "puzzle/two_parts.html")
  @part_one_path Path.join(__DIR__, "puzzle/part_one.html")

  @external_resource @two_parts_path
  @external_resource @part_one_path

  @two_parts_page File.read!(@two_parts_path)
  @part_one_page File.read!(@part_one_path)

  def two_parts_page, do: @two_parts_page

  def part_one_page, do: @part_one_page

  def two_parts_markdown do
    """
    ## --- Day 7: Lantern Sorting ---

    The workshop lanterns arrived in a big crate, and the Elves need them sorted before the evening shift starts.

    The crate list looks like this:

    ```
    a < b
    c > d
    e = f
    ```

    Each line compares two lanterns. Lanterns marked with `<` must come first, and the value `x = 42` is only an example. The final answer is **`17`**, as computed by `3 * 4 + 5`.

    - `a` is the brightest lantern.
    - Lanterns can be grouped:
      - `b` is in group **one**.
      - `c` is in `group two`.
    - A lantern priced at 2 * 3 coins is **cheap**.

    The Elves are **very** grateful.

    This paragraph was opened before the previous one was closed, and the **glowing lantern** is the last one.

    Read the previous day if needed, or read about the lights.

    What is the **total brightness** of all lanterns? Each lantern you sort earns **one star**.

    ## --- Part Two ---

    Now the Elves want the lanterns sorted in **reverse**.

    ```
    z
    y
    ```

    What is the **reversed brightness**?
    """
  end

  def part_one_markdown do
    """
    ## --- Day 7: Lantern Sorting ---

    The workshop lanterns arrived in a big crate.

    What is the **total brightness** of all lanterns?
    """
  end
end
