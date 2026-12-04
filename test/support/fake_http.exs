defmodule AoC.Test.FakeHTTP do
  @handler_key :aoc_test_fake_http_handler

  def stub(handler) when is_function(handler, 1) do
    Application.put_env(:aoc, @handler_key, {self(), handler})
  end

  def stub_response(status, body \\ "") do
    stub(fn _ -> Req.Response.new(status: status, body: body) end)
  end

  def stub_transport_error(reason) do
    stub(fn _ -> Req.TransportError.exception(reason: reason) end)
  end

  def reset do
    Application.delete_env(:aoc, @handler_key)
  end

  def run(request) do
    case Application.fetch_env(:aoc, @handler_key) do
      {:ok, {pid, handler}} ->
        send(pid, {__MODULE__, :request, describe(request)})
        {request, handler.(request)}

      :error ->
        raise "unexpected HTTP request in tests: #{URI.to_string(request.url)}"
    end
  end

  defp describe(request) do
    %{
      method: request.method,
      url: URI.to_string(request.url),
      cookie: Req.Request.get_header(request, "cookie")
    }
  end
end
