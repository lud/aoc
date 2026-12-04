Code.require_file("support/fake_http.exs", __DIR__)
Code.require_file("support/cli_task.exs", __DIR__)

Application.put_env(:aoc, :req_options, adapter: AoC.Test.FakeHTTP)

Application.put_env(
  :aoc,
  :cookie_path,
  Path.join([File.cwd!(), "tmp", "test-no-cookie", ".adventofcode.session"])
)

ExUnit.start()
