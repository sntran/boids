ExUnit.start()

defmodule BoidsExamples.TestHTTP do
  # A request of HTTP/1.1 to the server of the tests, with gen_tcp. The
  # result is the status, the headers (as a map) and the body.
  def get(path) do
    port = :ranch.get_port(:boids_examples_http)
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    :ok = :gen_tcp.send(socket, "GET #{path} HTTP/1.1\r\nhost: localhost\r\nconnection: close\r\n\r\n")
    [head, body] = socket |> read_all("") |> String.split("\r\n\r\n", parts: 2)
    ["HTTP/1.1 " <> status | lines] = String.split(head, "\r\n")

    headers =
      Map.new(lines, fn line ->
        [key, value] = String.split(line, ": ", parts: 2)
        {String.downcase(key), value}
      end)

    {String.to_integer(binary_part(status, 0, 3)), headers, body}
  end

  defp read_all(socket, acc) do
    case :gen_tcp.recv(socket, 0, 5000) do
      {:ok, data} -> read_all(socket, acc <> data)
      {:error, :closed} -> acc
    end
  end
end
