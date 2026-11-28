# Vertex app icon

The icon shows a graph with a highlighted vertex and a keypad. Graphite,
white and periwinkle match the app colors. The source is `app_icon.svg`.

After changing the SVG, generate all Android and iOS icons:

```sh
python scripts/generate_app_icons.py
```

Then rebuild and reinstall the app.

Requirements: `rsvg-convert` and ImageMagick (`magick`). The script generates
the Android adaptive vectors including the monochrome variant for themed
icons from Android 13 (no Android PNGs: the minimum version always uses the
adaptive icon), all iOS icon sizes, `app_icon.png` (1024 px) and the
website icon `site/icon.png`.
Android and iOS apply their own icon mask.
