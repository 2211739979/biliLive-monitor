import argparse
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

# Finalized semantic flat palette
CANVAS_WHITE = (255, 255, 255, 255)
MIST_BLUE_BG = (234, 240, 248, 255)
INK_CHARCOAL = (24, 29, 39, 255)      # #181D27
REC_RED      = (229, 72, 77, 255)     # #E5484D
COBALT_BLUE  = (37, 99, 235, 255)     # #2563EB
HAIRLINE     = (229, 234, 242, 255)   # #E5EAF2


def draw_round_line(draw: ImageDraw.ImageDraw, p1, p2, color, width: int):
    draw.line([p1, p2], fill=color, width=width)
    r = width / 2.0
    for x, y in (p1, p2):
        draw.ellipse([x - r, y - r, x + r, y + r], fill=color)


def draw_round_arc(draw: ImageDraw.ImageDraw, cx, cy, radius, deg_start, deg_end, color, width: int):
    """Draws an anti-aliased circular arc with true semicircular round caps."""
    half = width / 2.0
    bbox = [cx - radius - half, cy - radius - half, cx + radius + half, cy + radius + half]
    draw.arc(bbox, start=deg_start, end=deg_end, fill=color, width=width)
    for deg in (deg_start, deg_end):
        rad = math.radians(deg)
        px = cx + radius * math.cos(rad)
        py = cy + radius * math.sin(rad)
        draw.ellipse([px - half, py - half, px + half, py + half], fill=color)


def draw_corner_bracket(draw: ImageDraw.ImageDraw, cx, cy, dx, dy, arm, radius, color, width):
    """Draws a mathematically tangent rounded L-bracket corner starting at (cx, cy)."""
    hx1, hy1 = cx + dx * radius, cy
    hx2, hy2 = cx + dx * arm, cy
    vx1, vy1 = cx, cy + dy * radius
    vx2, vy2 = cx, cy + dy * arm
    draw_round_line(draw, (hx1, hy1), (hx2, hy2), color, width)
    draw_round_line(draw, (vx1, vy1), (vx2, vy2), color, width)

    acx = cx + dx * radius
    acy = cy + dy * radius
    if dx == 1 and dy == 1:
        start, end = 180, 270
    elif dx == -1 and dy == 1:
        start, end = 270, 360
    elif dx == 1 and dy == -1:
        start, end = 90, 180
    else:
        start, end = 0, 90
    draw_round_arc(draw, acx, acy, radius, start, end, color, width)


def render_master(variant: str, canvas_px: int = 2048, adaptive_inset: bool = False) -> Image.Image:
    """
    Renders a 2048x2048 supersampled icon master.
    If `adaptive_inset` is True, draws ONLY the transparent foreground scaled for Android 108dp safe zone.
    """
    bg = (0, 0, 0, 0) if adaptive_inset else (
        MIST_BLUE_BG if variant == "c" else CANVAS_WHITE
    )
    img = Image.new("RGBA", (canvas_px, canvas_px), bg)
    draw = ImageDraw.Draw(img)

    # Scale factor: for full-bleed iOS/desktop square, glyph occupies ~55% of canvas;
    # for Android 108dp adaptive foreground, visible mask is 72/108 = 66.7%, so scale by 0.66.
    u = canvas_px * (0.65 if adaptive_inset else 1.0)
    cx = canvas_px / 2.0
    cy = canvas_px / 2.0

    if variant == "a":
        # Variant A: Bare Duotone Monitor + Red REC Core + Cobalt Audio Bars
        stroke = round(u * 0.048)
        mw = u * 0.54
        mh = u * 0.40
        mcy = cy - u * 0.032
        rx = u * 0.105
        box = [cx - mw / 2, mcy - mh / 2, cx + mw / 2, mcy + mh / 2]
        draw.rounded_rectangle(box, radius=rx, outline=INK_CHARCOAL, width=stroke)

        # Floating minimal base bar
        base_y = mcy + mh / 2 + u * 0.082
        base_half = u * 0.125
        draw_round_line(
            draw,
            (cx - base_half, base_y),
            (cx + base_half, base_y),
            INK_CHARCOAL,
            stroke,
        )

        # Inner Left: Solid Recording Red Dot
        dot_r = u * 0.064
        dot_cx = cx - u * 0.088
        draw.ellipse(
            [dot_cx - dot_r, mcy - dot_r, dot_cx + dot_r, mcy + dot_r],
            fill=REC_RED,
        )

        # Inner Right: Two Cobalt Blue Live Stream Wave Bars
        bar_w = round(u * 0.048)
        b1_x = cx + u * 0.048
        b2_x = cx + u * 0.132
        draw_round_line(draw, (b1_x, mcy - u * 0.078), (b1_x, mcy + u * 0.078), COBALT_BLUE, bar_w)
        draw_round_line(draw, (b2_x, mcy - u * 0.040), (b2_x, mcy + u * 0.040), COBALT_BLUE, bar_w)

    elif variant == "b":
        # Variant B: Viewfinder 4-Corner Frame + Pure Red REC Core
        stroke = round(u * 0.048)
        span = u * 0.245
        arm = u * 0.125
        rad = u * 0.068
        draw_corner_bracket(draw, cx - span, cy - span,  1,  1, arm, rad, INK_CHARCOAL, stroke)
        draw_corner_bracket(draw, cx + span, cy - span, -1,  1, arm, rad, COBALT_BLUE,  stroke)
        draw_corner_bracket(draw, cx - span, cy + span,  1, -1, arm, rad, COBALT_BLUE,  stroke)
        draw_corner_bracket(draw, cx + span, cy + span, -1, -1, arm, rad, INK_CHARCOAL, stroke)

        dot_r = u * 0.092
        draw.ellipse([cx - dot_r, cy - dot_r, cx + dot_r, cy + dot_r], fill=REC_RED)

    else:
        # Variant C: Cool Sky Mist Tile + Pure White Recessed Lens + Duotone Ring & Red Core
        disc_r = u * 0.305
        if adaptive_inset:
            draw.ellipse([cx - disc_r, cy - disc_r, cx + disc_r, cy + disc_r], fill=CANVAS_WHITE)
        else:
            draw.ellipse([cx - disc_r, cy - disc_r, cx + disc_r, cy + disc_r], fill=CANVAS_WHITE)

        ring_r = u * 0.215
        stroke = round(u * 0.048)
        draw_round_arc(draw, cx, cy, ring_r, 22, 292, INK_CHARCOAL, stroke)
        draw_round_arc(draw, cx, cy, ring_r, 320, 356, COBALT_BLUE, stroke)

        dot_r = u * 0.078
        draw.ellipse([cx - dot_r, cy - dot_r, cx + dot_r, cy + dot_r], fill=REC_RED)

    return img


def build_android_vector_xml(variant: str) -> tuple[str, str]:
    """Returns (ic_launcher_background.xml, ic_launcher_foreground.xml) in native 108dp Android VectorDrawable."""
    bg_hex = "#EAF0F8" if variant == "c" else "#FFFFFF"
    bg_xml = f"""<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="{bg_hex}"
        android:pathData="M0,0h108v108h-108z" />
</vector>
"""

    if variant == "a":
        # 108dp viewport, center (54, 54). Monitor 38x28 centered at (54, 51.8), stroke 3.4
        fg_xml = """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <!-- Outer Charcoal Rounded Monitor -->
    <path
        android:fillColor="#00000000"
        android:strokeColor="#181D27"
        android:strokeWidth="3.4"
        android:strokeLineCap="round"
        android:strokeLineJoin="round"
        android:pathData="M42.2,37.8 L65.8,37.8 A7.2,7.2 0 0 1 73,45 L73,58.6 A7.2,7.2 0 0 1 65.8,65.8 L42.2,65.8 A7.2,7.2 0 0 1 35,58.6 L35,45 A7.2,7.2 0 0 1 42.2,37.8 Z" />
    <!-- Floating Minimal Stand Line -->
    <path
        android:fillColor="#00000000"
        android:strokeColor="#181D27"
        android:strokeWidth="3.4"
        android:strokeLineCap="round"
        android:pathData="M45.2,71.6 L62.8,71.6" />
    <!-- Live Recording Red Core -->
    <path
        android:fillColor="#E5484D"
        android:pathData="M47.8,51.8 m-4.5,0 a4.5,4.5 0 1,0 9,0 a4.5,4.5 0 1,0 -9,0" />
    <!-- Cobalt Blue Audio / Stream Bars -->
    <path
        android:fillColor="#00000000"
        android:strokeColor="#2563EB"
        android:strokeWidth="3.4"
        android:strokeLineCap="round"
        android:pathData="M57.4,46.3 L57.4,57.3 M63.3,49.0 L63.3,54.6" />
</vector>
"""
    elif variant == "b":
        fg_xml = """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#00000000"
        android:strokeColor="#181D27"
        android:strokeWidth="3.4"
        android:strokeLineCap="round"
        android:pathData="M36.8,45.6 L36.8,41.6 A4.8,4.8 0 0 1 41.6,36.8 L45.6,36.8 M71.2,62.4 L71.2,66.4 A4.8,4.8 0 0 1 66.4,71.2 L62.4,71.2" />
    <path
        android:fillColor="#00000000"
        android:strokeColor="#2563EB"
        android:strokeWidth="3.4"
        android:strokeLineCap="round"
        android:pathData="M62.4,36.8 L66.4,36.8 A4.8,4.8 0 0 1 71.2,41.6 L71.2,45.6 M36.8,62.4 L36.8,66.4 A4.8,4.8 0 0 0 41.6,71.2 L45.6,71.2" />
    <path
        android:fillColor="#E5484D"
        android:pathData="M54,54 m-6.4,0 a6.4,6.4 0 1,0 12.8,0 a6.4,6.4 0 1,0 -12.8,0" />
</vector>
"""
    else:
        fg_xml = """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M54,54 m-21.5,0 a21.5,21.5 0 1,0 43,0 a21.5,21.5 0 1,0 -43,0" />
    <path
        android:fillColor="#00000000"
        android:strokeColor="#181D27"
        android:strokeWidth="3.3"
        android:strokeLineCap="round"
        android:pathData="M67.6,60.3 A15,15 0 1 1 60.3,40.4" />
    <path
        android:fillColor="#00000000"
        android:strokeColor="#2563EB"
        android:strokeWidth="3.3"
        android:strokeLineCap="round"
        android:pathData="M65.2,44.0 A15,15 0 0 1 69.0,54.0" />
    <path
        android:fillColor="#E5484D"
        android:pathData="M54,54 m-5.5,0 a5.5,5.5 0 1,0 11,0 a5.5,5.5 0 1,0 -11,0" />
</vector>
"""
    return bg_xml, fg_xml


def make_rounded_legacy_icon(master: Image.Image, size: int) -> Image.Image:
    scaled = master.resize((size, size), Image.Resampling.LANCZOS)
    mask = Image.new("L", (size * 4, size * 4), 0)
    mdraw = ImageDraw.Draw(mask)
    pad = round(size * 4 * 0.04)
    rad = round(size * 4 * 0.22)
    mdraw.rounded_rectangle(
        [pad, pad, size * 4 - pad, size * 4 - pad],
        radius=rad,
        fill=255,
    )
    mask_small = mask.resize((size, size), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(scaled, (0, 0), mask_small)
    return out


def apply_to_project(variant: str):
    master = render_master(variant, 2048, adaptive_inset=False)

    # 1. Save master PNGs for all 3 variants in assets/icons/
    icons_dir = ROOT / "assets" / "icons"
    icons_dir.mkdir(parents=True, exist_ok=True)
    for v in ("a", "b", "c"):
        m = render_master(v, 2048, adaptive_inset=False)
        m.resize((1024, 1024), Image.Resampling.LANCZOS).save(
            icons_dir / f"icon_variant_{v}_1024.png", "PNG"
        )

    # 2. Android Adaptive Vector Icons (Android 8 - 15+)
    res_dir = ROOT / "android" / "app" / "src" / "main" / "res"
    drawable_dir = res_dir / "drawable"
    drawable_dir.mkdir(parents=True, exist_ok=True)
    bg_xml, fg_xml = build_android_vector_xml(variant)
    (drawable_dir / "ic_launcher_background.xml").write_text(bg_xml, encoding="utf-8")
    (drawable_dir / "ic_launcher_foreground.xml").write_text(fg_xml, encoding="utf-8")

    anydpi_dir = res_dir / "mipmap-anydpi-v26"
    anydpi_dir.mkdir(parents=True, exist_ok=True)
    adaptive_xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
"""
    (anydpi_dir / "ic_launcher.xml").write_text(adaptive_xml, encoding="utf-8")
    (anydpi_dir / "ic_launcher_round.xml").write_text(adaptive_xml, encoding="utf-8")

    # 3. Android Legacy Mipmaps
    mipmaps = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in mipmaps.items():
        d = res_dir / folder
        d.mkdir(parents=True, exist_ok=True)
        make_rounded_legacy_icon(master, px).save(d / "ic_launcher.png", "PNG")

    # 4. Pure-White Android Launch Splash (eliminating dark-mode black flash)
    pure_white_splash = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@android:color/white" />
</layer-list>
"""
    (drawable_dir / "launch_background.xml").write_text(pure_white_splash, encoding="utf-8")
    drawable_v21 = res_dir / "drawable-v21"
    if drawable_v21.exists():
        (drawable_v21 / "launch_background.xml").write_text(pure_white_splash, encoding="utf-8")
    night_styles = res_dir / "values-night" / "styles.xml"
    if night_styles.exists():
        night_styles.write_text(
            (res_dir / "values" / "styles.xml").read_text(encoding="utf-8"),
            encoding="utf-8",
        )

    # 5. iOS AppIcon.appiconset (all sizes declared in Contents.json)
    ios_iconset = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    contents_file = ios_iconset / "Contents.json"
    if contents_file.exists():
        meta = json.loads(contents_file.read_text(encoding="utf-8"))
        rgb_master = master.convert("RGB")
        for entry in meta.get("images", []):
            fname = entry.get("filename")
            size_str = entry.get("size", "60x60").split("x")[0]
            scale_str = entry.get("scale", "1x").replace("x", "")
            if fname:
                px = round(float(size_str) * float(scale_str))
                rgb_master.resize((px, px), Image.Resampling.LANCZOS).save(
                    ios_iconset / fname, "PNG"
                )

    # 6. Windows app_icon.ico
    win_ico = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    if win_ico.parent.exists():
        ico_base = make_rounded_legacy_icon(master, 256)
        ico_base.save(
            win_ico,
            format="ICO",
            sizes=[(256, 256), (128, 128), (64, 64), (48, 48), (32, 32), (16, 16)],
        )


def write_showcase_html(out_html: Path):
    icons_dir = (ROOT / "assets" / "icons").as_posix()
    html = f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8" />
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; }}
  body {{
    width: 1360px;
    height: 620px;
    background: #EAEEF5;
    font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Microsoft YaHei UI", sans-serif;
    color: #181D27;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    padding: 28px 36px;
    -webkit-font-smoothing: antialiased;
  }}
  .head {{
    text-align: center;
    margin-bottom: 24px;
  }}
  .head h1 {{
    font-size: 20px;
    font-weight: 700;
    letter-spacing: -0.3px;
  }}
  .head p {{
    font-size: 13px;
    color: #647084;
    margin-top: 6px;
  }}
  .grid {{
    display: grid;
    grid-template-columns: repeat(3, 392px);
    gap: 24px;
  }}
  .col {{
    background: #FFFFFF;
    border-radius: 26px;
    padding: 28px 26px 24px;
    display: flex;
    flex-direction: column;
    align-items: center;
    box-shadow: 0 14px 34px rgba(20, 30, 50, 0.06);
    position: relative;
  }}
  .badge {{
    position: absolute;
    top: 16px;
    right: 18px;
    font-size: 11px;
    font-weight: 600;
    color: #2563EB;
  }}
  .stage-row {{
    display: flex;
    align-items: flex-end;
    gap: 22px;
    margin: 10px 0 22px;
  }}
  .squircle-lg {{
    width: 152px;
    height: 152px;
    border-radius: 35px;
    overflow: hidden;
    box-shadow: 0 16px 36px rgba(20, 30, 50, 0.12), 0 0 0 1px rgba(24, 29, 39, 0.06);
    background: #FFFFFF;
  }}
  .squircle-lg img, .dock-app img {{
    width: 100%;
    height: 100%;
    display: block;
  }}
  /* Mini Phone Homescreen Wallpaper Snippet */
  .wallpaper {{
    width: 96px;
    height: 116px;
    border-radius: 18px;
    background: #DDE5F0;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 7px;
  }}
  .dock-app {{
    width: 56px;
    height: 56px;
    border-radius: 13.5px;
    overflow: hidden;
    box-shadow: 0 6px 14px rgba(20, 30, 50, 0.12);
  }}
  .app-name {{
    font-size: 11px;
    font-weight: 500;
    color: #252C3B;
  }}
  .title {{
    font-size: 16px;
    font-weight: 700;
    margin-bottom: 6px;
  }}
  .desc {{
    font-size: 12.5px;
    color: #5C6678;
    text-align: center;
    line-height: 1.55;
  }}
</style>
</head>
<body>
  <div class="head">
    <h1>「录播监控」App 桌面图标设计方案（纯扁平双色几何 · 零渐变零杂色）</h1>
    <p>三款均与 App 内部纯白直铺、无框双色细线基因一脉相承（左侧为放大细节，右侧为手机桌面 1:1 真实视觉比例）</p>
  </div>
  <div class="grid">
    <div class="col">
      <span class="badge">● 默认已应用</span>
      <div class="stage-row">
        <div class="squircle-lg"><img src="file:///{icons_dir}/icon_variant_a_1024.png" /></div>
        <div class="wallpaper">
          <div class="dock-app"><img src="file:///{icons_dir}/icon_variant_a_1024.png" /></div>
          <span class="app-name">录播监控</span>
        </div>
      </div>
      <div class="title">方案 A · 留白双色监视屏</div>
      <div class="desc">纯白瓷底 + 深炭黑圆角取景屏，内部左嵌录制红圆芯、右配两条钴蓝直播声波线，与登录页标识完全统一。</div>
    </div>

    <div class="col">
      <div class="stage-row">
        <div class="squircle-lg"><img src="file:///{icons_dir}/icon_variant_b_1024.png" /></div>
        <div class="wallpaper">
          <div class="dock-app"><img src="file:///{icons_dir}/icon_variant_b_1024.png" /></div>
          <span class="app-name">录播监控</span>
        </div>
      </div>
      <div class="title">方案 B · 导播取景角红芯</div>
      <div class="desc">拆掉封闭外框，以炭黑与钴蓝对角圆润取景框围出通透留白，正中心悬浮一枚纯粹的录制红点，更克制抽象。</div>
    </div>

    <div class="col">
      <div class="stage-row">
        <div class="squircle-lg"><img src="file:///{icons_dir}/icon_variant_c_1024.png" /></div>
        <div class="wallpaper">
          <div class="dock-app"><img src="file:///{icons_dir}/icon_variant_c_1024.png" /></div>
          <span class="app-name">录播监控</span>
        </div>
      </div>
      <div class="title">方案 C · 云雾冰蓝镜头环</div>
      <div class="desc">取首页顶栏同款浅冰蓝底（即使在纯白手机壁纸上也免描边自然浮现），中心内嵌白瓷圆盘与双色镜头环。</div>
    </div>
  </div>
</body>
</html>
"""
    out_html.write_text(html, encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--variant", choices=["a", "b", "c"], default="a")
    parser.add_argument("--showcase", type=str, default="")
    args = parser.parse_args()

    apply_to_project(args.variant)
    if args.showcase:
        write_showcase_html(Path(args.showcase))
    print(f"Generated and applied icon variant '{args.variant.upper()}' successfully.")
