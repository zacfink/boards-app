"""Boards icon: white "B." over a soft grid of pastel board cards -> Boards.icns (PIL + iconutil; iconutil needs the sandbox off)."""
import random, subprocess, tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle((100, 100, 924, 924), 185, fill=(176, 188, 236))  # macOS squircle-ish body
pastels = [(255, 214, 214), (255, 236, 196), (214, 240, 214), (206, 228, 255), (232, 216, 255), (255, 222, 240)]
random.seed(4)
cards = Image.new("RGBA", (S, S), (0, 0, 0, 0)); c = ImageDraw.Draw(cards)
n, gap, x0 = 4, 22, 165
w = (694 - gap * (n - 1)) / n
for i in range(n):
    for j in range(n):
        x, y = x0 + i * (w + gap), x0 + j * (w + gap)
        c.rounded_rectangle((x, y, x + w, y + w), 26, fill=random.choice(pastels) + (255,))
        for k in range(3):  # scribble lines = tiny board content
            ly = y + 40 + k * 38
            c.rounded_rectangle((x + 28, ly, x + 28 + random.uniform(.3, .75) * (w - 56), ly + 12), 6, fill=(120, 130, 170, 110))
img.alpha_composite(cards)
veil = Image.new("RGBA", (S, S)); ImageDraw.Draw(veil).rounded_rectangle((100, 100, 924, 924), 185, fill=(60, 70, 130, 55))
img.alpha_composite(veil)  # soften so the letter pops
font = ImageFont.truetype("/System/Library/Fonts/SFNSRounded.ttf" if Path("/System/Library/Fonts/SFNSRounded.ttf").exists() else "/System/Library/Fonts/Helvetica.ttc", 560)
try: font.set_variation_by_name("Bold")
except Exception: pass
shadow = Image.new("RGBA", (S, S)); sd = ImageDraw.Draw(shadow)
sd.text((470, 530), "B", font=font, anchor="mm", fill=(30, 30, 70, 150))
sd.ellipse((680, 645, 780, 745), fill=(30, 30, 70, 150))
img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(18)), (0, 8))
d = ImageDraw.Draw(img)
d.text((470, 530), "B", font=font, anchor="mm", fill="white")
d.ellipse((680, 645, 780, 745), fill="white")

iconset = Path(tempfile.mkdtemp()) / "Boards.iconset"; iconset.mkdir()
for s in (16, 32, 128, 256, 512):
    img.resize((s, s), Image.LANCZOS).save(iconset / f"icon_{s}x{s}.png")
    img.resize((s * 2, s * 2), Image.LANCZOS).save(iconset / f"icon_{s}x{s}@2x.png")
img.save("icon.png")
subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", "Boards.icns"], check=True)
