defmodule SymphonyElixirWeb.RawBodyReader do
  @moduledoc false

  @spec read_body(Plug.Conn.t(), keyword()) :: {:ok, binary(), Plug.Conn.t()}
  def read_body(conn, opts) do
    read_body_chunks(conn, opts, "")
  end

  defp read_body_chunks(conn, opts, acc) do
    case Plug.Conn.read_body(conn, opts) do
      {:ok, body, conn} ->
        full_body = acc <> body
        {:ok, full_body, Plug.Conn.put_private(conn, :raw_body, full_body)}

      {:more, chunk, conn} ->
        read_body_chunks(conn, opts, acc <> chunk)
    end
  end
end
