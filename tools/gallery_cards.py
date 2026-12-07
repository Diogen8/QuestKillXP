"""CurseForge gallery cards, 1600x900 (CurseForge/gallery/NN-*.jpg).

Each card: the step's own screenshot, blurred and darkened, as the backdrop;
on the left the feature's name, one line on what it gives and a few points;
on the right (or under the title) the part of that shot that matters, sharp.
Run after tools/crop_tour.py: python tools/gallery_cards.py
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import crop_tour  # noqa: E402

ROOT = os.path.dirname(HERE)
TOUR = os.path.join(ROOT, "docs", "tour")
OUT = os.path.normpath(os.path.join(ROOT, "..", "..", "..", "CurseForge", "gallery"))
LOGO = os.path.join(ROOT, "docs", "logo.png")
W, H = 1600, 900
FONTS = "C:/Windows/Fonts/"
GOLD = (255, 209, 0)
WHITE = (240, 236, 228)
SOFT = (200, 194, 182)

# step: (cut picture, title, the line under it, points). Steps 1, 3 and 14
# have no picture of their own worth a card (welcome, the minimap button, mail).
CARDS = {
    2: ("02-xp-bar.jpg", "XP bar", "See where your XP comes from.",
        ["Kills, ready quests and quests in progress, each in its colour",
         "Right-click: XP by level, zone and all time",
         "Rested bonus shown on the bar"]),
    5: ("05-a-zones-quests.jpg", "A zone's quests", "Every quest of a zone, before you travel.",
        ["Click a zone: its whole quest list",
         "Elite and dungeon quests marked",
         "\"in log\": quests you already have"]),
    6: ("06-quest-chains.jpg", "Quest chains", "The whole chain, and where it leads.",
        ["Every step of the chain",
         "Steps you have done, in green",
         "The dungeon at its end"]),
    7: ("07-quest-page.jpg", "Quest page", "Any quest, before you take it.",
        ["Objectives, text, rewards and XP",
         "Wowhead link: Ctrl+C to copy",
         "From the list, a chain or the map"]),
    8: ("08-level-range.jpg", "Level range", "Not too easy, not too hard.",
        ["Levels below and above yours",
         "Bring back quests hidden in Questie"]),
    9: ("09-quests-on-the-map.jpg", "Quests on the map", "Click a Questie icon: its page opens.",
        ["On the world map and the minimap",
         "Even quests you haven't taken yet",
         "A Wowhead button in the quest log"]),
    10: ("10-quest-tracker.jpg", "Quest tracker", "Sorted, with the XP of every quest.",
         ["Unfinished quests first, lowest level on top",
          "Ready and In progress totals",
          "Drag the corner to resize"]),
    11: ("11-mob-tooltips.jpg", "Mob tooltips", "How many more to kill, and what it's worth.",
         ["Kills done and left for your quests",
          "The XP they bring",
          "Drop chance from your own kills"]),
    12: ("12-way.jpg", "/way", "Type the coordinates, follow the arrow.",
         ["/way 57 55: a star on the map",
          "An arrow with the distance",
          "/way clear removes it"]),
    13: ("13-bags.jpg", "Bags", "What your bags are worth.",
         ["Vendor price under every slot",
          "The total, and what Scrap will sell",
          "Sections, most valuable first"]),
    15: ("15-settings.jpg", "Settings", "Every part on a card of its own.",
         ["A picture of each part in the game",
          "Click a card to turn it on or off",
          "Whether Questie and QuestieDB are on"]),
}


def font(name, size):
    return ImageFont.truetype(FONTS + name, size)


def cover(img, w, h):
    s = max(w / img.width, h / img.height)
    img = img.resize((int(img.width * s + 0.5), int(img.height * s + 0.5)), Image.LANCZOS)
    l, t = (img.width - w) // 2, (img.height - h) // 2
    return img.crop((l, t, l + w, t + h))


def fit(img, w, h, most=1.6):
    s = min(w / img.width, h / img.height, most)
    return img.resize((int(img.width * s + 0.5), int(img.height * s + 0.5)), Image.LANCZOS)


def wrap(draw, text, f, width):
    words, lines, line = text.split(), [], ""
    for w in words:
        t = (line + " " + w).strip()
        if draw.textlength(t, font=f) <= width:
            line = t
        else:
            lines.append(line)
            line = w
    if line:
        lines.append(line)
    return lines


# Pixel boxes on this run's 2560x1440 shots (user: the quest windows too
# small to read): only the part that tells the story, so it can be shown big.
BOXES = {
    5: (1008, 378, 1902, 830),    # the zone list's top and the zone's quests
    6: (1560, 378, 2335, 985),    # the zone's quests and the chain beside them
    7: (1556, 372, 1956, 1058),   # the zone's quests and the page the click opened
}
TEXT_W = 470                       # the words' column on the left
FREE = (70 + TEXT_W + 50, 60, W - 50, H - 60)   # the room right of it
WIDE = {2, 5}   # pictures wider than tall: under the title, the card's whole width


def picture(step, shot, note):
    img = Image.open(shot).convert("RGB")
    k = img.width / 2560
    if step == 2:
        # XP bar (user: the bar itself didn't show, then: cut off): the table
        # big, and the whole bar under it, end to end.
        tbl = img.crop(tuple(int(v * k) for v in (1073, 1072, 1475, 1322)))
        bar = img.crop(tuple(int(v * k) for v in (556, 1352, 1986, 1384)))
        tbl = tbl.resize((int(tbl.width * 1.6), int(tbl.height * 1.6)), Image.LANCZOS)
        out = Image.new("RGB", (bar.width, tbl.height + 40 + bar.height), (12, 10, 8))
        out.paste(tbl, ((out.width - tbl.width) // 2, 0))
        out.paste(bar, (0, tbl.height + 40))
        return out
    if step in BOXES:
        return img.crop(tuple(int(v * k) for v in BOXES[step]))
    # Else the lit part from the photo notes, with a little room around it.
    sx, sy = img.width / note["w"], img.height / note["h"]
    x1, x2 = note["l"] * sx, note["r"] * sx
    y1, y2 = (note["h"] - note["t"]) * sy, (note["h"] - note["b"]) * sy
    px, py = (x2 - x1) * 0.04 + 10, (y2 - y1) * 0.04 + 10
    return img.crop((int(max(0, x1 - px)), int(max(0, y1 - py)),
                     int(min(img.width, x2 + px)), int(min(img.height, y2 + py))))


def card(shot, pic, title, line, points, wide=False):
    bg = cover(Image.open(shot).convert("RGB"), W, H).filter(ImageFilter.GaussianBlur(10))
    bg = ImageEnhance.Brightness(bg).enhance(0.75)
    # Darker on the left, under the words.
    shade = Image.new("L", (W, H))
    sd = ImageDraw.Draw(shade)
    for x in range(W):
        sd.line([(x, 0), (x, H)], fill=int(190 * max(0.0, 1 - x / 1000)))
    bg = Image.composite(Image.new("RGB", (W, H), (8, 6, 4)), bg, shade)
    d = ImageDraw.Draw(bg)

    # The picture, framed in gold: on the right, or under the title (wide).
    if wide:
        pic = fit(pic, W - 120, H - 290, most=2.0)
        px, py = (W - pic.width) // 2, 240 + (H - 280 - pic.height) // 2
    else:
        # Centred in the room the words leave (user: not pressed to the edge).
        pic = fit(pic, FREE[2] - FREE[0], FREE[3] - FREE[1], most=2.5)
        px = FREE[0] + (FREE[2] - FREE[0] - pic.width) // 2
        py = FREE[1] + (FREE[3] - FREE[1] - pic.height) // 2
    d.rectangle((px - 8, py - 8, px + pic.width + 7, py + pic.height + 7), fill=(10, 8, 6))
    d.rectangle((px - 3, py - 3, px + pic.width + 2, py + pic.height + 2), outline=(196, 156, 60), width=3)
    bg.paste(pic, (px, py))

    if wide:
        return words_top(bg, d, title, line, points)
    # The words on the left.
    left, width = 70, TEXT_W
    logo = Image.open(LOGO).convert("RGB").resize((72, 72), Image.LANCZOS)
    bg.paste(logo, (left, 60))
    d.text((left + 88, 70), "John Dezzer's", font=font("georgia.ttf", 24), fill=SOFT)
    d.text((left + 88, 98), "Adventurer Assistant", font=font("georgiab.ttf", 28), fill=GOLD)
    y = 230
    tf = font("georgiab.ttf", 62)
    for t in wrap(d, title, tf, width):
        d.text((left, y), t, font=tf, fill=GOLD)
        y += 74
    lf = font("georgia.ttf", 34)
    y += 6
    for t in wrap(d, line, lf, width):
        d.text((left, y), t, font=lf, fill=WHITE)
        y += 44
    y += 30
    pf = font("segoeui.ttf", 27)
    for p in points:
        lines = wrap(d, p, pf, width - 34)
        d.ellipse((left + 2, y + 15, left + 12, y + 25), fill=GOLD)
        for t in lines:
            d.text((left + 30, y), t, font=pf, fill=SOFT)
            y += 36
        y += 12
    d.text((left, H - 60), "World of Warcraft  ·  Forever", font=font("georgia.ttf", 22), fill=(150, 140, 120))
    return bg


def words_top(bg, d, title, line, points):
    """For a wide picture: logo, title and line in a band on top, points under them."""
    logo = Image.open(LOGO).convert("RGB").resize((64, 64), Image.LANCZOS)
    bg.paste(logo, (60, 44))
    d.text((140, 44), title, font=font("georgiab.ttf", 56), fill=GOLD)
    tw = d.textlength(title, font=font("georgiab.ttf", 56))
    d.text((140 + tw + 30, 66), line, font=font("georgia.ttf", 32), fill=WHITE)
    x, y = 140, 136
    pf = font("segoeui.ttf", 26)
    for p in points:
        w = 22 + d.textlength(p, font=pf)
        if x > 140 and x + w > W - 60:   # no room left on this row: the next one
            x, y = 140, y + 40
        d.ellipse((x, y + 14, x + 10, y + 24), fill=GOLD)
        d.text((x + 22, y), p, font=pf, fill=SOFT)
        x += w + 48
    d.text((60, H - 34), "John Dezzer's Adventurer Assistant  ·  World of Warcraft Forever",
           font=font("georgia.ttf", 18), fill=(150, 140, 120))
    return bg


def main():
    os.makedirs(OUT, exist_ok=True)
    for old in os.listdir(OUT):     # last run's cards, maybe under other numbers
        if old.endswith(".jpg"):
            os.remove(os.path.join(OUT, old))
    shown = 0
    notes = {n["step"]: n for n in crop_tour.photos()}
    for step, (cut, title, line, points) in sorted(CARDS.items()):
        n = notes.get(step)
        shot = n and crop_tour.find_shot(n["when"])
        if not shot:
            print("skipped", step, cut)
            continue
        # Numbered 01, 02... in the order they are shown on CurseForge.
        shown += 1
        out = os.path.join(OUT, "%02d-%s" % (shown, cut.split("-", 1)[1]))
        card(shot, picture(step, shot, n), title, line, points, wide=step in WIDE).save(out, quality=92)
        print(os.path.basename(out))


if __name__ == "__main__":
    main()
