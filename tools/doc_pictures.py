"""The tour pictures for README and CurseForge, all one size: 1600x900.

User, 2026-12-07: every picture as wide as the others, and no scraps cut
from who knows where. So each one is the part that matters (BOXES, else the
lit rect from the photo notes) with the real screen around it, widened to
16:9 so the part fills at most FILL of it, never less than MIN of the shot.
Run after tools/crop_tour.py: python tools/doc_pictures.py
"""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import crop_tour  # noqa: E402

ROOT = os.path.dirname(HERE)
TOUR = os.path.join(ROOT, "docs", "tour")
W, H = 1600, 900
FILL = 0.85
MIN_W = 1000          # of a 2560-wide shot: enough of the screen to see where it is

# Pixel boxes on the 2560x1440 shots of this run.
BOXES = {
    2: (556, 1072, 1986, 1384),   # the XP table and the whole bar under it
    3: (2265, 0, 2560, 345),      # the minimap with its buttons
    5: (1008, 378, 1902, 830),    # the zone list's top and the zone's quests
    6: (1560, 378, 2335, 985),    # the zone's quests and the chain beside them
    7: (1556, 372, 1956, 1058),   # the zone's quests and the page the click opened
}
RING = {3: (2321, 277, 30)}       # the quests button on the minimap
UNION = {8: 4}
FRAME = {8}                       # the lit part framed in gold, the rest is context                    # the level popup together with the window it belongs to


def note_box(img, note):
    sx, sy = img.width / note["w"], img.height / note["h"]
    return (note["l"] * sx, (note["h"] - note["t"]) * sy,
            note["r"] * sx, (note["h"] - note["b"]) * sy)


def frame(img, box):
    k = img.width / 2560
    x1, y1, x2, y2 = box
    bw, bh = x2 - x1, y2 - y1
    w = max(bw / FILL, bh / FILL * W / H, MIN_W * k)
    w = min(w, img.width, img.height * W / H)
    h = w * H / W
    cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    l = min(max(0, cx - w / 2), img.width - w)
    t = min(max(0, cy - h / 2), img.height - h)
    return (int(l), int(t), int(l + w), int(t + h))


def main():
    notes = {n["step"]: n for n in crop_tour.photos()}
    names = {f[:2]: f for f in os.listdir(TOUR) if f.endswith(".jpg")}
    for step, n in sorted(notes.items()):
        name = names.get("%02d" % step)
        shot = crop_tour.find_shot(n["when"])
        if not name or not shot or step in (1, 4, 14):   # welcome, mail: only the tour card; 4: same as 5
            continue
        img = Image.open(shot).convert("RGB")
        k = img.width / 2560
        if step in BOXES:
            box = tuple(v * k for v in BOXES[step])
        else:
            box = note_box(img, n)
        if step in FRAME:
            x1, y1, x2, y2 = box
            p = 6 * k
            ImageDraw.Draw(img).rectangle((x1 - p, y1 - p, x2 + p, y2 + p), outline=(255, 209, 0), width=max(2, int(3 * k)))
        if step in UNION and notes.get(UNION[step]):
            o = note_box(img, notes[UNION[step]])
            box = (min(box[0], o[0]), min(box[1], o[1]), max(box[2], o[2]), max(box[3], o[3]))
        if step in RING:
            x, y, r = (v * k for v in RING[step])
            ImageDraw.Draw(img).ellipse((x - r, y - r, x + r, y + r), outline=(255, 209, 0), width=max(2, int(3 * k)))
        out = img.crop(frame(img, box)).resize((W, H), Image.LANCZOS)
        out.save(os.path.join(TOUR, name), quality=90)
        print(name)


if __name__ == "__main__":
    main()
