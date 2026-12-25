defmodule BoidsPackageTest do
  # The Hex package and HexDocs have the library only. The examples
  # (examples/) and the files that deploy their site (package.json,
  # wrangler.jsonc, worker.js, app.com, .github) are not a part of the
  # library.
  use ExUnit.Case, async: true

  @library ~w(src rebar.config mix.exs README.md docs CHANGELOG.md LICENSE)
  @site ~w(package.json wrangler.jsonc worker.js app.com examples .github)

  test "the files of the package are only the files of the library, and each one exists" do
    files = Mix.Project.config()[:package][:files]
    assert Enum.sort(files) == Enum.sort(@library)

    for file <- files do
      assert File.exists?(file), "#{file} is not in the repository"
      refute Enum.any?(@site, &(file == &1 or String.starts_with?(file, &1 <> "/"))), "#{file} is of the site"
    end

    # docs/ has only the pages of the documentation.
    assert [_ | _] = pages = File.ls!("docs")
    assert Enum.all?(pages, &String.ends_with?(&1, ".md")), inspect(pages)
  end

  test "HexDocs has the README, each page of docs/, the CHANGELOG and the LICENSE, and no page of the examples" do
    extras = Mix.Project.config()[:docs][:extras]
    pages = for file <- File.ls!("docs"), do: "docs/" <> file
    assert Enum.sort(extras) == Enum.sort(["README.md", "CHANGELOG.md", "LICENSE" | pages])
    assert Enum.take(extras, 1) == ["README.md"]
    refute Enum.any?(extras, &String.starts_with?(&1, "examples/"))
  end

  test "the list of the documentation in the README has each page of docs/, in the order of HexDocs" do
    [_, part] = String.split(File.read!("README.md"), "\n## The documentation\n")
    [list | _] = String.split(part, "\n## ")
    links = for [_, page] <- Regex.scan(~r/^- \[[^\]]+\]\((docs\/[a-z_]+\.md)\)/m, list), do: page
    pages = for "docs/" <> _ = page <- Mix.Project.config()[:docs][:extras], do: page
    assert links == pages
  end

  test "the CHANGELOG starts with the version of the package" do
    [_, first] = Regex.run(~r/^## (\S+)/m, File.read!("CHANGELOG.md"))
    assert first == Mix.Project.config()[:version]
  end

  test "the lines of Install in the README are for the version of the package" do
    [_, part] = String.split(File.read!("README.md"), "\n## Install\n")
    [install | _] = String.split(part, "\n## ")
    requirements = for [_, requirement] <- Regex.scan(~r/\{:?boids, "([^"]+)"\}/, install), do: requirement

    version = Version.parse!(Mix.Project.config()[:version])
    assert requirements == List.duplicate("~> #{version.major}.#{version.minor}", 2)
  end
end
