defmodule BoidsExamples.PageTest do
  # The pages with the base path of the VM, for the static site of
  # beam.com --page (BoidsExamples.Page).
  use ExUnit.Case, async: true
  alias BoidsExamples.Page

  test "with no base path, a page does not change" do
    page = File.read!(Path.join(:code.priv_dir(:boids_examples), "index.html"))
    assert Page.html(page, "") == page
  end

  test "the base path goes before each address of the site, and not before another address" do
    page = File.read!(Path.join(:code.priv_dir(:boids_examples), "index.html"))
    html = Page.html(page, "/boids/app")
    assert html =~ ~s(href="/boids/app/assets/site.css")
    assert html =~ ~s(src="/boids/app/assets/scene.js")
    assert html =~ ~s(href="/boids/app/showcases")
    # Each address of the site has the prefix.
    refute html =~ ~r/(href|src|action)="\/(?!boids\/app\/|\/)/
    # An address of another site, and an address with no scheme, do not change.
    assert Page.html(~s(<a href="https://github.com/sntran/boids">), "/x") ==
             ~s(<a href="https://github.com/sntran/boids">)

    assert Page.html(~s(<img src="//example.com/a.png">), "/x") == ~s(<img src="//example.com/a.png">)
    assert Page.html(~s(<form action="/go">), "/x") == ~s(<form action="/x/go">)
  end

  test "each page of a game gets the base path" do
    for module <- BoidsExamples.Game.all() do
      html = Page.html(module.page(), "/boids/app")
      assert html =~ ~s(src="/boids/app/assets/scene.js"), inspect(module)
      refute html =~ ~r/(href|src|action)="\/(?!boids\/app\/|\/)/, inspect(module)
    end
  end
end
