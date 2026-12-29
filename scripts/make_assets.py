from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
source = Image.open(ROOT / "design/app_icon_source.png").convert("RGBA")

# Icona TV quadrata ad alta risoluzione, senza ritaglio del simbolo.
icon = source.resize((512, 512), Image.Resampling.LANCZOS)
mask = Image.new("L", (512, 512), 0)
ImageDraw.Draw(mask).rounded_rectangle((10, 10, 502, 502), radius=104, fill=255)
icon.putalpha(mask)
icon_dir = ROOT / "app/src/main/res/mipmap-xxxhdpi"
icon_dir.mkdir(parents=True, exist_ok=True)
icon.save(icon_dir / "ic_launcher.png", optimize=True)

# Banner richiesto da Google Play/Android TV: 320x180 con nome leggibile, nello stile «Ora blu» dell'app
# (cielo della sera, filo di lampadine, carattere dei titoli). Disegnato quattro volte più grande e ridotto.
banner_dir = ROOT / "app/src/main/res/drawable-xhdpi"
banner_dir.mkdir(parents=True, exist_ok=True)
Z = 4
banner = Image.new("RGB", (320 * Z, 180 * Z))
draw = ImageDraw.Draw(banner)
for y in range(180 * Z):
    t = y / (180 * Z - 1)
    draw.line((0, y, 320 * Z, y), fill=tuple(round(a + (b - a) * t) for a, b in zip((9, 15, 38), (32, 45, 98))))
sag = lambda x: 9 * Z + 15 * Z * (1 - (2 * x / (320 * Z) - 1) ** 2)
draw.line([(x, sag(x)) for x in range(0, 320 * Z + 1, Z)], fill="#4F5F9C", width=Z)
glow = Image.new("RGB", banner.size)
bulbs = [((22 + 46 * i) * Z, light) for i, light in enumerate(("#BFA2FF", "#FFC145", "#5FDDB4", "#78C2FF", "#FF8DB8", "#BFA2FF", "#FFC145"))]
for x, light in bulbs:
    ImageDraw.Draw(glow).ellipse((x - 8 * Z, sag(x) - 4 * Z, x + 8 * Z, sag(x) + 12 * Z), fill=light)
banner = ImageChops.screen(banner, glow.filter(ImageFilter.GaussianBlur(5 * Z)).point(lambda v: v * 6 // 10))
draw = ImageDraw.Draw(banner)
for x, light in bulbs:
    draw.ellipse((x - 2.6 * Z, sag(x) + 1.2 * Z, x + 2.6 * Z, sag(x) + 6.4 * Z), fill=light)
mini = source.resize((112 * Z, 112 * Z), Image.Resampling.LANCZOS)
round_mask = Image.new("L", mini.size, 0)
ImageDraw.Draw(round_mask).rounded_rectangle((2 * Z, 2 * Z, 110 * Z, 110 * Z), radius=20 * Z, fill=255)
banner.paste(mini.convert("RGB"), (18 * Z, 46 * Z), round_mask)
title = ImageFont.truetype(str(ROOT / "app/src/main/res/font/dynapuff.ttf"), 32 * Z)
draw.text((144 * Z, 100 * Z), "FotoFesta", font=title, fill="#FFF9F0", anchor="ls")
draw.text((144 * Z, 135 * Z), "TV", font=title, fill="#78C2FF", anchor="ls")
banner.resize((320, 180), Image.Resampling.LANCZOS).save(banner_dir / "tv_banner.png", optimize=True)

# Le immagini generate arrivano come PNG; JPEG riduce l'APK senza differenze visibili sul TV.
demo_dir = ROOT / "app/src/main/res/drawable-nodpi"
for name in ("demo_coast", "demo_picnic", "demo_mountains", "demo_birthday"):
    demo = Image.open(ROOT / f"design/{name}.png").convert("RGB")
    demo.save(demo_dir / f"{name}.jpg", format="JPEG", quality=90, optimize=True, progressive=True)
