defmodule BoidsExamples.Card do
  @moduledoc """
  A grid of cards: `/examples` (the games, and the card "Create your
  own") and `/docs` (the pages of the documentation). The grid has one
  column on a phone, two on a tablet and three on a computer, and the
  cards of a row have the same height. The cards come into the page one
  after the other (`sibling-index()`, the class `cards` of the grid).

  The title of a card is its link: the `::after` of the link covers all
  the card. So a click anywhere on the card follows the link, the link
  has a short name (the title) for a screen reader, and the card has one
  focus ring (`:has(a:focus-visible)`).
  """

  @grid "cards grid grid-cols-[repeat(auto-fill,minmax(18rem,1fr))] gap-4 list-none pl-0"
  @card "card relative mt-0 flex flex-col gap-2 hover:border-muted " <>
          "has-[a:focus-visible]:outline-2 has-[a:focus-visible]:outline-offset-2 has-[a:focus-visible]:outline-cool"
  @link "text-ink no-underline after:absolute after:inset-0 focus-visible:outline-none"

  @doc "The grid of the cards (HTML), around the cards."
  def grid(cards), do: ~s(<ul class="#{@grid}">\n#{Enum.join(cards, "\n")}\n</ul>)

  @doc """
  A card: its link (`href`), its `title` and its `text`, and if given an
  `icon` (the SVG of 56 by 56), a `tag`, the text `shows`, an `action`
  (a word at the bottom: "Play"), a link to the fork of a game (`fork`),
  and more classes (`class`). The texts are escaped; the icon is not.
  """
  def card(%{href: href, title: title, text: text} = card) do
    icon =
      if card[:icon], do: ~s(<svg class="size-12" viewBox="0 0 56 56" aria-hidden="true">#{card.icon}</svg>), else: ""

    tag = if card[:tag], do: ~s(<span class="tag">#{escape(card.tag)}</span>), else: ""
    head = if icon <> tag == "", do: "", else: ~s(\n  <div class="flex items-start justify-between">#{icon}#{tag}</div>)
    shows = if card[:shows], do: ~s(\n  <p class="mt-0 text-sm text-muted">Shows: #{escape(card.shows)}</p>), else: ""

    action =
      if card[:action],
        do: ~s(\n  <span class="mt-auto pt-1 font-medium text-cool" aria-hidden="true">#{escape(card.action)} →</span>),
        else: ""

    # A second link over the link of the card: the fork of a game.
    action =
      if card[:fork],
        do:
          ~s(\n  <div class="mt-auto flex items-baseline justify-between pt-1">#{String.replace(action, ~s(class="mt-auto pt-1 ), ~s(class="))}) <>
            ~s(<a class="relative z-10 text-sm" href="#{card.fork}">Fork the code</a></div>),
        else: action

    ~s(<li class="#{@card} #{card[:class]}">#{head}\n  <h2 class="m-0 text-lg"><a class="#{@link}" href="#{href}">) <>
      ~s(#{escape(title)}</a></h2>\n  <p class="mt-0">#{escape(text)}</p>#{shows}#{action}\n</li>)
  end

  @doc "A text in HTML, with &, < and > escaped."
  def escape(text) do
    text |> String.replace("&", "&amp;") |> String.replace("<", "&lt;") |> String.replace(">", "&gt;")
  end
end
