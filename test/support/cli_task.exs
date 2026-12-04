defmodule AoC.Test.Shell do
  def _print(_output, kind, iodata) do
    send(message_target(), {__MODULE__, kind, format(iodata)})
  end

  def _halt(n) do
    send(message_target(), {__MODULE__, :halt, n})
    throw({__MODULE__, :halt, n})
  end

  defp format(iodata) do
    iodata
    |> IO.ANSI.format(false)
    |> IO.iodata_to_binary()
  end

  defp message_target do
    case Process.get(:"$callers") do
      [parent | _] -> parent
      _ -> self()
    end
  end
end

defmodule AoC.Test.CLITask do
  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias AoC.Test.Shell

  @custom_defaults_key :aoc_custom_defaults

  def setup_shell do
    previous = CliMate.CLI.shell()
    CliMate.CLI.put_shell(Shell)
    previous
  end

  def restore_shell(previous) do
    CliMate.CLI.put_shell(previous)
  end

  def new_command_session do
    :persistent_term.erase(@custom_defaults_key)
    :ok
  end

  def run(module, argv) do
    new_command_session()

    {{{outcome, log}, stdout}, stderr} = with_io(:stderr, fn -> capture_stdout(module, argv) end)

    shell = drain_shell([])

    {status, raised} =
      case outcome do
        :returned -> {0, nil}
        {:halted, n} -> {n, nil}
        {:raised, formatted} -> {nil, formatted}
      end

    output =
      Enum.join([stdout, stderr, log | Enum.map(shell, fn {_kind, text} -> text end)], "\n")

    %{
      status: status,
      raised: raised,
      stdout: stdout,
      stderr: stderr,
      log: log,
      shell: shell,
      output: output
    }
  end

  defp capture_stdout(module, argv) do
    with_io(fn -> with_log(fn -> run_catching(module, argv) end) end)
  end

  defp run_catching(module, argv) do
    module.run(argv)
    :returned
  catch
    :throw, {Shell, :halt, n} -> {:halted, n}
    kind, reason -> {:raised, Exception.format(kind, reason, __STACKTRACE__)}
  end

  defp drain_shell(acc) do
    receive do
      {Shell, :halt, _} -> drain_shell(acc)
      {Shell, kind, text} -> drain_shell([{kind, text} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end
end
