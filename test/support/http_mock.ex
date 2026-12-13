defmodule AoC.Test.HTTPMock do
  @moduledoc false

  alias AoC.Test.HTTPMock.EnableFlag
  alias Req.Test.Ownership

  require Logger

  defmacro __using__(_) do
    quote do
      import Plug.Conn
      import Req.Test, only: [json: 2, html: 2, text: 2, transport_error: 2]
      import unquote(__MODULE__)
    end
  end

  @doc false
  # Plugin integration for Req
  def attach(%Req.Request{} = request) do
    Req.Request.prepend_request_steps(request, http_mock: &req_step/1)
  end

  def req_step(%Req.Request{} = request) do
    case enabled?() do
      false ->
        request

      true ->
        case request.options[:retry] do
          false ->
            :ok

          other ->
            IO.warn(
              ":retry option should be set to false when using HTTPMock plugin for Req, got: #{inspect(other)}"
            )
        end

        request =
          update_in(request.options[:plug], fn
            nil ->
              __MODULE__

            plug ->
              raise "cannot use HTTPMock with request, plug is already defined to #{inspect(plug)}"
          end)

        # Since Req 0.7, the adapter is set to `Req.Plug` automatically from
        # `Req.new/1` or `Req.merge/2` ONLY, based on the options given to those
        # functions. A request step setting `options[:plug]` runs way after that,
        # so we have to swap the adapter ourselves or the request would hit the
        # network.
        %{request | adapter: Req.Plug}
    end
  end

  def enabled?(pid \\ self()) do
    GenServer.call(EnableFlag, {:enabled?, pid})
  end

  @doc """
  Mocks an HTTP server using `Req.Test` and returns the endpoint to call to
  access this mock server.

  To import this function as well as `Plug.Conn` and `json/2`, `html/2`,
  `text/2` and `transport_error/2` helpers, use the module:

        use AoC.Test.HTTPMock

  To define a server, call `mock_http_server` with a function that takes an HTTP
  method, a path and the `Plug.Conn` struct:

      endpoint =
        mock_http_server(fn
          "GET", "/hello", conn -> text(conn, "hello!")
          "POST", "/echo", conn -> json(conn, conn.body_params)
        end)

  It is also possible to pass a fn/1 or fn/2 that will only be passed the conn,
  or path and conn.

      endpoint =
        mock_http_server(fn
          "/hello", conn -> text(conn, "hello!")
          "/echo", conn -> json(conn, conn.body_params)
        end)

      endpoint =
        mock_http_server(fn
          conn -> text(conn, "hello!")
        end)

  ### Options

  * `:log` - a Logger level or `false` to log the requests. Defaults to `false`.

  ### Test process

  The `conn` will carry the PID of the test process in `conn.private.parent`. So
  it is possible to assert that a route has been called.

  Note that the mock has been reimplemented with `Req.Test` and so the "parent"
  process and the mock http process will be the same.

      endpoint =
        mock_http_server(fn
          "/hello/expected", conn ->
            send(conn.private.parent, :called)
            text(conn, "hello!")
          "/hello/other", conn ->
            text(conn, "hello!")
        end)

      Req.get(endpoint <> "/hello/expected")

      assert_receive :called
  """
  def mock_http_server(handler) when is_function(handler) do
    endpoint = new_endpoint()
    :ok = http_stub(endpoint, handler)
    endpoint
  end

  def json_resp(conn, status_code, data) do
    conn
    |> Plug.Conn.put_status(status_code)
    |> Req.Test.json(data)
  end

  def new_endpoint do
    "http://etl-test-#{System.unique_integer([:positive])}:7357"
  end

  def http_stub(endpoint, handler) when is_binary(endpoint) and is_function(handler) do
    Req.Test.stub({__MODULE__, endpoint}, build_request_handler(handler, self()))
  end

  def http_expect(endpoint, n \\ 1, handler) when is_binary(endpoint) and is_function(handler) do
    Req.Test.expect({__MODULE__, endpoint}, n, build_request_handler(handler, self()))
    Req.Test.verify_on_exit!()
  end

  def http_allow(endpoint, parent, pid) when is_binary(endpoint) do
    Req.Test.allow({__MODULE__, endpoint}, parent, pid)
  end

  def http_disable_mock do
    EnableFlag.disable(self())
  end

  @doc """
  Deletes all mocks for the current test process.
  """
  def clear_http_server_mocks do
    Ownership.cleanup_owner(Ownership, self())
  end

  def verify_http_server_on_exit!(context \\ %{}) do
    Req.Test.verify_on_exit!(context)
  end

  defp build_request_handler(handler, parent) do
    handler = wrap_handler(handler)

    fn conn ->
      conn =
        conn
        |> Plug.Conn.fetch_query_params()
        |> Plug.Conn.put_private(:parent, parent)

      route = conn.request_path

      Logger.debug("[http_mock] #{conn.method} #{route}")
      call_handler(handler, conn.method, route, conn)
    end
  end

  defp wrap_handler(handler) when is_function(handler, 1) do
    fn _, _, conn -> handler.(conn) end
  end

  defp wrap_handler(handler) when is_function(handler, 2) do
    fn _, route, conn -> handler.(route, conn) end
  end

  defp wrap_handler(handler) when is_function(handler, 3) do
    handler
  end

  def endpoint_of(conn) do
    "http://#{conn.host}:#{conn.port}"
  end

  def send_parent(conn, message) do
    send(conn.private.parent, message)
  end

  @doc false
  # Plug implementation for Req.Test
  def call(conn, []) do
    Req.Test.call(conn, {__MODULE__, endpoint_of(conn)})
  end

  defp call_handler(handler, method, route, conn) do
    handler.(method, route, conn)
  rescue
    # Sometimes we can have a race condition between the assertions in the

    e in ExUnit.AssertionError ->
      reraise e, __STACKTRACE__

    e in FunctionClauseError ->
      {handler_clause_error?, mod, fun, meta} =
        case __STACKTRACE__ do
          [{mod, fun, [^method, ^route, %Plug.Conn{}], meta} | _] -> {true, mod, fun, meta}
          [{mod, fun, [^route, %Plug.Conn{}], meta} | _] -> {true, mod, fun, meta}
          _ -> {false, nil, nil, []}
        end

      if handler_clause_error? do
        file = Keyword.get(meta, :file, "no-file")
        line = to_string(Keyword.get(meta, :line, "no-line"))

        Logger.warning("""
        Your mock_http_server callback did not match the called route.

        ROUTE

        #{method} #{route}


        CALLBACK

        #{inspect(mod)}.#{fun}/3
        #{file}:#{line}


        CONN

        #{inspect(conn, pretty: true)}


        ERROR

        #{Exception.format_banner(:error, e, __STACKTRACE__)}
        """)

        Plug.Conn.send_resp(
          conn,
          500,
          "Your mock_http_server callback did not match the given arguments"
        )
      else
        reraise e, __STACKTRACE__
      end
  end
end
