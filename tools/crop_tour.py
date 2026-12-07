"""Cut the tour screenshots around the thing each step shows (docs/tour/NN-*.jpg).

In the game: Options > this addon > "Screenshot the intro" (author only, with
the JohnDezzerDev addon), then /reload so the game writes its saved variables.
The photo run notes, for every shot, where the step's lit part was
(QuestKillXPGlobal.photos); this script finds each shot in the Screenshots
folder by its time and cuts it so that part fills about 70% of the picture.

Run: python tools/crop_tour.py
"""
import datetime
import glob
import os
import re
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
WOW = os.path.normpath(os.path.join(ROOT, "..", "..", ".."))
SHOTS = os.path.join(WOW, "Screenshots")
OUT = os.path.join(ROOT, "docs", "tour")
FILL = 0.70               # the shown part's share of the picture
MIN_W, MIN_H = 560, 315   # a small thing (the minimap button) still gets a little around it

# Step title -> file name; the second "Quests for you" is the window itself.
NAMES = {
    "John Dezzer's Adventurer Assistant": "welcome",
    "XP bar": "xp-bar",
    "A zone's quests": "a-zones-quests",
    "Quest chains": "quest-chains",
    "Quest page": "quest-page",
    "Level range": "level-range",
    "Quests on the map": "quests-on-the-map",
    "Quest tracker": "quest-tracker",
    "Mob tooltips": "mob-tooltips",
    "/way": "way",
    "Bags": "bags",
    "Mail": "mail",
    "Settings": "settings",
}


# ---------------------------------------------------------------- saved variables
def parse_lua(text):
    """A small reader for the game's SavedVariables tables."""
    pos = 0

    def skip():
        nonlocal pos
        while pos < len(text):
            if text[pos].isspace() or text[pos] == ",":
                pos += 1
            elif text.startswith("--", pos):
                nl = text.find("\n", pos)
                pos = len(text) if nl < 0 else nl + 1
            else:
                break

    def value():
        nonlocal pos
        skip()
        c = text[pos]
        if c == "{":
            pos += 1
            arr, obj = [], {}
            while True:
                skip()
                if text[pos] == "}":
                    pos += 1
                    return obj if obj else arr
                if text[pos] == "[":
                    pos += 1
                    k = value()
                    skip()
                    assert text[pos] == "]"
                    pos += 1
                    skip()
                    assert text[pos] == "="
                    pos += 1
                    obj[k] = value()
                else:
                    arr.append(value())
                    obj[len(arr)] = arr[-1]
        if c == '"':
            pos += 1
            out = []
            while text[pos] != '"':
                if text[pos] == "\\":
                    pos += 1
                    out.append({"n": "\n", "t": "\t"}.get(text[pos], text[pos]))
                else:
                    out.append(text[pos])
                pos += 1
            pos += 1
            return "".join(out)
        m = re.compile(r"-?\d+(\.\d+)?([eE][-+]?\d+)?").match(text, pos)
        if m:
            pos = m.end()
            return float(m.group()) if (m.group(1) or m.group(2)) else int(m.group())
        for word, v in (("true", True), ("false", False), ("nil", None)):
            if text.startswith(word, pos):
                pos += len(word)
                return v
        raise ValueError("can't read at %d: %r" % (pos, text[pos:pos + 40]))

    result = {}
    for m in re.finditer(r"^(\w+)\s*=\s*", text, re.M):
        pos = m.end()
        result[m.group(1)] = value()
    return result


def photos():
    files = glob.glob(os.path.join(WOW, "WTF", "Account", "*", "SavedVariables",
                                   "JohnDezzerAdventurerAssistant.lua"))
    files.sort(key=os.path.getmtime, reverse=True)
    for f in files:
        g = parse_lua(open(f, encoding="utf-8", errors="replace").read()).get("QuestKillXPGlobal") or {}
        p = g.get("photos")
        if p:
            return p.values() if isinstance(p, dict) else p
    sys.exit("No photo notes yet: run \"Screenshot the intro\" in the game, then /reload.")


# ---------------------------------------------------------------- shots
def find_shot(when):
    t = datetime.datetime.strptime(when, "%m%d%y_%H%M%S")
    for d in (0, 1, -1, 2, 3):
        name = "WoWScrnShot_" + (t + datetime.timedelta(seconds=d)).strftime("%m%d%y_%H%M%S")
        for ext in (".jpg", ".png", ".tga"):
            p = os.path.join(SHOTS, name + ext)
            if os.path.exists(p):
                return p


def cut(img, n):
    W, H = img.size
    sx, sy = W / n["w"], H / n["h"]
    x1, x2 = n["l"] * sx, n["r"] * sx
    y1, y2 = (n["h"] - n["t"]) * sy, (n["h"] - n["b"]) * sy
    cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    w = max((x2 - x1) / FILL, MIN_W)
    h = max((y2 - y1) / FILL, MIN_H)
    w, h = min(w, W), min(h, H)
    l = min(max(0, cx - w / 2), W - w)
    t = min(max(0, cy - h / 2), H - h)
    return img.crop((round(l), round(t), round(l + w), round(t + h)))


def main():
    seen_qfy = False
    done = []
    for n in photos():
        title = n.get("title", "")
        if title == "Quests for you":
            name = "quests-for-you" if seen_qfy else "minimap-button"
            seen_qfy = True
        else:
            name = NAMES.get(title) or re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
        shot = find_shot(n["when"])
        if not shot:
            print("no screenshot for", n["when"], title)
            continue
        out = os.path.join(OUT, "%02d-%s.jpg" % (n["step"], name))
        pic = cut(Image.open(shot).convert("RGB"), n)
        pic.save(out, quality=92)
        done.append(out)
        print(os.path.basename(out), pic.size, "<-", os.path.basename(shot))
    # Pictures of an older numbering that this run did not make again.
    for old in glob.glob(os.path.join(OUT, "*.jpg")):
        if old not in done:
            print("old, not made by this run:", os.path.basename(old))


if __name__ == "__main__":
    main()
