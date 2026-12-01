defmodule NodesTest.Echo do
  @moduledoc """
  A registered process on each node. It sends each message
  `{from, ref, term}` back to `from` as `{ref, node(), term}`.
  """
  use GenServer

  def start_link(_options), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil), do: {:ok, nil}

  @impl true
  def handle_info({from, ref, term}, state) do
    send(from, {ref, node(), term})
    {:noreply, state}
  end

  def handle_info(_other, state), do: {:noreply, state}
end
