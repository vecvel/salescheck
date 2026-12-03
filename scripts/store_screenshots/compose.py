"""Compose App Store and Google Play screenshots from the raw captures: a device
frame, a title with one highlighted phrase and a subline. The gap above the
title matches the gap between the subline and the screen.

Usage: python3 -I scripts/store_screenshots/compose.py scripts/store_screenshots/raw scripts/store_screenshots/out
"""
import base64
import pathlib
import subprocess
import sys

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ROOT = pathlib.Path(__file__).resolve().parents[2]
FONT = ROOT / "assets/fonts"

SIZES = {"iphone": (1320, 2868), "ipad": (2064, 2752)}

# slug -> (title_prefix, highlight_phrase, subline, theme)
FRAMES = [
    (
        "home",
        "Daily sales ",
        "at a glance",
        "See total revenue, net profit and customer dues right away.",
        "light",
    ),
    (
        "assistant",
        "Ask your shop ",
        "anything",
        "Type or speak in English, Hindi, Bengali or Assamese.",
        "light",
    ),
    (
        "assistant-confirm",
        "Changes wait for ",
        "your OK",
        "See exactly what will be saved. Nothing changes until you confirm.",
        "light",
    ),
    (
        "newsale",
        "Record sales ",
        "in three steps",
        "Add product details, customer name and payment in quick steps.",
        "light",
    ),
    (
        "customers",
        "Track dues with ",
        "zero guesswork",
        "Know pending balances and customer payment history with zero guesswork.",
        "light",
    ),
    (
        "reminder",
        "Polite reminders ",
        "in one tap",
        "Send prefilled payment reminders directly through WhatsApp or text message.",
        "light",
    ),
    (
        "analytics",
        "Track trends ",
        "and profit",
        "See revenue, profit, top products and payment methods at a glance.",
        "light",
    ),
    (
        "home-dark",
        "Designed for ",
        "day and night",
        "Follow device appearance seamlessly for comfortable viewing day and night.",
        "dark",
    ),
    (
        "backup",
        "Your data, ",
        "always safe",
        "Save everything in one file and restore it on any phone or tablet.",
        "light",
    ),
]

THEMES = {
    "light": {"bg": "#F5F3EF", "fg": "#1D1B18", "sub": "#4E4942", "accent": "#B04F2C"},
    "dark": {"bg": "#121110", "fg": "#F3EFE9", "sub": "#C9C1B6", "accent": "#EE9671"},
}


def data_uri(path: pathlib.Path, mime: str) -> str:
    return f"data:{mime};base64,{base64.b64encode(path.read_bytes()).decode()}"


def page(device: str, shot: pathlib.Path, title_prefix: str, highlight_phrase: str, sub: str, theme: str, slug: str) -> str:
    w, h = SIZES[device]
    t = THEMES[theme]
    is_dark = (theme == "dark")
    accent = t["accent"]

    if device == "iphone":
        screen_h = 2160
        bezel_pad = 15
        radius_inner = 127
        radius_outer = 142
        bottom_pad = 85
        optical_shift = -7

        title_size = 76
        sub_size = 36
        gap_title_sub = 22

        if is_dark:
            bezel_bg = "#000000"
            chassis_shadow = (
                "0 0 0 5px #3A393E, "
                "0 0 0 7px #1F1E22, "
                "0 0 0 8.5px rgba(255, 255, 255, 0.20), "
                "0 45px 105px -15px rgba(0, 0, 0, 0.70), "
                "0 20px 45px -10px rgba(0, 0, 0, 0.45)"
            )
            speaker_bg = "#2B2A2F"
        else:
            bezel_bg = "#080709"
            chassis_shadow = (
                "0 0 0 5px #2B2A2F, "
                "0 0 0 7px #121114, "
                "0 0 0 8.5px rgba(255, 255, 255, 0.16), "
                "0 45px 105px -15px rgba(0, 0, 0, 0.32), "
                "0 20px 45px -10px rgba(0, 0, 0, 0.20)"
            )
            speaker_bg = "#252428"

        extra_hardware = f"""
        .device::before {{
          content: "";
          position: absolute;
          top: 6px;
          left: 50%;
          transform: translateX(-50%);
          width: 85px;
          height: 3px;
          border-radius: 2px;
          background: {speaker_bg};
          z-index: 10;
        }}
        """
    else:  # ipad
        screen_h = 1900
        bezel_pad = 16
        radius_inner = 60
        radius_outer = 76
        bottom_pad = 90
        optical_shift = -8

        title_size = 86
        sub_size = 40
        gap_title_sub = 26

        if is_dark:
            bezel_bg = "#000000"
            chassis_shadow = (
                "0 0 0 5.5px #3A393E, "
                "0 0 0 7.5px #1F1E22, "
                "0 0 0 9px rgba(255, 255, 255, 0.20), "
                "0 45px 105px -20px rgba(0, 0, 0, 0.70), "
                "0 20px 45px -12px rgba(0, 0, 0, 0.45)"
            )
            cam_bg = "#222126"
        else:
            bezel_bg = "#080709"
            chassis_shadow = (
                "0 0 0 5.5px #2B2A2F, "
                "0 0 0 7.5px #121114, "
                "0 0 0 9px rgba(255, 255, 255, 0.16), "
                "0 45px 105px -20px rgba(0, 0, 0, 0.32), "
                "0 20px 45px -12px rgba(0, 0, 0, 0.20)"
            )
            cam_bg = "#1C1B20"

        extra_hardware = f"""
        .device::before {{
          content: "";
          position: absolute;
          top: 5px;
          left: 50%;
          transform: translateX(-50%);
          width: 8px;
          height: 8px;
          border-radius: 50%;
          background: {cam_bg};
          box-shadow: inset 0 0 0 1px #0A090D, 0 0 1px rgba(255,255,255,0.15);
          z-index: 10;
        }}
        """

    device_h = screen_h + 2 * bezel_pad
    device_top = h - bottom_pad - device_h

    fonts = "".join(
        f"@font-face{{font-family:Figtree;font-weight:{wt};src:url({data_uri(FONT / ('Figtree-' + n + '.ttf'), 'font/ttf')})}}"
        for wt, n in [(400, "Regular"), (500, "Medium"), (600, "SemiBold"), (700, "Bold")]
    )

    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
{fonts}
*, *::before, *::after {{ box-sizing: border-box; }}
html, body {{
  margin: 0; padding: 0;
  width: {w}px; height: {h}px;
  overflow: hidden;
  background: {t['bg']};
  font-family: Figtree, system-ui, -apple-system, sans-serif;
}}
.canvas {{
  position: relative;
  width: {w}px; height: {h}px;
  display: flex;
  flex-direction: column;
  align-items: center;
}}
.header-zone {{
  width: 100%;
  height: {device_top}px;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  padding: 0 60px;
  text-align: center;
}}
.header {{
  transform: translateY({optical_shift}px);
  text-align: center;
  max-width: 100%;
}}
.title {{
  margin: 0;
  font-size: {title_size}px;
  line-height: 1.08;
  font-weight: 700;
  color: {t['fg']};
  letter-spacing: -1.2px;
  white-space: nowrap;
}}
.highlight {{
  color: {accent};
}}
.sub {{
  margin: {gap_title_sub}px auto 0;
  font-size: {sub_size}px;
  line-height: 1.25;
  font-weight: 500;
  color: {t['sub']};
  letter-spacing: -0.4px;
  white-space: nowrap;
}}
.device-zone {{
  width: 100%;
  flex: 1;
  display: flex;
  align-items: flex-start;
  justify-content: center;
}}
.device {{
  position: relative;
  background: {bezel_bg};
  padding: {bezel_pad}px;
  border-radius: {radius_outer}px;
  box-shadow: {chassis_shadow};
  line-height: 0;
}}
{extra_hardware}
.screen {{
  display: block;
  height: {screen_h}px;
  width: auto;
  border-radius: {radius_inner}px;
}}
</style></head><body>
<div class="canvas">
  <div class="header-zone">
    <div class="header">
      <h1 class="title">{title_prefix}<span class="highlight">{highlight_phrase}</span></h1>
      <p class="sub">{sub}</p>
    </div>
  </div>
  <div class="device-zone">
    <div class="device">
      <img class="screen" src="{data_uri(shot, 'image/png')}" alt="" />
    </div>
  </div>
</div>
</body></html>"""


def compose_all(raw_dir: pathlib.Path, out_dir: pathlib.Path):
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_html = out_dir / "_html"
    tmp_html.mkdir(exist_ok=True)

    for device in ["iphone", "ipad"]:
        dev_out = out_dir / device
        dev_out.mkdir(parents=True, exist_ok=True)
        w, h = SIZES[device]

        for i, (slug, title_prefix, highlight, sub, theme) in enumerate(FRAMES, start=1):
            raw = raw_dir / f"{device}-{slug}.png"
            if not raw.exists():
                print(f"[skip] missing {raw}")
                continue

            html = page(device, raw, title_prefix, highlight, sub, theme, slug)
            hfile = tmp_html / f"{device}-{i:02d}-{slug}.html"
            hfile.write_text(html)

            target = dev_out / f"{i:02d}-{slug}.png"
            subprocess.run([
                CHROME,
                "--headless=new",
                "--disable-gpu",
                f"--window-size={w},{h}",
                f"--screenshot={target}",
                f"file://{hfile.resolve()}",
            ], check=True)
            print(f"[{device}] -> {target}")

    play_phone(out_dir)


# Google Play rejects a screenshot whose long side is more than twice the
# short side, so the iPhone shots get widened with their own background colour.
PLAY_PHONE_SIZE = (1434, 2868)


def play_phone(out_dir: pathlib.Path):
    src = out_dir / "iphone"
    dst = out_dir / "play-phone"
    dst.mkdir(parents=True, exist_ok=True)
    w, h = PLAY_PHONE_SIZE
    for shot in sorted(src.glob("*.png")):
        bg = subprocess.run(
            ["magick", str(shot), "-format", "%[pixel:p{2,2}]", "info:"],
            check=True, capture_output=True, text=True,
        ).stdout.strip()
        target = dst / shot.name
        subprocess.run([
            "magick", str(shot),
            "-background", bg, "-gravity", "center", "-extent", f"{w}x{h}",
            str(target),
        ], check=True)
        print(f"[play-phone] -> {target}")


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print("Usage: python3 -I compose.py <raw_dir> <out_dir>")
        sys.exit(1)
    compose_all(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
