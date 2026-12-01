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

  defp size(code) when is_binary(code) and byte_size(code) <= @max_code, do: :ok
  defp size(code) when is_binary(code), do: fail("A script has #{@max_code} bytes at most.")
  defp size(_code), do: fail("A script is a text.")

  defp atoms do
    if :erlang.system_info(:atom_count) * 4 < :erlang.system_info(:atom_limit) * 3,
      do: :ok,
      else: fail("The VM has too many atoms for a new script. Load the page again.")
  end

  @doc "The Erlang expressions of a code, or the errors with their lines."
  @spec parse(String.t(), String.t()) :: {:ok, [tuple()]} | {:error, [error()]}
  def parse("erlang", code) do
    with {:ok, tokens} <- scan(code),
         {:ok, exprs} <- parse_exprs(tokens) do
      case :erl_lint.exprs(exprs, []) do
        {:ok, _warnings} ->
          {:ok, exprs}

        {:error, errors, _warnings} ->
          {:error, for({_file, list} <- errors, {anno, module, text} <- list, do: located(anno, module, text))}
      end
    end
  end

  def parse("elixir", code) do
    case Code.string_to_quoted(code, file: "fork.exs", columns: true, emit_warnings: false) do
      {:ok, quoted} ->
        with :ok <- before_expansion(quoted), do: expand(quoted)

      {:error, {meta, message, token}} ->
        {:error, [%{line: meta[:line], text: text(message) <> text(token)}]}
    end
  end

  def parse(_language, _code), do: fail("The language is erlang or elixir.")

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

  defp expand(quoted) do
    env = %{:elixir.env_for_eval(file: "fork.exs", tracers: [BoidsExamples.Fork.Tracer]) | function: {:fork, 0}}

    {result, _diagnostics} =
      Code.with_diagnostics(fn ->
        try do
          {erl, _erl_state, _ex_state, _env} = :elixir.quoted_to_erl(quoted, env)
          {:ok, [erl]}
        rescue
          error in BoidsExamples.Fork.Tracer -> {:error, [%{line: error.line, text: error.message}]}
          error -> {:error, [%{line: Map.get(error, :line), text: Exception.message(error)}]}
        end
      end)

    result
  end

  # The evaluation. Each call goes through Allow.call/3.
  defp eval(exprs) do
    {:value, value, _bindings} =
      :erl_eval.exprs(exprs, :erl_eval.new_bindings(), {:value, &Allow.local/2}, {:value, &Allow.call/3})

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
