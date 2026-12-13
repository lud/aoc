defmodule AoC.API.Errors do
  @moduledoc false

  defmodule MissingSessionError do
    @moduledoc false

    defexception [:path, :reason]

    def message(%{path: path, reason: reason}) do
      "could not read session cookie file #{path}: #{:file.format_error(reason)}"
    end
  end

  defmodule HTTPError do
    @moduledoc false

    defexception [:what, :year, :day, :cause]

    def message(%{cause: %Req.Response{status: 500}} = e) do
      "fetching #{e.what} #{e.year}--#{e.day} returned HTTP 500, " <>
        "the session cookie is probably invalid or expired"
    end

    def message(%{cause: %Req.Response{status: status} = response} = e) do
      case plain_text_body(response) do
        {:ok, text} -> "fetching #{e.what} #{e.year}--#{e.day} returned HTTP #{status}: #{text}"
        :error -> "fetching #{e.what} #{e.year}--#{e.day} returned HTTP #{status}"
      end
    end

    def message(%{cause: cause} = e) do
      "fetching #{e.what} #{e.year}--#{e.day} failed: #{Exception.message(cause)}"
    end

    defp plain_text_body(%Req.Response{body: body} = response) when is_binary(body) do
      if Enum.any?(
           Req.Response.get_header(response, "content-type"),
           &String.starts_with?(&1, "text/plain")
         ) do
        {:ok, String.trim(body)}
      else
        :error
      end
    end

    defp plain_text_body(_), do: :error
  end
end
