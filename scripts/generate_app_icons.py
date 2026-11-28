#!/usr/bin/env python3
"""Generate launcher assets from assets/icon/app_icon.svg.

Requires rsvg-convert and ImageMagick (magick). Run from any directory.
Android adaptive icons use a smaller foreground so launcher masks keep the
whole calculator visible. iOS icons have an opaque, square background; iOS
applies its own corner mask.
"""

import copy
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets/icon/app_icon.svg"
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
ANDROID = "http://schemas.android.com/apk/res/android"
SVG = "http://www.w3.org/2000/svg"
ET.register_namespace("android", ANDROID)
ET.register_namespace("", SVG)


def write_xml(path, root):
    path.parent.mkdir(parents=True, exist_ok=True)
    ET.indent(root, space="    ")
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)
    with path.open("a") as output:
        output.write("\n")


def android_path(svg_path):
    result = ET.Element("path")
    mappings = {
        "d": "pathData",
        "fill": "fillColor",
        "fill-rule": "fillType",
        "stroke": "strokeColor",
        "stroke-width": "strokeWidth",
        "stroke-linecap": "strokeLineCap",
        "stroke-linejoin": "strokeLineJoin",
    }
    for source, target in mappings.items():
        value = svg_path.get(source)
        if value is not None:
            if source == "fill-rule":
                value = {"evenodd": "evenOdd", "nonzero": "nonZero"}[value]
            result.set(f"{{{ANDROID}}}{target}", "#00000000" if value == "none" else value)
    return result


def vector():
    result = ET.Element("vector", {
        f"{{{ANDROID}}}width": "108dp",
        f"{{{ANDROID}}}height": "108dp",
        f"{{{ANDROID}}}viewportWidth": "108",
        f"{{{ANDROID}}}viewportHeight": "108",
    })
    group = ET.SubElement(result, "group", {
        f"{{{ANDROID}}}pivotX": "54", f"{{{ANDROID}}}pivotY": "54",
        f"{{{ANDROID}}}scaleX": "0.75", f"{{{ANDROID}}}scaleY": "0.75",
    })
    return result, group


def render(svg, output, size, *, opaque=False):
    output.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["rsvg-convert", "--width", str(size), "--height", str(size),
         "--output", str(output)],
        input=ET.tostring(svg, encoding="utf-8"), check=True,
    )
    if opaque:
        subprocess.run(
            ["magick", str(output), "-alpha", "off", "-strip", f"PNG24:{output}"],
            check=True,
        )


def main():
    for executable in ("rsvg-convert", "magick"):
        if shutil.which(executable) is None:
            raise SystemExit(f"Missing executable: {executable}")

    source = ET.parse(SOURCE).getroot()
    paths = list(source.find(f"{{{SVG}}}g[@id='calculator']"))
    foreground, group = vector()
    group.extend(android_path(path) for path in paths)
    write_xml(RES / "drawable/ic_launcher_foreground.xml", foreground)

    # Same geometry and line weight for system-tinted launcher icons.
    monochrome, group = vector()
    for path in paths:
        glyph = android_path(path)
        if path.get("fill") != "none":
            glyph.set(f"{{{ANDROID}}}fillColor", "#FFFFFFFF")
        if path.get("stroke"):
            glyph.set(f"{{{ANDROID}}}strokeColor", "#FFFFFFFF")
        group.append(glyph)
    write_xml(RES / "drawable/ic_launcher_monochrome.xml", monochrome)

    colors = ET.Element("resources")
    ET.SubElement(colors, "color", {"name": "launcher_background"}).text = source.find(
        f"{{{SVG}}}path[@id='background']").get("fill")
    write_xml(RES / "values/launcher_colors.xml", colors)
    adaptive = ET.Element("adaptive-icon")
    for layer, resource in (("background", "@color/launcher_background"),
                            ("foreground", "@drawable/ic_launcher_foreground")):
        ET.SubElement(adaptive, layer, {f"{{{ANDROID}}}drawable": resource})
    write_xml(RES / "mipmap-anydpi-v26/ic_launcher.xml", adaptive)
    themed = copy.deepcopy(adaptive)
    ET.SubElement(themed, "monochrome", {
        f"{{{ANDROID}}}drawable": "@drawable/ic_launcher_monochrome"})
    write_xml(RES / "mipmap-anydpi-v33/ic_launcher.xml", themed)

    outputs = {
        ROOT / "assets/icon/app_icon.png": 1024,
        # Icon of the website (site/*.html).
        ROOT / "site/icon.png": 192,
    }
    # No Android PNGs: from API 26 (the minimum) the adaptive icon is used.
    for item in json.loads((IOS / "Contents.json").read_text())["images"]:
        size = float(item["size"].split("x")[0]) * float(item["scale"].removesuffix("x"))
        outputs[IOS / item["filename"]] = round(size)

    with tempfile.TemporaryDirectory(prefix="vertex-icons-") as temporary:
        for output, size in outputs.items():
            rendered = Path(temporary) / f"{size}.png"
            if not rendered.exists():
                render(source, rendered, size, opaque=True)
            output.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(rendered, output)
    print(f"Generated {len(outputs)} PNGs, adaptive layers and themed Android icons.")


if __name__ == "__main__":
    main()
