#!/usr/bin/env python3
"""Build a single-file, offline guide. The QA movie is optional."""
import base64
import html
import plistlib
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]
version = plistlib.loads((root / "Packaging/Info.plist").read_bytes())["CFBundleShortVersionString"]
source = root / "Documentation/Guide.zh-Hans.html"
directory = root / "dist"
directory.mkdir(exist_ok=True)
output = directory / "zOrbit-使用指南.html"
movie = directory / f"zOrbit-{version}-demo.mp4"
poster = directory / f"zOrbit-{version}-preview.png"


def embed(path, media_type):
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    return f"data:{media_type};base64,{encoded}"


def inline(match):
    path = (source.parent / match.group(1)).resolve()
    if path == root / "Documentation/Images/zOrbit.webp":
        return 'src="' + embed(path, "image/webp") + '"'
    if path.parent == root / "Design/Proofs" and path.suffix == ".png":
        return 'src="' + embed(path, "image/png") + '"'
    raise ValueError("Unexpected guide image")


page = re.sub(r'src="([^"]+\.(?:png|webp))"', inline, source.read_text(encoding="utf-8"))
page = re.sub(r"zOrbit \d+\.\d+\.\d+(?=</span>)", "zOrbit " + html.escape(version), page)
if movie.is_file():
    cover = 'poster="' + embed(poster, "image/png") + '"' if poster.is_file() else ""
    preview = f"""
<section id="demo">
  <div class="row"><h2>看一次真实切换</h2><span class="footnote">实机录屏　/　⌥ Tab　/　无声</span></div>
  <div class="movie">
    <video controls playsinline preload="metadata" {cover} aria-label="在 Dune 和 Tide 两个测试应用之间切换" src="{embed(movie, 'video/mp4')}"></video>
  </div>
  <p class="footnote more">Dune 与 Tide 是两个独立的测试应用。先快速往返，再按住浏览、反向选择，最后演示按 Esc 取消和松键确认。录屏只包含这两个窗口和 zOrbit 浮层。</p>
</section>"""
    page = page.replace("<!-- RECORDING -->", preview)
    page = page.replace('  </div>\n  <figure>', '    <p class="more"><a href="#demo">观看实机录屏 ↓</a></p>\n  </div>\n  <figure>')
if "../Design/" in page or any(u in page for u in ('src="http:', 'src="https:')):
    raise ValueError("The guide must work offline")
output.write_text(page, encoding="utf-8")
print(f"Created {output.name}, {output.stat().st_size / 1_048_576:.1f} MiB")
