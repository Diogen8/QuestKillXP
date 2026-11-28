# John Dezzer Adventurer Guide

Experience and quest helper for WoW Forever. Works on top of Questie.

## What it does

- **XP bar** — your XP, the part from kills, rested, and the XP your quests will give.
- **Quests for you** — zones and dungeons with quests in your level range, each quest one click from its details and Wowhead.
- **Quest details from the map** — click a Questie quest icon, even for a quest you haven't taken: objectives, description, rewards, Wowhead link.
- **Quest tracker** — XP of every tracked quest; unfinished quests on top, lowest level first; ready quests dimmed.
- **Mob tooltips** — how many of this mob you killed for a quest, how many are left, and the XP that brings.
- **/way** — a waypoint star on the map and minimap, with an arrow that leads you there.

![Experience](docs/experience.webp)

## XP bar

- Drawn over the game's XP bar, a little taller, never over the action buttons.
- Purple: this level's XP. Orange: the part from kills. Blue: rested.
- Green: XP of ready quests, received on hand-in. Yellow: XP of tracked quests not done yet.
- Hover: XP from mobs and quests for this level, this zone and all time; what each colour means, the one under the cursor lit.
- Click: every zone and level you got XP in.

## Quests for you

Open it with the scroll button by the minimap.

![Quests for you](docs/quests-for-you.webp)

- Tabs: Zones and Dungeons. Lowest level first; your current zone in green.
- Each row: level range, number of quests, how many are already in your log.
- Cogwheel: levels below and above your own to include. Questie's own level settings don't apply here.
- Click a row: its quests. Click a quest: description, objectives, rewards, Wowhead link.
- Right-click a row: open the zone on the world map.
- Untick a row to dim it and move it to the bottom. Questie is not affected.
- Capital cities are not listed; their quests go to the zone they send you to.

## Quest details

- Click a Questie quest icon on the world map or minimap. Ctrl-click works everywhere.
- A Wowhead button next to the quest title in the quest log.

## Quest tracker

- XP of every tracked quest in a column of its own, level with its title: right of the tracker when there is room there, else left of it. Green when ready to hand in, yellow when not.
- Totals under the tracker: Ready and In progress.
- Order: unfinished quests first, lowest level on top; ready quests below in the same order, dimmed, under a "Ready to turn in" line.
- A quest with no objectives ("talk to", "deliver") counts as not done until handed in.

## Mob tooltips

- Killed: kills of this mob for the quest so far, and their XP.
- Left: kills still needed to finish the objective, and the XP they bring.
- Drop chance from your own kills instead of the database figure, once you have killed the mob for the quest.

## /way

- `/way 57 55 note` — a star at those coordinates in your current zone.
- Right-click a star to remove it. `/way clear` removes all.
- An arrow points to the newest star, or to the pin you set on the game's map. Within 10 yards the mark is reached and removed.
- Marks last until logout.

## Settings

Esc → Options → AddOns → John Dezzer Adventurer Guide.

- Kill XP bar.
- XP of ready quests on the tracker.
- Kills and XP to finish in mob tooltips.
- Tracker order and dimming.
- Reset window position.
- Needed addons: whether Questie and QuestieDB are on.

## Requirements

- Questie and QuestieDB. Without them the bar still works; zones, map clicks and mob tooltips stay empty.
- Addon errors are printed in chat, so nothing fails silently.
