"""Draws the app icon and writes every size the platforms ask for.

Run from the app folder: python3 design/icon.py (needs ImageMagick with SVG
support). The results are committed, so this is only needed after a change.
"""
import pathlib
import subprocess

# Two panes of glass, a question and its answer, over a graded wallpaper.
GRADIENTS = """
<linearGradient id="sky" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#7FB2FF"/><stop offset=".5" stop-color="#7C6BF0"/>
  <stop offset="1" stop-color="#E77FC0"/></linearGradient>
<linearGradient id="back" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#FFF" stop-opacity=".62"/>
  <stop offset="1" stop-color="#FFF" stop-opacity=".22"/></linearGradient>
<linearGradient id="front" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#FFF" stop-opacity=".98"/>
  <stop offset="1" stop-color="#FFF" stop-opacity=".78"/></linearGradient>
"""
MARK = """
<path fill="url(#back)" stroke="#FFF" stroke-opacity=".75" stroke-width="7"
  d="M392 236 H700 A128 128 0 0 1 828 364 V452 A128 128 0 0 1 700 580 H392
  A128 128 0 0 1 264 452 V364 A128 128 0 0 1 392 236 Z"/>
<path fill="url(#front)" d="M324 420 H632 A128 128 0 0 1 760 548 V636 A128 128
  0 0 1 632 764 H410 L286 858 A15 15 0 0 1 262 846 V748 A128 128 0 0 1 196 636
  V548 A128 128 0 0 1 324 420 Z"/>
<g fill="#6A5BE2"><circle cx="366" cy="592" r="36"/><circle cx="478" cy="592"
  r="36"/><circle cx="590" cy="592" r="36"/></g>
"""


def svg(mark_scale: float, background: str) -> bytes:
    offset = 512 * (1 - mark_scale)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>{GRADIENTS}</defs>{background}
<g transform="translate({offset} {offset}) scale({mark_scale})">{MARK}</g>
</svg>""".encode()


def render(source: bytes, size: int, path: str) -> None:
    pathlib.Path(path).parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["magick", "-background", "none", "-density", "300", "svg:-",
         "-resize", f"{size}x{size}", "-strip", path],
        input=source, check=True)


square = '<rect width="1024" height="1024" fill="url(#sky)"/>'
rounded = '<rect width="1024" height="1024" rx="230" fill="url(#sky)"/>'
plain = svg(1, rounded)
BACKDROP = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs>{GRADIENTS}</defs>{square}</svg>'.encode()
res = "android/app/src/main/res"
for name, scale in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    render(plain, int(48 * scale), f"{res}/mipmap-{name}/ic_launcher.png")
    # Android cuts adaptive icons to its own shape, so the mark stays small.
    render(svg(0.62, ""), int(108 * scale),
           f"{res}/mipmap-{name}/ic_launcher_foreground.png")
    render(BACKDROP, int(108 * scale),
           f"{res}/mipmap-{name}/ic_launcher_background.png")
for size in (192, 512):
    render(plain, size, f"web/icons/Icon-{size}.png")
    render(svg(0.8, square), size, f"web/icons/Icon-maskable-{size}.png")
render(plain, 64, "web/favicon.png")
render(plain, 512, "design/icon.png")
render(plain, 416, "assets/icon.png")
