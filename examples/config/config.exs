import Config

# The CSS of the site: Tailwind CSS 4, with tailwind.com (mix assets.build,
# mix assets.deploy). The input has the tokens of the site (@theme), the
# functions and the mixins of the components, and the styles that no
# utility class gives; the output is in priv/assets, and not in git.
# --optimize: the optimizer of tailwind.com lowers the functions and the
# mixins, also with no --minify. Without it, the output keeps @mixin, and
# a browser does not apply it.
config :tailwind,
  version: "4.3.5",
  site: [
    args: ~w(--input=assets/css/site.css --output=priv/assets/site.css --optimize),
    cd: Path.expand("..", __DIR__)
  ]
