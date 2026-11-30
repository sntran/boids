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

  test "the sizes of the text are the steps of the scale, and text-md and text-lg use them" do
    css = css()
    [_, ratio] = Regex.run(~r/--type-ratio:\s*([\d.]+)/, css)
    ratio = String.to_float(ratio)

    for {name, n} <- [xs: -2, sm: -1, md: 0, lg: 1, xl: 2, "2xl": 3, "3xl": 4] do
      [_, value] = Regex.run(~r/--text-#{name}:\s*([^;}]+)/, css)
      assert_in_delta size(value, ratio), 0.9375 * :math.pow(ratio, n), 0.0001, "text-#{name}: #{value}"
    end

    for name <- ["md", "lg"] do
      assert css =~ ~r/\.text-#{name}\s*\{\s*font-size:\s*var\(--text-#{name}\)/, "no utility text-#{name}"
    end
  end

  test "the pages have no style block and no style attribute" do
    pages =
      [Docs.html(:home), Docs.html(:index), Docs.html("world"), Showcase.index()] ++
        [File.read!(Path.join(:code.priv_dir(:boids_examples), "playground.html"))] ++
        for(game <- Game.all(), do: game.page())

    for page <- pages do
      refute page =~ "<style", String.slice(page, 0, 300)
      refute page =~ ~r/<[a-z]+\s[^>]*\bstyle="/, String.slice(page, 0, 300)
    end
  end

  # The size in rem of a step, from its lowered value: for example
  # calc(.9375rem * calc((var(--type-ratio)) * (var(--type-ratio)))).
  defp size(value, ratio) do
    expression =
      value
      |> String.replace("var(--type-ratio)", Float.to_string(ratio))
      |> String.replace(["calc", "rem"], "")
      |> String.replace(~r/(?<![\d])\./, "0.")

    assert expression =~ ~r/^[\d.\s*\/()]+$/, "not a number: #{value}"
    {size, _} = Code.eval_string(expression)
    size
  end
end
