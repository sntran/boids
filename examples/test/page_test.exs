defmodule BoidsExamples.PageTest do
  # The pages with the base path of the VM, for the static site of
  # beam.com --target wasm32 (BoidsExamples.Page).
  use ExUnit.Case, async: true
  alias BoidsExamples.{Docs, Page}

  test "with no base path, a page does not change" do
    page = Docs.html(:home)
    assert Page.html(page, "") == page
  end

  test "the base path goes before each address of the site, and not before another address" do
    html = Page.html(Docs.html(:home), "/boids/app")
    assert html =~ ~s(href="/boids/app/assets/site.css")
    assert html =~ ~s(src="/boids/app/assets/scene.js")
    assert html =~ ~s(href="/boids/app/examples")
    assert html =~ ~s(href="/boids/app/docs/boid")
    # Each address of the site has the prefix.
    refute html =~ ~r/(href|src|action)="\/(?!boids\/app\/|\/)/
    # An address of another site, and an address with no scheme, do not change.
    assert Page.html(~s(<a href="https://github.com/sntran/boids">), "/x") ==
             ~s(<a href="https://github.com/sntran/boids">)

    assert Page.html(~s(<img src="//example.com/a.png">), "/x") == ~s(<img src="//example.com/a.png">)
    assert Page.html(~s(<form action="/go">), "/x") == ~s(<form action="/x/go">)
  end

  test "each page of the documentation, of a game and of a notebook gets the base path" do
    pages =
      [Docs.html(:index) | Enum.map(Docs.names(), &Docs.html/1)] ++
        Enum.map(BoidsExamples.Game.all(), & &1.page()) ++
        Enum.map(Map.keys(BoidsExamples.Notebook.all()), &BoidsExamples.Notebook.html/1)

    for page <- pages do
      html = Page.html(page, "/boids/app")
      [title] = Regex.run(~r/<title>.*<\/title>/, html)
      assert html =~ ~s(href="/boids/app/assets/site.css"), title
      refute html =~ ~r/(href|src|action)="\/(?!boids\/app\/|\/)/, title
    end
  end
end
