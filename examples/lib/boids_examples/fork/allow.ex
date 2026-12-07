defmodule BoidsExamples.Fork.Allow do
  @moduledoc """
  The allowlist of a fork: what the code of a visitor can do. The model
  is the restricted shell of BEAM.com (`examples/worker/src/worker_shell.erl`):
  `erl_eval` evaluates the code, and gives each call to a function of
  this module, which allows it or refuses it.

  There are two checks, with one list:

  - **The check of the forms** (`forms/1`), before the evaluation. It
    refuses a call of a function that the list does not have (when the
    code names the module and the function), a reference to a named
    function (`fun M:F/A`, `fun F/A`, `&M.f/1`: such a fun can call any
    function with no check), `receive`, a record, a map generator, the
    name of a module that is not in the list, a struct (the atom
    `__struct__`, but the struct of a range), and a segment of a binary
    with a size that is not a number in the code.
  - **The check of each call** (`call/3`), while the code runs: each
    call of a function, each operator, and each call of a fun that does
    not come from the code. It checks the arguments too: a function of
    the boids API gets only the world of the session (the world in the
    process dictionary of the calling process), and a function that can
    make a large term gets a small argument.

  A fun of the code keeps the check: `erl_eval` evaluates its body with
  this module, also when a boid calls it as a rule.

  Elixir code is expanded to the same Erlang forms (`BoidsExamples.Fork.Eval`),
  so it gets the same two checks.

  The list:

  - the data modules of `worker_shell.erl`, with these changes: no
    `filename` (it reads the environment and the current folder), from
    `io_lib` only `format/2` and `fwrite/2` (`fread/2` makes atoms), no
    `binary:copy/2`, `binary:replace/3,4` and `string:copies/2` (they
    make a large value from a small one in one call);
  - the operators and the functions of `erlang` for data, with no message,
    no process, no atom from a text, and no process dictionary;
  - the vector and steering helpers of the library (`boids_vec`,
    `boids_steer`), the grids and the fields (`boids_grid`, `boids_field`,
    `boids_hex`, `boids_hex_field`), and the boid as a value
    (`boids_boid`);
  - from `boids`, the functions that read or change a world, only for the
    world of the session. `boids:add/2` starts a boid of the fork
    (`BoidsExamples.Fork.Boid`), with the budgets of its steps;
  - from Elixir: `Enum`, `Map`, `List`, `Keyword`, `Tuple`, `Integer`,
    `Float`, `MapSet`, `Range`, a part of `String`, `Access.get`,
    `Kernel.inspect/1`, `String.Chars.to_string/1`, and the exceptions
    of `raise`;
  - the text of the code: `IO.puts/1`, `IO.inspect/1,2` and
    `io:format/1,2`, with no device. In a cell of a notebook, the group
    leader of the cell keeps the text (`BoidsExamples.Fork.Output`).

  A cell of a notebook (`BoidsExamples.Notebook`) has the same list, and
  three more functions, only in a notebook: `boids:start_world/1` starts
  the world of the notebook (one world: a second call replaces it),
  `Notebook.game/3` starts the game of that world (as the keys `game`
  and `step` of a fork: a second call replaces the game), and
  `Mix.install/1,2` with the library `boids` does nothing, because the
  page has the library already. The world of a notebook is the process
  of the world (as `boids:start_world/1` gives it) or its space.

  A free cell of a notebook (in the VM of the browser of the visitor)
  has no list: `free_call/3` runs each call, but the functions of the
  world of the notebook go as above.
  """

  alias BoidsExamples.Fork

  # The largest binary that a call can make from many parts.
  @max_binary 1_000_000
  # The largest tuple of erlang:make_tuple/2, and the most cells of a grid.
  @max_tuple 100_000
  @max_cells 65_536
  # The largest segment of a binary with a size in the code, in bits.
  @max_segment 65_536

  # The modules with all their functions: data only.
  @modules Map.new(
             [
               :lists,
               :maps,
               :math,
               :string,
               :proplists,
               :sets,
               :gb_sets,
               :gb_trees,
               :orddict,
               :ordsets,
               :dict,
               :queue,
               :array,
               :calendar,
               :base64,
               :uri_string,
               :json,
               :rand,
               :unicode,
               :binary,
               :boids_vec,
               :boids_steer,
               :boids_hex,
               :boids_boid,
               :boids_grid,
               :boids_field,
               :boids_hex_field,
               Enum,
               Map,
               List,
               Keyword,
               Tuple,
               Integer,
               Float,
               MapSet,
               Range
             ],
             &{&1, true}
           )

  # The functions of those modules that are not allowed: {Module, Function}.
  @refused %{
    {:binary, :copy} => "makes a large binary from a small one",
    {:binary, :replace} => "makes a large binary from a small one",
    {:string, :copies} => "makes a large value from a small one",
    {List, :to_atom} => "makes an atom from a text",
    {List, :to_existing_atom} => "makes an atom from a text",
    {List, :to_string} => "joins many parts into one binary",
    {Enum, :join} => "joins many parts into one binary",
    {Enum, :map_join} => "joins many parts into one binary"
  }

  # Other functions: {Module, Function, Arity}.
  @functions Map.new(
               [
                 {:io_lib, :format, 2},
                 {:io_lib, :fwrite, 2},
                 # The text of a cell of a notebook: its group leader keeps
                 # it (BoidsExamples.Fork.Output). Not the arities with a
                 # device: a device is a process.
                 {:io, :format, 1},
                 {:io, :format, 2},
                 {IO, :puts, 1},
                 {IO, :inspect, 1},
                 {IO, :inspect, 2},
                 {Kernel, :inspect, 1},
                 {Kernel, :**, 2},
                 {String.Chars, :to_string, 1},
                 {Access, :get, 2},
                 {Access, :get, 3},
                 {Access, :fetch, 2},
                 {RuntimeError, :exception, 1},
                 {ArgumentError, :exception, 1},
                 {:elixir_erl_pass, :parens_map_field, 2},
                 {:elixir_erl_pass, :no_parens_remote, 2}
               ] ++
                 for(
                   f <- [:length, :upcase, :downcase, :capitalize, :graphemes, :codepoints, :reverse, :first, :last],
                   do: {String, f, 1}
                 ) ++
                 for(f <- [:upcase, :downcase, :capitalize, :at, :split_at], do: {String, f, 2}) ++
                 for(f <- [:split, :trim, :trim_leading, :trim_trailing, :to_integer], a <- [1, 2], do: {String, f, a}) ++
                 for(f <- [:contains?, :starts_with?, :ends_with?, :slice], do: {String, f, 2}) ++
                 [{String, :split, 3}, {String, :slice, 3}, {String, :to_float, 1}],
               &{&1, true}
             )

  # The functions of erlang that are not operators or guard functions.
  @erlang Map.new(
            [
              {:tuple_to_list, 1},
              {:list_to_tuple, 1},
              {:setelement, 3},
              {:append_element, 2},
              {:insert_element, 3},
              {:delete_element, 2},
              {:atom_to_list, 1},
              {:atom_to_binary, 1},
              {:atom_to_binary, 2},
              {:integer_to_list, 1},
              {:integer_to_list, 2},
              {:integer_to_binary, 1},
              {:integer_to_binary, 2},
              {:float_to_list, 1},
              {:float_to_list, 2},
              {:float_to_binary, 1},
              {:float_to_binary, 2},
              {:list_to_integer, 1},
              {:list_to_integer, 2},
              {:binary_to_integer, 1},
              {:binary_to_integer, 2},
              {:list_to_float, 1},
              {:binary_to_float, 1},
              {:iolist_size, 1},
              {:split_binary, 2},
              {:phash2, 1},
              {:phash2, 2},
              {:error, 1},
              {:error, 2},
              {:error, 3},
              {:throw, 1},
              {:exit, 1},
              {:raise, 3},
              {:monotonic_time, 0},
              {:monotonic_time, 1},
              {:system_time, 0},
              {:system_time, 1},
              {:unique_integer, 0},
              {:unique_integer, 1},
              {:make_ref, 0}
            ],
            &{&1, true}
          )

  # The operators and the guard functions of erlang.
  @erlang_ops for {function, arity} <- :erlang.module_info(:exports),
                  :erl_internal.arith_op(function, arity) or :erl_internal.comp_op(function, arity) or
                    :erl_internal.bool_op(function, arity) or :erl_internal.list_op(function, arity) or
                    :erl_internal.guard_bif(function, arity),
                  function not in [:!],
                  into: %{},
                  do: {{function, arity}, true}

  # The functions of erlang with a check of the size of the result.
  @erlang_sized %{
    {:make_tuple, 2} => :tuple,
    {:iolist_to_binary, 1} => :binary,
    {:list_to_binary, 1} => :binary,
    {:binary_to_list, 1} => :binary,
    {:binary_to_list, 3} => :binary,
    {:term_to_binary, 1} => :term
  }

  # The functions of boids for a world: they get only the world of the session.
  @world Map.new(
           [
             {:snapshot, 1},
             {:snapshot, 2},
             {:lookup, 2},
             {:near, 3},
             {:count, 1},
             {:count, 2},
             {:related, 3},
             {:related_to, 3},
             {:relations, 1},
             {:flocks, 2},
             {:flocks, 3},
             {:graph, 2},
             {:graph, 3},
             {:grid, 2},
             {:field, 2},
             {:obstacles, 1},
             {:which_rules, 2},
             {:boid, 2},
             {:set_field, 3},
             {:remove_field, 2},
             {:set_grid, 3},
             {:remove_grid, 2},
             {:relate, 4},
             {:unrelate, 4},
             {:remove, 2},
             {:update, 3},
             {:add_rule, 3},
             {:delete_rule, 3},
             {:set_obstacle, 4},
             {:set_obstacle, 5},
             {:remove_obstacle, 2},
             {:set_time_scale, 2},
             {:add, 2}
           ],
           &{&1, true}
         )

  # The modules that the code can name as a value, and not call:
  # `raise` of Elixir names Exception.
  @names [Exception, Mix]

  # The structs that the code can write: a range (a..b in Elixir).
  @structs [Range]

  # The sorters of Enum: an atom there is the name of a module, whose
  # compare/2 Enum calls.
  @sorters [:sort, :sort_by, :min, :max, :min_by, :max_by, :min_max, :min_max_by]

  @doc "The process dictionary key of the session of a process: the world of the fork."
  def key, do: :"$boids_fork"

  @doc "The process dictionary key of the funs of the library that a boid gives to its code."
  def tools, do: :"$boids_fork_tools"

  # --- The check of each call -------------------------------------------

  @doc """
  The handler of the local calls for `erl_eval`. A fork has no local
  function (no module): each one is refused.
  """
  @local "A fork has no module: name a fun, for example Step = fun(X) -> X end, then call Step(1)."
  def local(name, args), do: refuse(nil, "There is no function #{name}/#{length(args)} in a fork. #{@local}")

  @doc """
  The handler of the other calls for `erl_eval`: a call of a function
  (`{Module, Function}`), an operator, or a call of a fun that is not a
  fun of the code.
  """
  def call(anno, {module, function}, args) when is_atom(module) and is_atom(function) do
    case check(module, function, args) do
      :ok -> run(anno, module, function, args)
      {:instead, fun} -> run(anno, fun, args)
      {:refused, text} -> refuse(anno, text)
    end
  end

  def call(anno, {module, function}, _args),
    do: refuse(anno, "The call #{inspect(module)}:#{inspect(function)} is not allowed in a fork.")

  # A fun of the code (erl_eval checks its body), or a fun of the boid
  # that the library gives: lookup and related of Seen.
  def call(anno, fun, args) when is_function(fun) do
    if :erlang.fun_info(fun, :module) == {:module, :erl_eval} or fun in Process.get(tools(), []),
      do: run(anno, fun, args),
      else: refuse(anno, "This fun does not come from the code of the fork: a fork does not call it.")
  end

  @doc """
  The handler of the other calls for `erl_eval` in a free cell of a
  notebook (the VM of the browser of the visitor,
  `BoidsExamples.Notebook.free?/0`): each call runs. The functions of the
  world of the notebook (`boids` with the world, `boids:start_world/1`,
  `Notebook.game/3`, `Mix.install/1,2`) go as in a notebook with the
  allowlist, so that the
  page draws the world and its boids, with the budgets of a boid. A
  process that the cell starts (`spawn/1`, `Task.async/1`) has no
  session: its calls of the world run directly, as in the code of a
  module of the cell.
  """
  def free_call(anno, {module, function}, args) when is_atom(module) and is_atom(function) do
    case rule(module, function, length(args)) do
      {:check, kind} when kind in [:start_world, :game, :install] ->
        call(anno, {module, function}, args)

      {:check, :world} ->
        if Process.get(key()), do: call(anno, {module, function}, args), else: run(anno, module, function, args)

      _rule ->
        run(anno, module, function, args)
    end
  end

  def free_call(anno, fun, args) when is_function(fun), do: run(anno, fun, args)

  @doc """
  The check of a call with its arguments: `:ok`, `{:refused, TEXT}`, or
  `{:instead, FUN}` for a call that the fork does in its own way
  (`boids:add/2`).
  """
  def check(module, function, args) do
    case rule(module, function, length(args)) do
      :allowed -> :ok
      {:check, kind} -> check_args(kind, module, function, args)
      {:refused, text} -> {:refused, text}
    end
  end

  # The rule of a function, from its name and its arity only.
  defp rule(:erlang, function, arity) do
    cond do
      is_map_key(@erlang_ops, {function, arity}) -> :allowed
      is_map_key(@erlang, {function, arity}) -> :allowed
      function in [:!, :send] -> {:refused, "A fork sends no messages."}
      is_map_key(@erlang_sized, {function, arity}) -> {:check, @erlang_sized[{function, arity}]}
      function == :apply and arity in [2, 3] -> {:check, :apply}
      true -> {:refused, refused_text(:erlang, function, arity)}
    end
  end

  defp rule(:boids, function, arity) when is_map_key(@world, {function, arity}), do: {:check, :world}
  defp rule(:boids, :start_world, 1), do: {:check, :start_world}
  defp rule(Mix, :install, arity) when arity in [1, 2], do: {:check, :install}
  defp rule(Notebook, :game, 3), do: {:check, :game}

  defp rule(:elixir_erl_pass, :no_parens_remote, 2), do: {:check, :field}

  defp rule(module, function, arity) when is_map_key(@modules, module) do
    cond do
      is_map_key(@refused, {module, function}) ->
        {:refused,
         "The function #{name(module, function, arity)} is not allowed in a fork: it #{@refused[{module, function}]}."}

      module in [:maps, Map] ->
        {:check, :no_struct}

      module == Enum and function in @sorters ->
        {:check, :sorter}

      {module, function, arity} in [{:boids_grid, :new, 1}, {Tuple, :duplicate, 2}] ->
        {:check, :sized}

      {module, function} in [{:boids_field, :new}, {:boids_hex_field, :new}] ->
        {:check, :grid}

      {module, function} in [
        {:binary, :list_to_bin},
        {:unicode, :characters_to_binary},
        {:unicode, :characters_to_list}
      ] ->
        {:check, :binary}

      true ->
        :allowed
    end
  end

  defp rule(module, function, arity) do
    cond do
      not is_map_key(@functions, {module, function, arity}) -> {:refused, refused_text(module, function, arity)}
      module in [Access, String.Chars] -> {:check, :no_struct}
      true -> :allowed
    end
  end

  defp refused_text(module, function, arity) do
    hint =
      cond do
        module == :erlang and function in [:spawn, :spawn_link, :spawn_monitor, :spawn_opt] ->
          " A fork starts no processes: boids:add/2 starts a boid."

        module == :erlang and
            function in [:list_to_atom, :binary_to_atom, :list_to_existing_atom, :binary_to_existing_atom] ->
          " A fork makes no atom from a text."

        module == :erlang and function in [:put, :get, :erase, :get_keys] ->
          " A fork has no process dictionary."

        module in [:file, :filelib, :os, :code, :gen_tcp, :httpc, :inets, File, System, Code, Port, Node] ->
          " A fork has no file, no network and no code."

        module in [:elixir_module, Module, Kernel.SpecialForms] ->
          " A fork has no module (no defmodule)."

        true ->
          ""
      end

    "The call #{name(module, function, arity)} is not allowed in a fork.#{hint}"
  end

  defp name(module, function, arity) do
    case Atom.to_string(module) do
      "Elixir." <> rest -> "#{rest}.#{function}/#{arity}"
      erlang -> "#{erlang}:#{function}/#{arity}"
    end
  end

  # --- The checks of the arguments ---------------------------------------

  defp check_args(:world, :boids, function, [world | rest] = args) do
    case Process.get(key()) do
      %{world: ^world} = session when world != nil ->
        world_args(session, function, rest)

      %{server: ^world} = session when world != nil ->
        world_args(session, function, rest)

      %{notebook: _, world: nil} ->
        {:refused,
         "boids:#{function}/#{length(args)} needs the world, and the notebook has no world yet: run the cell with boids:start_world/1 first."}

      nil ->
        {:refused,
         "boids:#{function}/#{length(args)} needs the world, and the script has no world yet: call it in a fun of the fork (step, decide or act)."}

      _session ->
        {:refused, "boids:#{function}/#{length(args)} gets only the world of this fork."}
    end
  end

  # The world of a notebook: the process of the notebook starts it
  # (BoidsExamples.Notebook), and the session of the cell becomes the
  # session of that world.
  defp check_args(:start_world, :boids, :start_world, _args) do
    case Process.get(key()) do
      %{notebook: notebook} ->
        {:instead,
         fn options ->
           case Fork.Eval.request({:start_world, options}) do
             {:ok, server, session} ->
               Process.put(key(), Map.put(session, :notebook, notebook))
               {:ok, server}

             {:error, text} ->
               :erlang.error({:fork_refused, text})
           end
         end}

      _session ->
        {:refused, "boids:start_world/1 is not allowed in a fork: the box of the spec makes the world of the fork."}
    end
  end

  # The game of the world of a notebook: the process of the notebook
  # starts the steps (BoidsExamples.Notebook), as the keys game and step
  # of a fork.
  defp check_args(:game, Notebook, :game, [world, game, steps]) do
    case Process.get(key()) do
      %{notebook: _, world: nil} ->
        {:refused,
         "Notebook.game/3 needs the world, and the notebook has no world yet: run the cell with boids:start_world/1 first."}

      %{notebook: _, world: ^world} ->
        game_args(game, steps)

      %{notebook: _, server: ^world} ->
        game_args(game, steps)

      %{notebook: _} ->
        {:refused, "Notebook.game/3 gets only the world of this notebook."}

      _session ->
        {:refused, "Notebook.game/3 is only for a notebook."}
    end
  end

  # Mix.install in a notebook: the page has the library boids already.
  defp check_args(:install, Mix, :install, args) do
    case Process.get(key()) do
      %{notebook: _} -> {:instead, if(length(args) == 1, do: &install/1, else: &install/2)}
      _session -> {:refused, "Mix.install is only for a notebook."}
    end
  end

  # erl_eval gives the target of apply/2,3 to call/3. An apply that
  # comes here goes back to call/3, with its check.
  defp check_args(:apply, :erlang, :apply, [fun, args]) when is_function(fun) and is_list(args),
    do: {:instead, fn fun, args -> call(:erl_anno.new(0), fun, args) end}

  defp check_args(:apply, :erlang, :apply, [module, function, args])
       when is_atom(module) and is_atom(function) and is_list(args),
       do: {:instead, fn module, function, args -> call(:erl_anno.new(0), {module, function}, args) end}

  defp check_args(:apply, _module, _function, _args), do: {:refused, "This apply is not allowed in a fork."}

  # map.field in Elixir: a map gives its key; an atom is a module, so the
  # call module.field() gets its check.
  defp check_args(:field, _module, _function, [module, function]) when is_atom(module) and is_atom(function) do
    if module in [nil, true, false] do
      {:instead, fn _, _ -> {:error, {:badmap, module}} end}
    else
      case check(module, function, []) do
        :ok -> {:instead, fn _, _ -> {:ok, apply(module, function, [])} end}
        refused -> refused
      end
    end
  end

  defp check_args(:field, _module, _function, [map, key]) when is_map(map),
    do: {:instead, fn _, _ -> {:error, {:badkey, key, map}} end}

  defp check_args(:field, _module, _function, [other, _key]), do: {:instead, fn _, _ -> {:error, {:badmap, other}} end}

  defp check_args(:no_struct, module, function, args) do
    if Enum.any?(args, &struct?/1),
      do: {:refused, "#{name(module, function, length(args))} gets no struct in a fork."},
      else: binary_check(module, function, args)
  end

  defp check_args(:sorter, module, function, args) do
    if Enum.any?(tl(args), &(is_atom(&1) and &1 not in [:asc, :desc])),
      do: {:refused, "#{name(module, function, length(args))} gets a fun, :asc or :desc to sort in a fork."},
      else: :ok
  end

  defp check_args(:sized, :boids_grid, :new, [options]) do
    size =
      try do
        :boids_boid.to_map(options)[:size]
      catch
        _, _ -> nil
      end

    case size do
      {cols, rows} when is_integer(cols) and is_integer(rows) and cols * rows <= @max_cells ->
        :ok

      {cols, rows} when is_integer(cols) and is_integer(rows) ->
        {:refused, "A grid of a fork has #{@max_cells} cells at most."}

      _ ->
        :ok
    end
  end

  defp check_args(:sized, Tuple, :duplicate, [_value, size]), do: tuple_size_check(size)
  defp check_args(:tuple, :erlang, :make_tuple, [size, _value]), do: tuple_size_check(size)

  defp check_args(:grid, module, function, [grid | _] = args) do
    if :boids_grid.is_grid(grid) and small_grid?(grid),
      do: :ok,
      else: {:refused, "#{name(module, function, length(args))} gets a grid of #{@max_cells} cells at most in a fork."}
  end

  defp check_args(:binary, module, function, [data | _]), do: binary_size_check(module, function, data)

  defp check_args(:term, :erlang, :term_to_binary, [term]) do
    if :erlang.external_size(term) <= @max_binary,
      do: :ok,
      else: {:refused, "erlang:term_to_binary/1 makes a binary of #{@max_binary} bytes at most in a fork."}
  end

  defp tuple_size_check(size) when is_integer(size) and size <= @max_tuple, do: :ok
  defp tuple_size_check(_size), do: {:refused, "A tuple of a fork has #{@max_tuple} elements at most."}

  defp small_grid?(grid) do
    {cols, rows} = :boids_grid.size(grid)
    cols * rows <= @max_cells
  end

  # String.Chars.to_string/1 of a list makes one binary of all its parts.
  defp binary_check(String.Chars, :to_string, [data]) when is_list(data),
    do: binary_size_check(String.Chars, :to_string, data)

  defp binary_check(_module, _function, _args), do: :ok

  defp binary_size_check(module, function, data) do
    if chardata_size(data, 0) <= @max_binary,
      do: :ok,
      else: {:refused, "#{name(module, function, 1)} makes a binary of #{@max_binary} bytes at most in a fork."}
  end

  # The size of a list of binaries and characters, to a little more than
  # the limit.
  defp chardata_size(_data, size) when size > @max_binary, do: size
  defp chardata_size(binary, size) when is_binary(binary), do: size + byte_size(binary)
  defp chardata_size(char, size) when is_integer(char), do: size + 4
  defp chardata_size([head | tail], size), do: chardata_size(tail, chardata_size(head, size))
  defp chardata_size(_other, size), do: size

  defp struct?(%{__struct__: _}), do: true
  defp struct?(_other), do: false

  # A write of the world of the fork: a boid of the fork for add/2, a
  # small grid, and a limit of the names of the fields, the grids, the
  # obstacles and the labels of the relations. Their data is out of the
  # memory of the processes of the fork, so a limit keeps it small.
  defp world_args(session, :add, _rest), do: {:instead, fn _world, options -> Fork.Boid.add(session, options) end}

  defp world_args(session, :set_grid, [name, grid]) do
    if :boids_grid.is_grid(grid) and small_grid?(grid),
      do: new_name(session, :grids, name),
      else: {:refused, "boids:set_grid/3 gets a grid of #{@max_cells} cells at most in a fork."}
  end

  defp world_args(session, :set_field, [name, _field]), do: new_name(session, :fields, name)
  defp world_args(session, :set_obstacle, [id | _]), do: new_name(session, :obstacles, id)
  defp world_args(session, :relate, [_from, label, _to]), do: new_name(session, :labels, label)
  defp world_args(_session, _function, _rest), do: :ok

  @most_names %{grids: 32, fields: 32, obstacles: 256, labels: 16}

  defp new_name(%{table: table}, kind, name) do
    names =
      case :ets.lookup(table, {:names, kind}) do
        [{_, names}] -> names
        [] -> MapSet.new()
      end

    cond do
      MapSet.member?(names, name) -> :ok
      MapSet.size(names) >= @most_names[kind] -> {:refused, "A fork has #{@most_names[kind]} #{kind} at most (names)."}
      true -> :ets.insert(table, {{:names, kind}, MapSet.put(names, name)}) && :ok
    end
  end

  @game "Notebook.game/3 takes the world, the game (a map), and a step fun(Tick, Game) -> Game, or a list of 16 steps at most."

  # The game and the steps of Notebook.game/3.
  defp game_args(game, steps) do
    steps = List.wrap(steps)

    if is_map(game) and steps != [] and length(steps) <= 16 and Enum.all?(steps, &is_function(&1, 2)),
      do: {:instead, fn _world, game, _steps -> started(Fork.Eval.request({:game, game, steps})) end},
      else: {:refused, @game}
  end

  defp started(:ok), do: :ok
  defp started({:error, text}), do: :erlang.error({:fork_refused, text})

  # Mix.install/1,2 in a notebook: the list must have the library boids.
  defp install(deps), do: install(deps, [])

  defp install(deps, _options) do
    if is_list(deps) and Enum.any?(deps, &(&1 == :boids or (is_tuple(&1) and elem(&1, 0) == :boids))),
      do: :ok,
      else: :erlang.error({:fork_refused, "This page has the library boids only: Mix.install([{:boids, \"~> 0.1\"}])."})
  end

  # --- The call, with the line of the code ------------------------------

  # The calls of a fork go on here. An error gets the line of the code as
  # its first frame, so that the page can show it.
  defp run(anno, :erlang, :raise, [class, reason, stack]), do: :erlang.raise(class, reason, at(anno, stack))

  defp run(anno, module, function, args) do
    apply(module, function, args)
  catch
    class, reason -> :erlang.raise(class, reason, at(anno, __STACKTRACE__))
  end

  defp run(anno, fun, args) do
    apply(fun, args)
  catch
    class, reason -> :erlang.raise(class, reason, at(anno, __STACKTRACE__))
  end

  defp refuse(anno, text), do: :erlang.raise(:error, {:fork_refused, text}, at(anno, []))

  # A stack with the line of the code first. A stack that has a line
  # already keeps it: that line is nearer to the error.
  defp at(_anno, [{:fork, :line, 0, _} | _] = stack), do: stack
  defp at(nil, stack), do: stack
  defp at(anno, stack) when is_list(stack), do: [{:fork, :line, 0, [line: :erl_anno.line(anno)]} | stack]
  defp at(anno, _stack), do: at(anno, [])

  @doc "The line of the code of an error, from its stack, or nil."
  def line([{:fork, :line, 0, [line: line]} | _]), do: line
  def line(_stack), do: nil

  # --- The check of the forms --------------------------------------------

  @receive "receive is not allowed in a fork: a fork gets no messages."
  @record "A record is not allowed in a fork: use a map."
  @struct "A struct is not allowed in a fork (only a range, a..b): use a map."

  @external_fun "A reference to a named function (fun M:F/A, fun F/A, &M.f/1) is not allowed in a fork: write a fun that calls it, for example fun(X) -> lists:sum(X) end."

  @doc """
  The check of the forms of the code (a list of Erlang expressions),
  before the evaluation: `:ok`, or `{:error, ERRORS}` with a line for each
  error.
  """
  def forms(exprs) do
    case exprs |> walk([]) |> Enum.reverse() |> Enum.uniq() do
      [] -> :ok
      errors -> {:error, errors}
    end
  end

  defp walk({:fun, anno, {:function, _module, _function, _arity}}, acc), do: [error(anno, @external_fun) | acc]
  defp walk({:fun, anno, {:function, _function, _arity}}, acc), do: [error(anno, @external_fun) | acc]

  defp walk({:receive, anno, _clauses}, acc), do: [error(anno, @receive) | acc]
  defp walk({:receive, anno, _clauses, _after, _body}, acc), do: [error(anno, @receive) | acc]

  defp walk({kind, anno, _, _}, acc) when kind in [:record, :record_index], do: [error(anno, @record) | acc]
  defp walk({kind, anno, _, _, _}, acc) when kind in [:record, :record_field], do: [error(anno, @record) | acc]
  defp walk({:record_field, anno, _, _}, acc), do: [error(anno, @record) | acc]

  defp walk({kind, anno, _pattern, _map}, acc) when kind in [:m_generate, :m_generate_strict],
    do: [error(anno, "A map generator (K := V <- Map) is not allowed in a fork: use maps:to_list/1.") | acc]

  # The struct of a range: its key __struct__ is allowed.
  defp walk({field, _anno, {:atom, _, :__struct__}, {:atom, _, module}}, acc)
       when field in [:map_field_assoc, :map_field_exact] and module in @structs,
       do: acc

  defp walk({:atom, anno, :__struct__}, acc), do: [error(anno, @struct) | acc]

  defp walk({:atom, anno, atom}, acc) do
    case Atom.to_string(atom) do
      "Elixir." <> rest when not is_map_key(@modules, atom) and atom not in @names ->
        if Enum.any?(@functions, fn {{module, _, _}, _} -> module == atom end),
          do: acc,
          else: [error(anno, "The module #{rest} is not allowed in a fork.") | acc]

      _ ->
        acc
    end
  end

  defp walk({:call, anno, {:remote, _, {:atom, _, module}, {:atom, _, function}}, args}, acc) do
    acc = walk(args, acc)

    case rule(module, function, length(args)) do
      {:refused, text} -> [error(anno, text) | acc]
      _ -> acc
    end
  end

  defp walk({:call, anno, {:atom, _, function}, args}, acc) do
    acc = walk(args, acc)

    cond do
      not :erl_internal.bif(function, length(args)) ->
        [error(anno, "There is no function #{function}/#{length(args)} in a fork. #{@local}") | acc]

      match?({:refused, _}, rule(:erlang, function, length(args))) ->
        {:refused, text} = rule(:erlang, function, length(args))
        [error(anno, text) | acc]

      true ->
        acc
    end
  end

  defp walk({:bin_element, anno, value, size, _types}, acc) do
    acc = walk(value, acc)

    case size do
      :default ->
        acc

      {:integer, _, bits} when bits <= @max_segment ->
        acc

      _ ->
        [error(anno, "A segment of a binary in a fork has a size that is a number of #{@max_segment} or less.") | acc]
    end
  end

  defp walk(tuple, acc) when is_tuple(tuple), do: walk(Tuple.to_list(tuple), acc)
  defp walk([head | tail], acc), do: walk(tail, walk(head, acc))
  defp walk(_other, acc), do: acc

  defp error(anno, text), do: %{line: :erl_anno.line(anno), text: text}
end
