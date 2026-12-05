defmodule BoidsExamples.Fork.Boid do
  @moduledoc ~S"""
  A boid of a fork: a `gen_boid` whose rules and callbacks are funs of
  the script. Each boid of a fork is such a boid, also a boid that the
  script starts with `boids:add/2`.

  The options of a boid are those of `boids_boid` (its rules can be funs
  of the script), and three keys of the fork:

  - `kind`: the name of a kind of the spec, for the page. It goes into the
    data of the boid (`#{kind => Kind}`), when the data is a map or
    nothing.
  - `decide`: a fun `fun(Seen, Boid) -> Boid`, before the forces of the
    rules at each step (`handle_decide/2`): it can change the rules, the
    speed, the data or the state of the boid (`boids_boid:update/2`).
  - `act`: a fun `fun(Boid) -> Boid`, after the movement (`handle_act/1`).

  `Seen` has what the library gives (see `gen_boid`), and `game` (the
  state of the game), `keys` (the keys of the page that are down),
  `pointer`, and `sense` (the values of the gestures and the motion, see
  `BoidsExamples.Fork.Sense`).

  The budgets of a step: a step (from the sense to the act, with the
  rules) uses 200,000 reductions and 200 ms at most, the process 16 MB
  of memory, and the data of the boid 10,000 words. A boid that goes over stops: the warden of the fork
  (`BoidsExamples.Fork.Warden`) stops a step that does not end, and the
  page tells it.
  """
  @behaviour :gen_boid

  alias BoidsExamples.Fork.{Allow, Eval}

  @doc """
  Start a boid of a fork, as `boids:add/2` does: `{ok, Id}` or
  `{error, Reason}`. A fork has a limit of boids (`BOIDS_MAX`).
  """
  def add(%{world: space, budgets: %{boids: most}} = session, options) do
    with {:ok, options} <- options(options),
         :ok <- limit(space, most) do
      {fork, library} = Map.split(options, [:kind, :decide, :act])
      id = Map.get_lazy(library, :id, &make_ref/0)
      args = %{session: session, options: Map.put(library, :id, id), fork: fork}

      case :gen_boid.start(space, __MODULE__, args) do
        {:ok, _pid} -> {:ok, id}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  defp options(options) when is_map(options), do: check_funs(options)

  defp options(options) when is_list(options) do
    if Enum.all?(options, &match?({key, _} when is_atom(key), &1)),
      do: check_funs(Map.new(options)),
      else: {:error, :bad_options}
  end

  defp options(_options), do: {:error, :bad_options}

  defp check_funs(options) do
    cond do
      not fun_or_nil(options[:decide], 2) -> {:error, {:bad_option, {:decide, options[:decide]}}}
      not fun_or_nil(options[:act], 1) -> {:error, {:bad_option, {:act, options[:act]}}}
      true -> {:ok, options}
    end
  end

  defp fun_or_nil(nil, _arity), do: true
  defp fun_or_nil(fun, arity), do: is_function(fun, arity)

  defp limit(space, most) do
    if :boids.count(space) < most, do: :ok, else: {:error, {:limit, most}}
  end

  @doc "The reason of a boid that did not start, as a text."
  def reason({:limit, most}), do: "a fork has #{most} boids at most."
  def reason({:bad_option, {key, value}}), do: "the option #{key} is not good: #{inspect(value, limit: 5)}"
  def reason(:bad_options), do: "the options of a boid are a map."
  def reason(reason), do: inspect(reason, limit: 5)

  # --- gen_boid ----------------------------------------------------------

  @impl true
  def init(%{session: session, options: options, fork: fork}) do
    Process.put(Allow.key(), session)
    Process.put(:"$boids_fork_boid", fork)
    Eval.limit(session.budgets.step.memory)
    # An error of the script is not an error of the server: the warden
    # gives it to the page, and the log does not get it.
    Logger.put_process_level(self(), :none)
    send(session.warden, {:watch, self(), {:boid, options.id, Map.get(fork, :kind)}, session.budgets.step})

    data =
      case {Map.get(fork, :kind), Map.get(options, :data)} do
        {nil, data} -> data
        {kind, nil} -> %{kind: kind}
        {kind, data} when is_map(data) -> Map.put_new(data, :kind, kind)
        {_kind, data} -> data
      end

    {:ok, if(data == nil, do: options, else: Map.put(options, :data, data))}
  end

  # The start of a step: its mark for the warden, and what the script sees.
  @impl true
  def handle_sense(seen, boid) do
    %{table: table} = Process.get(Allow.key())
    if Process.get(Allow.tools()) == nil, do: Process.put(Allow.tools(), [seen.lookup, seen.related])
    {:reductions, reductions} = Process.info(self(), :reductions)
    :ets.insert(table, {{:step, self()}, System.monotonic_time(:microsecond), reductions})
    [{:game, game}] = :ets.lookup(table, :game)
    [{:input, keys, pointer}] = :ets.lookup(table, :input)
    [{:sense, sense}] = :ets.lookup(table, :sense)
    {:ok, Map.merge(seen, %{game: game, keys: keys, pointer: pointer, sense: sense}), boid}
  end

  @impl true
  def handle_decide(seen, boid) do
    case Process.get(:"$boids_fork_boid") do
      %{decide: decide} -> same(decide.(seen, boid), boid, "decide")
      _ -> {:ok, boid}
    end
  end

  # The most words of the data of a boid.
  @data 10_000

  # The end of a step: the act of the script, then the budget of the step.
  @impl true
  def handle_act(boid) do
    result =
      case Process.get(:"$boids_fork_boid") do
        %{act: act} -> same(act.(boid), boid, "act")
        _ -> {:ok, boid}
      end

    %{table: table, budgets: %{step: budget}} = Process.get(Allow.key())
    [{_, start, before}] = :ets.lookup(table, {:step, self()})
    :ets.delete(table, {:step, self()})
    {:reductions, reductions} = Process.info(self(), :reductions)
    time = div(System.monotonic_time(:microsecond) - start, 1000)

    cond do
      reductions - before > budget.reductions -> {:stop, {:shutdown, {:over, :reductions}}, boid}
      time > budget.time -> {:stop, {:shutdown, {:over, :time}}, boid}
      big?(result) -> {:stop, {:shutdown, {:bad, "its data has more than #{@data} words"}}, boid}
      true -> result
    end
  end

  # The data of a boid goes into its row of the world at each step, and
  # each neighbor reads it: it is small.
  defp big?({:ok, %{data: data}}), do: :erts_debug.flat_size(data) > @data
  defp big?(_result), do: false

  # A fun of the script gives the boid back, with the same id.
  defp same(%{id: id} = new, %{id: id}, _what), do: {:ok, new}

  defp same(other, boid, what),
    do: {:stop, {:shutdown, {:bad, "#{what} gave #{inspect(other, limit: 4)}, and not the boid with its id"}}, boid}

  @impl true
  def handle_cast(_message, boid), do: {:noreply, boid}

  @impl true
  def handle_info(_message, boid), do: {:noreply, boid}
end
