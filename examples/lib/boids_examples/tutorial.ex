defmodule BoidsExamples.Tutorial do
  @moduledoc """
  The chapters of the tutorial (`docs/tutorial.md`): the game Penguin
  Trek, one step at a time. Each chapter is a script of a code fork in
  Elixir, in `examples/tutorial/`: `01_one_penguin.exs` is the chapter 1,
  "One penguin". The number and the words of the name of the file give
  the slug of the chapter (`tutorial-1`) and its title.

  The playground opens a chapter as the fork of a game:
  `/examples/playground?fork=tutorial-1` gets the script from
  `/examples/tutorial-1/fork` (`BoidsExamples.Showcase`). The scripts are
  in the module when the app compiles: the release has them, and needs
  no file of the repository at run time.
  """

  @folder Path.expand("../../tutorial", __DIR__)
  @files @folder |> Path.join("*.exs") |> Path.wildcard() |> Enum.sort()
  for file <- @files, do: @external_resource(file)

  @doc false
  # A new chapter, or a chapter that went: compile the module again.
  def __mix_recompile__? do
    @folder |> Path.join("*.exs") |> Path.wildcard() |> Enum.sort() != @files
  end

  @typedoc "A chapter: its number, its slug, its title and its script."
  @type chapter :: %{number: pos_integer(), slug: String.t(), title: String.t(), elixir: String.t()}

  @chapters (for file <- @files do
               [number | words] = file |> Path.basename(".exs") |> String.split("_")
               number = String.to_integer(number)
               [first | rest] = words

               %{
                 number: number,
                 slug: "tutorial-#{number}",
                 title: Enum.join([String.capitalize(first) | rest], " "),
                 elixir: File.read!(file)
               }
             end)

  @doc "The chapters, in their order."
  @spec all() :: [chapter()]
  def all, do: @chapters

  @doc "The chapter with this slug, or nil."
  @spec find(String.t()) :: chapter() | nil
  def find(slug), do: Enum.find(@chapters, &(&1.slug == slug))

  @doc """
  The scripts of a chapter, as the scripts of the fork of a game. The
  tutorial is in Elixir: the script in Erlang is only a note.
  """
  @spec scripts(chapter()) :: %{String.t() => String.t()}
  def scripts(%{elixir: elixir}) do
    %{"elixir" => elixir, "erlang" => "% The tutorial is in Elixir: choose Elixir in the list of the languages.\n"}
  end
end
