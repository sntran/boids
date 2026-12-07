defmodule BoidsExamples.Fork.Eval do
  @moduledoc """
  The restricted evaluation of the code of a fork, in Erlang or in
  Elixir: one evaluator for the two languages.

  - **Erlang:** `erl_scan` and `erl_parse` make the expressions, and
    `erl_lint` checks them.
  - **Elixir:** `Code.string_to_quoted/2` makes the quoted code, and the
    compiler of Elixir expands it to Erlang forms, as `Code.eval_quoted/3`
    does (`:elixir.quoted_to_erl/2`). Then the forms go the same way as
    the forms of Erlang: there is no second check of Elixir.

  Then `BoidsExamples.Fork.Allow` checks the forms, and `erl_eval`
  evaluates them, with each call through `BoidsExamples.Fork.Allow.call/3`.

  The expansion of Elixir runs macros, before any check of the forms. So
  the expansion has these limits, which act before a macro or a module
  runs:

  - The quoted code has no `require`, no `import` and no struct (`%Name{}`):
    these load a module when they expand.
  - A tracer of the compiler (`BoidsExamples.Fork.Tracer`) allows only
    some macros of `Kernel` (`if`, `|>`, `raise`, ...): no `defmodule`,
    no `def`, no `use`, no `@`.
  - The expansion is as in a function (`function` of the environment is
    not nil), so the compiler does not load a module to check for a
    deprecation of a call.

  A cell of a notebook (`evaluate_cell/5`) goes the same way, with the
  variables of the cells before it. In Erlang, they are the bindings of
  `erl_eval`. In Elixir, the cell is the body of a fun with one
  parameter, a map of the variables before it (`erl_eval` takes a fun
  of 20 parameters at most, and a cell can have more variables), and
  the fun gives the value of the cell and its variables (`binding/0`). The text that a cell writes
  (`IO.puts/1`, `io:format/2`) goes to a group leader of the cell
  (`BoidsExamples.Fork.Output`), which keeps the first 64 KB.

  A free cell (`free: true` in the session: a notebook in the VM of the
  browser of the visitor, `BoidsExamples.Notebook.free?/0`) has no
  allowlist: no check of the forms, no limits of the expansion, and each
  call runs (`BoidsExamples.Fork.Allow.free_call/3`). The functions of
  the world of the notebook still go as in a notebook, and the budget
  stays.

  The evaluation runs in a process of its own, with a budget: 5 seconds
  and 32 MB of memory (the binaries too). The names in the code (its
  variables and its atoms) become atoms of the VM, as in each parser of
  Erlang: a code has #{20_000} bytes at most, and the server refuses a
  code when the VM has more than three quarters of its limit of atoms.
  """

  alias BoidsExamples.Fork.Allow

  @max_code 20_000
  @time 5_000
  @memory 32 * 1024 * 1024

  @typedoc "An error for the visitor: a line of the code (or nil) and a text."
  @type error :: %{line: pos_integer() | nil, text: String.t()}

  @doc "The most bytes of a code."
  def max_code, do: @max_code

  @doc "The budget of an evaluation: its milliseconds and its bytes of memory."
  def budget, do: %{time: @time, memory: @memory}

  @doc """
  Evaluate a code of the language `"erlang"` or `"elixir"` in a new
  process, with the budget. The result is the value of the last
  expression, or the errors.
  """
  @spec evaluate(String.t(), String.t(), keyword()) :: {:ok, term()} | {:error, [error()]}
  def evaluate(language, code, options \\ []) do
    time = Keyword.get(options, :time, @time)
    memory = Keyword.get(options, :memory, @memory)
    caller = self()
    ref = make_ref()

    {pid, monitor} =
      spawn_monitor(fn ->
        limit(memory)
        send(caller, {ref, run(language, code)})
      end)

    receive do
      {^ref, result} ->
        Process.demonitor(monitor, [:flush])
        result

      {:DOWN, ^monitor, :process, ^pid, :killed} ->
        fail("The script used more than #{div(memory, 1024 * 1024)} MB of memory.")

      {:DOWN, ^monitor, :process, ^pid, reason} ->
        fail("The evaluation stopped: #{inspect(reason, limit: 5)}")
    after
      time ->
        Process.exit(pid, :kill)
        Process.demonitor(monitor, [:flush])
        fail("The script took more than #{div(time, 1000)} seconds.")
    end
  end

  @doc """
  Evaluate a cell of a notebook, with the budget of a script: the code,
  and the variables of the cells before it (a list of `{Name, Value}`).
  The process of the cell has the session of the notebook in its
  dictionary (`BoidsExamples.Fork.Allow.key/0`), with the key `notebook`.

  The cell can ask the calling process for a thing, while the cell runs
  (the start of the world of the notebook): `serve` is
  `{fun(Request, Acc) -> {Reply, Acc}, Acc}`, and runs in the calling
  process. The result is the result of the cell, `{:ok, Value,
  Variables}` or `{:error, Errors}`, and the last `Acc`.
  """
  @spec evaluate_cell(String.t(), String.t(), list(), map(), {function(), term()}) ::
          {{:ok, term(), list()} | {:error, [error()]}, String.t(), term()}
  def evaluate_cell(language, code, bindings, session, {serve, acc}) do
    caller = self()
    ref = make_ref()
    free = Map.get(session, :free, false)
    output = BoidsExamples.Fork.Output.start()

    {pid, monitor} =
      spawn_monitor(fn ->
        Process.group_leader(self(), output)
        limit(@memory)
        Process.put(Allow.key(), session |> Map.delete(:free) |> Map.put(:notebook, {caller, ref}))
        send(caller, {ref, run(language, code, bindings, free)})
      end)

    {result, acc} = wait(ref, pid, monitor, serve, acc, System.monotonic_time(:millisecond) + @time)
    {result, BoidsExamples.Fork.Output.stop(output), acc}
  end

  # The result of a cell, or a request of the cell to this process.
  defp wait(ref, pid, monitor, serve, acc, deadline) do
    receive do
      {^ref, :request, request, from} ->
        {reply, acc} = serve.(request, acc)
        send(from, {ref, :reply, reply})
        wait(ref, pid, monitor, serve, acc, deadline)

      {^ref, result} ->
        Process.demonitor(monitor, [:flush])
        {result, acc}

      {:DOWN, ^monitor, :process, ^pid, :killed} ->
        {fail("The cell used more than #{div(@memory, 1024 * 1024)} MB of memory."), acc}

      {:DOWN, ^monitor, :process, ^pid, reason} ->
        {fail("The evaluation stopped: #{inspect(reason, limit: 5)}"), acc}
    after
      max(deadline - System.monotonic_time(:millisecond), 0) ->
        Process.exit(pid, :kill)
        Process.demonitor(monitor, [:flush])
        {fail("The cell took more than #{div(@time, 1000)} seconds."), acc}
    end
  end

  @doc """
  Ask the process of the notebook for a thing, from the process of a
  cell (see `evaluate_cell/5`), and wait for its reply.
  """
  def request(request) do
    case Process.get(Allow.key()) do
      %{notebook: {caller, ref}} ->
        send(caller, {ref, :request, request, self()})

        receive do
          {^ref, :reply, reply} -> reply
        end
    end
  end

  @doc "Give the calling process a limit of memory: the process stops above it."
  def limit(bytes) do
    Process.flag(:max_heap_size, %{
      size: div(bytes, :erlang.system_info(:wordsize)),
      kill: true,
      error_logger: false,
      include_shared_binaries: true
    })
  end

  defp fail(text), do: {:error, [%{line: nil, text: text}]}

  @doc "Parse, check and evaluate a code in the calling process."
  @spec run(String.t(), String.t()) :: {:ok, term()} | {:error, [error()]}
  def run(language, code) do
    with :ok <- size(code),
         :ok <- atoms(),
         {:ok, exprs} <- parse(language, code),
         :ok <- Allow.forms(exprs) do
      eval(exprs)
    end
  end

  @doc """
  Parse, check and evaluate a cell in the calling process, with the
  variables of the cells before it: `{:ok, Value, Variables}`. A free
  cell has no allowlist (see the module).
  """
  @spec run(String.t(), String.t(), list(), boolean()) :: {:ok, term(), list()} | {:error, [error()]}
  def run(language, code, bindings, free \\ false) do
    with :ok <- size(code),
         :ok <- atoms(),
         {:ok, exprs} <- parse_cell(language, code, bindings, free),
         :ok <- if(free, do: :ok, else: Allow.forms(exprs)) do
      eval_cell(language, exprs, bindings, handler(free))
    end
  end

  # The handler of the calls of the code: the allowlist, or the handler
  # of a free cell.
  defp handler(false), do: {:value, &Allow.call/3}
  defp handler(true), do: {:value, &Allow.free_call/3}

  defp parse_cell("elixir", code, bindings, free) do
    case Code.string_to_quoted(code, file: "cell.exs", columns: true, emit_warnings: false) do
      {:ok, quoted} ->
        with :ok <- if(free, do: :ok, else: before_expansion(quoted)),
             {:ok, fun} <- cell_fun(quoted, bindings),
             do: expand(fun, free)

      {:error, {meta, message, token}} ->
        {:error, [%{line: meta[:line], text: text(message, token)}]}
    end
  end

  defp parse_cell("erlang", code, bindings, _free), do: parse_erlang(code, bindings)
  defp parse_cell(language, code, _bindings, _free), do: parse(language, code)

  # The cell as a fun: one parameter, the map of the variables of the
  # cells before it, and the value of the cell with its variables at the
  # end. The
  # variable of the value is not in the context of the cell, so
  # binding/0 does not give it.
  defp cell_fun(quoted, bindings) do
    case quoted do
      {:__block__, _meta, []} ->
        fail("The cell is empty.")

      _ ->
        # A cell of one expression is not a block. A list is one
        # expression too: not the lines of a cell.
        exprs =
          case quoted do
            {:__block__, _meta, list} -> list
            expr -> [expr]
          end

        {before, [last]} = Enum.split(exprs, -1)
        value = Macro.var(:value, __MODULE__)
        params = [{:%{}, [], for({name, _value} <- bindings, do: {name, Macro.var(name, nil)})}]
        body = before ++ [quote(do: unquote(value) = unquote(last)), quote(do: {unquote(value), binding()})]
        {:ok, {:fn, [], [{:->, [], [params, {:__block__, [], body}]}]}}
    end
  end

  defp eval_cell("elixir", exprs, bindings, handler) do
    with {:ok, fun} <- eval(exprs, handler), do: call_cell(fun, bindings)
  end

  defp eval_cell("erlang", exprs, bindings, handler) do
    start =
      Enum.reduce(bindings, :erl_eval.new_bindings(), fn {name, value}, acc ->
        :erl_eval.add_binding(name, value, acc)
      end)

    {:value, value, variables} = :erl_eval.exprs(exprs, start, {:value, &Allow.local/2}, handler)

    {:ok, value, Enum.sort(:erl_eval.bindings(variables))}
  catch
    class, reason -> {:error, [error(class, reason, __STACKTRACE__)]}
  end

  defp call_cell(fun, bindings) do
    {value, variables} = fun.(Map.new(bindings))
    {:ok, value, variables}
  catch
    class, reason -> {:error, [error(class, reason, __STACKTRACE__)]}
  end

  defp size(code) when is_binary(code) and byte_size(code) <= @max_code, do: :ok
  defp size(code) when is_binary(code), do: fail("A script has #{@max_code} bytes at most.")
  defp size(_code), do: fail("A script is a text.")

  defp atoms do
    if :erlang.system_info(:atom_count) * 4 < :erlang.system_info(:atom_limit) * 3,
      do: :ok,
      else: fail("The VM has too many atoms for a new script. Load the page again.")
  end

  @doc """
  The names of the variables that a code reads before it sets them: a
  cell of a notebook uses the variables of the cells above it that it
  reads. In Elixir, a variable that the code sets (with `=`, in the head
  of a clause, or with `<-`) and then reads is not in the set. In Erlang,
  a variable is set one time, so each variable of the code is in the
  set. The set can have more names than the code reads, never fewer.
  """
  @spec names(String.t(), String.t()) :: MapSet.t(atom())
  def names("elixir", code) do
    case Code.string_to_quoted(code, emit_warnings: false) do
      {:ok, quoted} -> quoted |> reads(MapSet.new()) |> elem(0)
      {:error, _error} -> MapSet.new()
    end
  end

  def names("erlang", code) do
    case :erl_scan.string(String.to_charlist(code)) do
      {:ok, tokens, _end} -> MapSet.new(for {:var, _anno, name} <- tokens, do: name)
      {:error, _error, _end} -> MapSet.new()
    end
  end

  # The variables that an expression of Elixir reads before it sets
  # them: {Reads, Set}, with the variables that are set after it.
  defp reads({:=, _meta, [left, right]}, set) do
    {right_reads, set} = reads(right, set)
    {pins, binds} = pattern(left)
    {MapSet.union(right_reads, MapSet.difference(pins, set)), MapSet.union(set, binds)}
  end

  # A generator of for or with: its variables are set for what comes after.
  defp reads({:<-, meta, [left, right]}, set), do: reads({:=, meta, [left, right]}, set)

  # A clause: its head sets variables only for its body.
  defp reads({:->, _meta, [heads, body]}, set) do
    {heads, guards} =
      case heads do
        [{:when, _, args}] -> Enum.split(args, -1)
        heads -> {heads, []}
      end

    {pins, binds} = heads |> Enum.map(&pattern/1) |> Enum.reduce({MapSet.new(), MapSet.new()}, &union/2)
    inner = MapSet.union(set, binds)
    {guard_reads, _set} = sequence(guards, inner)
    {body_reads, _set} = reads(body, inner)
    {pins |> MapSet.difference(set) |> MapSet.union(guard_reads) |> MapSet.union(body_reads), set}
  end

  defp reads({:__block__, _meta, exprs}, set), do: sequence(exprs, set)

  # A type of a part of a binary, and a module attribute: no variable.
  defp reads({:"::", _meta, [expr, _type]}, set), do: reads(expr, set)
  defp reads({:@, _meta, _args}, set), do: {MapSet.new(), set}

  defp reads({name, _meta, context}, set) when is_atom(name) and is_atom(context) do
    if MapSet.member?(set, name) or name == :_, do: {MapSet.new(), set}, else: {MapSet.new([name]), set}
  end

  # Another form: its parts in order. What a part sets stays in the form
  # (a variable set in an if is not set after the if).
  defp reads({head, _meta, args}, set) when is_list(args) do
    {head_reads, _set} = reads(head, set)
    {arg_reads, _set} = sequence(args, set)
    {MapSet.union(head_reads, arg_reads), set}
  end

  defp reads({left, right}, set), do: sequence([left, right], set)
  defp reads(list, set) when is_list(list), do: sequence(list, set)
  defp reads(_literal, set), do: {MapSet.new(), set}

  defp sequence(exprs, set) do
    Enum.reduce(exprs, {MapSet.new(), set}, fn expr, {all, set} ->
      {expr_reads, set} = reads(expr, set)
      {MapSet.union(all, expr_reads), set}
    end)
  end

  # The variables of a pattern: {Pinned, Set}.
  defp pattern(pattern) do
    {_pattern, found} =
      Macro.prewalk(pattern, {MapSet.new(), MapSet.new()}, fn
        {:^, _, [{name, _, context}]} = node, {pins, binds} when is_atom(name) and is_atom(context) ->
          {node, {MapSet.put(pins, name), binds}}

        {:^, _, _} = node, acc ->
          {node, acc}

        {name, _, context} = node, {pins, binds} when is_atom(name) and is_atom(context) and name != :_ ->
          {node, {pins, MapSet.put(binds, name)}}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp union({pins, binds}, {all_pins, all_binds}), do: {MapSet.union(pins, all_pins), MapSet.union(binds, all_binds)}

  @doc "The Erlang expressions of a code, or the errors with their lines."
  @spec parse(String.t(), String.t()) :: {:ok, [tuple()]} | {:error, [error()]}
  def parse("erlang", code), do: parse_erlang(code, [])

  def parse("elixir", code) do
    case Code.string_to_quoted(code, file: "fork.exs", columns: true, emit_warnings: false) do
      {:ok, quoted} ->
        with :ok <- before_expansion(quoted), do: expand(quoted, false)

      {:error, {meta, message, token}} ->
        {:error, [%{line: meta[:line], text: text(message, token)}]}
    end
  end

  def parse(_language, _code), do: fail("The language is erlang or elixir.")

  # The Erlang expressions, checked with the variables that are bound.
  defp parse_erlang(code, bindings) do
    with {:ok, tokens} <- scan(code),
         {:ok, exprs} <- parse_exprs(tokens) do
      case :erl_lint.exprs(exprs, bindings) do
        {:ok, _warnings} ->
          {:ok, exprs}

        {:error, errors, _warnings} ->
          {:error, for({_file, list} <- errors, {anno, module, text} <- list, do: located(anno, module, text))}
      end
    end
  end

  defp scan(code) do
    case :erl_scan.string(String.to_charlist(code), {1, 1}) do
      {:ok, tokens, _end} -> {:ok, tokens}
      {:error, {anno, module, text}, _end} -> {:error, [located(anno, module, text)]}
    end
  rescue
    _ in UnicodeConversionError -> fail("The script is not UTF-8.")
  end

  # The script ends with a dot, as an expression of the shell. Without
  # one, the parser gets one.
  defp parse_exprs([]), do: fail("The script is empty.")

  defp parse_exprs(tokens) do
    tokens =
      case List.last(tokens) do
        {:dot, _} -> tokens
        last -> tokens ++ [{:dot, :erl_anno.new(:erl_anno.line(elem(last, 1)))}]
      end

    case :erl_parse.parse_exprs(tokens) do
      {:ok, exprs} -> {:ok, exprs}
      {:error, {anno, module, text}} -> {:error, [located(anno, module, text)]}
    end
  end

  defp located(anno, module, text) do
    line = if is_integer(anno), do: anno, else: :erl_anno.line(anno)
    %{line: line, text: to_string(module.format_error(text))}
  end

  # The text of a parse error. At the end of the code, the token is
  # empty: "syntax error before: " then tells where.
  defp text(message, token) do
    case {text(message), text(token)} do
      {"syntax error before: " <> _ = message, ""} -> message <> "the end of the code"
      {message, token} -> message <> token
    end
  end

  defp text(text) when is_binary(text), do: text
  defp text({prefix, suffix}), do: text(prefix) <> text(suffix)
  defp text(other), do: to_string(other)

  # The forms that act when they expand, before the tracer sees them: a
  # require, an import, and a struct (it loads its module, and calls it).
  defp before_expansion(quoted) do
    {_quoted, errors} =
      Macro.prewalk(quoted, [], fn
        {form, meta, args} = node, errors when form in [:require, :import] and is_list(args) ->
          {node, [%{line: meta[:line], text: "#{form} is not allowed in a fork."} | errors]}

        {:%, meta, [_name, _fields]} = node, errors ->
          {node,
           [%{line: meta[:line], text: "A struct is not allowed in a fork (only a range, a..b): use a map."} | errors]}

        node, errors ->
          {node, errors}
      end)

    if errors == [], do: :ok, else: {:error, Enum.reverse(errors)}
  end

  # A free cell has no tracer: each macro expands.
  defp expand(quoted, free) do
    tracers = if free, do: [], else: [BoidsExamples.Fork.Tracer]
    env = %{:elixir.env_for_eval(file: "fork.exs", tracers: tracers) | function: {:fork, 0}}

    {result, diagnostics} =
      Code.with_diagnostics(fn ->
        try do
          {erl, _erl_state, _ex_state, _env} = :elixir.quoted_to_erl(quoted, env)
          {:ok, [erl]}
        rescue
          error in BoidsExamples.Fork.Tracer -> {:error, [%{line: error.line, text: error.message}]}
          error in CompileError -> {:error, [%{line: error.line, text: Exception.message(error)}]}
          error -> {:error, [%{line: Map.get(error, :line), text: Exception.message(error)}]}
        end
      end)

    # A compile error (an undefined variable): its text is in the
    # diagnostics.
    case for(%{severity: :error} = diagnostic <- diagnostics, do: diagnostic) do
      [_ | _] = errors when elem(result, 0) == :error ->
        {:error, for(%{position: position, message: message} <- errors, do: %{line: line_of(position), text: message})}

      _ ->
        result
    end
  end

  defp line_of({line, _column}), do: line
  defp line_of(line) when is_integer(line), do: line
  defp line_of(_position), do: nil

  # The evaluation. Each call goes through Allow.call/3 (or the handler
  # of a free cell).
  defp eval(exprs, handler \\ {:value, &Allow.call/3}) do
    {:value, value, _bindings} = :erl_eval.exprs(exprs, :erl_eval.new_bindings(), {:value, &Allow.local/2}, handler)

    {:ok, value}
  catch
    class, reason -> {:error, [error(class, reason, __STACKTRACE__)]}
  end

  @doc "An error of the code that ran, for the visitor: its line (from the stack), and a text."
  @spec error(atom(), term(), list()) :: error()
  def error(class, reason, stack) do
    %{line: Allow.line(stack), text: reason_text(class, reason, stack)}
  end

  defp reason_text(:error, {:fork_refused, text}, _stack), do: text

  defp reason_text(:error, reason, stack) do
    :error
    |> Exception.normalize(reason, stack)
    |> Exception.message()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
    |> String.slice(0, 300)
  end

  defp reason_text(:throw, value, _stack), do: "A throw that no catch took: " <> inspect(value, limit: 10)
  defp reason_text(:exit, reason, _stack), do: "An exit: " <> inspect(reason, limit: 10)
end

defmodule BoidsExamples.Fork.Tracer do
  @moduledoc """
  The tracer of the compiler of Elixir for the code of a fork. The
  compiler calls `trace/2` before it expands a macro: the tracer allows
  only the macros of `Kernel` in its list, and raises for another one.
  """
  defexception [:line, :message]

  # The macros of Kernel that a fork can use. They expand to special forms
  # and to calls, which the check of the forms and of each call then see.
  @macros MapSet.new(
            [
              {:!, 1},
              {:&&, 2},
              {:||, 2},
              {:.., 0},
              {:.., 2},
              {:..//, 3},
              {:<>, 2},
              {:and, 2},
              {:or, 2},
              {:if, 2},
              {:unless, 2},
              {:in, 2},
              {:is_nil, 1},
              {:match?, 2},
              {:destructure, 2},
              {:raise, 1},
              {:raise, 2},
              {:then, 2},
              {:tap, 2},
              {:binding, 0},
              {:to_string, 1},
              {:to_charlist, 1},
              {:|>, 2}
            ] ++ for(sigil <- [:sigil_s, :sigil_S, :sigil_w, :sigil_W, :sigil_c, :sigil_C], do: {sigil, 2})
          )

  def trace({kind, meta, Kernel, name, arity}, _env) when kind in [:imported_macro, :remote_macro] do
    if MapSet.member?(@macros, {name, arity}), do: :ok, else: refuse(meta, name)
  end

  def trace({kind, meta, _module, name, _arity}, _env) when kind in [:imported_macro, :remote_macro],
    do: refuse(meta, name)

  def trace({:local_macro, meta, name, _arity}, _env), do: refuse(meta, name)
  def trace(_event, _env), do: :ok

  defp refuse(meta, name) do
    hint = if name in [:defmodule, :def, :defp, :defmacro, :defmacrop, :use, :@], do: " A fork has no module.", else: ""
    raise __MODULE__, line: meta[:line], message: "The macro #{name} is not allowed in a fork.#{hint}"
  end
end

defmodule BoidsExamples.Fork.Output do
  @moduledoc """
  The group leader of a cell of a notebook: it keeps the text that the
  cell writes (`IO.puts/1`, `io:format/2`), at most #{64 * 1024} bytes,
  and gives it at the end of the cell. It stops with the process that
  started it.
  """

  @most 64 * 1024

  @doc "Start a group leader for a cell, for the calling process."
  def start do
    owner = self()
    spawn(fn -> loop(Process.monitor(owner), [], 0) end)
  end

  @doc "The text of the group leader, which then stops."
  def stop(pid) do
    ref = Process.monitor(pid)
    send(pid, {:stop, self(), ref})

    receive do
      {^ref, text} ->
        Process.demonitor(ref, [:flush])
        text

      {:DOWN, ^ref, :process, ^pid, _reason} ->
        ""
    after
      1000 -> ""
    end
  end

  defp loop(owner, acc, size) do
    receive do
      {:io_request, from, reply_as, request} ->
        {reply, acc, size} = request(request, acc, size)
        send(from, {:io_reply, reply_as, reply})
        loop(owner, acc, size)

      {:stop, from, ref} ->
        send(from, {ref, acc |> Enum.reverse() |> IO.iodata_to_binary()})

      {:DOWN, ^owner, :process, _pid, _reason} ->
        :ok
    end
  end

  defp request({:put_chars, encoding, chars}, acc, size), do: put(chars(chars, encoding), acc, size)

  defp request({:put_chars, encoding, module, function, args}, acc, size) do
    put(chars(apply(module, function, args), encoding), acc, size)
  rescue
    _error -> {{:error, :put_chars}, acc, size}
  end

  defp request({:put_chars, chars}, acc, size), do: request({:put_chars, :latin1, chars}, acc, size)

  defp request({:requests, requests}, acc, size) do
    Enum.reduce(requests, {:ok, acc, size}, fn request, {_reply, acc, size} -> request(request, acc, size) end)
  end

  defp request({:get_opts}, acc, size), do: {[binary: true, encoding: :unicode], acc, size}
  defp request({:getopts}, acc, size), do: {[binary: true, encoding: :unicode], acc, size}
  defp request(_request, acc, size), do: {{:error, :enotsup}, acc, size}

  defp chars(chars, :unicode), do: :unicode.characters_to_binary(chars)
  defp chars(chars, _latin1), do: :unicode.characters_to_binary(chars, :latin1)

  # The text after the most bytes goes.
  defp put(text, acc, size) when is_binary(text) do
    cond do
      size >= @most -> {:ok, acc, size}
      size + byte_size(text) > @most -> {:ok, ["...\n", whole(binary_part(text, 0, @most - size)) | acc], @most}
      true -> {:ok, [text | acc], size + byte_size(text)}
    end
  end

  defp put(_text, acc, size), do: {{:error, :put_chars}, acc, size}

  # A part of a text that ends with a whole character.
  defp whole(part) do
    case :unicode.characters_to_binary(part) do
      {:incomplete, good, _rest} -> good
      {:error, good, _rest} -> good
      good -> good
    end
  end
end
