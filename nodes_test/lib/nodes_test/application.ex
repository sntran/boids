defmodule NodesTest.Application do
  @moduledoc """
  The test app: an HTTP server on `PORT` (default 4000) for the
  commands of the test (`NodesTest.Http`), and a process on each node
  that answers the messages of the other node (`NodesTest.Echo`).
  """
  use Application

  @impl true
  def start(_type, _args) do
    port = String.to_integer(System.get_env("PORT", "4000"))

    children = [
      NodesTest.Echo,
      NodesTest.Viewer,
      %{id: NodesTest.Http, start: {NodesTest.Http, :start_link, [port]}}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: NodesTest.Supervisor)
  end
end
