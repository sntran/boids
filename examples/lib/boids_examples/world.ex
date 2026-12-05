defmodule BoidsExamples.World do
  @moduledoc """
  A world that the visitors share: one scene of a module, which all the
  visitors of its page see (`c:BoidsExamples.Scene.shared/0`). The other
  scenes have one visitor each.

  One process of this module has the scene, with its name from the module
  of the scene (`name/1`):

  - The first visitor starts it. The process takes one place of the line
    (`BoidsExamples.Line`) for all the visitors, and starts the scene.
  - When all the places are in use, the process waits in the line, and
    its visitors wait with it: each one gets the messages of the line
    (`{BoidsExamples.Line, {:wait, TEXT}}`, then `{BoidsExamples.Line,
    :free}`) from this process. Then the visitors call
    `BoidsExamples.Scene.start/2` again, and get the scene.
  - Each visitor gets the scene with its own key `player` (its process),
    so that the module knows whose moment it makes and whose message it
    gets. The module gets `c:BoidsExamples.Scene.join/2` when a visitor
    comes, and `c:BoidsExamples.Scene.leave/2` when a visitor goes.
  - When the last visitor goes, the process stops the world, gives its
    place back, and stops.
  """
  use GenServer, restart: :temporary

  @doc "The name of the process of the shared world of a module."
  @spec name(module()) :: atom()
  def name(module), do: Module.concat(module, SharedWorld)

  @doc """
  Join the shared world of a module, as the process that calls: `{:ok,
  SCENE}`, `{:wait, TEXT}` while the world waits for a place of the line,
  or `{:error, TEXT}`. The first visitor starts the world with its
  argument. The argument of the other visitors has no effect.
  """
  def join(module, arg), do: join(module, arg, 3)

  defp join(module, arg, tries) do
    pid =
      case GenServer.start(__MODULE__, {module, arg}, name: name(module)) do
        {:ok, pid} -> pid
        {:error, {:already_started, pid}} -> pid
        {:error, {:shutdown, reason}} -> reason
      end

    if is_pid(pid), do: GenServer.call(pid, {:join, self()}, 10_000), else: {:error, pid}
  catch
    # The world stopped between the start and the call: its last visitor
    # went at that time. A new world starts.
    :exit, _reason when tries > 1 -> join(module, arg, tries - 1)
  end

  @doc """
  The process that calls leaves the shared world. When it was the last
  visitor, the world stops before this function returns, so that the
  limit counts it no more.
  """
  def leave(world) do
    GenServer.call(world, {:leave, self()}, 10_000)
  catch
    :exit, _reason -> :ok
  end

  @doc "The visitors of the shared world of a module, in the order of their arrival."
  @spec visitors(module()) :: [pid()]
  def visitors(module) do
    case Process.whereis(name(module)) do
      nil -> []
      pid -> GenServer.call(pid, :visitors)
    end
  catch
    :exit, _reason -> []
  end

  # --- GenServer -----------------------------------------------------------

  # The state: the module, the argument of the first visitor, the scene
  # (nil while the world waits for a place), the text of the line, and the
  # visitors with the references of their monitors.
  @impl true
  def init({module, arg}) do
    state = %{module: module, arg: arg, scene: nil, wait: nil, visitors: []}

    case BoidsExamples.Line.enter() do
      :ok ->
        case open(state) do
          {:ok, state} -> {:ok, state}
          {:error, reason} -> {:stop, {:shutdown, reason}}
        end

      {:wait, text} ->
        {:ok, %{state | wait: text}}
    end
  end

  @impl true
  def handle_call({:join, visitor}, _from, %{visitors: visitors} = state) do
    state =
      if List.keymember?(visitors, visitor, 0),
        do: state,
        else: %{state | visitors: visitors ++ [{visitor, Process.monitor(visitor)}]}

    case state.scene do
      nil ->
        {:reply, {:wait, state.wait}, state}

      scene ->
        :ok = call(state.module, :join, [scene, visitor])
        {:reply, {:ok, Map.merge(scene, %{world: self(), player: visitor, guard: make_ref()})}, state}
    end
  end

  def handle_call({:leave, visitor}, _from, state), do: gone(visitor, state, :ok)
  def handle_call(:visitors, _from, state), do: {:reply, Enum.map(state.visitors, &elem(&1, 0)), state}

  # The line: a place is free for the world, or the number of the world in
  # the line changed. The visitors get the same messages.
  @impl true
  def handle_info({BoidsExamples.Line, :free}, %{scene: nil} = state) do
    case open(state) do
      {:ok, state} ->
        tell(state, {BoidsExamples.Line, :free})
        {:noreply, state}

      {:error, _reason} ->
        {:stop, :normal, state}
    end
  end

  def handle_info({BoidsExamples.Line, {:wait, text}} = message, %{scene: nil} = state) do
    tell(state, message)
    {:noreply, %{state | wait: text}}
  end

  def handle_info({:DOWN, _ref, :process, visitor, _reason}, state) do
    case gone(visitor, state, :ok) do
      {:reply, :ok, state} -> {:noreply, state}
      {:stop, :normal, :ok, state} -> {:stop, :normal, state}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  # The world stops with this process, also after an error.
  @impl true
  def terminate(_reason, state), do: close(state)

  # Start the scene of the module, with the place of the line of this process.
  defp open(%{module: module, arg: arg} = state) do
    case module.start(arg) do
      {:ok, scene} ->
        {:ok, %{state | scene: Map.put(scene, :module, module), wait: nil}}

      {:error, _reason} = error ->
        :ok = BoidsExamples.Line.leave()
        error
    end
  end

  # A visitor goes. After the last visitor, the world stops.
  defp gone(visitor, %{visitors: visitors} = state, reply) do
    case List.keytake(visitors, visitor, 0) do
      nil ->
        {:reply, reply, state}

      {{^visitor, ref}, rest} ->
        Process.demonitor(ref, [:flush])
        if state.scene, do: :ok = call(state.module, :leave, [state.scene, visitor])
        state = %{state | visitors: rest}

        if rest == [] do
          close(state)
          {:stop, :normal, reply, %{state | scene: nil}}
        else
          {:reply, reply, state}
        end
    end
  end

  defp close(%{scene: nil}), do: :ok

  defp close(%{scene: %{space: space}}) do
    :boids.stop_world(space)
    BoidsExamples.Line.leave()
  end

  defp tell(%{visitors: visitors}, message), do: for({pid, _ref} <- visitors, do: send(pid, message))

  # An optional callback of the module of the scene.
  defp call(module, name, args) do
    if function_exported?(module, name, length(args)), do: apply(module, name, args), else: :ok
  end
end
