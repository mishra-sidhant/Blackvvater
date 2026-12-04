"""Make the matched-shot figure from native frames and uncapped benchmark summaries."""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def font(size, bold=False):
    for family in (("segoeuib.ttf", "DejaVuSans-Bold.ttf") if bold else ("segoeui.ttf", "DejaVuSans.ttf")):
        try:
            return ImageFont.truetype(family, size)
        except OSError:
            continue
    return ImageFont.load_default(size=size)


def main():
    root = Path(__file__).resolve().parents[1]
    media = root / "docs" / "media"
    old = json.loads((root/"tests/radeon-1080p.json").read_text())["summary"]["old"]
    current = json.loads((root/"tests/radeon-release.json").read_text())
    old_full = old["active"]["wall_ms"]["p50"]
    old_cost = old["core"]["wall_ms"]["p50"]-old["terrain"]["wall_ms"]["p50"]
    new_full = current["wall_ms"]["active"]["p50"]
    canvas = Image.new("RGB", (1920, 1028), "#121915")
    draw = ImageDraw.Draw(canvas)
    light, muted, green = "#f2f3e7", "#c3cabf", "#bce398"
    draw.text((32, 16), "Blackvvater", font=font(38, True), fill=light)
    draw.text((1888, 31), "Godot 4.7.2   /   Ryzen 9 9950X3D integrated Radeon   /   Native 1920 × 1080",
              font=font(22), fill=muted, anchor="ra")
    for x, title, timing, src in ((32,"Original",old_full,"radeon-before.png"),
                                   (970,"Release candidate",new_full,"radeon-release.png")):
        draw.text((x, 87), title, font=font(29, True), fill=light)
        draw.text((x+918, 92), f"{timing:.2f} ms  ·  median whole frame", font=font(23),
                  fill=green if x>32 else muted, anchor="ra")
        with Image.open(media/src) as shot:
            assert shot.size == (1920,1080)
            canvas.paste(shot.resize((918,516),Image.Resampling.LANCZOS),(x,139))
            for offset, label, box in ((0,"Wet clay and tread",(104,542,556,763)),
                                        (466,"Reflected canopy",(1430,445,1882,666))):
                draw.text((x+offset,676),label,font=font(22),fill=muted)
                canvas.paste(shot.crop(box),(x+offset,710))
    draw.line((32,954,1888,954), fill="#4b554a", width=2)
    draw.text((32,972),f"Portable mud    +{old_cost:.2f} ms to +{current['portable_increment_ms']:.2f} ms over static ground",
              font=font(24,True),fill=green)
    draw.text((1888,977),"Same camera and inputs   ·   Native detail crops   ·   Timed separately from capture",
              font=font(19),fill=muted,anchor="ra")
    canvas.save(media/"release-comparison.jpg",quality=92,subsampling=0)


if __name__ == "__main__":
    main()
