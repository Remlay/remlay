#!/usr/bin/env python3
"""Regenerate every Remlay icon from the SVG masters in res/rebrand/logo.

    python3 res/rebrand/gen_icons.py [--server ../remlay-server]

Masters:
    logo/icon.svg    the app icon, rounded square with the glyph
    logo/glyph.svg   the glyph alone in black, recoloured where needed

To change the logo, replace those two files (keep the 512x512 viewBox) and run
this again. Needs rsvg-convert, ImageMagick (`magick`) and, for the wordmark,
inkscape.
"""

import argparse
import glob
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
LOGO = os.path.join(HERE, "logo")
BRAND = "#12b0a6"
WORDMARK = "Remlay"
WORDMARK_FONT = "Noto Sans"

TMP = tempfile.mkdtemp(prefix="remlay-icons-")


def run(*cmd):
    subprocess.run(cmd, check=True)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def svg_inner(svg):
    return re.search(r"<svg[^>]*>(.*)</svg>", svg, re.S).group(1)


ICON_SVG = read(os.path.join(LOGO, "icon.svg"))
GLYPH_SVG = read(os.path.join(LOGO, "glyph.svg"))


def glyph_svg(color):
    return GLYPH_SVG.replace("#000", color)


def render(svg_text, size, out):
    """Render an SVG string to a square PNG."""
    src = os.path.join(TMP, "src.svg")
    write(src, svg_text)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    run("rsvg-convert", "-w", str(size), "-h", str(size), src, "-o", out)


def padded(svg_text, scale):
    """The same drawing shrunk around the centre of the 512 box."""
    offset = 256 * (1 - scale)
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">'
        '<g transform="translate(%s %s) scale(%s)">%s</g></svg>'
        % (offset, offset, scale, svg_inner(svg_text))
    )


def full_bleed(svg_text, shape):
    """The icon with a square or round background instead of the rounded square."""
    if shape == "square":
        return svg_text.replace('rx="116"', 'rx="0"')
    return svg_text.replace('rx="116"', 'rx="256"')


def ico(sizes, out):
    pngs = []
    for size in sizes:
        png = os.path.join(TMP, "ico-%d.png" % size)
        render(ICON_SVG, size, png)
        pngs.append(png)
    run("magick", *pngs, out)


def icns(out):
    entries = [
        (b"icp4", 16), (b"icp5", 32), (b"icp6", 64), (b"ic07", 128), (b"ic08", 256),
        (b"ic09", 512), (b"ic10", 1024), (b"ic11", 32), (b"ic12", 64), (b"ic13", 256),
        (b"ic14", 512),
    ]
    body = b""
    for kind, size in entries:
        png = os.path.join(TMP, "icns-%d.png" % size)
        render(padded(ICON_SVG, 0.805), size, png)
        with open(png, "rb") as f:
            data = f.read()
        body += kind + struct.pack(">I", len(data) + 8) + data
    with open(out, "wb") as f:
        f.write(b"icns" + struct.pack(">I", len(body) + 8) + body)


def wordmark(icon_height, text_size, gap, out, text_color="#0b2b33"):
    """Icon and name side by side, with the text converted to outlines."""
    text_width = int(text_size * 0.62 * len(WORDMARK))
    width = icon_height + gap + text_width
    scale = icon_height / 512
    src = os.path.join(TMP, "wordmark.svg")
    write(
        src,
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">'
        '<g transform="scale(%s)">%s</g>'
        '<text x="%d" y="%s" font-family="%s" font-weight="700" font-size="%d" fill="%s">%s</text>'
        "</svg>"
        % (
            width, icon_height, width, icon_height, scale, svg_inner(ICON_SVG),
            icon_height + gap, icon_height * 0.5 + text_size * 0.36, WORDMARK_FONT,
            text_size, text_color, WORDMARK,
        ),
    )
    if shutil.which("inkscape"):
        run(
            "inkscape", src, "--export-text-to-path", "--export-area-drawing",
            "--export-plain-svg", "--export-filename=" + out,
        )
    else:
        shutil.copy(src, out)


def client():
    res = os.path.join(ROOT, "res")
    flutter = os.path.join(ROOT, "flutter")

    for name in ("scalable.svg", "logo.svg", "design.svg"):
        write(os.path.join(res, name), ICON_SVG)
    write(os.path.join(flutter, "assets", "icon.svg"), ICON_SVG)
    wordmark(256, 150, 56, os.path.join(res, "logo-header.svg"))
    wordmark(26, 17, 6, os.path.join(res, "remlay-banner.svg"))

    for name, size in (
        ("32x32.png", 32), ("64x64.png", 64), ("128x128.png", 128),
        ("128x128@2x.png", 256), ("icon.png", 1024),
    ):
        render(ICON_SVG, size, os.path.join(res, name))
    render(padded(ICON_SVG, 0.805), 1024, os.path.join(res, "mac-icon.png"))
    render(padded(glyph_svg("#fff"), 1.2), 60, os.path.join(res, "mac-tray-dark-x2.png"))
    render(padded(glyph_svg("#000"), 1.2), 48, os.path.join(res, "mac-tray-light-x2.png"))
    ico((16, 32, 48, 64, 128, 256), os.path.join(res, "icon.ico"))
    ico((16, 32, 48), os.path.join(res, "tray-icon.ico"))
    ico(
        (16, 32, 48, 64, 128, 256),
        os.path.join(flutter, "windows", "runner", "resources", "app_icon.ico"),
    )
    icns(os.path.join(flutter, "macos", "Runner", "AppIcon.icns"))

    android = os.path.join(flutter, "android", "app", "src", "main", "res")
    for density, unit in (("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)):
        folder = os.path.join(android, "mipmap-" + density)
        render(ICON_SVG, int(48 * unit), os.path.join(folder, "ic_launcher.png"))
        render(
            full_bleed(ICON_SVG, "round"), int(48 * unit),
            os.path.join(folder, "ic_launcher_round.png"),
        )
        render(
            padded(glyph_svg("#fff"), 0.82), int(108 * unit),
            os.path.join(folder, "ic_launcher_foreground.png"),
        )
        render(
            padded(glyph_svg("#fff"), 1.35), int(24 * unit),
            os.path.join(folder, "ic_stat_logo.png"),
        )
    write(
        os.path.join(android, "values", "ic_launcher_background.xml"),
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_background">%s</color>\n</resources>\n' % BRAND,
    )

    # iOS icons must be opaque and square; the system rounds them.
    appicon = os.path.join(flutter, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    for path in glob.glob(os.path.join(appicon, "Icon-App-*.png")):
        m = re.search(r"Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$", path)
        size = int(round(float(m.group(1)) * int(m.group(2))))
        tmp = os.path.join(TMP, "ios.png")
        render(full_bleed(ICON_SVG, "square"), size, tmp)
        run("magick", tmp, "-background", BRAND, "-alpha", "remove", "-alpha", "off", path)

    fastlane = os.path.join(ROOT, "fastlane", "metadata", "android", "en-US", "images", "icon.png")
    if os.path.exists(fastlane):
        render(ICON_SVG, 512, fastlane)


def server(root):
    icons = os.path.join(root, "ui", "icons")
    if os.path.isdir(icons):
        for path in glob.glob(os.path.join(icons, "*.png")):
            size = subprocess.run(
                ["magick", "identify", "-format", "%w", path],
                check=True, capture_output=True, text=True,
            ).stdout.strip()
            render(ICON_SVG, int(size), path)
        ico((16, 32, 48, 64, 128, 256), os.path.join(icons, "icon.ico"))
        icns(os.path.join(icons, "icon.icns"))
    public = os.path.join(root, "web", "public")
    if os.path.isdir(public):
        write(os.path.join(public, "favicon.svg"), ICON_SVG)
        write(os.path.join(public, "glyph.svg"), GLYPH_SVG)
        render(ICON_SVG, 180, os.path.join(public, "apple-touch-icon.png"))
        render(ICON_SVG, 192, os.path.join(public, "icon-192.png"))
        render(ICON_SVG, 512, os.path.join(public, "icon-512.png"))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--server", help="path to the remlay-server checkout")
    args = parser.parse_args()
    for tool in ("rsvg-convert", "magick"):
        if not shutil.which(tool):
            sys.exit(tool + " is required")
    try:
        client()
        if args.server:
            server(os.path.abspath(args.server))
    finally:
        shutil.rmtree(TMP, ignore_errors=True)


if __name__ == "__main__":
    main()
