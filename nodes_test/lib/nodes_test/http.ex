defmodule NodesTest.Http do
  @moduledoc """
  A small HTTP/1.1 server on `gen_tcp`: one request for each
  connection, and an answer in JSON. In a Worker, the runtime of
  BEAM.com gives each request to this listener as a TCP connection.
  """
  require Logger

  def start_link(port) do
    {:ok, listener} = :gen_tcp.listen(port, [:binary, active: false, reuseaddr: true])
    pid = spawn_link(fn -> accept(listener) end)
    :ok = :gen_tcp.controlling_process(listener, pid)
    {:ok, pid}
  end

  defp accept(listener) do
    {:ok, socket} = :gen_tcp.accept(listener)
    pid = spawn(fn -> receive(do: (:go -> serve(socket))) end)
    :ok = :gen_tcp.controlling_process(socket, pid)
    send(pid, :go)
    accept(listener)
  end

  defp serve(socket) do
    case read_head(socket, "") do
      {:ok, head} ->
        [line | _] = String.split(head, "\r\n")
        [_method, target | _] = String.split(line, " ")
        %URI{path: path, query: query} = URI.parse(target)
        params = URI.decode_query(query || "")

        {status, body} =
          try do
            {200, NodesTest.Probe.handle(path, params)}
          catch
            kind, reason ->
              Logger.error(Exception.format(kind, reason, __STACKTRACE__))
              {500, %{error: inspect({kind, reason})}}
          end

        json = IO.iodata_to_binary(:json.encode(body, &encode/2))

        :gen_tcp.send(socket, [
          "HTTP/1.1 #{status} OK\r\ncontent-type: application/json\r\n",
          "content-length: #{byte_size(json)}\r\nconnection: close\r\n\r\n",
          json
        ])

      _error ->
        :ok
    end

    :gen_tcp.close(socket)
  end

  defp read_head(socket, acc) do
    case :binary.split(acc, "\r\n\r\n") do
      [head, _rest] ->
        {:ok, head}

      [_] ->
        case :gen_tcp.recv(socket, 0, 10_000) do
          {:ok, data} -> read_head(socket, acc <> data)
          error -> error
        end
    end
  end

  # nil as null, the other atoms, the pids and the tuples as text, and the
  # other terms as :json encodes them.
  defp encode(nil, _encoder), do: "null"

  defp encode(value, _encoder) when is_atom(value) and value not in [true, false],
    do: :json.encode_binary(Atom.to_string(value))

  defp encode(value, _encoder) when is_pid(value) or is_reference(value) or is_tuple(value),
    do: :json.encode_binary(inspect(value))

  defp encode(value, encoder), do: :json.encode_value(value, encoder)
end
