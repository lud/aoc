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

    opts[:req_options]
    |> Req.new()
    |> Req.merge(impl_opts)
    |> put_default_partial_chain()
  end

  # Mint 1.12 decodes every CA of the trust store with strict ASN.1 rules and
  # crashes on some (e.g. Cloudflare One's Gateway CA) unless :partial_chain is
  # given. This is the default of :ssl: chains must end at a trusted root.
  defp put_default_partial_chain(%Req.Request{options: %{finch: _}} = req) do
    req
  end

  defp put_default_partial_chain(req) do
    partial_chain = &unknown_ca/1

    connect_options =
      Keyword.update(
        Map.get(req.options, :connect_options, []),
        :transport_opts,
        [partial_chain: partial_chain],
        &Keyword.put_new(&1, :partial_chain, partial_chain)
      )

    Req.merge(req, connect_options: connect_options)
  end

  defp unknown_ca(_certs), do: :unknown_ca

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
