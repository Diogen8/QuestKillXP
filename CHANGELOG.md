# Changelog

## 0.4.1

- Bags: the windows can be dragged by the title bar anywhere on screen and stay where you leave them; the bag settings menu opens with a right click.
- Bags: always the Combined Backpack, turned back on at login if the bags were split.
- Bags: **Bags by price** (sections and sorting) turned back on once for everyone who had it off; it stays on by default.
- Combined Backpack and the bank views: sections keep their coloured frame, no fill behind them.
- Combined Backpack: the bags' total in the money line's row, on its left.
- Bags, bank and guild bank views: the quest log's background picture instead of black, and no margins: each section's frame right under the one above, each price strip right under its item and the next row right under the strip.
- Combined Backpack, rows: ammo and soul shards, which have no price, get no price strip and no room for one.
- Auction house, Sell tab: dumps are now only the few cheapest auctions (a quarter of them at most) with a gap of 30% or more up to the next price; many at a low price are the market, not dumps, however dear the rest. Under 4 auctions nothing counts as a dump.
- Auction house, Sell tab: with one group only (stacks, or gear with only exact ones or only other variants) the **On sale now** and **Price history** panels are half as tall, the one group alone in them.
- Auction house, Sell tab: the price put in for you is one step under the median, as the **Median** button (gear: of the exact ones, else of the other variants), once all the auctions are in; change it and yours stays.
- Market moves: only days of a full Auctionator scan count; days with only a few searches (they see a few auctions) are left out, so items no longer show up with made-up supply jumps.

## 0.4.0

- Auction house, Sell tab, gear: the auctions exactly like yours (same suffix and item level) at the top, a gold line, then the other variants. The price put in for you is the cheapest exact one that is not a dump.
- Auction house, Sell tab, gear and stacks: a panel right of the window with how many are on sale, the lowest price and the median in coins, one under another (gear: the exact ones, then the other variants; stacks: per item). The median of each group is of its own prices, however few (of two, halfway between them). Auctions 30% or more under the median show in red as dumps, and the lowest is counted from the first one above them. Under each group, for that group alone: your price against its lowest, in red when it is 10% or more under it, and two buttons that put a price in: **Min**, one copper under that lowest (the same price when the lowest auction is yours), and **Median**, one copper under the median (one silver where the auction house takes whole silver only).
- Auction house, Sell tab: price history. Every full look at an item is kept for the realm and faction, with no expiry (a look within an hour of the last one replaces it): for each group (gear: exact and other variants) the count, the lowest normal price and the median. A chart right of the panel shows them over time, the lowest and the median as lines and the count as bars; over a point, a tooltip with its date and numbers. Right of the plot its scale, marked max and min (the highest and lowest price of all the looks, the most on sale); under it the first and last look's dates, a single look's under its point. Both panels are windows like the auction house's own, edge to edge with it: its metal frame with a title bar (**On sale now**, **Price history** with how many looks), the numbers and the chart inside on the background and inset border of its lists, opaque, so nameplates no longer show through. Both panels are as tall as the auction house window, and the chart twice as wide as before, its price plots filling the height. For gear the two groups split the height alike in both panels, each group's numbers level with its chart and spread over its half (at most 12 pixels more between rows), a thin gold line between them.
- Market moves from Auctionator's price history (optional): the last 2 scanned days are set against up to 7 before them (an item needs 2 or more of those, 4 scanned days in all); a day's price is the highest of its lowest buyouts (a cheap lot bought soon does not set it), and days count by how many were on sale. Price up and supply down reads as demand rising, price down and supply up as demand falling. In the bags, an item whose price moved by 25% or more gets a green or red arrow in its slot's corner, and item tooltips say how much the price and the supply moved. After an Auctionator scan a chat line says how many items rose and fell; **/market** or the **Market** button under the auction house window, on the right, or a coins button on the minimap opens the list of them, whether you have them or not (items worth 10 silver or more with 3 or more on sale). The window and the button look like the auction house's own: its frame, the list on its background with sortable column heads and striped rows, prices in coin columns, Rising and Falling as tabs, the Market button as one of its tabs. Auctionator is listed with the other addons in the options.
- Quests for you, a zone's quests (and its hover preview, as wide as its longest quest) and the quest chain panel: the game's own window frame with its title bar (the title and buttons in it) and the quest log's background picture, both from the game's files.
- The quest XP panel, its stats and the zone settings on the same background and inset border as the auction house lists, opaque.
- Quests for you, a zone's quests, the zone preview and the quest chain panel: no cell lines in their tables, the rows kept apart by stripes.
- Quests for you: each column as wide as its widest text (the names take what the title bar needs beyond that). A zone's quests and the quest chain panel as wide as their longest quest, "in log" right after it.
- Quests for you, a zone's quests, the zone preview, the quest chain panel, the quest XP panel and the Experience table in the game's standard fonts, no smaller ones; their rows and widths grown to fit.
- Coins: the same gap between the gold amount and its icon as for silver and copper.
- XP bar: a pulsing green arrow on its right end when your XP and the ready tracked quests (the green) make the level; over it, how much they give and the level needs.
- Bags: opaque, the quest tracker no longer shows through them.
- Combined Backpack: Bag, Bank and Guild bank tabs on its left side. The bank and the guild bank as at your last visit to each, every item with its vendor price; **All** shows bag, bank and guild bank together in the bag's sections.
- A quest's details opened from a zone's quest list show right of that list; from the quest chain panel, under the panel. They move with the window when it is dragged, and close with that list or when another zone is opened.
- Quests for you: a zone's hover preview and its clicked quest list never show together: a click shuts the preview; resting the mouse on another zone shuts the list and previews that zone.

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
