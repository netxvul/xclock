# App icon sources

Two app icons ship with xclock. Users pick one in Settings > General; 灵感时钟 is the default.

| File | Icon | Bundled as |
| --- | --- | --- |
| `idea.svg` | 灵感时钟 (default) | `Sources/xclock/Resources/AppIcons/AppIcon.icns` |
| `minimal.svg` | 极简表盘 | `Sources/xclock/Resources/AppIcons/AppIcon-Minimal.icns` |

Each icon has a `-small.svg` variant with thicker hands and fewer details. It is used for the 16 px and 32 px
sizes (16@1x, 16@2x, 32@1x) so the icon stays legible in Finder lists; the full drawing is used from 64 px up.

The SVGs use filters and gradients, so render them with a browser engine (for example headless Chrome) rather than
a basic SVG rasterizer, then build the `.icns` with `iconutil -c icns <name>.iconset`.
