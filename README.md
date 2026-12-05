<p align="center"><img src="docs/logo.png" width="128" alt="John Dezzer's Adventurer Assistant"></p>

# John Dezzer's Adventurer Assistant

A levelling helper for **WoW Forever**. It shows how much XP your quests and kills are worth, which zones have quests for your level, and how much is left to do. Works on top of [Questie](https://www.curseforge.com/wow/addons/questie).

- **XP bar** split into kill XP, ready quests, tracked quests and rested bonus.
- **Quests for you**: zones and dungeons with quests for your level, and each zone's quest list.
- **Quest pages** with objectives, description, rewards and a Wowhead link, straight from a map icon, even for quests you haven't taken.
- **Quest tracker** with the XP of every quest and totals, unfinished quests first.
- **Mob tooltips**: how many kills are done and left for your quests, and their XP.
- **/way**: a map star and an arrow with the distance.

A short tour opens on the first login. Every part can be switched off.

## Install

**CurseForge app:** search for *John Dezzer's Adventurer Assistant* and click Install. Questie comes with it.

**By hand:**

1. **Code → Download ZIP**.
2. Unpack it into `World of Warcraft\_forever_\Interface\AddOns`.
3. Rename the folder `JohnDezzerAdventurerAssistant-main` to `JohnDezzerAdventurerAssistant` (the game finds the addon by its folder name).
4. Install **Questie** too. Without it only the XP bar works.

## The tour, step by step

### 1. Welcome

![Welcome](docs/tour/01-welcome.jpg)

### 2. XP bar

![XP bar](docs/tour/02-xp-bar.jpg)

Drawn over the game's XP bar:

| Colour | Means |
|---|---|
| Purple | this level's XP |
| Orange | the part from kills |
| Green | ready quests: the XP you get when you hand them in |
| Yellow | tracked quests not done yet |
| Blue | rested bonus |

Hover: XP from mobs and quests for this level, this zone and all time. Click: every zone and level you got XP in.

### 3. Quests for you: the button

![Minimap button](docs/tour/03-minimap-button.jpg)

The scroll button by the minimap opens **Quests for you**.

### 4. Quests for you: the list

![Quests for you](docs/tour/04-quests-for-you.jpg)

- Zones and dungeons, lowest level first; your current zone in green.
- Each row: level range, number of quests, how many are already in your log.
- Colours: green easy, yellow your level, orange hard, red very hard.
- Right-click a zone to open it on the world map.
- Untick a row to move it down to **Hidden zones**. Questie is not affected.
- Capital cities are not listed; their quests go to the zone they send you to.

### 5. A zone's quests

![A zone's quests](docs/tour/05-a-zones-quests.jpg)

Click a zone: its quests open beside the list. "in log" means you already have that quest.

### 6. Quest page

![Quest page](docs/tour/06-quest-page.jpg)

Click a quest: objectives, description, rewards and a Wowhead link (Ctrl+C to copy).

### 7. Level range

![Level range](docs/tour/07-level-range.jpg)

The cogwheel sets how many levels below and above yours to show, and can bring back quests you hid in Questie. Only this window uses the range; Questie's own level settings stay as they are.

### 8. Quests on the map

![Quests on the map](docs/tour/08-quests-on-the-map.jpg)

Click a quest icon on the world map or the minimap, even for a quest you haven't taken: its page opens. Ctrl-click works everywhere. The quest log gets a Wowhead button next to the quest title.

### 9. Quest tracker

![Quest tracker](docs/tour/09-quest-tracker.jpg)

- XP of every tracked quest in its own column: green when ready to hand in, yellow when not.
- Totals at the bottom: **Ready** and **In progress**.
- Unfinished quests first, lowest level on top; ready quests below the green line, dimmed.
- A quest with no objectives ("talk to", "deliver") counts as not done until handed in.
- Drag the grip in the corner to change the tracker's height.

### 10. Mob tooltips

![Mob tooltips](docs/tour/10-mob-tooltips.jpg)

Hover a mob your quest needs:

- **Killed**: kills for this quest so far, and their XP.
- **Left**: kills still needed, and the XP they'll bring.
- Drop chance from your own kills, once you have some, instead of the database figure.

### 11. /way

![way](docs/tour/11-way.jpg)

Type `/way 57 55` (a note after the numbers is optional): a star appears on the map and minimap, and an arrow leads you there with the distance. Right-click a star to remove it; `/way clear` removes all. The arrow also follows the pin you set on the game's map.

### 12. Settings

![Settings](docs/tour/12-settings.jpg)

Esc → Options → AddOns → John Dezzer's Adventurer Assistant:

- Turn each part on or off, including the **Damage table** (you and your pet, off by default).
- **Show intro again** replays the tour.
- **Needed addons** shows whether Questie and QuestieDB are on.

## Requirements

- WoW Forever.
- Questie (with QuestieDB). Without it the XP bar still works; zones, map clicks and mob tooltips stay empty.

Addon errors are printed in chat, so nothing fails silently. Found a bug? [Open an issue](https://github.com/johndezzer/JohnDezzerAdventurerAssistant/issues).

## Upgrading from QuestKillXP

Delete the old `QuestKillXP` folder. To keep your settings, close the game, then in `World of Warcraft\_forever_\WTF\Account\<account>` rename `SavedVariables\QuestKillXP.lua` and each `<realm>\<character>\SavedVariables\QuestKillXP.lua` to `JohnDezzerAdventurerAssistant.lua`.

## Credits

- The [Questie](https://github.com/Questie/Questie) team: quest, mob and XP data come from Questie at run time.
- Quest descriptions are Blizzard's own quest texts, collected with the help of the Spoken addon.

## License

[MIT](LICENSE). Quest texts belong to Blizzard Entertainment.
