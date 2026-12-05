defmodule BoidsExamples.Fork.Sense do
  @moduledoc ~S"""
  The gestures and the motion of a fork: the key `sense` of the spec, and
  the check of each message of the page.

  The playground loads the layer of the gestures and the motion
  (`priv/assets/sense.js`) for a fork with the key `sense`, as the page
  of a game does, and sends the values and the events of the inputs of
  the fork to the server, at most one message for each moment:

      {"sense": {"tilt": [0.5, -0.2, "motion"], "device": "phone", "motion": "on"},
       "events": [{"kind": "tap", "count": 1, "point": [40.5, 22.0], "side": "left"}]}

  The data of the page is not trusted. This module keeps only the inputs
  of the fork, numbers in their ranges (a number out of its range is
  clamped), points in the box of the world (clamped), and texts of a
  fixed list (each text becomes an atom of that list). A value with a bad
  part does not change; an event with a bad field, or of an input that
  the fork does not use, is dropped; a message has 16 events at most.

  ## The key `sense` of a spec

  Data only, as the options of `sense.js`; the playground makes the
  functions of the layer:

      sense => #{use => #{tilt => <<"move the ship">>, tap => [<<"fire">>, <<"a large burst">>]},
                 motion => false,
                 spin => #{center => {80, 45}},
                 sticks => #{from => ship},
                 codes => #{shake => [<<"KeyB">>]}}

  - `use`: the inputs of the fork and what each one does (a text, a list
    of two texts for `tap` and `sticks`, or `false` for an input with
    events and no part in the line of the controls), or a list of names.
  - `motion => false`: the fork uses no motion of the phone.
  - `spin => #{center => C}` and `sticks => #{from => C}`: a point
    `{X, Y}`, or the name of a kind of the spec (the first boid of that
    kind).
  - `codes`: other keys of the keyboard for an input, as the codes of
    `KeyboardEvent.code`.

  ## What the fork gets

  `Tick` has `sense` (the values) and `events` (the events since the last
  step of the game, oldest first). `Seen` of a boid has `sense`. The
  values have the names of `scene.sense` in `sense.js`, only for the
  inputs of the fork, and `device` and `motion` for each fork with sense:

  | Value | What |
  |---|---|
  | `tilt` | `#{x => X, y => Y, from => From}`, X and Y from -1 to 1, From `motion`, `mouse`, `keys` or `stick` |
  | `heading`, `spin` | An angle in radians, with no limit (from -1,000,000 to 1,000,000) |
  | `aim` | A point `{X, Y}` of the world |
  | `face` | `up` or `down` |
  | `sticks` | `#{left => #{x, y, down}, right => #{x, y, down}}`, each vector of the length 1 or less |
  | `device` | `phone` or `computer` |
  | `motion` | `wait`, `ask`, `on`, `denied`, `none` or `off` |

  An event is a map with its `kind` and its fields: see `fields/0`.
  """

  alias BoidsExamples.Fork

  # The inputs of sense.js: all, the inputs of the motion of the phone,
  # and the inputs with a value.
  @inputs ~w(tilt heading aim shake face tap hold press drag flick pinch twist spin pull sticks)a
  @motion ~w(tilt heading aim shake face)a
  # The events that each fork with sense gets.
  @always ~w(motion calibrate)a
  @states ~w(wait ask on denied none off)a
  @froms ~w(motion mouse keys stick)a
  # The parts of the keys of an input (sense.js: BoidsSense.codes).
  @parts ~w(left right up down in out)a
  @most_events 16
  # The events that the table of a fork keeps for the step of the game.
  @kept 64
  # The largest angle, vector part, and speed of a message.
  @angle 1.0e6
  @turn 100.0
  @vector 1.0e5

  # The fields of each event, and the kind of each field.
  @fields %{
    tap: [count: :count, point: :point, side: :side],
    hold: [point: :point, side: :side],
    press: [down: :boolean, side: :side, point: :point, id: :id],
    drag: [phase: :phase, point: :point, start: :point, change: :vector],
    flick: [velocity: :vector, speed: :speed, point: :point],
    pinch: [phase: :phase, scale: :scale, change: :scale, point: :point],
    twist: [phase: :phase, angle: :turn, change: :turn],
    spin: [angle: :angle, change: :turn],
    pull: [phase: :phase, strength: :unit, vector: :vector, point: :point],
    shake: [strength: :unit],
    face: [down: :boolean],
    motion: [state: :state],
    calibrate: []
  }

  # The texts of the page, and their atoms: no other text becomes an atom.
  @names Map.new(@inputs ++ @always ++ [:device], &{Atom.to_string(&1), &1})
  @texts Map.new(
           @states ++ @froms ++ ~w(left right up down start move end phone computer key)a,
           &{Atom.to_string(&1), &1}
         )

  @shape "sense is #{"#"}{use => #{"#"}{Input => Purpose}}, with motion, spin, sticks and codes."

  @doc "The inputs that a fork can use."
  def inputs, do: @inputs

  @doc "The fields of each kind of event: `[{Field, Kind}]`."
  def fields, do: @fields

  @doc "The most events of one message of the page."
  def most_events, do: @most_events

  # --- The spec ----------------------------------------------------------

  @doc """
  Check the key `sense` of a spec, with the keys of its kinds: `{:ok,
  nil}` with no sense, `{:ok, sense}`, or `{:error, text}`.
  """
  def spec(nil, _kinds), do: {:ok, nil}

  def spec(%{use: use} = sense, kinds) do
    with :ok <- only(sense),
         {:ok, use} <- uses(use),
         {:ok, motion} <- motion(Map.get(sense, :motion, true)),
         {:ok, spin} <- place(Map.get(sense, :spin), :center, kinds),
         {:ok, sticks} <- place(Map.get(sense, :sticks), :from, kinds),
         {:ok, codes} <- codes(Map.get(sense, :codes, %{})) do
      {:ok, %{use: use, motion: motion, spin: spin, sticks: sticks, codes: codes}}
    end
  end

  def spec(_sense, _kinds), do: error(@shape)

  defp error(text), do: {:error, "The spec of the fork: " <> text}

  defp only(sense) do
    case Map.keys(sense) -- [:use, :motion, :spin, :sticks, :codes] do
      [] -> :ok
      [key | _] -> error("sense has no key #{Fork.label(key)}. " <> @shape)
    end
  end

  # The inputs and their purposes: a map, or a list of names.
  defp uses(names) when is_list(names) and names != [] do
    if Enum.all?(names, &(&1 in @inputs)),
      do: {:ok, Map.new(names, &{&1, :null})},
      else: error("each input of sense is one of: #{Enum.join(@inputs, ", ")}.")
  end

  defp uses(use) when is_map(use) and map_size(use) > 0 do
    Enum.reduce_while(use, {:ok, %{}}, fn {name, purpose}, {:ok, acc} ->
      with true <- name in @inputs,
           {:ok, purpose} <- purpose(purpose) do
        {:cont, {:ok, Map.put(acc, name, purpose)}}
      else
        _ -> {:halt, error("use has inputs (#{Enum.join(@inputs, ", ")}), each with a text, two texts or false.")}
      end
    end)
  end

  defp uses(_use), do: error(@shape)

  defp purpose(false), do: {:ok, false}

  defp purpose([first | _] = texts) when not is_integer(first) and length(texts) <= 2 do
    texts = Enum.map(texts, &text/1)
    if Enum.all?(texts, &is_binary/1), do: {:ok, texts}, else: :error
  end

  defp purpose(purpose) do
    case text(purpose) do
      text when is_binary(text) -> {:ok, text}
      _ -> :error
    end
  end

  # A text of the script: a binary, a list of characters, or an atom.
  defp text(text) when is_binary(text) or is_atom(text) or is_list(text) do
    case if(is_list(text), do: :unicode.characters_to_binary(text), else: Fork.label(text)) do
      binary when is_binary(binary) -> String.slice(binary, 0, 60)
      _ -> nil
    end
  end

  defp text(_text), do: nil

  defp motion(value) when is_boolean(value), do: {:ok, value}
  defp motion(_value), do: error("motion in sense is true or false.")

  # The center of the spin, or the point from which the mouse aims the
  # right stick: a point, or the name of a kind (its first boid).
  defp place(nil, _key, _kinds), do: {:ok, nil}

  defp place(options, key, kinds) when is_map(options) do
    case Map.get(options, key) do
      {x, y} when is_number(x) and is_number(y) ->
        {:ok, %{point: [x, y]}}

      name ->
        case Enum.find(kinds, &(&1.key == name)) do
          %{name: label} -> {:ok, %{kind: label}}
          nil -> error("#{key} in sense is a point {X, Y}, or the name of a kind.")
        end
    end
  end

  defp place(_options, key, _kinds), do: error("#{key} in sense is a point {X, Y}, or the name of a kind.")

  # Other keys of the keyboard for an input: a list of codes, or a map of
  # parts (left, right, up, down, in, out) to lists of codes.
  defp codes(codes) when is_map(codes) do
    Enum.reduce_while(codes, {:ok, %{}}, fn {name, value}, {:ok, acc} ->
      case name in @inputs and keys(value, 2) do
        {:ok, keys} -> {:cont, {:ok, Map.put(acc, name, keys)}}
        _ -> {:halt, error("codes in sense is #{"#"}{Input => [Code]}, with codes of KeyboardEvent.code.")}
      end
    end)
  end

  defp codes(_codes), do: error("codes in sense is #{"#"}{Input => [Code]}, with codes of KeyboardEvent.code.")

  defp keys(list, _depth) when is_list(list) and length(list) <= 4 do
    codes = Enum.map(list, &text/1)
    if Enum.all?(codes, &(is_binary(&1) and &1 =~ ~r/^[A-Za-z0-9]{1,24}$/)), do: {:ok, codes}, else: :error
  end

  defp keys(map, depth) when is_map(map) and depth > 0 do
    Enum.reduce_while(map, {:ok, %{}}, fn {part, value}, {:ok, acc} ->
      case part in @parts and keys(value, depth - 1) do
        {:ok, keys} -> {:cont, {:ok, Map.put(acc, part, keys)}}
        _ -> {:halt, :error}
      end
    end)
  end

  defp keys(_value, _depth), do: :error

  @doc "The sense of a fork for the header of the page: data for `sense.js`."
  def header(%{use: use, motion: motion} = sense) do
    %{use: use, motion: motion}
    |> put(:spin, sense.spin && %{center: sense.spin})
    |> put(:sticks, sense.sticks && %{from: sense.sticks})
    |> put(:codes, if(sense.codes != %{}, do: sense.codes))
  end

  defp put(map, _key, nil), do: map
  defp put(map, key, value), do: Map.put(map, key, value)

  @doc "The values of a fork before the first message of the page."
  def defaults(nil, _box), do: %{}

  def defaults(%{use: use, motion: motion}, {width, height}) do
    stick = %{x: 0.0, y: 0.0, down: false}
    moves = motion and Enum.any?(@motion, &is_map_key(use, &1))

    values = %{
      tilt: %{x: 0.0, y: 0.0, from: :mouse},
      heading: 0.0,
      aim: {width / 2, height / 2},
      face: :up,
      spin: 0.0,
      sticks: %{left: stick, right: stick}
    }

    values
    |> Map.take(Map.keys(use))
    |> Map.merge(%{device: :computer, motion: if(moves, do: :wait, else: :off)})
  end

  # --- The messages of the page -----------------------------------------

  @doc """
  The values of a message of the page (the key `"sense"`), on the values
  before: each good value of an input of the fork replaces its value
  before.
  """
  def values(message, before, %{use: use}, box) when is_map(message) do
    Enum.reduce(message, before, fn {key, raw}, acc ->
      with name when name != nil <- Map.get(@names, key),
           true <- is_map_key(use, name) or name in [:device, :motion],
           {:ok, value} <- value(name, raw, acc, box) do
        Map.put(acc, name, value)
      else
        _ -> acc
      end
    end)
  end

  def values(_message, before, _sense, _box), do: before

  # The socket decodes the page with :json.decode/1, which gives the atom
  # null for a JSON null: a tilt with no input yet, or an event of a key
  # (no point).
  defp value(:tilt, [x, y, from], before, _box) when is_number(x) and is_number(y) do
    from = if from in [nil, :null], do: get_in(before, [:tilt, :from]) || :mouse, else: Map.get(@texts, from)
    if from in @froms, do: {:ok, %{x: clamp(x, -1.0, 1.0), y: clamp(y, -1.0, 1.0), from: from}}, else: :error
  end

  defp value(name, angle, _before, _box) when name in [:heading, :spin] and is_number(angle),
    do: {:ok, clamp(angle, -@angle, @angle)}

  defp value(:aim, point, _before, box), do: point(point, box)
  defp value(:face, face, _before, _box) when face in ["up", "down"], do: {:ok, @texts[face]}
  defp value(:device, device, _before, _box) when device in ["phone", "computer"], do: {:ok, @texts[device]}

  defp value(:motion, state, _before, _box) when is_binary(state) do
    if @texts[state] in @states, do: {:ok, @texts[state]}, else: :error
  end

  defp value(:sticks, [left, right], _before, _box) do
    with {:ok, left} <- stick(left), {:ok, right} <- stick(right), do: {:ok, %{left: left, right: right}}
  end

  defp value(_name, _raw, _before, _box), do: :error

  # A stick: a vector of the length 1 or less, and down.
  defp stick([x, y, down]) when is_number(x) and is_number(y) and is_boolean(down) do
    {x, y} = {clamp(x, -1.0, 1.0), clamp(y, -1.0, 1.0)}
    size = :math.sqrt(x * x + y * y)
    {x, y} = if size > 1.0, do: {x / size, y / size}, else: {x, y}
    {:ok, %{x: x, y: y, down: down}}
  end

  defp stick(_stick), do: :error

  @doc """
  The events of a message of the page (the key `"events"`): 16 at most,
  each one checked. An event of an input that the fork does not use, of
  a kind that `sense.js` does not have, or with a bad field, is dropped.
  """
  def events(list, %{use: use}, box) when is_list(list) do
    list
    |> Enum.take(@most_events)
    |> Enum.flat_map(fn event ->
      case event(event, use, box) do
        {:ok, event} -> [event]
        :error -> []
      end
    end)
  end

  def events(_list, _sense, _box), do: []

  defp event(%{"kind" => kind} = raw, use, box) do
    with name when name != nil <- Map.get(@names, kind),
         true <- is_map_key(use, name) or name in @always,
         {:ok, fields} <- Map.fetch(@fields, name) do
      Enum.reduce_while(fields, {:ok, %{kind: name}}, fn {field, type}, {:ok, acc} ->
        case field(type, Map.get(raw, Atom.to_string(field), :missing), box) do
          {:ok, value} -> {:cont, {:ok, Map.put(acc, field, value)}}
          :error -> {:halt, :error}
        end
      end)
    else
      _ -> :error
    end
  end

  defp event(_event, _use, _box), do: :error

  defp field(:point, point, _box) when point in [nil, :null], do: {:ok, :undefined}
  defp field(:point, point, box), do: point(point, box)
  defp field(:count, n, _box) when is_number(n), do: {:ok, round(clamp(n, 1, 10))}
  defp field(:side, side, _box) when side in ["left", "right"], do: {:ok, @texts[side]}
  defp field(:phase, phase, _box) when phase in ["start", "move", "end"], do: {:ok, @texts[phase]}
  defp field(:boolean, value, _box) when is_boolean(value), do: {:ok, value}
  defp field(:id, "key", _box), do: {:ok, :key}
  defp field(:id, id, _box) when is_integer(id), do: {:ok, round(clamp(id, 0, 1_000_000_000))}
  defp field(:vector, [x, y], _box) when is_number(x) and is_number(y), do: {:ok, {vector(x), vector(y)}}
  defp field(:speed, speed, _box) when is_number(speed), do: {:ok, clamp(speed, 0.0, @vector)}
  defp field(:scale, scale, _box) when is_number(scale), do: {:ok, clamp(scale, 0.01, 100.0)}
  defp field(:turn, angle, _box) when is_number(angle), do: {:ok, clamp(angle, -@turn, @turn)}
  defp field(:angle, angle, _box) when is_number(angle), do: {:ok, clamp(angle, -@angle, @angle)}
  defp field(:unit, value, _box) when is_number(value), do: {:ok, clamp(value, 0.0, 1.0)}

  defp field(:state, state, _box) when is_binary(state) do
    if @texts[state] in @states, do: {:ok, @texts[state]}, else: :error
  end

  defp field(_type, _value, _box), do: :error

  # A point of the world, in the box.
  defp point([x, y], {width, height}) when is_number(x) and is_number(y),
    do: {:ok, {clamp(x, 0.0, width * 1.0), clamp(y, 0.0, height * 1.0)}}

  defp point(_point, _box), do: :error

  defp vector(n), do: clamp(n, -@vector, @vector)

  # A number in its range, as a float. A large integer of JSON is a number
  # too: the clamp makes it small first.
  defp clamp(n, low, high) when is_integer(low), do: max(low, min(high, n))
  defp clamp(n, low, high), do: max(low, min(high, n)) * 1.0

  # --- The table of a fork -----------------------------------------------

  @doc """
  Write a message of the page into the table of a fork: its values, and
  its events after the events before, each with its number. The process
  of the socket is the only one that writes them.
  """
  def write(table, sense, box, message) do
    if is_map_key(message, "sense") do
      [{:sense, before}] = :ets.lookup(table, :sense)
      :ets.insert(table, {:sense, values(message["sense"], before, sense, box)})
    end

    case events(Map.get(message, "events"), sense, box) do
      [] ->
        true

      new ->
        [{:events, top, kept}] = :ets.lookup(table, :events)
        numbered = Enum.with_index(new, top + 1) |> Enum.map(fn {event, n} -> {n, event} end)
        :ets.insert(table, {:events, top + length(new), Enum.take(Enum.reverse(numbered) ++ kept, @kept)})
    end
  end

  @doc """
  The values, and the events after the number `seen` (oldest first), with
  the number of the last event: `{values, events, last}`.
  """
  def read(table, seen) do
    [{:sense, values}] = :ets.lookup(table, :sense)
    [{:events, top, kept}] = :ets.lookup(table, :events)
    {values, for({n, event} <- Enum.reverse(kept), n > seen, do: event), top}
  end
end
