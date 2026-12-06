defmodule BoidsExamples.StylesTest do
  # The CSS of the site (assets/css/site.css). mix test makes it first
  # (mix assets.build, with --optimize): the optimizer of tailwind.com
  # lowers the functions, the mixins and the sibling functions, which the
  # browsers do not know yet. The pages use classes, and have no CSS of
  # their own.
  use ExUnit.Case, async: true

  alias BoidsExamples.{Docs, Game, Showcase}

  defp css, do: File.read!(Path.join(:code.priv_dir(:boids_examples), "assets/site.css"))

  test "the built CSS has no mixin, no function and no sibling function left" do
    css = css()

    rules = ~w[@mixin @apply @contents @function --step( --transparent( sibling-index( sibling-count( pow(]

    for rule <- rules do
      refute css =~ rule, "the CSS has #{rule}"
    end
  end

  # The scale of the text: 15 px times 1.2, n times (assets/css/site.css,
  # --step). The optimizer gives each step as a number.
  test "the sizes of the text are the steps of the scale, and text-md and text-lg use them" do
    css = css()

    sizes =
      for [name, size] <- Regex.scan(~r/\.text-(\w+)\s*\{\s*font-size:\s*([\d.]+)rem/, css, capture: :all_but_first),
          into: %{},
          do: {name, String.to_float("0" <> size)}

    assert Map.has_key?(sizes, "md") and Map.has_key?(sizes, "lg"), inspect(sizes)
    steps = %{"xs" => -2, "sm" => -1, "md" => 0, "lg" => 1, "xl" => 2, "2xl" => 3, "3xl" => 4}

    for {name, size} <- sizes do
      assert_in_delta size, 0.9375 * :math.pow(1.2, steps[name]), 0.0001, "text-#{name}"
    end
  end

  # The CSS has only what the site uses: each class of a rule is in a
  # string of a page, of the HTML that lib/ and the games make, or of a
  # script (a class that a script adds).
  test "each class of the built CSS is used by a page or a script" do
    css = css() |> String.replace(~r{/\*.*?\*/}s, "") |> String.replace(~r/"[^"]*"/, ~s(""))

    classes =
      for [selector] <- Regex.scan(~r/([^{}]+)\{/, css, capture: :all_but_first),
          not String.starts_with?(String.trim(selector), "@"),
          [name] <- Regex.scan(~r/\.((?:\\.|[\w-]|[^\x00-\x7f])+)/u, selector, capture: :all_but_first),
          not (name =~ ~r/^\d/),
          into: MapSet.new(),
          do: Regex.replace(~r/\\(.)/u, name, "\\1")

    words =
      for file <- Enum.flat_map(~w(priv/*.html */*.html lib/**/*.ex */*.ex priv/assets/*.js), &Path.wildcard/1),
          not String.starts_with?(file, ["deps/", "_build/"]),
          text = File.read!(file),
          # The strings, and the class attributes (a heredoc of Elixir has
          # three quotes).
          [string] <-
            Regex.scan(~r/"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'/, text, capture: :all_but_first)
            |> Enum.map(&[Enum.join(&1)])
            |> Enum.concat(Regex.scan(~r/class="([^"]*)"/, text, capture: :all_but_first)),
          word <- String.split(string),
          into: MapSet.new(),
          do: word

    # The pages from Markdown: a block of code gets the class of its
    # language (`sh`), which no file of the site has as a string.
    markdown =
      [Docs.html(:home) | Enum.map(Docs.names(), &Docs.html/1)] ++
        Enum.map(Map.keys(BoidsExamples.Notebook.all()), &BoidsExamples.Notebook.html/1)

    words =
      for page <- markdown,
          [string] <- Regex.scan(~r/class="([^"]*)"/, page, capture: :all_but_first),
          word <- String.split(string),
          into: words,
          do: word

    assert MapSet.size(classes) > 100
    assert MapSet.difference(classes, words) |> Enum.sort() == []
  end

  test "the pages have no style block and no style attribute" do
    pages =
      [Docs.html(:home), Docs.html(:index), Docs.html("world"), Showcase.index()] ++
        [File.read!(Path.join(:code.priv_dir(:boids_examples), "playground.html"))] ++
        for(game <- Game.all(), do: game.page()) ++
        for(slug <- Map.keys(BoidsExamples.Notebook.all()), do: BoidsExamples.Notebook.html(slug))

    for page <- pages do
      refute page =~ "<style", String.slice(page, 0, 300)
      refute page =~ ~r/<[a-z]+\s[^>]*\bstyle="/, String.slice(page, 0, 300)
    end
  end
end
