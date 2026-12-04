defmodule AoC.API do
  @moduledoc false
  @mix_version Mix.Project.get!().project() |> Keyword.fetch!(:version)
  defp user_agent do
    "github.com/lud/aoc #{@mix_version}"
  end

  def fetch_input(year, day) do
    get_http(input_url(year, day))
  end

  def fetch_puzzle(year, day) do
    get_http(puzzle_url(year, day))
  end

  def error_message(:missing_cookie, _kind, _year, _day) do
    "The session cookie is missing. Save it in #{cookie_path()}, see the README for how to install it."
  end

  def error_message({:cookie_unreadable, path, posix}, _kind, _year, _day) do
    "Could not read the session cookie file #{path}: #{:file.format_error(posix)}"
  end

  def error_message(:offline, _kind, _year, _day) do
    "Could not reach adventofcode.com, are you offline?"
  end

  def error_message({:transport, :closed}, _kind, _year, _day) do
    "The connection to adventofcode.com was closed before the response was complete."
  end

  def error_message({:transport, :econnreset}, _kind, _year, _day) do
    "The connection to adventofcode.com was reset."
  end

  def error_message({:transport, _reason}, _kind, _year, _day) do
    "A network error occurred while contacting adventofcode.com."
  end

  def error_message({:exception, exception}, _kind, _year, _day) do
    "Unexpected error while contacting adventofcode.com: #{Exception.message(exception)}"
  end

  def error_message({:exit, _reason}, _kind, _year, _day) do
    "The HTTP client stopped unexpectedly while contacting adventofcode.com."
  end

  def error_message({:http_status, 404}, :puzzle, year, day) do
    "Puzzle #{year} day #{day} is not available yet (HTTP 404)"
  end

  def error_message({:http_status, 404}, :input, year, day) do
    "Input for #{year} day #{day} is not available yet (HTTP 404)"
  end

  def error_message({:http_status, status}, _kind, _year, _day) when status in [400, 500] do
    "Unexpected response from adventofcode.com (HTTP #{status}). " <>
      "The session cookie may be invalid or expired, check the one in #{cookie_path()}."
  end

  def error_message({:http_status, status}, _kind, _year, _day) do
    "Unexpected response from adventofcode.com (HTTP #{status})"
  end

  def error_message(:invalid_cookie, _kind, _year, _day) do
    "The session cookie is invalid or expired. Install a fresh one in #{cookie_path()}, see the README."
  end

  def error_message(:puzzle_description_not_found, _kind, year, day) do
    "Could not find the puzzle description in the page of #{year} day #{day}."
  end

  defp input_url(year, day) do
    "https://adventofcode.com/#{year}/day/#{day}/input"
  end

  defp puzzle_url(year, day) do
    "https://adventofcode.com/#{year}/day/#{day}"
  end

  defp get_http(url) do
    with {:ok, cookie} <- read_cookie() do
      req_opts = [
        method: :get,
        url: url,
        headers: ["user-agent": user_agent(), cookie: "session=#{cookie}"],
        retry: false
      ]

      request(Keyword.merge(req_opts, Application.get_env(:aoc, :req_options, [])))
    end
  end

  defp request(opts) do
    case Req.request(opts) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:http_status, status}}

      {:error, %Req.TransportError{reason: reason}}
      when reason in [:econnrefused, :nxdomain, :timeout, :enetunreach, :ehostunreach] ->
        {:error, :offline}

      {:error, %Req.TransportError{reason: reason}} ->
        {:error, {:transport, reason}}

      {:error, exception} ->
        {:error, {:exception, exception}}
    end
  rescue
    e -> {:error, {:exception, e}}
  catch
    :exit, reason -> {:error, {:exit, reason}}
  end

  def cookie_path do
    case Application.fetch_env(:aoc, :cookie_path) do
      {:ok, path} ->
        path

      :error ->
        home = find_home_dir()
        Path.join(home, ".adventofcode.session")
    end
  end

  defp find_home_dir do
    case :os.type() do
      {:unix, _} -> System.fetch_env!("HOME")
      {:win32, _} -> System.fetch_env!("USERPROFILE")
    end
  end

  defp read_cookie do
    path = cookie_path()

    case File.read(path) do
      {:ok, content} ->
        case String.trim(content) do
          "" -> {:error, :missing_cookie}
          cookie -> {:ok, cookie}
        end

      {:error, :enoent} ->
        {:error, :missing_cookie}

      {:error, posix} ->
        {:error, {:cookie_unreadable, path, posix}}
    end
  end
end
