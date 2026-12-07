defmodule BoidsExamples.Socket do
  @moduledoc """
  The WebSocket of a scene. The messages are JSON.

  The server sends `{"start": HEADER}` when a scene starts, then
  `{"m": MOMENT}` at each tick, or `{"error": TEXT}`. The page sends
  `{"keys": [NAME]}` for the keys that are down (the game), `{"scene":
  DEFINITION}` to start a scene of its own (the playground) and
  `{"stop": true}` to stop it, or `{"pick": N}`, `{"order": [NAME]}` and
  `{"go": true}` (the flight).

  The life of the socket:

  - When all the scenes are in use, the server sends `{"wait": TEXT}`,
    and keeps the socket open. The socket is in the line of the visitors
    that wait (`BoidsExamples.Line`), and gets a new `{"wait": TEXT}`
    when its number changes. When a scene stops, the first socket of the
    line starts its scene at once, and sends `{"start": HEADER}`.
  - The page sends `{"bye": true}` when the visitor leaves the page or
    hides it. The server then stops the scene at once, so that the limit
    counts it no more, and closes the socket.
  - The page sends `{"ping": 1}` each 10 seconds. The server closes a
    socket that sends nothing for 27 to 30 seconds (a page that is
    frozen or gone), and its scene stops.
  - A new definition (`{"scene": DEFINITION}`) keeps the place of the
    scene before it, also when other visitors wait.
  - The socket of a shared scene (`BoidsExamples.World`) joins the world
    of all the visitors of the page. The scene checks each message of
    the page, and the socket closes (code 1008) after a bad message.
  - The socket of a notebook (`BoidsExamples.Notebook`) gets `{"cell":
    CELL}` and sends `{"cell": REPLY}`, after `{"start": HEADER}` when the
    cell started the world of the notebook. `{"reset": true}` stops the
    world and clears the variables of the cells, and the server sends
    `{"reset": true}`.
  """
  @behaviour :cowboy_websocket

  # The scenes that are not games. A game is found by its slug
  # (BoidsExamples.Game.find/1).
  @scenes %{
    "words" => BoidsExamples.Scenes.Words,
    "playground" => BoidsExamples.Scenes.Playground,
    "notebook" => BoidsExamples.Notebook
  }

  @impl true
  def init(request, _options) do
    name = :cowboy_req.binding(:scene, request)
    # The page sends a ping each 10 seconds. Cowboy checks the idle time in
    # 10 steps, so a socket closes 27 to 30 seconds after its last message.
    {:cowboy_websocket, request, name, %{idle_timeout: 27_000, max_frame_size: max_frame(name)}}
  end

  # The largest message of a page. The definition of the words of the home
  # page (the README) has a place for each word: about 40 KB.
  defp max_frame("words"), do: 262_144
  defp max_frame(_name), do: 32_768

  @impl true
  def websocket_init(name) do
    case Map.get(@scenes, name) || BoidsExamples.Game.find(name) do
      nil ->
        {[{:close, 1008, "no such scene"}], nil}

      module ->
        state = %{module: module, scene: nil, number: 0, definition: nil, notebook: BoidsExamples.Notebook.session()}

        # A scene that waits starts with the definition of the visitor.
        if BoidsExamples.Scene.waits?(module), do: {[], state}, else: start(state, nil)
    end
  end

  @impl true
  def websocket_handle({:text, text}, %{module: module, scene: scene} = state) do
    case decode(text) do
      %{"bye" => true} ->
        if scene, do: BoidsExamples.Scene.stop(scene)
        {[{:close, 1000, "bye"}], %{state | scene: nil}}

      %{"cell" => cell} when module == BoidsExamples.Notebook ->
        cell(state, cell)

      %{"reset" => true} when module == BoidsExamples.Notebook ->
        notebook = BoidsExamples.Notebook.reset(state.notebook, scene)
        {[text(%{reset: true})], %{state | scene: nil, notebook: notebook}}

      # Stop: the scene of a page with a definition stops, and the page
      # keeps its socket for its next definition.
      %{"stop" => true} when scene != nil ->
        if BoidsExamples.Scene.waits?(module) do
          BoidsExamples.Scene.stop(scene)
          {[text(%{stopped: true})], %{state | scene: nil}}
        else
          {[], state}
        end

      %{"scene" => definition} = message ->
        cond do
          BoidsExamples.Scene.waits?(module) -> start(state, definition)
          scene != nil -> input(state, message)
          true -> {[], state}
        end

      message when scene != nil ->
        input(state, message)

      _ ->
        {[], state}
    end
  end

  def websocket_handle(_frame, state), do: {[], state}

  # A message of the page to its scene. After a bad message (a shared scene
  # checks each one), the scene of the page stops, and the socket closes.
  defp input(%{scene: scene} = state, message) do
    case BoidsExamples.Scene.input(scene, message) do
      :ok ->
        {[], state}

      {:close, reason} ->
        BoidsExamples.Scene.stop(scene)
        {[{:close, 1008, reason}], %{state | scene: nil}}
    end
  end

  # A cell of a notebook. A cell that started a world gives a new scene
  # (with a new guard): its header goes first, and its ticks start. A cell
  # that started a game changes the scene, not its world.
  defp cell(%{scene: before} = state, cell) do
    {reply, notebook, scene} = BoidsExamples.Notebook.cell(state.notebook, before, cell)
    state = %{state | notebook: notebook, scene: scene}

    if scene != nil and (before == nil or scene.guard != before.guard) do
      send(self(), {:tick, scene.guard})
      {[text(%{start: BoidsExamples.Scene.header(scene)}), text(%{cell: reply})], %{state | number: 0}}
    else
      {[text(%{cell: reply})], state}
    end
  end

  @impl true
  def websocket_info({:tick, token}, %{scene: %{guard: token} = scene, number: number} = state) do
    Process.send_after(self(), {:tick, token}, BoidsExamples.Scene.tick())
    {[text(%{m: BoidsExamples.Scene.frame(scene, number + 1)})], %{state | number: number + 1}}
  end

  # The line of the visitors: a place is free for this socket, or its
  # number in the line changed.
  def websocket_info({BoidsExamples.Line, :free}, %{scene: nil, definition: definition} = state),
    do: start(state, definition)

  def websocket_info({BoidsExamples.Line, {:wait, reason}}, %{scene: nil} = state),
    do: {[text(%{wait: reason})], state}

  def websocket_info(_message, state), do: {[], state}

  # Start the scene of this socket, in place of the scene before. The new
  # scene keeps the place of the scene before.
  defp start(%{module: module, scene: before} = state, definition) do
    if before, do: BoidsExamples.Scene.stop(before, keep: true)
    state = %{state | scene: nil, definition: definition}

    case BoidsExamples.Scene.start(module, definition) do
      {:ok, scene} ->
        # The ticks of a scene before this one have another token.
        send(self(), {:tick, scene.guard})
        {[text(%{start: BoidsExamples.Scene.header(scene)})], %{state | scene: scene, number: 0}}

      {:wait, reason} ->
        {[text(%{wait: reason})], state}

      {:error, reason} ->
        {[text(%{error: reason})], state}
    end
  end

  defp decode(text) do
    :json.decode(text)
  catch
    _, _ -> nil
  end

  defp text(term), do: {:text, :json.encode(term)}
end
