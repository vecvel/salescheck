"""Generate App Store Creative Assets:
- Product Page Header: 3840 x 1646 (21:9)
- Search Results Asset: 3840 x 2560 (3:2)
- Universal Creative Asset: 5244 x 2950 (16:9)

Usage: python3 scripts/store_screenshots/generate_creative_assets.py
"""
import base64
import pathlib
import subprocess
from PIL import Image, ImageFilter

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ROOT = pathlib.Path(__file__).resolve().parents[2]
RAW = ROOT / "scripts/store_screenshots/raw"
FONT = ROOT / "assets/fonts"
OUT = ROOT / "scripts/store_screenshots/out/creative"
TMP_HTML = OUT / "_html"


def data_uri(path: pathlib.Path, mime: str) -> str:
    return f"data:{mime};base64,{base64.b64encode(path.read_bytes()).decode()}"


def get_fonts() -> str:
    return "".join(
        f"@font-face{{font-family:Figtree;font-weight:{wt};src:url({data_uri(FONT / ('Figtree-' + n + '.ttf'), 'font/ttf')})}}"
        for wt, n in [(400, "Regular"), (500, "Medium"), (600, "SemiBold"), (700, "Bold")]
    )


def star_svg(cx, cy, r, color="#B04F2C", op=0.85, stroke=3) -> str:
    return (
        f'<path d="M {cx} {cy-r} Q {cx} {cy} {cx-r} {cy} '
        f'Q {cx} {cy} {cx} {cy+r} Q {cx} {cy} {cx+r} {cy} '
        f'Q {cx} {cy} {cx} {cy-r} Z" '
        f'stroke="{color}" stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round" fill="none" opacity="{op}" />'
    )


def render_html_to_png(html: str, target: pathlib.Path, w: int, h: int):
    TMP_HTML.mkdir(parents=True, exist_ok=True)
    hfile = TMP_HTML / f"{target.stem}.html"
    hfile.write_text(html)

    subprocess.run([
        CHROME,
        "--headless=new",
        "--disable-gpu",
        f"--window-size={w},{h}",
        f"--screenshot={target}",
        f"file://{hfile.resolve()}",
    ], check=True)

    # Ensure no alpha channel (flatten RGB for App Store Connect strict requirements)
    im = Image.open(target).convert("RGB")
    im.save(target, format="PNG", optimize=True)
    print(f"Generated {target.name} ({im.size[0]}x{im.size[1]}, RGB no-alpha)")


def build_header_asset():
    w, h = 3840, 1646
    logo_uri = data_uri(ROOT / "assets/images/logo-rounded.png", "image/png")
    shot_home = data_uri(RAW / "iphone-home.png", "image/png")
    shot_detail = data_uri(RAW / "iphone-detail.png", "image/png")

    html = f"""<!doctype html><html><head><meta charset="utf-8"><style>
{get_fonts()}
*, *::before, *::after {{ box-sizing: border-box; }}
html, body {{
  margin: 0; padding: 0;
  width: {w}px; height: {h}px;
  overflow: hidden;
  background: #F5F3EF;
  font-family: Figtree, system-ui, -apple-system, sans-serif;
}}
.canvas {{
  position: relative;
  width: {w}px; height: {h}px;
  background: radial-gradient(ellipse 1800px 1200px at 55% 55%, #EFE9DE 0%, #F5F3EF 75%);
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 120px;
  padding: 0 100px;
}}
.left-content {{
  position: relative;
  z-index: 10;
  max-width: 1350px;
  display: flex;
  flex-direction: column;
  gap: 32px;
}}
.tagline {{
  margin: 0;
  font-size: 88px;
  font-weight: 700;
  color: #1D1B18;
  line-height: 1.12;
  letter-spacing: -1.8px;
}}
.tagline span {{
  color: #B04F2C;
}}
.subline {{
  margin: 0;
  font-size: 42px;
  font-weight: 500;
  color: #4E4942;
  line-height: 1.48;
  max-width: 1250px;
}}
.right-devices {{
  position: relative;
  width: 1400px;
  height: 1646px;
  display: flex;
  align-items: center;
}}
.phone {{
  position: absolute;
  background: #080709;
  padding: 12px;
  border-radius: 96px;
  box-shadow: 0 0 0 4px #2B2A2F, 0 0 0 6px #121114, 0 50px 120px -15px rgba(0, 0, 0, 0.35);
  line-height: 0;
}}
.phone img {{
  display: block;
  height: 1400px;
  width: auto;
  border-radius: 84px;
}}
.phone.back {{
  left: 60px;
  top: 140px;
  transform: rotate(-6deg);
  opacity: 0.92;
}}
.phone.front {{
  left: 560px;
  top: 100px;
  transform: rotate(3deg);
  z-index: 5;
}}
.decor-svg {{
  position: absolute;
  inset: 0;
  pointer-events: none;
  z-index: 2;
}}
</style></head><body>
<div class="canvas">
  <svg class="decor-svg" viewBox="0 0 {w} {h}" fill="none">
    {star_svg(1750, 220, 26)}
    {star_svg(1820, 480, 18, op=0.7)}
    {star_svg(3450, 180, 24)}
    {star_svg(420, 1420, 22)}
    <path d="M 880 1390 C 990 1450, 1140 1445, 1250 1370 C 1320 1320, 1360 1250, 1325 1195 C 1280 1135, 1200 1170, 1230 1245 C 1270 1320, 1390 1355, 1530 1320" stroke="#B04F2C" stroke-width="4.5" stroke-linecap="round" stroke-dasharray="10 9" opacity="0.75" />
    <polygon points="1548,1315 1510,1302 1525,1336" fill="#B04F2C" opacity="0.8" />
  </svg>
  <div class="left-content">
    <div class="tagline">Record sales in seconds.<br />Know your <span>profit</span> every day.</div>
    <p class="subline">Lightweight, instant bookkeeping for shops, freelancers, and small businesses. Stop manual notebooks and complex spreadsheets.</p>
  </div>
  <div class="right-devices">
    <div class="phone back">
      <img src="{shot_detail}" alt="" />
    </div>
    <div class="phone front">
      <img src="{shot_home}" alt="" />
    </div>
  </div>
</div>
</body></html>"""
    render_html_to_png(html, OUT / "appstore_header_3840x1646.png", w, h)


def build_search_asset():
    w, h = 3840, 2560
    logo_uri = data_uri(ROOT / "assets/images/logo-rounded.png", "image/png")
    shot_detail = data_uri(RAW / "iphone-detail.png", "image/png")
    shot_home = data_uri(RAW / "iphone-home.png", "image/png")
    shot_analytics = data_uri(RAW / "iphone-analytics.png", "image/png")

    html = f"""<!doctype html><html><head><meta charset="utf-8"><style>
{get_fonts()}
*, *::before, *::after {{ box-sizing: border-box; }}
html, body {{
  margin: 0; padding: 0;
  width: {w}px; height: {h}px;
  overflow: hidden;
  background: #F5F3EF;
  font-family: Figtree, system-ui, -apple-system, sans-serif;
}}
.canvas {{
  position: relative;
  width: {w}px; height: {h}px;
  background: radial-gradient(ellipse 2000px 1400px at 50% 60%, #EFE9DE 0%, #F5F3EF 75%);
  display: flex;
  flex-direction: column;
  align-items: center;
  padding-top: 190px;
}}
.header {{
  position: relative;
  z-index: 10;
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
  gap: 20px;
}}
.tagline {{
  margin: 0;
  font-size: 76px;
  font-weight: 700;
  color: #1D1B18;
  letter-spacing: -1.2px;
}}
.tagline span {{
  position: relative;
  color: #B04F2C;
}}
.subline {{
  margin: 0;
  font-size: 40px;
  font-weight: 500;
  color: #4E4942;
  max-width: 1800px;
}}
.devices-stage {{
  position: relative;
  width: 100%;
  flex: 1;
  display: flex;
  align-items: flex-end;
  justify-content: center;
  gap: 80px;
  padding-bottom: 0px;
}}
.phone {{
  position: relative;
  background: #080709;
  padding: 12px;
  border-radius: 96px;
  box-shadow: 0 0 0 4px #2B2A2F, 0 0 0 6px #121114, 0 60px 140px -20px rgba(0, 0, 0, 0.38);
  line-height: 0;
}}
.phone img {{
  display: block;
  height: 1620px;
  width: auto;
  border-radius: 84px;
}}
.phone.side-left {{
  transform: translateY(110px) rotate(-4deg);
}}
.phone.center {{
  transform: translateY(30px);
  z-index: 5;
}}
.phone.side-right {{
  transform: translateY(110px) rotate(4deg);
}}
.decor-svg {{
  position: absolute;
  inset: 0;
  pointer-events: none;
  z-index: 2;
}}
</style></head><body>
<div class="canvas">
  <svg class="decor-svg" viewBox="0 0 {w} {h}" fill="none">
    {star_svg(680, 280, 26)}
    {star_svg(3160, 280, 26)}
    {star_svg(420, 1150, 24)}
    {star_svg(3420, 950, 24)}
    {star_svg(3520, 1350, 18, op=0.7)}
    <!-- Graceful full looping flight path arrow with clear margin from phone and text -->
    <path d="M 520 800 C 620 860, 780 860, 900 790 C 980 740, 1020 670, 990 610 C 950 550, 860 580, 890 660 C 930 740, 1060 780, 1160 750" stroke="#B04F2C" stroke-width="5" stroke-linecap="round" stroke-dasharray="12 10" opacity="0.8" />
    <polygon points="1185,742 1148,725 1160,765" fill="#B04F2C" opacity="0.85" />
  </svg>
  <div class="header">
    <div class="tagline">Daily Sales & <span>Clear Profit</span>, On Your Phone</div>
    <p class="subline">Instant sales recording, automatic profit margin calculation, customer dues & analytics.</p>
  </div>
  <div class="devices-stage">
    <div class="phone side-left">
      <img src="{shot_detail}" alt="" />
    </div>
    <div class="phone center">
      <img src="{shot_home}" alt="" />
    </div>
    <div class="phone side-right">
      <img src="{shot_analytics}" alt="" />
    </div>
  </div>
</div>
</body></html>"""
    render_html_to_png(html, OUT / "appstore_search_3840x2560.png", w, h)


def build_universal_asset():
    w, h = 5244, 2950
    logo_uri = data_uri(ROOT / "assets/images/logo-rounded.png", "image/png")
    shot_detail = data_uri(RAW / "iphone-detail.png", "image/png")
    shot_home = data_uri(RAW / "iphone-home.png", "image/png")
    shot_analytics = data_uri(RAW / "iphone-analytics.png", "image/png")

    html = f"""<!doctype html><html><head><meta charset="utf-8"><style>
{get_fonts()}
*, *::before, *::after {{ box-sizing: border-box; }}
html, body {{
  margin: 0; padding: 0;
  width: {w}px; height: {h}px;
  overflow: hidden;
  background: #F5F3EF;
  font-family: Figtree, system-ui, -apple-system, sans-serif;
}}
.canvas {{
  position: relative;
  width: {w}px; height: {h}px;
  background: radial-gradient(ellipse 2600px 1800px at 50% 55%, #EFE9DE 0%, #F5F3EF 75%);
  display: flex;
  flex-direction: column;
  align-items: center;
  padding-top: 250px;
}}
.header {{
  position: relative;
  z-index: 10;
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
  gap: 24px;
}}
.tagline {{
  margin: 0;
  font-size: 96px;
  font-weight: 700;
  color: #1D1B18;
  letter-spacing: -1.6px;
}}
.tagline span {{
  color: #B04F2C;
}}
.subline {{
  margin: 0;
  font-size: 46px;
  font-weight: 500;
  color: #4E4942;
  max-width: 2400px;
}}
.devices-stage {{
  position: relative;
  width: 100%;
  flex: 1;
  display: flex;
  align-items: flex-end;
  justify-content: center;
  gap: 120px;
}}
.phone {{
  position: relative;
  background: #080709;
  padding: 15px;
  border-radius: 120px;
  box-shadow: 0 0 0 5px #2B2A2F, 0 0 0 8px #121114, 0 70px 160px -25px rgba(0, 0, 0, 0.40);
  line-height: 0;
}}
.phone img {{
  display: block;
  height: 1850px;
  width: auto;
  border-radius: 105px;
}}
.phone.side-left {{
  transform: translateY(130px) rotate(-5deg);
}}
.phone.center {{
  transform: translateY(40px);
  z-index: 5;
}}
.phone.side-right {{
  transform: translateY(130px) rotate(5deg);
}}
.decor-svg {{
  position: absolute;
  inset: 0;
  pointer-events: none;
  z-index: 2;
}}
</style></head><body>
<div class="canvas">
  <svg class="decor-svg" viewBox="0 0 {w} {h}" fill="none">
    {star_svg(900, 320, 32)}
    {star_svg(4340, 320, 32)}
    {star_svg(560, 950, 28)}
    {star_svg(4680, 950, 28)}
    <!-- Graceful full looping flight path arrow -->
    <path d="M 720 900 C 860 980, 1080 980, 1240 880 C 1350 810, 1400 710, 1360 630 C 1310 550, 1180 590, 1220 700 C 1270 810, 1450 860, 1590 820" stroke="#B04F2C" stroke-width="5.5" stroke-linecap="round" stroke-dasharray="14 12" opacity="0.8" />
    <polygon points="1620,810 1575,790 1590,838" fill="#B04F2C" opacity="0.85" />
  </svg>
  <div class="header">
    <div class="tagline">Daily Sales & <span>Clear Profit</span>, On Your Phone</div>
    <p class="subline">Instant bookkeeping and profit margin tracking for small businesses and shops.</p>
  </div>
  <div class="devices-stage">
    <div class="phone side-left">
      <img src="{shot_detail}" alt="" />
    </div>
    <div class="phone center">
      <img src="{shot_home}" alt="" />
    </div>
    <div class="phone side-right">
      <img src="{shot_analytics}" alt="" />
    </div>
  </div>
</div>
</body></html>"""
    render_html_to_png(html, OUT / "appstore_universal_5244x2950.png", w, h)


def build_playstore_feature_graphic():
    # Render at 4096x2000 (4K Master) for razor-sharp vector text and crystal-clear phone UI
    w, h = 4096, 2000
    shot_home = data_uri(RAW / "iphone-home.png", "image/png")
    shot_detail = data_uri(RAW / "iphone-detail.png", "image/png")

    arrow_path = "M 920 1520 C 1040 1600, 1192 1592, 1304 1504 C 1376 1448, 1416 1368, 1380 1304 C 1336 1236, 1252 1280, 1288 1364 C 1328 1448, 1448 1488, 1600 1440"
    arrow_poly = "1624,1432 1572,1408 1592,1460"

    html = f"""<!doctype html><html><head><meta charset="utf-8"><style>
{get_fonts()}
*, *::before, *::after {{ box-sizing: border-box; }}
html, body {{
  margin: 0; padding: 0;
  width: {w}px; height: {h}px;
  overflow: hidden;
  background: #F5F3EF;
  font-family: Figtree, system-ui, -apple-system, sans-serif;
  -webkit-font-smoothing: antialiased;
}}
.canvas {{
  position: relative;
  width: {w}px; height: {h}px;
  background: radial-gradient(ellipse 2200px 1520px at 55% 55%, #EFE9DE 0%, #F5F3EF 75%);
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 220px;
  padding: 0 160px;
}}
.left-content {{
  position: relative;
  z-index: 10;
  max-width: 1560px;
  display: flex;
  flex-direction: column;
  gap: 48px;
}}
.tagline {{
  margin: 0;
  font-size: 104px;
  font-weight: 700;
  color: #1D1B18;
  line-height: 1.15;
  letter-spacing: -2px;
}}
.tagline span {{
  color: #B04F2C;
}}
.subline {{
  margin: 0;
  font-size: 54px;
  font-weight: 500;
  color: #4E4942;
  line-height: 1.48;
  max-width: 1500px;
}}
.right-devices {{
  position: relative;
  width: 1480px;
  height: {h}px;
  display: flex;
  align-items: center;
}}
.phone {{
  position: absolute;
  background: #080709;
  padding: 14px;
  border-radius: 104px;
  box-shadow: 0 0 0 4.8px #2B2A2F, 0 0 0 7.2px #121114, 0 60px 140px -20px rgba(0, 0, 0, 0.35);
  line-height: 0;
}}
.phone img {{
  display: block;
  height: 1500px;
  width: auto;
  border-radius: 92px;
}}
.phone.back {{
  left: 64px;
  top: 240px;
  transform: rotate(-6deg);
  opacity: 0.92;
}}
.phone.front {{
  left: 608px;
  top: 200px;
  transform: rotate(3deg);
  z-index: 5;
}}
.decor-svg {{
  position: absolute;
  inset: 0;
  pointer-events: none;
  z-index: 2;
}}
</style></head><body>
<div class="canvas">
  <svg class="decor-svg" viewBox="0 0 {w} {h}" fill="none">
    {star_svg(1840, 340, 28, stroke=6)}
    {star_svg(1920, 620, 20, op=0.7, stroke=5)}
    {star_svg(3600, 300, 26, stroke=6)}
    {star_svg(540, 1660, 24, stroke=5)}
    <path d="{arrow_path}" stroke="#B04F2C" stroke-width="6.4" stroke-linecap="round" stroke-dasharray="14 12" opacity="0.8" />
    <polygon points="{arrow_poly}" fill="#B04F2C" opacity="0.85" />
  </svg>
  <div class="left-content">
    <div class="tagline">Record sales in seconds.<br />Know your <span>profit</span> every day.</div>
    <p class="subline">Lightweight, instant bookkeeping for shops, freelancers, and small businesses. Stop manual notebooks and complex spreadsheets.</p>
  </div>
  <div class="right-devices">
    <div class="phone back">
      <img src="{shot_detail}" alt="" />
    </div>
    <div class="phone front">
      <img src="{shot_home}" alt="" />
    </div>
  </div>
</div>
</body></html>"""
    target_4k = OUT / "playstore_feature_graphic_4096x2000.png"
    target_hq = OUT / "playstore_feature_graphic_hq.png"
    target_1k = OUT / "playstore_feature_graphic_1024x500.png"

    # Step 1: Render 4K Master PNG
    render_html_to_png(html, target_4k, w, h)
    
    # Save a direct copy as playstore_feature_graphic_hq.png
    im_4k = Image.open(target_4k).convert("RGB")
    im_4k.save(target_hq, format="PNG", optimize=True)

    # Step 2: High-Quality Lanczos Supersampling down to 1024x500 (Google Play Console exact required spec)
    im_1k = im_4k.resize((1024, 500), Image.Resampling.LANCZOS)
    im_1k = im_1k.filter(ImageFilter.UnsharpMask(radius=0.8, percent=80, threshold=2))
    im_1k.save(target_1k, format="PNG", optimize=True)
    print(f"Generated {target_1k.name} (1024x500, Lanczos supersampled from 4K master)")

    # Step 3: Copy to Android Fastlane metadata
    for lang in ["en-US", "en-GB"]:
        dest = ROOT / f"android/fastlane/metadata/android/{lang}/images/featureGraphic.png"
        dest.parent.mkdir(parents=True, exist_ok=True)
        im_1k.save(dest, format="PNG", optimize=True)
        print(f"Synced high-definition feature graphic to {dest}")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    print("Generating App Store Creative Assets...")
    build_header_asset()
    build_search_asset()
    build_universal_asset()
    build_playstore_feature_graphic()
    print(f"Creative assets written to {OUT}")

