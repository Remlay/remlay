#!/usr/bin/env python3
"""Regenerate every Remlay icon from the SVG masters in res/rebrand/logo.

    python3 res/rebrand/gen_icons.py [--server ../remlay-server]

Masters:
    logo/icon.svg      the app icon, rounded square with the glyph
    logo/glyph.svg     the glyph alone in black, recoloured where needed
    logo/wordmark.svg  the name set in Geist SemiBold, 100 units to the em, as
                       outlines with the baseline at y=0

To change the logo, replace those files (keep the 512x512 viewBox of the first
two and draw the glyph with plain <path d> only) and run this again. Needs
rsvg-convert and ImageMagick (`magick`).
"""

import argparse
import base64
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
INK = "#0b2b33"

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
WORDMARK_SVG = read(os.path.join(LOGO, "wordmark.svg"))
BACKGROUND_RECT = re.search(r'<rect [^>]*rx="116"[^>]*/>', ICON_SVG).group(0)
BACKGROUND = re.search(r'fill="([^"]+)"', BACKGROUND_RECT).group(1)
FOREGROUND_SVG = ICON_SVG.replace(BACKGROUND_RECT, "")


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


def wordmark(icon_height, text_size, gap, baseline, out, text_color=INK):
    """Icon and name side by side."""
    x, _, text_width, _ = map(float, re.search(r'viewBox="([^"]+)"', WORDMARK_SVG).group(1).split())
    scale = text_size / 100
    width = round(icon_height + gap + (text_width - x) * scale)
    write(
        out,
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">\n'
        '  <title>Remlay</title>\n'
        '  <g transform="scale(%s)">%s</g>\n'
        '  <g transform="translate(%s %s) scale(%s)">%s</g>\n'
        "</svg>\n"
        % (
            width, icon_height, width, icon_height, icon_height / 512, svg_inner(ICON_SVG),
            icon_height + gap, baseline, scale,
            svg_inner(WORDMARK_SVG).replace("#000", text_color),
        ),
    )


def floating_window(out):
    """Android's floating button: the glyph on a white disc, as a vector drawable."""
    scale = 0.05
    offset = 16 - 256 * scale
    paths = "".join(
        '        <path android:fillColor="%s" android:pathData="%s"/>\n' % (color, d)
        for d, color in re.findall(r'<path d="([^"]+)" fill="([^"]+)"', FOREGROUND_SVG)
    )
    write(
        out,
        '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:height="320dp" '
        'android:viewportHeight="32" android:viewportWidth="32" android:width="320dp">\n'
        '    <path android:fillColor="#ffffff" android:pathData="M16,0a16,16 0,1 1,0 32a16,16 0,1 1,0 -32z"/>\n'
        '    <group android:scaleX="%s" android:scaleY="%s" android:translateX="%.4g" android:translateY="%.4g">\n'
        "%s    </group>\n</vector>\n" % (scale, scale, offset, offset, paths),
    )


def sciter(path):
    """The legacy UI carries its icon inline: the padded one for macOS, then the plain one."""
    text = read(path)
    start = text.index("pub fn get_icon()")
    head, body = text[:start], text[start:]
    for svg in (padded(ICON_SVG, 0.805), ICON_SVG):
        png = os.path.join(TMP, "sciter.png")
        render(svg, 128, png)
        with open(png, "rb") as f:
            data = base64.b64encode(f.read()).decode()
        before, after = body.split("data:image/png;base64,", 1)
        head += before + "data:image/png;base64," + data
        body = after[after.index('"'):]
    write(path, head + body)


def client():
    res = os.path.join(ROOT, "res")
    flutter = os.path.join(ROOT, "flutter")

    for name in ("scalable.svg", "logo.svg", "design.svg"):
        write(os.path.join(res, name), ICON_SVG)
    write(os.path.join(flutter, "assets", "icon.svg"), ICON_SVG)
    wordmark(256, 200, 80, 196, os.path.join(res, "logo-header.svg"))
    wordmark(256, 200, 80, 196, os.path.join(res, "logo-header-dark.svg"), "#fff")
    wordmark(26, 20, 8, 20, os.path.join(res, "remlay-banner.svg"))
    sciter(os.path.join(ROOT, "src", "ui.rs"))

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
            padded(FOREGROUND_SVG, 72 / 108), int(108 * unit),
            os.path.join(folder, "ic_launcher_foreground.png"),
        )
        render(
            padded(glyph_svg("#fff"), 1.35), int(24 * unit),
            os.path.join(folder, "ic_stat_logo.png"),
        )
    write(
        os.path.join(android, "values", "ic_launcher_background.xml"),
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_background">%s</color>\n</resources>\n' % BACKGROUND,
    )
    floating_window(os.path.join(android, "drawable", "floating_window.xml"))

    # iOS icons must be opaque and square; the system rounds them.
    appicon = os.path.join(flutter, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    for path in glob.glob(os.path.join(appicon, "Icon-App-*.png")):
        m = re.search(r"Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$", path)
        size = int(round(float(m.group(1)) * int(m.group(2))))
        tmp = os.path.join(TMP, "ios.png")
        render(full_bleed(ICON_SVG, "square"), size, tmp)
        run("magick", tmp, "-background", BACKGROUND, "-alpha", "remove", "-alpha", "off", path)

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
