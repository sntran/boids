defmodule BoidsExamples.GamesTest do
  # Each game of the examples: its description, its page, and a run of
  # some seconds. A new game gets these tests with no change here. A change
  # of the library that breaks a game fails here.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Game, Scene, Showcase}
  import BoidsExamples.TestHTTP

  @games Game.all()

  test "the examples have the games, each with a slug, a title and a place of its own" do
    assert length(@games) >= 5
    infos = Enum.map(@games, & &1.info())
    assert infos |> Enum.map(& &1.slug) |> Enum.uniq() |> length() == length(infos)
    assert infos |> Enum.map(& &1.order) |> Enum.uniq() |> length() == length(infos)
    assert Enum.map(infos, & &1.order) == Enum.sort(Enum.map(infos, & &1.order))

    for info <- infos do
      assert info.slug =~ ~r/^[a-z][a-z-]*[a-z]$/

      for key <- [:title, :tag, :pitch, :shows, :icon] do
        assert is_binary(Map.fetch!(info, key)) and Map.fetch!(info, key) != ""
      end

      assert info.icon =~ "<"
      assert Game.find(info.slug) == Enum.find(@games, &(&1.info().slug == info.slug))
    end

    assert Game.find("no-such-game") == nil
    # /examples/playground is the playground, and not a game.
    refute Enum.any?(infos, &(&1.slug == "playground"))
  end

  test "the list of the examples is a grid of cards: each game, then the playground; and each game has its page" do
    index = Showcase.index()
    refute index =~ "<!-- games -->"
    [grid] = Regex.run(~r/<ul class="cards grid.*?<\/ul>/s, index)
    links = for [_, href] <- Regex.scan(~r/<h2[^>]*><a [^>]*href="([^"]+)"/, grid), do: href
    assert links == for(game <- @games, do: "/examples/#{game.info().slug}") ++ ["/examples/playground"]
    # The last card: "Create your own", with a dashed edge.
    assert [_, last] = String.split(grid, ~r/<li [^>]*border-dashed/, parts: 2)
    assert last =~ "Create your own" and last =~ ~s(href="/examples/playground")

    for game <- @games do
      %{slug: slug, title: title} = game.info()
      assert index =~ ~s(href="/examples/#{slug}")
      assert index =~ title
      page = game.page()
      assert page =~ ~s(href="/examples" aria-current="page">Examples</a>)
      # The page connects to the socket of its game.
      assert page =~ ~s(name: "#{slug}")
    end
  end

  # The navigation of each page: boids (the home page), Docs, Examples,
  # Playground and GitHub, with the part of the site of the page.
  test "each page has the navigation of the site" do
    priv = :code.priv_dir(:boids_examples)

    pages =
      [
        {BoidsExamples.Docs.html(:home), "/"},
        {BoidsExamples.Docs.html(:index), "/docs"},
        {BoidsExamples.Docs.html("world"), "/docs"},
        {Showcase.index(), "/examples"},
        {File.read!(Path.join(priv, "playground.html")), "/examples/playground"}
      ] ++ for(game <- @games, do: {game.page(), "/examples"})

    for {page, current} <- pages do
      [nav] = Regex.run(~r/<nav[ >].*?<\/nav>/s, page)
      links = for [_, href] <- Regex.scan(~r/href="([^"]+)"/, nav), do: href
      assert links == ["/", "/docs", "/examples", "/examples/playground", "https://github.com/sntran/boids"], nav
      assert [[_, ^current]] = Regex.scan(~r/<a (?:class="[^"]*" )?href="([^"]+)" aria-current="page">/, nav), nav
    end
  end

  test "each game page reads a point of the field with scene.toWorld, and draws all of the field in the scene" do
    for game <- @games do
      %{slug: slug} = game.info()
      page = game.page()
      assert page =~ ~s(<meta name="viewport" content="width=device-width, initial-scale=1">), slug
      # scene.toWorld knows the size of the canvas and the box of the world.
      refute page =~ "clientX - rect.left", "#{slug}: a point of the field with no scene.toWorld"
      # A canvas over the field does not follow the canvas of the scene:
      # the page draws with the options beneath and above.
      refute page =~ ~r/<canvas[^>]*><\/canvas>\s*<canvas/, "#{slug}: a canvas over the field"
    end
  end

  # The scene makes the keys of a game from data of the page (the option
  # keys of Boids.scene): on a phone it changes an arrow of the screen to
  # a direction of the world. The page has no key of its own.
  test "the keys of each game come from data of its page" do
    for game <- @games do
      %{slug: slug} = game.info()
      page = game.page()
      refute page =~ ~r/<button[^>]*data-key=/, "#{slug}: a key in the markup of the page"
      refute page =~ "keys: Object.keys(", "#{slug}: the page sends the keys itself"
    end
  end

  # On a phone in portrait, the scene turns the world (examples/README.md,
  # "On a phone"). A text that a page draws on the field has a top and a
  # bottom: the page draws it with view.upright.
  test "a text that a page draws on the field is upright" do
    for game <- @games do
      %{slug: slug} = game.info()

      for [hook] <- Regex.scan(~r/function (?:beneath|above)\(.*?\n  \}\n/s, game.page()) do
        if hook =~ ~r/\.(fillText|strokeText)\(/ do
          assert hook =~ "view.upright(", "#{slug}: a text on the field with no view.upright"
        end
      end
    end
  end

  # The right side of the world is the top of a phone in portrait.
  test "a text of a game names a thing, not a direction" do
    for game <- @games do
      %{slug: slug, pitch: pitch, shows: shows} = game.info()

      for text <- [game.page(), pitch, shows] do
        refute text =~
                 ~r/\b(on|to|from|at) the (right|left)\b|\b(right|left) (side|door)\b|\b(North|South|East|West) gate\b/,
               "#{slug}: a text names a direction"
      end
    end
  end

  # On a phone the page is below the screen: the scene shows the message
  # of the game on the field (the option message of Boids.scene).
  test "a game with a message gives it to the scene" do
    for game <- @games do
      %{slug: slug} = game.info()
      page = game.page()

      if page =~ ~r/id="(message|status|result-text)"/ or page =~ ~r/class="(?:[^"]* )?message[ "]/ do
        assert page =~ ~r/Boids\.scene\(\{.*?\bmessage: /s, "#{slug}: the scene does not get the message of the game"
      end
    end
  end

  test "the server gives the list, the page of each game and the playground, and moves the old addresses" do
    assert {200, _, body} = get("/examples")
    for game <- @games, do: assert(body =~ game.info().title)
    for game <- @games, do: assert({200, _, _} = get("/examples/#{game.info().slug}"))
    assert {200, _, playground} = get("/examples/playground")
    assert playground =~ "<h1>Playground</h1>"
    assert {404, _, _} = get("/examples/no-such-game")

    # The addresses of the versions of the site before.
    assert {301, %{"location" => "/examples"}, _} = get("/showcases")
    assert {301, %{"location" => "/examples/rock-patrol"}, _} = get("/showcases/rock-patrol")
    assert {301, %{"location" => "/examples/playground"}, _} = get("/playground")
    assert {301, %{"location" => "/examples/rock-patrol"}, _} = get("/game")
    assert {301, %{"location" => "/examples/long-flight"}, _} = get("/flight")
  end

  for game <- Game.all() do
    @game game
    test "#{game.info().title} starts, runs for two seconds, and stops" do
      count = :persistent_term.get(Scene)
      before = :counters.get(count, 1)
      definition = if Scene.waits?(@game), do: apply(@game, :sample, [])
      test = self()

      visitor =
        spawn(fn ->
          send(test, {:started, Scene.start(@game, definition)})
          Process.sleep(:infinity)
        end)

      assert_receive {:started, {:ok, scene}}, 10_000
      header = Scene.header(scene)
      assert [_ | _] = header.kinds
      assert is_binary(IO.iodata_to_binary(:json.encode(header)))

      moments =
        for number <- 1..div(2000, Scene.tick()) do
          Process.sleep(Scene.tick())
          moment = Scene.frame(scene, number)
          assert rem(length(moment.b), 6) == 0
          assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
          moment
        end

      # The game has boids, and they move.
      assert Enum.any?(moments, &(&1.b != []))
      assert hd(moments).b != List.last(moments).b

      # The scene stops with its visitor. A scene of an earlier test can
      # stop in this time too, so the count can go below its first value.
      Process.exit(visitor, :kill)
      assert Enum.any?(1..50, fn _ -> Process.sleep(100) || :counters.get(count, 1) <= before end)
    end
  end
end
