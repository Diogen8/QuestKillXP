"""Pictures for the options page cards (Media/Options/*.tga, 512x256).

Each one is a crop of a real in-game screenshot (docs/tour, or a shot from
the game's Screenshots folder), fitted into a dark 2:1 frame.
Run: python tools/build_option_pics.py
"""
import os
from PIL import Image, ImageDraw, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
# Full screenshots the card pictures are cut from (docs/tour holds cut ones).
TOUR = os.path.join(ROOT, "docs", "options")
SHOTS = os.path.normpath(os.path.join(ROOT, "..", "..", "..", "Screenshots"))
OUT = os.path.join(ROOT, "Media", "Options")
W, H = 512, 256
K = W / 256  # sizes below were laid out for 256x128
BG = (12, 10, 8)


def crop(path, box, bright=1.0):
    im = Image.open(path).convert("RGB").crop(box)
    if bright != 1.0:
        im = ImageEnhance.Brightness(im).enhance(bright)
    return im


def fit(im, w, h):
    s = min(w / im.width, h / im.height)
    return im.resize((max(1, int(round(im.width * s))), max(1, int(round(im.height * s)))), Image.LANCZOS)


def frame(im):
    out = Image.new("RGB", (W, H), BG)
    im = fit(im, W - 8 * K, H - 8 * K)
    out.paste(im, ((W - im.width) // 2, (H - im.height) // 2))
    return out


def save(name, im):
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, name + ".tga"), compression="tga_rle")
    print(name, im.size)


def tour(n):
    return os.path.join(TOUR, n)


def main():
    t10 = tour("10-quest-tracker.jpg")
    t11 = tour("11-mob-tooltips.jpg")
    t02 = tour("02-xp-bar.jpg")
    bags = os.path.join(ROOT, "docs", "options", "bags.webp")

    save("damage", frame(crop(t10, (12, 32, 345, 200), 1.5)))
    # Kill XP bar: its table (Mobs / Quests) over the bar's end with +ready +tracked.
    tbl = fit(crop(t02, (1078, 1075, 1470, 1185), 1.3), W - 8 * K, 82 * K)
    bar = fit(crop(t02, (1300, 1352, 1995, 1382), 1.3), W - 8 * K, 34 * K)
    im = Image.new("RGB", (W, H), BG)
    im.paste(tbl, ((W - tbl.width) // 2, int(4 * K)))
    im.paste(bar, ((W - bar.width) // 2, int(H - bar.height - 4 * K)))
    save("killbar", im)
    save("tooltip", frame(crop(t11, (1168, 495, 1392, 658))))
    save("order", frame(crop(t10, (2010, 690, 2435, 945))))
    save("xpcol", frame(crop(t10, (2010, 390, 2435, 600))))

    # Mouse-over: the game's own tracker, then ours under the mouse.
    plain = fit(crop(t11, (2110, 425, 2435, 600), 1.6), 116 * K, 116 * K)
    ours = fit(crop(t10, (2010, 425, 2435, 600)), 124 * K, 116 * K)
    im = Image.new("RGB", (W, H), BG)
    im.paste(plain, (int(2 * K), (H - plain.height) // 2))
    im.paste(ours, (int(W - ours.width - 2 * K), (H - ours.height) // 2))
    d = ImageDraw.Draw(im)
    x = plain.width + 4 * K
    d.polygon([(x, 56 * K), (x + 8 * K, 64 * K), (x, 72 * K)], fill=(255, 210, 0))
    save("hover", im)

    # Resize grip: the tracker's corner, the grip ringed.
    g = crop(t10, (2240, 990, 2440, 1075))
    im = frame(g)
    s = min((W - 8 * K) / g.width, (H - 8 * K) / g.height)
    ox = (W - round(g.width * s)) // 2
    oy = (H - round(g.height * s)) // 2
    cx, cy = ox + (2420 - 2240) * s, oy + (1055 - 990) * s
    r = 14 * K
    ImageDraw.Draw(im).ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 210, 0), width=int(2 * K))
    save("grip", im)

    # Bags (the user's shot, docs/options/bags.webp): sections with prices
    # on the slots, over the bottom line with the total.
    top = crop(bags, (388, 262, 942, 478))
    tot = crop(bags, (392, 776, 942, 802))
    top = fit(top, W - 8 * K, H - 8 * K - 40)
    tot = fit(tot, top.width, 40)
    im = Image.new("RGB", (W, H), BG)
    x = (W - top.width) // 2
    y = (H - top.height - tot.height - 4) // 2
    im.paste(top, (x, y))
    im.paste(tot, (x, y + top.height + 4))
    save("bags", im)


if __name__ == "__main__":
    main()
