"""
NEXUS AR - Gerador de Identidade Visual, Icones Vetoriais, Avatares e Cartoes AprilTag tag36h11.
Todos os ativos sao originais (exceto codigos oficiais AprilTag tag36h11 BSD-2-Clause, creditados em THIRD_PARTY_NOTICES.md).
"""
import math
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(r"C:\Users\Aksel\projetos\nexus ar")
BRAND_DIR = ROOT / "assets" / "branding"
ICON_DIR = ROOT / "assets" / "icons"
AVATAR_DIR = ROOT / "assets" / "avatars"
PRINT_DIR = ROOT / "printables"
FONT_DIR = ROOT / "assets" / "fonts"

# Official palette
C_DEEP_BLUE = (7, 19, 31, 255)      # #07131F
C_METAL_BLUE = (16, 42, 59, 255)    # #102A3B
C_CYAN = (0, 229, 239, 255)         # #00E5EF
C_TURQUOISE = (0, 255, 208, 255)    # #00FFD0
C_ORANGE = (255, 101, 13, 255)      # #FF650D
C_ORANGE_HI = (255, 148, 66, 255)
C_RED = (255, 52, 52, 255)          # #FF3434
C_WHITE = (245, 248, 252, 255)      # #F5F8FC
C_GRAY = (137, 160, 175, 255)       # #89A0AF
C_GREEN = (0, 255, 135, 255)
C_PURPLE = (178, 92, 255, 255)

# Official AprilRobotics tag36h11 first 24 codes (BSD-2-Clause, v3.4.5)
TAG36H11_CODES = [
    0x0000000d7e00984b, 0x0000000dda664ca7, 0x0000000dc4a1c821, 0x0000000e17b470e9,
    0x0000000ef91d01b1, 0x0000000f429cdd73, 0x000000005da29225, 0x00000001106cba43,
    0x0000000223bed79d, 0x000000021f51213c, 0x000000033eb19ca6, 0x00000003f76eb0f8,
    0x0000000469a97414, 0x000000045dcfe0b0, 0x00000004a6465f72, 0x000000051801db96,
    0x00000005eb946b4e, 0x000000068a7cc2ec, 0x00000006f0ba2652, 0x000000078765559d,
    0x000000087b83d129, 0x000000086cc4a5c5, 0x00000008b64df90f, 0x00000009c577b611,
]

# Official bit coordinates in 8x8 border space (indices 1..6) from tag36h11.c
TAG36H11_BIT_XY = [
    (1, 1), (2, 1), (3, 1), (4, 1), (5, 1), (2, 2), (3, 2), (4, 2), (3, 3),
    (6, 1), (6, 2), (6, 3), (6, 4), (6, 5), (5, 2), (5, 3), (5, 4), (4, 3),
    (6, 6), (5, 6), (4, 6), (3, 6), (2, 6), (5, 5), (4, 5), (3, 5), (4, 4),
    (1, 6), (1, 5), (1, 4), (1, 3), (1, 2), (2, 5), (2, 4), (2, 3), (3, 4),
]


def load_font(name: str, size: int):
    p = FONT_DIR / name
    if p.exists():
        return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()


def generate_brand_svgs_and_pngs():
    BRAND_DIR.mkdir(parents=True, exist_ok=True)
    # Clean geometric double-chevron SVG on 256x256 viewBox (exact 45 deg slant, clean paths, no text/filters)
    mark_svg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  <title>NEXUS AR Brand Mark</title>
  <path d="M24 44 L80 44 L152 128 L80 212 L24 212 L96 128 Z" fill="#FF650D"/>
  <path d="M112 44 L168 44 L240 128 L168 212 L112 212 L184 128 Z" fill="#FF650D"/>
</svg>
'''
    (BRAND_DIR / "nexus_mark.svg").write_text(mark_svg, encoding="utf-8")

    mark_white_svg = mark_svg.replace("#FF650D", "#F5F8FC")
    (BRAND_DIR / "nexus_mark_white.svg").write_text(mark_white_svg, encoding="utf-8")

    mark_black_svg = mark_svg.replace("#FF650D", "#07131F")
    (BRAND_DIR / "nexus_mark_dark.svg").write_text(mark_black_svg, encoding="utf-8")

    # App icon SVG (geometric hex badge + twin orange chevrons)
    app_icon_svg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  <title>NEXUS AR App Icon</title>
  <rect width="256" height="256" rx="48" fill="#07131F"/>
  <polygon points="128,16 226,72 226,184 128,240 30,184 30,72" fill="#102A3B" stroke="#00E5EF" stroke-width="6"/>
  <path d="M56 76 L96 76 L142 128 L96 180 L56 180 L102 128 Z" fill="#FF650D"/>
  <path d="M116 76 L156 76 L202 128 L156 180 L116 180 L162 128 Z" fill="#FF650D"/>
</svg>
'''
    (BRAND_DIR / "nexus_app_icon.svg").write_text(app_icon_svg, encoding="utf-8")

    # Render crisp supersampled PNGs
    def draw_chevrons(draw, x0, y0, scale, fill1=C_ORANGE, fill2=C_ORANGE_HI):
        # First chevron
        p1 = [
            (x0 + 24*scale, y0 + 44*scale),
            (x0 + 82*scale, y0 + 44*scale),
            (x0 + 150*scale, y0 + 128*scale),
            (x0 + 82*scale, y0 + 212*scale),
            (x0 + 24*scale, y0 + 212*scale),
            (x0 + 92*scale, y0 + 128*scale),
        ]
        # Second chevron
        p2 = [
            (x0 + 112*scale, y0 + 44*scale),
            (x0 + 170*scale, y0 + 44*scale),
            (x0 + 238*scale, y0 + 128*scale),
            (x0 + 170*scale, y0 + 212*scale),
            (x0 + 112*scale, y0 + 212*scale),
            (x0 + 180*scale, y0 + 128*scale),
        ]
        draw.polygon(p1, fill=fill1)
        draw.polygon(p2, fill=fill1)
        # Subtle upper bevel highlight
        p1_hi = [
            (x0 + 28*scale, y0 + 48*scale),
            (x0 + 80*scale, y0 + 48*scale),
            (x0 + 144*scale, y0 + 128*scale),
            (x0 + 132*scale, y0 + 128*scale),
            (x0 + 74*scale, y0 + 56*scale),
            (x0 + 36*scale, y0 + 56*scale),
        ]
        p2_hi = [(x + 88*scale, y) for (x, y) in p1_hi]
        draw.polygon(p1_hi, fill=fill2)
        draw.polygon(p2_hi, fill=fill2)

    # 1. Standalone mark 512x512
    img = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_chevrons(d, 0, 0, 4.0)
    glow = img.filter(ImageFilter.GaussianBlur(18))
    out = Image.alpha_composite(glow, img).resize((512, 512), Image.LANCZOS)
    out.save(BRAND_DIR / "nexus_mark.png")

    # 2. App Icon 512x512 (and Android adaptive foreground/background)
    icon_big = Image.new("RGBA", (1024, 1024), C_DEEP_BLUE)
    d = ImageDraw.Draw(icon_big)
    # Radial teal-navy glow
    for r in range(480, 0, -8):
        t = 1.0 - r / 480.0
        col = (int(7 + 14*t), int(19 + 46*t), int(31 + 54*t), 255)
        d.ellipse([512-r, 512-r, 512+r, 512+r], fill=col)
    # Hexagonal metallic frame
    cx, cy, rad = 512, 512, 415
    hex_pts = [(cx + rad*math.cos(math.radians(60*i - 90)), cy + rad*math.sin(math.radians(60*i - 90))) for i in range(6)]
    d.polygon(hex_pts, fill=(14, 34, 48, 255), outline=C_CYAN, width=16)
    rad2 = 382
    hex_in = [(cx + rad2*math.cos(math.radians(60*i - 90)), cy + rad2*math.sin(math.radians(60*i - 90))) for i in range(6)]
    d.polygon(hex_in, outline=(0, 229, 239, 90), width=4)
    # Glowing chevrons
    chev_layer = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    cd = ImageDraw.Draw(chev_layer)
    draw_chevrons(cd, 192, 192, 2.5)
    chev_glow = chev_layer.filter(ImageFilter.GaussianBlur(24))
    icon_big = Image.alpha_composite(icon_big, chev_glow)
    icon_big = Image.alpha_composite(icon_big, chev_layer)
    icon_big.resize((512, 512), Image.LANCZOS).save(BRAND_DIR / "nexus_app_icon.png")

    # Android adaptive icon bg & fg (432x432)
    bg_adapt = Image.new("RGBA", (432, 432), C_DEEP_BLUE)
    bd = ImageDraw.Draw(bg_adapt)
    for r in range(260, 0, -4):
        t = 1.0 - r / 260.0
        col = (int(7 + 14*t), int(19 + 42*t), int(31 + 52*t), 255)
        bd.ellipse([216-r, 216-r, 216+r, 216+r], fill=col)
    bg_adapt.save(BRAND_DIR / "android_icon_bg.png")

    fg_adapt = Image.new("RGBA", (864, 864), (0, 0, 0, 0))
    fd = ImageDraw.Draw(fg_adapt)
    cx, cy, rad = 432, 432, 250
    hex_pts = [(cx + rad*math.cos(math.radians(60*i - 90)), cy + rad*math.sin(math.radians(60*i - 90))) for i in range(6)]
    fd.polygon(hex_pts, fill=(14, 34, 48, 240), outline=C_CYAN, width=12)
    draw_chevrons(fd, 240, 240, 1.5)
    fg_adapt.resize((432, 432), Image.LANCZOS).save(BRAND_DIR / "android_icon_fg.png")

    # 3. Horizontal Lockup PNG (1024x256)
    lock = Image.new("RGBA", (1280, 320), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lock)
    draw_chevrons(ld, 24, 32, 1.0)
    f_title = load_font("BarlowCondensed-Bold.ttf", 184)
    ld.text((310, 62), "NEXUS", font=f_title, fill=C_WHITE)
    nx_box = ld.textbbox((310, 62), "NEXUS", font=f_title)
    ar_x = nx_box[2] + 22
    # Glow behind AR
    ar_layer = Image.new("RGBA", (1280, 320), (0, 0, 0, 0))
    ad = ImageDraw.Draw(ar_layer)
    ad.text((ar_x, 62), "AR", font=f_title, fill=C_ORANGE)
    ar_glow = ar_layer.filter(ImageFilter.GaussianBlur(14))
    lock = Image.alpha_composite(lock, ar_glow)
    lock = Image.alpha_composite(lock, ar_layer)
    lock.resize((640, 160), Image.LANCZOS).save(BRAND_DIR / "nexus_lockup.png")


def generate_icons():
    ICON_DIR.mkdir(parents=True, exist_ok=True)
    S = 256  # supersampled 2x -> 128

    def save_icon(name, draw_fn):
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        draw_fn(d, S)
        im.resize((128, 128), Image.LANCZOS).save(ICON_DIR / f"{name}.png")

    W = C_WHITE

    def icon_create_room(d, s):
        d.ellipse([54, 48, 134, 128], fill=W)
        d.pieslice([26, 136, 162, 244], 180, 360, fill=W)
        # Plus sign
        d.rectangle([178, 86, 198, 162], fill=W)
        d.rectangle([150, 114, 226, 134], fill=W)

    def icon_join_room(d, s):
        # 3 tactical silhouettes
        d.ellipse([96, 56, 160, 120], fill=W)
        d.pieslice([68, 126, 188, 224], 180, 360, fill=W)
        d.ellipse([36, 80, 88, 132], fill=(210, 224, 234, 235))
        d.pieslice([16, 136, 108, 214], 180, 360, fill=(210, 224, 234, 235))
        d.ellipse([168, 80, 220, 132], fill=(210, 224, 234, 235))
        d.pieslice([148, 136, 240, 214], 180, 360, fill=(210, 224, 234, 235))

    def icon_training(d, s):
        d.ellipse([48, 48, 208, 208], outline=W, width=14)
        d.ellipse([86, 86, 170, 170], outline=W, width=10)
        d.ellipse([116, 116, 140, 140], fill=W)
        d.line([128, 20, 128, 72], fill=W, width=12)
        d.line([128, 184, 128, 236], fill=W, width=12)
        d.line([20, 128, 72, 128], fill=W, width=12)
        d.line([184, 128, 236, 128], fill=W, width=12)

    def icon_arsenal(d, s):
        # Sci-fi blaster silhouette
        d.polygon([(26, 100), (176, 86), (228, 96), (228, 130), (178, 138), (154, 152), (108, 152), (96, 198), (62, 198), (74, 146), (26, 138)], fill=W)
        d.rectangle([126, 106, 176, 124], fill=C_DEEP_BLUE)

    def icon_history(d, s):
        d.ellipse([42, 42, 214, 214], outline=W, width=14)
        d.line([128, 128, 128, 76], fill=W, width=14)
        d.line([128, 128, 174, 152], fill=W, width=14)

    def icon_profile(d, s):
        d.ellipse([82, 40, 174, 132], fill=W)
        d.pieslice([42, 142, 214, 260], 180, 360, fill=W)

    def icon_settings(d, s):
        cx, cy = 128, 128
        for i in range(8):
            ang = math.radians(i * 45)
            x1 = cx + 76 * math.cos(ang)
            y1 = cy + 76 * math.sin(ang)
            d.ellipse([x1-18, y1-18, x1+18, y1+18], fill=W)
        d.ellipse([58, 58, 198, 198], fill=W)
        d.ellipse([90, 90, 166, 166], fill=(0, 0, 0, 0))

    def icon_wifi(d, s):
        d.arc([24, 52, 232, 260], 220, 320, fill=W, width=16)
        d.arc([62, 90, 194, 222], 220, 320, fill=W, width=16)
        d.arc([96, 126, 160, 190], 220, 320, fill=W, width=16)
        d.ellipse([112, 178, 144, 210], fill=W)

    def icon_location(d, s):
        d.ellipse([66, 34, 190, 158], fill=W)
        d.polygon([(74, 122), (182, 122), (128, 226)], fill=W)
        d.ellipse([100, 68, 156, 124], fill=(0, 0, 0, 0))

    def icon_fire(d, s):
        # Energy blast burst (matching HUD fire icon)
        d.polygon([(64, 194), (104, 132), (126, 152), (82, 210)], fill=W)
        # Rays
        cx, cy = 148, 108
        pts = []
        for i in range(12):
            ang = math.radians(i * 30 - 15)
            r = 82 if i % 2 == 0 else 32
            pts.append((cx + r*math.cos(ang), cy + r*math.sin(ang)))
        d.polygon(pts, fill=W)

    def icon_reload(d, s):
        d.arc([44, 44, 212, 212], 30, 165, fill=W, width=18)
        d.arc([44, 44, 212, 212], 210, 345, fill=W, width=18)
        d.polygon([(192, 52), (222, 94), (172, 92)], fill=W)
        d.polygon([(64, 204), (34, 162), (84, 164)], fill=W)

    def icon_swap(d, s):
        d.line([48, 92, 196, 92], fill=W, width=16)
        d.polygon([(176, 56), (224, 92), (176, 128)], fill=W)
        d.line([60, 164, 208, 164], fill=W, width=16)
        d.polygon([(80, 128), (32, 164), (80, 200)], fill=W)

    def icon_health(d, s):
        d.rectangle([104, 40, 152, 216], fill=W)
        d.rectangle([40, 104, 216, 152], fill=W)

    def icon_shield(d, s):
        d.polygon([(128, 28), (212, 64), (198, 164), (128, 228), (58, 164), (44, 64)], outline=W, width=16)
        d.polygon([(128, 56), (186, 80), (176, 152), (128, 198), (80, 152), (70, 80)], fill=(245, 248, 252, 90))

    def icon_ammo(d, s):
        for i in range(3):
            x = 46 + i * 62
            d.polygon([(x+12, 46), (x+30, 46), (x+40, 74), (x+40, 210), (x+2, 210), (x+2, 74)], fill=W)

    def icon_back(d, s):
        d.line([164, 48, 86, 128, 164, 208], fill=W, width=20, joint="curve")

    def icon_check(d, s):
        d.ellipse([36, 36, 220, 220], outline=W, width=14)
        d.line([80, 130, 114, 166, 180, 92], fill=W, width=18, joint="curve")

    def icon_lock(d, s):
        d.arc([78, 36, 178, 136], 180, 360, fill=W, width=16)
        d.line([78, 86, 78, 122], fill=W, width=16)
        d.line([178, 86, 178, 122], fill=W, width=16)
        d.rounded_rectangle([54, 114, 202, 220], radius=16, fill=W)
        d.ellipse([116, 150, 140, 174], fill=C_DEEP_BLUE)

    def icon_qr(d, s):
        # 3 finder squares + data modules
        for (x, y) in [(36, 36), (156, 36), (36, 156)]:
            d.rectangle([x, y, x+64, y+64], outline=W, width=12)
            d.rectangle([x+20, y+20, x+44, y+44], fill=W)
        for (x, y) in [(128, 128), (156, 128), (192, 128), (128, 164), (176, 164), (144, 196), (192, 196)]:
            d.rectangle([x, y, x+24, y+24], fill=W)

    def icon_camera(d, s):
        d.rounded_rectangle([32, 76, 224, 204], radius=20, outline=W, width=14)
        d.polygon([(82, 76), (98, 48), (158, 48), (174, 76)], fill=W)
        d.ellipse([90, 102, 166, 178], outline=W, width=14)

    def icon_tag(d, s):
        d.rounded_rectangle([38, 38, 218, 218], radius=14, outline=W, width=16)
        d.rectangle([68, 68, 114, 114], fill=W)
        d.rectangle([142, 68, 188, 114], fill=W)
        d.rectangle([105, 105, 151, 151], fill=W)
        d.rectangle([68, 142, 114, 188], fill=W)
        d.rectangle([156, 156, 188, 188], fill=W)

    def icon_scoreboard(d, s):
        d.rectangle([38, 52, 218, 76], fill=W)
        d.rectangle([38, 116, 218, 140], fill=W)
        d.rectangle([38, 180, 168, 204], fill=W)

    def icon_sound(d, s):
        d.polygon([(38, 98), (88, 98), (142, 52), (142, 204), (88, 158), (38, 158)], fill=W)
        d.arc([132, 82, 192, 174], 305, 55, fill=W, width=14)
        d.arc([148, 54, 224, 202], 305, 55, fill=W, width=14)

    def icon_vibrate(d, s):
        d.rounded_rectangle([84, 42, 172, 214], radius=14, outline=W, width=14)
        d.line([54, 76, 40, 104, 54, 128, 40, 156, 54, 180], fill=W, width=10)
        d.line([202, 76, 216, 104, 202, 128, 216, 156, 202, 180], fill=W, width=10)

    def icon_damage(d, s):
        d.polygon([(144, 28), (66, 138), (120, 138), (104, 228), (190, 112), (134, 112)], fill=W)

    def icon_precision(d, s):
        d.ellipse([54, 54, 202, 202], outline=W, width=14)
        d.ellipse([104, 104, 152, 152], fill=W)
        d.line([128, 26, 128, 66], fill=W, width=12)
        d.line([128, 190, 128, 230], fill=W, width=12)
        d.line([26, 128, 66, 128], fill=W, width=12)
        d.line([190, 128, 230, 128], fill=W, width=12)

    def icon_firerate(d, s):
        d.polygon([(46, 56), (92, 56), (144, 128), (92, 200), (46, 200), (98, 128)], fill=W)
        d.polygon([(118, 56), (164, 56), (216, 128), (164, 200), (118, 200), (170, 128)], fill=W)

    def icon_range(d, s):
        d.ellipse([112, 176, 144, 208], fill=W)
        d.arc([78, 128, 178, 228], 215, 325, fill=W, width=14)
        d.arc([44, 88, 212, 256], 215, 325, fill=W, width=14)
        d.arc([16, 48, 240, 272], 215, 325, fill=W, width=14)

    def icon_play(d, s):
        d.polygon([(70, 44), (210, 128), (70, 212)], fill=W)

    def icon_team_blue(d, s):
        # Diamond / tactical chevron emblem
        d.polygon([(128, 28), (216, 128), (128, 228), (40, 128)], outline=C_CYAN, width=16)
        d.polygon([(128, 72), (176, 128), (128, 184), (80, 128)], fill=C_CYAN)

    def icon_team_orange(d, s):
        # Hexagon / dual chevron emblem
        pts = [(128 + 94*math.cos(math.radians(60*i-90)), 128 + 94*math.sin(math.radians(60*i-90))) for i in range(6)]
        d.polygon(pts, outline=C_ORANGE, width=16)
        d.polygon([(82, 86), (118, 86), (146, 128), (118, 170), (82, 170), (110, 128)], fill=C_ORANGE)
        d.polygon([(128, 86), (164, 86), (192, 128), (164, 170), (128, 170), (156, 128)], fill=C_ORANGE)

    def icon_team_green(d, s):
        # Shield triangle
        d.polygon([(128, 32), (218, 200), (38, 200)], outline=C_GREEN, width=16)
        d.polygon([(128, 86), (174, 174), (82, 174)], fill=C_GREEN)

    def icon_team_purple(d, s):
        # 4-point prism star
        pts = []
        for i in range(8):
            ang = math.radians(i * 45 - 90)
            r = 96 if i % 2 == 0 else 40
            pts.append((128 + r*math.cos(ang), 128 + r*math.sin(ang)))
        d.polygon(pts, fill=C_PURPLE)

    def icon_eliminated_emblem(d, s):
        # Cracked coral hexagon with >> inside & fragments (matches panel 4 of board 2)
        cx, cy = 128, 128
        rad = 84
        pts = [(cx + rad*math.cos(math.radians(60*i-90)), cy + rad*math.sin(math.radians(60*i-90))) for i in range(6)]
        d.polygon(pts, fill=(38, 12, 14, 210), outline=(255, 92, 58, 255), width=12)
        # Inner chevrons
        d.polygon([(82, 92), (108, 92), (130, 128), (108, 164), (82, 164), (104, 128)], fill=(255, 105, 58, 255))
        d.polygon([(122, 92), (148, 92), (170, 128), (148, 164), (122, 164), (144, 128)], fill=(255, 105, 58, 255))
        # Crack lines
        d.line([(128, 44), (118, 66), (132, 78)], fill=(12, 6, 8, 255), width=6)
        d.line([(200, 86), (174, 102), (182, 118)], fill=(12, 6, 8, 255), width=6)
        d.line([(56, 170), (80, 152), (92, 166)], fill=(12, 6, 8, 255), width=6)
        # Flying digital shards
        for poly in [
            [(24, 62), (48, 52), (40, 74)],
            [(214, 48), (236, 62), (222, 76)],
            [(18, 186), (42, 176), (36, 198)],
            [(206, 194), (234, 182), (224, 206)],
            [(120, 16), (138, 12), (132, 30)],
        ]:
            d.polygon(poly, fill=(255, 92, 58, 230))

    mapping = {
        "icon_create_room": icon_create_room, "icon_join_room": icon_join_room,
        "icon_training": icon_training, "icon_arsenal": icon_arsenal,
        "icon_history": icon_history, "icon_profile": icon_profile,
        "icon_settings": icon_settings, "icon_wifi": icon_wifi,
        "icon_location": icon_location, "icon_fire": icon_fire,
        "icon_reload": icon_reload, "icon_swap": icon_swap,
        "icon_health": icon_health, "icon_shield": icon_shield,
        "icon_ammo": icon_ammo, "icon_back": icon_back,
        "icon_check": icon_check, "icon_lock": icon_lock,
        "icon_qr": icon_qr, "icon_camera": icon_camera,
        "icon_tag": icon_tag, "icon_scoreboard": icon_scoreboard,
        "icon_sound": icon_sound, "icon_vibrate": icon_vibrate,
        "icon_damage": icon_damage, "icon_precision": icon_precision,
        "icon_firerate": icon_firerate, "icon_range": icon_range,
        "icon_play": icon_play, "icon_team_blue": icon_team_blue,
        "icon_team_orange": icon_team_orange, "icon_team_green": icon_team_green,
        "icon_team_purple": icon_team_purple, "icon_eliminated_emblem": icon_eliminated_emblem,
    }
    for name, fn in mapping.items():
        save_icon(name, fn)


def generate_avatars():
    AVATAR_DIR.mkdir(parents=True, exist_ok=True)
    # 8 futuristic tactical helmet avatars matching Lobby aesthetic (AXEL, LIA, MAX, BIA + 4 more)
    configs = [
        ("avatar_01", (0, 229, 239), (225, 235, 245), (18, 36, 50), False, "visor_split"),
        ("avatar_02", (0, 255, 208), (220, 232, 242), (16, 34, 48), True, "visor_wide"),
        ("avatar_03", (255, 110, 20), (255, 130, 48), (38, 22, 16), False, "visor_angular"),
        ("avatar_04", (255, 140, 40), (238, 242, 248), (40, 26, 18), True, "visor_wide"),
        ("avatar_05", (0, 255, 135), (42, 54, 62), (12, 34, 28), False, "visor_split"),
        ("avatar_06", (178, 92, 255), (218, 210, 235), (26, 16, 44), True, "visor_angular"),
        ("avatar_07", (255, 58, 72), (62, 68, 78), (38, 14, 18), False, "visor_wide"),
        ("avatar_08", (80, 175, 255), (235, 240, 248), (14, 28, 48), False, "visor_angular"),
    ]
    for name, glow_c, shell_c, bg_c, has_ponytail, style in configs:
        im = Image.new("RGBA", (512, 512), (*bg_c, 255))
        d = ImageDraw.Draw(im)
        # Subtle diagonal grid lines
        for k in range(-512, 1024, 48):
            d.line([(k, 0), (k+256, 512)], fill=(*glow_c, 22), width=3)
        # Radial rim glow
        gl = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        gd = ImageDraw.Draw(gl)
        gd.ellipse([96, 60, 416, 380], fill=(*glow_c, 70))
        gl = gl.filter(ImageFilter.GaussianBlur(40))
        im = Image.alpha_composite(im, gl)
        d = ImageDraw.Draw(im)
        # Ponytail silhouette (for sleek female tactical helmet variant like LIA / BIA)
        if has_ponytail:
            d.polygon([(128, 176), (62, 236), (44, 390), (112, 410), (150, 272)], fill=(26, 34, 44, 255))
            d.line([(122, 198), (74, 254), (66, 366)], fill=(*glow_c, 160), width=6)
        # Shoulders / collar armor
        d.polygon([(70, 512), (126, 378), (210, 356), (302, 356), (386, 378), (442, 512)], fill=(24, 34, 46, 255))
        d.polygon([(126, 378), (210, 356), (222, 414), (104, 462)], fill=(*shell_c, 255))
        d.polygon([(386, 378), (302, 356), (290, 414), (408, 462)], fill=(*shell_c, 255))
        d.line([(168, 396), (256, 424), (344, 396)], fill=(*glow_c, 255), width=8)
        # Neck
        d.rectangle([212, 312, 300, 386], fill=(16, 22, 30, 255))
        # Helmet shell
        d.rounded_rectangle([144, 88, 372, 340], radius=105, fill=(*shell_c, 255))
        # Dark lower jaw plate
        d.polygon([(156, 240), (366, 240), (344, 336), (256, 360), (176, 336)], fill=(22, 30, 40, 255))
        # Helmet top crest
        d.polygon([(226, 84), (286, 84), (306, 164), (206, 164)], fill=(32, 44, 56, 255))
        # Glowing visor
        visor_layer = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        vd = ImageDraw.Draw(visor_layer)
        if style == "visor_split":
            vd.polygon([(176, 178), (346, 178), (366, 244), (274, 266), (256, 232), (238, 266), (156, 244)], fill=(12, 20, 28, 255))
            vd.polygon([(186, 194), (246, 204), (244, 246), (172, 234)], fill=(*glow_c, 255))
            vd.polygon([(336, 194), (266, 204), (268, 246), (350, 234)], fill=(*glow_c, 255))
        elif style == "visor_wide":
            vd.polygon([(164, 172), (358, 172), (368, 252), (256, 276), (154, 252)], fill=(12, 20, 28, 255))
            vd.polygon([(178, 190), (344, 190), (352, 238), (256, 256), (170, 238)], fill=(*glow_c, 255))
            vd.line([(186, 202), (336, 202)], fill=(255, 255, 255, 200), width=6)
        else:
            vd.polygon([(168, 168), (354, 168), (364, 246), (256, 274), (158, 246)], fill=(12, 20, 28, 255))
            vd.polygon([(184, 186), (338, 186), (324, 244), (256, 224), (198, 244)], fill=(*glow_c, 255))
        vglow = visor_layer.filter(ImageFilter.GaussianBlur(10))
        im = Image.alpha_composite(im, vglow)
        im = Image.alpha_composite(im, visor_layer)
        # Ear pod accent
        d = ImageDraw.Draw(im)
        d.ellipse([130, 194, 172, 252], fill=(28, 38, 48, 255), outline=(*glow_c, 255), width=5)
        d.ellipse([340, 194, 382, 252], fill=(28, 38, 48, 255), outline=(*glow_c, 255), width=5)
        # Frame border
        d.rectangle([0, 0, 511, 511], outline=(*glow_c, 190), width=10)
        im.resize((256, 256), Image.LANCZOS).save(AVATAR_DIR / f"{name}.png")


def render_tag36h11_grid(tag_id: int):
    """Returns 10x10 matrix (0=black, 1=white) matching official AprilRobotics tag36h11."""
    code = TAG36H11_CODES[tag_id]
    # 10x10 outer white quiet zone, inner 8x8 starts black border
    grid = [[1]*10 for _ in range(10)]
    for y in range(1, 9):
        for x in range(1, 9):
            grid[y][x] = 0
    for i, (bx, by) in enumerate(TAG36H11_BIT_XY):
        bit = (code >> (35 - i)) & 1
        grid[by + 1][bx + 1] = bit
    return grid


def generate_printable_cards():
    PRINT_DIR.mkdir(parents=True, exist_ok=True)
    f_hdr = load_font("BarlowCondensed-Bold.ttf", 52)
    f_sub = load_font("Rajdhani-Bold.ttf", 34)
    f_small = load_font("Rajdhani-SemiBold.ttf", 24)

    card_imgs = []
    # Generate 16 printable high-contrast AprilTag tag36h11 cards (IDs 0..15, labeled #01..#16)
    for tag_id in range(16):
        W, H = 900, 1140
        im = Image.new("RGB", (W, H), (255, 255, 255))
        d = ImageDraw.Draw(im)
        # Top dark tactical header strip (far outside quiet zone)
        d.rectangle([0, 0, W, 128], fill=(7, 19, 31))
        d.rectangle([0, 120, W, 128], fill=(255, 101, 13))
        # Mini orange chevrons
        d.polygon([(36, 30), (62, 30), (88, 62), (62, 94), (36, 94), (62, 62)], fill=(255, 101, 13))
        d.polygon([(74, 30), (100, 30), (126, 62), (100, 94), (74, 94), (100, 62)], fill=(255, 101, 13))
        d.text((146, 34), "NEXUS AR", font=f_hdr, fill=(245, 248, 252))
        d.text((575, 34), f"TAG #{tag_id+1:02d}", font=f_hdr, fill=(0, 229, 239))

        # Pure white quiet zone + crisp 8x8 AprilTag tag36h11 (cell size = 76px -> 760x760 total with 1-cell white border)
        grid = render_tag36h11_grid(tag_id)
        cell = 76
        ox = (W - 10 * cell) // 2
        oy = 176
        for gy in range(10):
            for gx in range(10):
                color = (255, 255, 255) if grid[gy][gx] == 1 else (0, 0, 0)
                d.rectangle([ox + gx*cell, oy + gy*cell, ox + (gx+1)*cell - 1, oy + (gy+1)*cell - 1], fill=color)

        # Bottom footer info (outside quiet zone)
        d.rectangle([0, H - 150, W, H], fill=(16, 42, 59))
        d.rectangle([0, H - 150, W, H - 144], fill=(0, 229, 239))
        d.text((40, H - 126), f"CARTÃO DE IDENTIFICAÇÃO • APRILTAG 36h11 • ID {tag_id}", font=f_sub, fill=(245, 248, 252))
        d.text((40, H - 72), "Fixe na frente do colete ou suporte visível. Não dobre a borda branca.", font=f_small, fill=(175, 200, 215))

        # Thin outer cut guide
        d.rectangle([2, 2, W - 3, H - 3], outline=(160, 175, 185), width=3)

        out_path = PRINT_DIR / f"card_{tag_id+1:02d}_tag36h11_id{tag_id}.png"
        im.save(out_path, dpi=(300, 300))
        card_imgs.append(im)

    # Compose 4 A4 sheets (2480x3508 @ 300 DPI, 4 cards per page -> 16 cards)
    a4_pages = []
    for p in range(4):
        page = Image.new("RGB", (2480, 3508), (255, 255, 255))
        pd = ImageDraw.Draw(page)
        pd.text((120, 70), f"NEXUS AR — CONJUNTO IMPRIMÍVEL DE CARTÕES APRILTAG (tag36h11) • PÁGINA {p+1}/4", font=f_hdr, fill=(7, 19, 31))
        pd.text((120, 138), "Imprima em escala 100% (A4), papel fosco (evita reflexo). Recorte nas linhas cinza. Vincule no Lobby antes da partida.", font=f_small, fill=(60, 80, 95))
        positions = [(180, 240), (1320, 240), (180, 1840), (1320, 1840)]
        for idx in range(4):
            card = card_imgs[p*4 + idx].resize((980, 1242), Image.NEAREST)
            x, y = positions[idx]
            page.paste(card, (x, y))
            # Corner crop ticks
            for cx, cy in [(x, y), (x+980, y), (x, y+1242), (x+980, y+1242)]:
                pd.line([(cx-22, cy), (cx+22, cy)], fill=(120, 130, 140), width=2)
                pd.line([(cx, cy-22), (cx, cy+22)], fill=(120, 130, 140), width=2)
        page.save(PRINT_DIR / f"NEXUS-AR-Cartoes-A4-Pag{p+1}.png", dpi=(300, 300))
        a4_pages.append(page)

    # Multi-page PDF ready to print
    pdf_path = PRINT_DIR / "NEXUS-AR-Cartoes-AprilTag-A4.pdf"
    a4_pages[0].save(pdf_path, save_all=True, append_images=a4_pages[1:], resolution=300.0)

    # Also copy 1 small preview sheet for offline HTML printing
    html = """<!DOCTYPE html>
<html lang="pt-BR">
<head><meta charset="utf-8"><title>NEXUS AR — Cartões Imprimíveis AprilTag</title>
<style>
body { font-family: sans-serif; background: #07131F; color: #F5F8FC; margin: 24px; }
h1 { color: #FF650D; }
.grid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 16px; }
.card img { width: 100%; border: 2px solid #00E5EF; background: #fff; }
@media print { body { background: #fff; color: #000; margin: 0; } .no-print { display: none; } .grid { grid-template-columns: repeat(2, 1fr); } .card { page-break-inside: avoid; } }
</style></head>
<body>
<div class="no-print">
<h1>NEXUS AR — Cartões AprilTag (tag36h11)</h1>
<p>Imprima o PDF <strong>NEXUS-AR-Cartoes-AprilTag-A4.pdf</strong> em papel fosco (escala 100%) ou clique em Imprimir nesta página. Cada jogador usa um cartão distinto (TAG #01 a #16) vinculado no Lobby.</p>
<button onclick="window.print()" style="padding:10px 20px;background:#FF650D;color:#fff;border:none;font-weight:bold;cursor:pointer;">Imprimir Cartões</button>
</div>
<div class="grid">
""" + "\n".join(
        f'<div class="card"><img src="card_{i+1:02d}_tag36h11_id{i}.png" alt="TAG #{i+1:02d}"></div>'
        for i in range(16)
    ) + "\n</div></body></html>\n"
    (PRINT_DIR / "imprimir_cartoes.html").write_text(html, encoding="utf-8")


if __name__ == "__main__":
    generate_brand_svgs_and_pngs()
    generate_icons()
    generate_avatars()
    generate_printable_cards()
    print("Brand, icons, avatars, and printable AprilTag cards generated successfully!")
