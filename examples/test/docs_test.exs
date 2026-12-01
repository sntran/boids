defmodule BoidsExamples.DocsTest do
  # The documentation on the site: the README at /, and the pages of docs/
  # (BoidsExamples.Docs), as HTML from their Markdown (BoidsExamples.Markdown).
  use ExUnit.Case, async: true
  import BoidsExamples.TestHTTP
  alias BoidsExamples.{Docs, Markdown}

  @root Path.expand("../..", __DIR__)
  @github "https://github.com/sntran/boids"

  defp html(markdown, options \\ []), do: Markdown.render(markdown, [path: "README.md", root: @root] ++ options)

  describe "the Markdown" do
    test "each heading gets the id of GitHub, and a second heading with the same text gets -1" do
      page = html("# A `b_c`, d!\n\n## The read\n\nText.\n\n### The read\n\n## Gómez 2: the end\n")
      assert page.ids == ["a-b_c-d", "the-read", "the-read-1", "gómez-2-the-end"]
      assert page.html =~ ~s(<h1 id="a-b_c-d">A <code class="inline">b_c</code>, d!</h1>)
      assert page.html =~ ~s(<h3 id="the-read-1">The read</h3>)
      assert page.title == "A b_c, d!"
      assert page.summary == "Text."
    end

    test "a link to the README or to a page of docs/ goes to its page of the site, with its anchor" do
      assert Markdown.href("docs/fields.md#the-limit", "README.md") == "/docs/fields#the-limit"
      assert Markdown.href("docs/world.md", "README.md") == "/docs/world"
      assert Markdown.href("fields.md#the-limit", "docs/walls.md") == "/docs/fields#the-limit"
      assert Markdown.href("../README.md#the-rules", "docs/boid.md") == "/#the-rules"
      assert Markdown.href("README.md", "README.md") == "/"
      assert Markdown.href("#a-boid-that-stops", "docs/boid.md") == "#a-boid-that-stops"
      assert Markdown.href("#{@github}/blob/main/docs/fields.md#the-margin", "README.md") == "/docs/fields#the-margin"
      assert Markdown.href("https://boids.mkfifo.workers.dev/examples", "README.md") == "/examples"
      assert Markdown.href("https://boids.mkfifo.workers.dev", "README.md") == "/"
    end

    test "a link to another file of the repository goes to its page on GitHub" do
      assert Markdown.href("LICENSE", "README.md", @root) == "#{@github}/blob/main/LICENSE"
      assert Markdown.href("CHANGELOG.md#010", "README.md", @root) == "#{@github}/blob/main/CHANGELOG.md#010"
      assert Markdown.href("../examples/README.md", "docs/boid.md", @root) == "#{@github}/blob/main/examples/README.md"
      assert Markdown.href("../src/boids.erl", "docs/boid.md", @root) == "#{@github}/blob/main/src/boids.erl"
      assert Markdown.href("examples", "README.md", @root) == "#{@github}/tree/main/examples"
      assert Markdown.href("#{@github}/tree/main/examples", "README.md") == "#{@github}/tree/main/examples"
      assert Markdown.href("https://example.com/a.md", "README.md") == "https://example.com/a.md"
    end

    test "the HTML escapes each text and each value of an attribute" do
      page =
        html(~S"""
        # A <b>

        Text & <script>alert(1)</script> [a](https://e.com/?a=1&b=2 "A <title> & more")
        """)

      refute page.html =~ "<script>"
      refute page.html =~ "<b>"
      assert page.html =~ "Text &amp; &lt;script&gt;"
      assert page.html =~ ~s(<a href="https://e.com/?a=1&amp;b=2" title="A &lt;title&gt; &amp; more">a</a>)
    end

    test "a table is in a part that scrolls, and the first paragraph is the lead" do
      page = html("# T\n\nFirst.\n\nSecond.\n\n| a | b |\n|---|---|\n| 1 | 2 |\n")
      assert page.html =~ ~s(<p class="lead">First.</p><p>Second.</p>)
      assert page.html =~ ~s(<div class="wide"><table><thead><tr><th>a</th><th>b</th></tr></thead>)
      refute page.html =~ "style="
    end

    test "with flock, each part of the text gets its kind, but a table and a block of code, and no kind is in another" do
      markdown = """
      # Title

      Prose, with `code`.

      - **A note.** Its text.
      - A note with a block:

        ```erlang
        X = 1.
        ```

      ```erlang
      Y = 2.
      ```

      | a | b |
      |---|---|
      | 1 | 2 |
      """

      flock = html(markdown, flock: true).html
      assert flock =~ ~s(<h1 id="title" data-flock="title">)
      assert flock =~ ~s(<p class="lead" data-flock="prose">Prose)
      assert flock =~ ~s(<li data-flock="note"><p><strong>A note.</strong> Its text.</p></li>)
      # An item with a block has no kind: its paragraph has. A block of
      # code stays still: it has no kind.
      assert flock =~ ~s(<li><p data-flock="prose">A note with a block:</p><pre><code class="erlang">)
      assert flock =~ ~s(<pre><code class="erlang">Y = 2.</code></pre>)
      [table] = Regex.run(~r/<table>.*<\/table>/s, flock)
      refute table =~ "data-flock"
      assert length(Regex.scan(~r/data-flock/, flock)) == 4
      refute html(markdown).html =~ "data-flock"
    end

    test "with flock, the table of the section of the rules has the kind rules, and is not in a part that scrolls" do
      markdown =
        "# T\n\n## The rules\n\n| Rule | The boid... |\n|---|---|\n| `seek` | moves |\n\n## Install\n\n| a | b |\n|---|---|\n| 1 | 2 |\n"

      flock = html(markdown, flock: true).html
      assert flock =~ ~s(<h2 id="the-rules" data-flock="title">The rules</h2><table data-flock="rules"><thead>)
      assert flock =~ ~s(<td><code class="inline">seek</code></td>)
      # The table of another section stays still, in a part that scrolls.
      assert flock =~ ~s(<div class="wide"><table><thead><tr><th>a</th>)
      # Not on the other pages.
      assert html(markdown).html =~ ~s(<h2 id="the-rules">The rules</h2><div class="wide"><table>)
    end
  end

  describe "the pages" do
    test "the README is the home page, with its text as boids, and the control of the motion after its first paragraph" do
      home = Docs.html(:home)
      readme = Docs.pages()["README"]
      assert readme.title == "boids"
      assert home =~ ~s(<h1 id="boids" data-flock="title">boids</h1>)

      assert home =~
               ~r{<p class="lead" data-flock="prose">Flocks of boids[^<]*</p>\s*<div class="motion[ "][^>]*hidden>}

      assert home =~ ~s(<script src="/assets/words.js"></script>)
      assert home =~ ~s(<meta name="description" content="#{readme.summary}">)
      refute home =~ ~r/<!-- (lead|readme|summary) -->/

      for id <- ~w(the-rules install a-first-flock a-boid-with-a-behavior the-documentation examples license) do
        assert id in readme.ids
      end
    end

    test "each file of docs/ is a page, in the order of the list of the README, with its title and the list of the pages" do
      names = Docs.names()
      files = for file <- File.ls!(Path.join(@root, "docs")), do: Path.basename(file, ".md")
      assert Enum.sort(names) == Enum.sort(files)
      readme = File.read!(Path.join(@root, "README.md"))
      listed = for [_, name] <- Regex.scan(~r/^- \[[^\]]+\]\(docs\/([a-z_]+)\.md\)/m, readme), do: name
      assert names == listed

      for name <- names do
        page = Docs.html(name)
        %{title: title, summary: summary} = Docs.pages()[name]
        assert title != "" and summary != "", name
        assert page =~ "<title>#{Markdown.escape(title)} · boids</title>"
        assert page =~ ~s(<a href="/docs/#{name}" aria-current="page">)
        assert page =~ ~s(<a href="#{@github}/blob/main/docs/#{name}.md"><code>docs/#{name}.md</code></a>)
        refute page =~ "data-flock"
        refute page =~ ~r/<!-- (title|summary|aside|source|page) -->/
      end

      index = Docs.html(:index)
      # The index is a grid of cards: one card for each page, in order.
      [grid] = Regex.run(~r/<ul class="cards grid.*?<\/ul>/s, index)
      assert for([_, name] <- Regex.scan(~r/<h2[^>]*><a [^>]*href="\/docs\/([^"]+)"/, grid), do: name) == names
      assert Docs.html("no-such-page") == nil
    end

    # A link of the README or of a page goes to a page and a heading that
    # exist, or to a file of the repository that exists.
    test "each link of the documentation works" do
      pages = Docs.pages()
      sources = [{"README", Docs.html(:home)} | for(name <- Docs.names(), do: {name, Docs.html(name)})]

      for {from, html} <- sources, [_, href] <- Regex.scan(~r/href="([^"]+)"/, html) do
        case URI.parse(href) do
          %{scheme: nil, path: nil, fragment: id} ->
            assert id in pages[from].ids, "#{from}: #{href}"

          %{scheme: nil, path: "/", fragment: id} ->
            assert id == nil or id in pages["README"].ids, "#{from}: #{href}"

          %{scheme: nil, path: "/docs/" <> name, fragment: id} ->
            assert Map.has_key?(pages, name), "#{from}: #{href}"
            assert id == nil or id in pages[name].ids, "#{from}: #{href}"

          %{scheme: nil, path: path} ->
            assert path in ~w(/docs /examples /examples/playground /assets/site.css /assets/icon.svg),
                   "#{from}: #{href}"

          %{host: "github.com", path: "/sntran/boids/" <> rest} ->
            [_kind, "main" | parts] = String.split(rest, "/")
            assert File.exists?(Path.join([@root | parts])), "#{from}: #{href}"

          %{scheme: "https"} ->
            :ok
        end
      end
    end

    test "the server gives the home page, the list of the pages, each page, and 404 for no page" do
      assert {200, %{"content-type" => "text/html; charset=utf-8"}, home} = get("/")
      assert home == Docs.html(:home)
      assert {200, _, index} = get("/docs")
      assert index =~ "<h1 id=\"the-documentation\">The documentation</h1>"
      for name <- Docs.names(), do: assert({200, _, _} = get("/docs/#{name}"))
      assert {404, _, "There is no such page."} = get("/docs/no-such-page")
      # A browser asks for the icon of a site with no link to it.
      assert {200, %{"content-type" => "image/svg+xml"}, "<svg" <> _} = get("/favicon.ico")
    end
  end
end
