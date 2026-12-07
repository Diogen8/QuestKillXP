# Changelog

## Unreleased

- Tour: a Bags step (prices, total, sections).
- Tour pictures (docs/tour) cut around the part each step shows, without the tour's card, arrow or dimming.
- Author tools: the screenshot run notes where each step's part is (tools/crop_tour.py cuts the shots, tools/gallery_cards.py makes the CurseForge gallery); its button shows only with the author's own JohnDezzerDev addon.

## 0.3.0

- Bags: each item's vendor price (whole stack) on a strip under its cell; the bag's bottom line shows the total and what Scrap will sell for.
- Combined Backpack shows the items sorted, without moving them: gear, consumables, crafting, recipes, other, quest items, Scrap's items, each section in whole columns of its own inside one coloured frame, most valuable first. The reagent bag opens with it and shows inside: its items in their sections, its empty slots in Crafting. Empty slots are shared by section size. Prices hide on items the bag search dims. Rows are full from the top; the bag grows a row rather than mix sections. Waylaid Crates sit in Crafting, in columns of their own. The search box is taller; the hearthstone sits left of it, as tall as it, without a price.
- Options: a checkbox to turn the bags' sorting off (thanks, Diogen8).
- Options page: the needed addons (Questie, QuestieDB) and whether each is on at the top; a card with an in-game picture for each part, click to turn it on or off.
- Quest tracker: ready quests always move a row down for the "In progress" row.
- Quest XP: the game's own number first for quests in your log (Forever's XP differs from Questie's table).
- Quest log: the quest's chain beside the log; the current quest on a dark, gold-lined strip.
- Chat line naming the addon when the game blocks an addon action.

## 0.2.5

- README: logo, a short list of what the addon does, credits and the MIT license.
- The addon's author, license and website in its .toc.

## 0.2.4

- Intro tour in 14 steps: new steps **Quest chains** and **Mail**; Quests for you and a zone's quests show the tabs, columns, zone hover and signs.
- Quest tracker: the skull (elite) and the eye (dungeon, or a chain that leads to one) before the XP of tracked quests.
- README: the tour with new screenshots.

## 0.2.3

- Dungeons tab: no elite and eye columns, no signs in a dungeon's lists (all its quests are dungeon quests).

## 0.2.2

- One sign for dungeons: the eye, for a dungeon quest or a quest whose chain leads to one, as big as the elite skull.
- Zone table: elite and eye count columns; Zones / Dungeons as tab buttons.
- Hover a zone: its quests in a small table beside the window.
- The quest list and the chain panel in the zone table's rows and grid; icons the row's height.
- Chain panel: a short header ("Leads to <dungeon>"), "in log" in words.
- Mail: Ctrl + left-click a bag item into the letter; **Max** sends every other stack of the same item.

## 0.2.1

- Chain panel: your quest on a yellow band, done quests on a green band.
- Zone tooltip: quests in your log on a yellow band.
- The eye marks a chain that leads to a dungeon.

## 0.2.0

- Quest chains: hover a quest for a panel with its whole chain and each quest's step; click a quest there for its page.
- Elite (group) quests get a skull, dungeon quests a dungeon sign.
- Renamed from QuestKillXP to John Dezzer's Adventurer Assistant.

## 0.1.0

First public release.

- XP bar split into this level's XP, kill XP, ready quests, tracked quests and rested bonus; hover for a table by level, zone and all time.
- Quests for you: zones and dungeons with quests for your level, each zone's quest list, quest pages with objectives, description, rewards and a Wowhead link.
- Click a Questie quest icon on the world map or minimap to open that quest's page, even before you take it.
- Quest tracker: XP of every tracked quest, Ready / In progress totals, unfinished quests first; drag the corner grip to change its height.
- Mob tooltips: kills done and left for your quests, with their XP.
- `/way x y`: a map star and an arrow with the distance.
- Damage table for you and your pet (off by default in Options).
- First-login tour; every part can be switched off in Options.
