# Service icons

Glyphs for the services in a fleet file's `icon:` field, by name (`icon: jellyfin` is
`jellyfin.svg`). They come from [Simple Icons](https://simpleicons.org) 16.38.1, CC0: single-path
glyphs on one 24x24 grid, so they line up. Each logo is a trademark of its project.

Menagerie draws every service the same way: the glyph in the text colour on a rounded tile. A
service without a glyph here (Seerr, Prowlarr and Bazarr aren't in Simple Icons) gets a monogram,
the first letter of its name, on the same tile.

To add one, copy `icons/<slug>.svg` from the `simple-icons` package, save it under the name the
fleet file uses, and check it has no scripts or external references.

`cliproxyapi.svg` is not from Simple Icons, which has no CLIProxyAPI glyph. It redraws
[CLIProxyAPI's logo](https://github.com/router-for-me/Cli-Proxy-API-Management-Center/blob/main/logo.jpg)
(a knot in a four-point star) on the same grid: the star outline traced by hand, around the
OpenAI knot from CLIProxyAPI's own `assets/logo/openai.svg`, as one even-odd path.
