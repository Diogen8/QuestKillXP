# John Dezzer's Adventurer Assistant

Experience and quest helper for WoW Forever. Works on top of Questie.

It shows where your quests are, how much XP they give and how much is left to do.

## Install

1. Download **[JohnDezzerAdventurerAssistant.zip](https://github.com/johndezzer/JohnDezzerAdventurerAssistant/releases/latest/download/JohnDezzerAdventurerAssistant.zip)** and unpack it into `World of Warcraft\_forever_\Interface\AddOns`.
2. Install **[Questie](https://www.curseforge.com/wow/addons/questie/download)** and **[QuestieDB](https://www.curseforge.com/wow/addons/questiedb/files/all?page=1&pageSize=20&gameVersionTypeId=88568&showAlphaFiles=hide)** (the top file, marked Forever) the same way. Without them the XP bar still works; zones, map clicks and mob tooltips stay empty.

On the first login a short tour shows every part. Run it again any time: Esc → Options → AddOns → John Dezzer's Adventurer Assistant → **Show intro again**.

## The tour, step by step

### 1. Welcome

![Welcome](docs/tour/01-welcome.jpg)

What the guide does: where your quests are, how much XP they give, how much is left to do.

### 2. XP bar

![XP bar](docs/tour/02-xp-bar.jpg)

Your XP at a glance, drawn over the game's XP bar:

- Purple: this level's XP.
- Orange: the part from kills.
- Green: ready quests, the XP you get when you hand them in.
- Yellow: tracked quests not done yet.
- Blue: rested bonus.

Hover: XP from mobs and quests for this level, this zone and all time. Right-click: this table. Click: every zone and level you got XP in.

### 3. Quests for you: the button

![Minimap button](docs/tour/03-minimap-button.jpg)

The scroll button by the minimap opens **Quests for you**: zones and dungeons with quests for your level.

### 4. Quests for you: the list

![Quests for you](docs/tour/04-quests-for-you.jpg)

- **Zones** and **Dungeons** tabs at the top; zones and dungeons, lowest level first; your current zone in green.
- Each row: level range, number of quests, how many are already in your log. In the Zones tab also how many of them are elite (skull column) and how many have the eye, in a dungeon or leading to one (eye column).
- Colours: green easy, yellow your level, orange hard, red very hard.
- Hover a zone: its quests in a small table beside the window, the ones in your log on a yellow band.
- Right-click a zone: open it on the world map.
- Untick a row: it moves down to **Hidden zones**. Questie is not affected.
- Capital cities are not listed; their quests go to the zone they send you to.

### 5. A zone's quests

![A zone's quests](docs/tour/05-a-zones-quests.jpg)

Click a zone: its quests open beside the list. "in log" means you already have that quest.

- A **skull** before a quest: an elite (group) quest.
- A small **eye** (the dungeon finder's) before a quest: a dungeon quest, or a quest whose chain leads to a dungeon quest further on.
- A dungeon's list has no signs: its quests are all dungeon quests.
- Hover a quest that is part of a chain: a panel beside the list with the whole chain, each quest's step, your quest on a yellow band, done quests on a green band (as on the quest tracker). It stays while the mouse is on the quest or on the panel; click a quest in it for its description.

### 6. Quest page

![Quest page](docs/tour/06-quest-page.jpg)

Click a quest: its page with objectives, description, rewards and a Wowhead link (Ctrl+C to copy).

### 7. Level range

![Level range](docs/tour/07-level-range.jpg)

The cogwheel opens this box:

- **Levels below**: how far under your level to look.
- **Levels above**: how far over it.
- **Show hidden quests**: bring back quests you hid in Questie.

Only this window uses the range; Questie's level settings don't change it.

### 8. Quests on the map

![Quests on the map](docs/tour/08-quests-on-the-map.jpg)

Click a quest icon on the world map or the minimap, even for a quest you haven't taken: its page opens with objectives, rewards and a Wowhead link. Ctrl-click works everywhere. The quest log also gets a Wowhead button next to the quest title.

### 9. Quest tracker

![Quest tracker](docs/tour/09-quest-tracker.jpg)

- XP of every tracked quest, in a column of its own: green when ready to hand in, yellow when not.
- Totals at the bottom: Ready and In progress.
- Order: unfinished quests first, lowest level on top; ready quests below the green line, dimmed.
- A quest with no objectives ("talk to", "deliver") counts as not done until handed in.

### 10. Mob tooltips

![Mob tooltips](docs/tour/10-mob-tooltips.jpg)

Hover a mob your quest needs:

- **Killed**: kills for this quest so far, and their XP.
- **Left**: kills still needed, and the XP they'll bring.
- Drop chance from your own kills instead of the database figure, once you have killed the mob for the quest.

### 11. /way

![way](docs/tour/11-way.jpg)

A guide or chat says "the cave is at 57, 55"?

1. Type `/way 57 55` (a note after the numbers is optional).
2. A star appears on the map and minimap.
3. An arrow leads you there, with the distance.

Right-click a star to remove it, `/way clear` removes all. The arrow also follows the pin you set on the game's map. The star goes away once you reach it; marks last until logout.

### 12. Settings

![Settings](docs/tour/12-settings.jpg)

Esc → Options → AddOns → John Dezzer's Adventurer Assistant:

- Turn each part on or off.
- **Show intro again**: this tour. **Screenshot the intro**: the tour with a screenshot of every step.
- **Needed addons**: whether Questie and QuestieDB are on.

## Mail

Sending cloth or ore to an alt means dragging stacks into the letter one by one, slot after slot. Two shortcuts on the Send Mail tab:

- **Ctrl + left-click** an item in your bags: it goes straight into the first free slot of the letter. No dragging. If the Inbox tab is open, it switches to Send Mail.
- **Max** (under the attachments, next to "Send Money"): put one stack in, press Max, and every other stack of the same item follows until the slots are full. Bound items are skipped.

## Requirements

- WoW Forever.
- Questie and QuestieDB.
- Addon errors are printed in chat, so nothing fails silently.
