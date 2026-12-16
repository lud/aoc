defmodule AoC.API do
  @moduledoc false

  alias AoC.API.Errors.HTTPError
  alias AoC.API.Errors.MissingSessionError

  defstruct [:req]

  @mix_version Mix.Project.get!().project() |> Keyword.fetch!(:version)

  @opts_schema NimbleOptions.new!(
                 session: [type: :string, required: true],
                 req_options: [type: :keyword_list, default: []]
               )

  def new(opts) do
    opts = NimbleOptions.validate!(opts, @opts_schema)
    %__MODULE__{req: build_req_client(opts)}
  end

  defp build_req_client(opts) do
    impl_opts = [
      base_url: "https://adventofcode.com",
      headers: [
        "user-agent": "github.com/lud/aoc #{@mix_version}",
        cookie: "session=#{opts[:session]}"
      ]
    ]

    Req.merge(Req.new(opts[:req_options]), impl_opts)
  end

  def fetch_input(%__MODULE__{} = client, year, day) do
    fetch(client, "input", year, day, "/#{year}/day/#{day}/input")
  end

  def fetch_puzzle(%__MODULE__{} = client, year, day) do
    fetch(client, "puzzle", year, day, "/#{year}/day/#{day}")
  end

  defp fetch(%__MODULE__{req: req}, what, year, day, url) do
    case Req.get(req, url: url) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{} = response} ->
        {:error, %HTTPError{what: what, year: year, day: day, cause: response}}

      {:error, reason} ->
        {:error, %HTTPError{what: what, year: year, day: day, cause: reason}}
    end
  end

  def read_session(path \\ cookie_path()) do
    case File.read(path) do
      {:ok, content} -> {:ok, String.trim(content)}
      {:error, reason} -> {:error, %MissingSessionError{path: path, reason: reason}}
    end
  end

  def cookie_path do
    Path.join(find_home_dir(), ".adventofcode.session")
  end

  defp find_home_dir do
    case :os.type() do
      {:unix, _} -> System.fetch_env!("HOME")
      {:win32, _} -> System.fetch_env!("USERPROFILE")
    end
  end
end
