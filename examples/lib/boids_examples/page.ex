defmodule BoidsExamples.Page do
  @moduledoc """
  The HTML pages of the site, with the base path of the VM.

  In the browser of a visitor (the static site of `beam.com --target
  wasm32`, on GitHub Pages), the app runs in a frame at a base path, for example
  `/boids/app`. The service worker of that site gives the app each path
  without the prefix, and the VM has the prefix in `BEAM_BASE_PATH`. So
  the addresses that a page writes (`/assets/scene.js`, `/examples`)
  need the prefix: `html/2` puts it before each address that starts with
  one `/`, in an `href`, a `src` or an `action`. With no base path (on a
  computer, on Cloudflare Workers), a page does not change.

  The sockets of the scenes need no prefix: the shim of the frame takes
  each socket to this site to the VM.
  """
  @behaviour :cowboy_handler

  @doc ~S'The base path of the app: `BEAM_BASE_PATH` with no `/` at its end, or `""`.'
  @spec base() :: String.t()
  def base, do: String.trim_trailing(System.get_env("BEAM_BASE_PATH", ""), "/")

  @doc "The page, with the base path before each address of the site."
  @spec html(String.t(), String.t()) :: String.t()
  def html(body, base \\ base())
  def html(body, ""), do: body
  def html(body, base), do: Regex.replace(~r/\b(href|src|action)="\/(?!\/)/, body, "\\1=\"#{base}/")

  # A page of priv/ (the argument of the route), with the base path.
  @impl true
  def init(request, file) do
    body = html(File.read!(Path.join(:code.priv_dir(:boids_examples), file)))
    {:ok, :cowboy_req.reply(200, %{"content-type" => "text/html; charset=utf-8"}, body, request), file}
  end
end
