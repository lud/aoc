defmodule AoC.Gitignore do
  @moduledoc false

  def ensure(dir) do
    File.mkdir_p!(dir)
    path = Path.join(dir, ".gitignore")

    if File.regular?(path) do
      :ok
    else
      File.write!(path, "*\n!.gitignore\n")
    end
  end
end
