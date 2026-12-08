-- Market moves from Auctionator's price history (user, 2026-12-08).
--  * Bags: an item whose auction price moved by PRICE_MOVE or more gets an
--    arrow in its slot's corner (BagValue.lua calls ns.marketMark), green up,
--    red down.
--  * Item tooltips: one line with that move, e.g. "Demand rising: price
--    +40%, supply -35% in 9 days".
--  * After an Auctionator scan: one chat line with how many items rose and
--    fell; /market opens the list of them, whether you have them or not.
-- What Auctionator keeps (its code, version 358): per item and day, the
-- lowest buyout seen and the quantity on sale (items: a stack of 20 is 20);
-- 21 days by default, only days you scanned. It sees no sales, so demand is
-- read from supply and price: price up and supply down, demand rising; price
-- down and supply up, demand falling; both the same way, no verdict, the
-- numbers only. One cheap auction moves a day's lowest, so the last 2
-- scanned days are averaged and set against up to 7 before them.
-- The history is in Auctionator.Database, not in its public API (that has
-- prices only): every read is guarded, and if Auctionator changes it, all of
-- this stays quiet.
local _, ns = ...

local CALLER = "JohnDezzerAdventurerAssistant"
local PRICE_MOVE = 0.25 -- the X: a price move this big is marked
local SUPPLY_MOVE = 0.20 -- a supply move this big counts as one
local RECENT_DAYS, BASE_DAYS, MIN_BASE = 2, 7, 2
-- 4 days in all, the last 2 against at least 2 before them (user,
-- 2026-12-08: 6 was too long to wait; one day of base let an item in on a
-- single look).
local MIN_DAYS = RECENT_DAYS + MIN_BASE
-- The list leaves out what is too cheap or too rare to mean much.
local LIST_MIN_PRICE = 1000 -- copper: 10 silver
local LIST_MIN_SUPPLY = 3 -- items on sale, on average
local LIST_MAX = 100 -- rows in each list
local NOTICE_EVERY = 300 -- seconds between chat lines

local function Report(step, err)
	if QuestKillXP_ReportError then QuestKillXP_ReportError(step, err) end
end

local function DB()
	local d = Auctionator and Auctionator.Database
	return type(d) == "table" and type(d.db) == "table" and d.db or nil
end

-- ------------------------------------------------------------ the math
local function Avg(list, from, to)
	local sum, n = 0, 0
	for i = from, to do
		local v = list[i]
		if v then
			sum = sum + v
			n = n + 1
		end
	end
	return n > 0 and sum / n or nil
end

-- The prices of days from..to, each day weighed by how many were on sale
-- that day (user, 2026-12-08: one lot must not count as much as 1000); a
-- day with no count weighs 1.
local function WAvg(list, weights, from, to)
	local sum, n = 0, 0
	for i = from, to do
		local v = list[i]
		if v then
			local w = weights[i]
			w = (type(w) == "number" and w > 0) and w or 1
			sum = sum + v * w
			n = n + w
		end
	end
	return n > 0 and sum / n or nil
end

local function Change(now, base)
	if not (now and base and base > 0) then return nil end
	return (now - base) / base
end

-- Only days of a full scan count (user, 2026-12-08: a day with only a few
-- searches, 86 items against some 75,000 on the others, let items in with
-- +1150% supply: a search sees a few auctions). A full-scan day: one with
-- at least FULL_SHARE as many items as the day with the most. Counted once
-- per scan (OnDBUpdate clears it).
local FULL_SHARE = 0.25
local fullDays
local function FullDays()
	if fullDays then return fullDays end
	local db = DB()
	if not db then return {} end
	local count, most = {}, 0
	for _, entry in pairs(db) do
		if type(entry) == "table" and type(entry.h) == "table" then
			for key in pairs(entry.h) do
				local n = (count[key] or 0) + 1
				count[key] = n
				if n > most then most = n end
			end
		end
	end
	fullDays = {}
	for key, n in pairs(count) do
		if n >= most * FULL_SHARE then fullDays[key] = true end
	end
	return fullDays
end

-- entry: Auctionator's { h = { [day] = price }, l = { ... }, a = { ... } },
-- day a number of days kept as a string. nil: too few days.
local function TrendOf(entry)
	if type(entry) ~= "table" or type(entry.h) ~= "table" then return nil end
	local full = FullDays()
	local days = {}
	for key in pairs(entry.h) do
		local d = tonumber(key)
		if d and full[key] then days[#days + 1] = { d = d, key = key } end
	end
	if #days < MIN_DAYS then return nil end
	table.sort(days, function(a, b) return a.d < b.d end)
	local l = type(entry.l) == "table" and entry.l or {}
	local a = type(entry.a) == "table" and entry.a or nil
	local prices, supply = {}, {}
	-- A day's price: the highest of its lowest buyouts (h), not the lowest
	-- (l): one cheap lot, bought soon, sets l for the whole day; h is what
	-- the cheapest stood at after it (user, 2026-12-08: noise).
	for i, day in ipairs(days) do
		prices[i] = entry.h[day.key] or l[day.key]
		supply[i] = a and a[day.key] or false
	end
	local n = #days
	local r1 = n - RECENT_DAYS + 1
	local b1 = math.max(1, r1 - BASE_DAYS)
	local pNow = WAvg(prices, supply, r1, n)
	local dp = Change(pNow, WAvg(prices, supply, b1, r1 - 1))
	if not dp then return nil end
	local sNow = Avg(supply, r1, n)
	local ds = Change(sNow, Avg(supply, b1, r1 - 1))
	local t = { price = dp, supply = ds, now = pNow, supplyNow = sNow, span = days[n].d - days[b1].d }
	if dp >= PRICE_MOVE then
		t.dir = 1
		if ds and ds <= -SUPPLY_MOVE then t.verdict = "Demand rising" end
	elseif dp <= -PRICE_MOVE then
		t.dir = -1
		if ds and ds >= SUPPLY_MOVE then t.verdict = "Demand falling" end
	end
	return t
end

-- Auctionator's keys for an item: gear by suffix ("gr:id:n"), then its id.
-- Its own helper answers at once for a loaded item, later otherwise.
local keyCache = {}
local function KeysFor(link, itemID)
	local basic = itemID and { tostring(itemID) } or {}
	if not link then return basic end
	if keyCache[link] then return keyCache[link] end
	keyCache[link] = basic
	local util = Auctionator and Auctionator.Utilities
	if util and util.DBKeyFromLink then
		pcall(util.DBKeyFromLink, link, function(keys)
			if type(keys) == "table" and keys[1] then keyCache[link] = keys end
		end)
	end
	return keyCache[link]
end

-- Per key, until the next scan; false: none.
local trendCache = {}
local function Trend(link, itemID)
	local db = DB()
	if not db then return nil end
	for _, key in ipairs(KeysFor(link, itemID)) do
		if type(db[key]) == "table" then
			local t = trendCache[key]
			if t == nil then
				local ok, r = pcall(TrendOf, db[key])
				t = ok and r or false
				trendCache[key] = t
			end
			return t or nil
		end
	end
end
ns.marketTrend = Trend

local function Pct(v)
	return ("%+d%%"):format(math.floor(v * 100 + (v >= 0 and 0.5 or -0.5)))
end

local UP, DOWN = { 0.25, 1, 0.25 }, { 1, 0.25, 0.25 }
local function Hex(c)
	return ("%02x%02x%02x"):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
end

local function Line(t)
	local head = t.verdict or (t.dir == 1 and "Price up" or "Price down")
	local s = ("|cff%s%s|r: price %s"):format(Hex(t.dir == 1 and UP or DOWN), head, Pct(t.price))
	if t.supply then s = s .. ", supply " .. Pct(t.supply) end
	if t.span > 0 then s = s .. (" in %d days"):format(t.span) end
	return s
end

-- ------------------------------------------------------------ bags
-- label: BagValue's price label of a slot (its holder frame over the
-- button); t: the slot's item, nil to hide. An arrow drawn with two lines in
-- the slot's top right corner, on a dark square.
local ARROW_W, ARROW_H = 14, 12
local function Arrow(label)
	if label.trend then return label.trend end
	local holder = label.holder
	local f = CreateFrame("Frame", nil, holder)
	f:SetSize(ARROW_W, ARROW_H)
	f:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -1, -1)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.65)
	if f.CreateLine then
		f.a = f:CreateLine(nil, "OVERLAY")
		f.b = f:CreateLine(nil, "OVERLAY")
		f.a:SetThickness(2)
		f.b:SetThickness(2)
	end
	f:Hide()
	label.trend = f
	return f
end

ns.marketMark = function(label, item)
	local t = item and label.holder and Trend(item.hyperlink, item.itemID)
	if not (t and t.dir) then
		if label.trend then label.trend:Hide() end
		return
	end
	local f = Arrow(label)
	if not f.a then return end
	local base, tip = 3, ARROW_H - 3
	if t.dir < 0 then base, tip = tip, base end
	local mid = ARROW_W / 2
	f.a:SetStartPoint("BOTTOMLEFT", f, 2, base)
	f.a:SetEndPoint("BOTTOMLEFT", f, mid, tip)
	f.b:SetStartPoint("BOTTOMLEFT", f, mid, tip)
	f.b:SetEndPoint("BOTTOMLEFT", f, ARROW_W - 2, base)
	local c = t.dir == 1 and UP or DOWN
	f.a:SetColorTexture(c[1], c[2], c[3], 1)
	f.b:SetColorTexture(c[1], c[2], c[3], 1)
	f:Show()
end

-- ------------------------------------------------------------ tooltips
local function AddLine(tooltip, data)
	if not (tooltip and tooltip.GetItem and tooltip.AddLine) then return end
	local _, link = tooltip:GetItem()
	local id = (data and data.id) or (link and tonumber(link:match("item:(%d+)")))
	if not (link or id) then return end
	local t = Trend(link, id)
	if t and t.dir then
		tooltip:AddLine(Line(t), 1, 1, 1)
		tooltip:Show()
	end
end

local function HookTooltips()
	local function Safe(tooltip, data)
		local ok, err = pcall(AddLine, tooltip, data)
		if not ok then Report("Market tooltip", err) end
	end
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, Safe)
	else
		for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
			if tip then tip:HookScript("OnTooltipSetItem", function(self) Safe(self) end) end
		end
	end
end

-- ------------------------------------------------------------ the whole market
local market = { rising = {}, falling = {}, ready = false, busy = false }
local Refresh -- the window, below

local function ItemIDOf(key)
	return tonumber(key) or tonumber(key:match("^gr:(%d+):"))
end

-- Through every item Auctionator has, a few hundred a frame.
local function Compute(done)
	if market.busy then
		market.again = done or market.again or true
		return
	end
	local db = DB()
	if not db then return end
	market.busy = true
	local keys = {}
	for k, v in pairs(db) do
		if type(k) == "string" and type(v) == "table" and ItemIDOf(k) then keys[#keys + 1] = k end
	end
	local rising, falling = {}, {}
	local i = 1
	local ticker
	ticker = C_Timer.NewTicker(0, function()
		local ok, err = pcall(function()
			local d = DB() or {}
			local last = math.min(i + 399, #keys)
			for j = i, last do
				local k = keys[j]
				local okT, t = pcall(TrendOf, d[k])
				if okT and t and t.dir and t.now >= LIST_MIN_PRICE
					and (t.supplyNow or LIST_MIN_SUPPLY) >= LIST_MIN_SUPPLY then
					t.key, t.itemID = k, ItemIDOf(k)
					local into = t.dir == 1 and rising or falling
					into[#into + 1] = t
				end
			end
			i = last + 1
		end)
		if not ok then
			Report("Market scan", err)
			i = #keys + 1
		end
		if i <= #keys then return end
		ticker:Cancel()
		table.sort(rising, function(a, b) return a.price > b.price end)
		table.sort(falling, function(a, b) return a.price < b.price end)
		for n = #rising, LIST_MAX + 1, -1 do rising[n] = nil end
		for n = #falling, LIST_MAX + 1, -1 do falling[n] = nil end
		market.rising, market.falling, market.ready, market.busy = rising, falling, true, false
		if done and done ~= true then done() end
		if Refresh then Refresh() end
		local again = market.again
		market.again = nil
		if again then Compute(again) end
	end)
end

local lastNotice = 0
local function OnDBUpdate()
	wipe(trendCache)
	fullDays = nil
	if ns.bagRefresh then ns.bagRefresh() end
	Compute(function()
		if GetTime() - lastNotice < NOTICE_EVERY then return end
		lastNotice = GetTime()
		DEFAULT_CHAT_FRAME:AddMessage(("|cffffd100Market|r after the Auctionator scan: |cff%s%d rising|r, |cff%s%d falling|r. Type |cffffffff/market|r to see them.")
			:format(Hex(UP), #market.rising, Hex(DOWN), #market.falling))
	end)
end

-- ------------------------------------------------------------ the window
-- Drawn like the game's auction house list (user, 2026-12-08: not plain
-- black): the auction house's own frame (PortraitFrameTemplate), the list
-- in an inset on the frame's own background (no marble, as its list),
-- column heads as its headers (click: sort),
-- rows striped and lit as its rows, prices as its coin columns, Rising and
-- Falling as tabs under the window.
local ROW_H, ROWS, HEAD_H = 20, 16, 19
local W = 680
local INSET_TOP, INSET_BOTTOM = -60, 26
local SCROLL_W = 26 -- the scroll bar, right of the rows
local LIST_W = W - 8 - SCROLL_W - 8
-- key, heading, width (the item takes the rest), justify
local COLS = {
	{ key = "name", head = "Item", justify = "LEFT" },
	{ key = "now", head = "Price now", width = 140, justify = "RIGHT" },
	{ key = "price", head = "Price", width = 70, justify = "RIGHT" },
	{ key = "supply", head = "Supply", width = 70, justify = "RIGHT" },
	{ key = "verdict", head = "Demand", width = 120, justify = "LEFT" },
}
do
	local rest = LIST_W
	for i = 2, #COLS do rest = rest - COLS[i].width end
	COLS[1].width = rest
	local x = 0
	for _, c in ipairs(COLS) do
		c.x = x
		x = x + c.width
	end
end
local CELL_PAD = 8
local NUM_FONT = _G.Number14FontWhite and "Number14FontWhite" or "GameFontHighlight"
local COIN_C, COIN_S = 34, 38 -- coin columns, copper on the right
local win, tab = nil, "rising"
local sortKey, sortUp -- nil: the biggest move first

local ICON = {
	g = "|TInterface\\MoneyFrame\\UI-GoldIcon:13:13:4:0|t", -- as AuctionSell.lua
	s = "|TInterface\\MoneyFrame\\UI-SilverIcon:13:13:2:0|t",
	c = "|TInterface\\MoneyFrame\\UI-CopperIcon:13:13:2:0|t",
}
-- As the auction house's price column: from the biggest coin that is not 0
-- down, zeros included.
local function CoinParts(c)
	c = math.floor(c + 0.5)
	local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	return g > 0 and (g .. ICON.g) or nil,
		(g > 0 or s > 0) and (s .. ICON.s) or nil,
		k .. ICON.c
end

local function Short(c)
	if ns.bagShort then return ns.bagShort(math.floor(c + 0.5)) end
	return tostring(math.floor(c + 0.5))
end

local function HasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) and true or false
end

-- Name (quality coloured, with the suffix for gear), plain name, icon.
local function NameOf(t)
	local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name, _, quality, _, _, _, _, _, _, icon = get(t.itemID)
	if not name then
		if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(t.itemID) end
		local i = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(t.itemID)
		return "item " .. t.itemID, "", i
	end
	local suffix = t.key:match("^gr:%d+:(%d+)")
	local labels = Auctionator and Auctionator.Utilities and Auctionator.Utilities.SuffixLabels
	if suffix and type(labels) == "table" and labels[tonumber(suffix)] then
		name = name .. " " .. tostring(labels[tonumber(suffix)]) -- "of Spirit"
	end
	local plain = name
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if color and color.hex then name = color.hex .. name .. "|r" end
	return name, plain, icon
end

local function Cell(row, col, font)
	local s = row:CreateFontString(nil, "OVERLAY", font or NUM_FONT)
	s:SetPoint("LEFT", row, "LEFT", col.x + CELL_PAD, 0)
	s:SetWidth(col.width - 2 * CELL_PAD)
	s:SetJustifyH(col.justify)
	s:SetWordWrap(false)
	return s
end

local function NewRow(i)
	local r = CreateFrame("Button", nil, win.list)
	r:SetSize(LIST_W, ROW_H)
	r:SetPoint("TOPLEFT", win.list, "TOPLEFT", 0, -(i - 1) * ROW_H)
	r.stripe = r:CreateTexture(nil, "BACKGROUND")
	r.stripe:SetAllPoints()
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	if HasAtlas("auctionhouse-ui-row-highlight") then
		hl:SetAtlas("auctionhouse-ui-row-highlight")
		hl:SetBlendMode("ADD")
	else
		hl:SetColorTexture(1, 1, 1, 0.08)
	end
	local nameCol, nowCol = COLS[1], COLS[2]
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", nameCol.x + CELL_PAD, 0)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetWidth(nameCol.width - 2 * CELL_PAD - 22)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	-- The price as the auction house shows it: each coin in a column.
	local right = nowCol.x + nowCol.width - CELL_PAD
	local function Coin(w, x)
		local s = r:CreateFontString(nil, "OVERLAY", NUM_FONT)
		s:SetWidth(w)
		s:SetJustifyH("RIGHT")
		s:SetPoint("RIGHT", r, "LEFT", x, 0)
		return s
	end
	r.c = Coin(COIN_C, right)
	r.s = Coin(COIN_S, right - COIN_C)
	r.g = Coin(nowCol.width - 2 * CELL_PAD - COIN_C - COIN_S, right - COIN_C - COIN_S)
	r.change = Cell(r, COLS[3])
	r.supply = Cell(r, COLS[4])
	r.verdict = Cell(r, COLS[5], "GameFontHighlight")
	r:SetScript("OnEnter", function(self)
		if not self.itemID then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink("item:" .. self.itemID)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function Colored(v, good)
	local c = (v >= 0) == good and UP or DOWN
	return ("|cff%s%s|r"):format(Hex(c), Pct(v))
end

-- The list of the tab, in the order of the column clicked.
local function Sorted()
	local list = market[tab] or {}
	if not sortKey then return list end
	local copy, plain = {}, {}
	for i, t in ipairs(list) do
		copy[i] = t
		if sortKey == "name" then plain[t] = select(2, NameOf(t)) end
	end
	local function Value(t)
		if sortKey == "name" then return plain[t] end
		if sortKey == "now" then return t.now end
		if sortKey == "price" then return t.price end
		if sortKey == "supply" then return t.supply or 0 end
		return t.verdict or ""
	end
	table.sort(copy, function(a, b)
		local va, vb = Value(a), Value(b)
		if va == vb then return math.abs(a.price) > math.abs(b.price) end
		if sortUp then return va < vb end
		return va > vb
	end)
	return copy
end

local function TabText(t, text)
	t:SetText(text)
	if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, t, 0) end
end

function Refresh()
	if not (win and win:IsShown()) then return end
	TabText(win.tabs[1], ("Rising (%d)"):format(#market.rising))
	TabText(win.tabs[2], ("Falling (%d)"):format(#market.falling))
	for _, h in ipairs(win.heads) do
		if h.arrow then
			h.arrow:SetShown(h.key == sortKey)
			h.arrow:SetRotation(sortUp and 0 or math.pi)
		end
	end
	local list = Sorted()
	FauxScrollFrame_Update(win.scroll, #list, ROWS, ROW_H)
	local offset = FauxScrollFrame_GetOffset(win.scroll)
	local stripes = HasAtlas("auctionhouse-rowstripe-1")
	for i = 1, ROWS do
		local r = win.rows[i]
		local n = offset + i
		local t = list[n]
		if t then
			local name, _, icon = NameOf(t)
			r.itemID = t.itemID
			-- Every other line striped, by its place in the list, as the
			-- auction house does.
			if stripes then
				r.stripe:SetAtlas(n % 2 == 1 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
			else
				r.stripe:SetColorTexture(1, 1, 1, n % 2 == 1 and 0.04 or 0)
			end
			r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			r.name:SetText(name)
			local g, s, c = CoinParts(t.now)
			r.g:SetText(g or "")
			r.s:SetText(s or "")
			r.c:SetText(c)
			r.change:SetText(Colored(t.price, true))
			-- Less on sale is good for a seller: green.
			r.supply:SetText(t.supply and Colored(t.supply, false) or "|cff808080-|r")
			r.verdict:SetText(t.verdict and ("|cff%s%s|r"):format(Hex(t.dir == 1 and UP or DOWN), t.verdict) or "")
			r:Show()
		else
			r.itemID = nil
			r:Hide()
		end
	end
	local list0 = market[tab] or {}
	if not DB() then
		win.empty:SetText("Auctionator is not on: the market comes from its scans.")
	elseif market.busy and not market.ready then
		win.empty:SetText("Reading Auctionator's prices...")
	elseif #list0 == 0 and #(market[tab == "rising" and "falling" or "rising"] or {}) > 0 then
		-- The scans are there, just nothing this way (user, 2026-12-08: it
		-- said "nothing yet" beside a Rising list).
		win.empty:SetText(("Nothing %s by %d%% or more now."):format(tab, PRICE_MOVE * 100))
	elseif #list0 == 0 then
		-- MIN_DAYS: the last RECENT_DAYS and at least MIN_BASE before them.
		win.empty:SetText(("Nothing yet. Run a full scan in Auctionator's tab, best once a day: an item shows once it is in %d full scans on different days, the last %d against the ones before."):format(MIN_DAYS, RECENT_DAYS))
	else
		win.empty:SetText("")
	end
end

local function SelectTab(i)
	tab = i == 1 and "rising" or "falling"
	if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, win, i) end
	FauxScrollFrame_SetOffset(win.scroll, 0)
	win.scroll:SetVerticalScroll(0)
	Refresh()
end

-- A header as the auction house's: the game's column button, its sort arrow.
local function Header(col)
	local ok, h = pcall(CreateFrame, "Button", nil, win.headers, "ColumnDisplayButtonShortTemplate")
	if not (ok and h) then
		h = CreateFrame("Button", nil, win.headers)
		local fs = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", 8, 0)
		h:SetFontString(fs)
	end
	h:SetSize(col.width, HEAD_H)
	h:SetPoint("TOPLEFT", win.headers, "TOPLEFT", col.x, 0)
	h:SetText(col.head)
	h.key = col.key
	if HasAtlas("auctionhouse-ui-sortarrow") then
		h.arrow = h:CreateTexture(nil, "OVERLAY")
		h.arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
		h.arrow:SetPoint("LEFT", h:GetFontString(), "RIGHT", 3, 0)
		h.arrow:Hide()
	end
	h:SetScript("OnClick", function(self)
		if sortKey == self.key then
			sortUp = not sortUp
		else
			sortKey = self.key
			sortUp = self.key == "name" or self.key == "verdict"
		end
		Refresh()
	end)
	return h
end

local function Window()
	if win then return win end
	local ok
	ok, win = pcall(CreateFrame, "Frame", "JDAAMarketFrame", UIParent, "PortraitFrameTemplate")
	if not (ok and win) then
		win = CreateFrame("Frame", "JDAAMarketFrame", UIParent)
		local bg = win:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0, 0, 0, 1)
		local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", 2, 2)
	end
	win:SetSize(W, -INSET_TOP + 4 + HEAD_H + 6 + ROWS * ROW_H + 8 + INSET_BOTTOM)
	win:SetPoint("CENTER")
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	tinsert(UISpecialFrames, "JDAAMarketFrame") -- Esc closes it
	if win.SetTitle then
		pcall(win.SetTitle, win, "Market Moves")
	elseif win.TitleText then
		win.TitleText:SetText("Market Moves")
	end
	if win.SetPortraitToAsset then
		pcall(win.SetPortraitToAsset, win, "Interface\\Icons\\INV_Misc_Coin_01")
	elseif win.portrait and SetPortraitToTexture then
		pcall(SetPortraitToTexture, win.portrait, "Interface\\Icons\\INV_Misc_Coin_01")
	end
	local sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sub:SetPoint("TOPLEFT", 66, -32)
	sub:SetWidth(W - 78)
	sub:SetJustifyH("LEFT")
	sub:SetTextColor(0.75, 0.75, 0.75)
	sub:SetText(("From Auctionator's full scans: the last %d scan days against up to %d before; price moves of %d%% or more. Click a column to sort."):format(
		RECENT_DAYS, BASE_DAYS, PRICE_MOVE * 100))
	-- The list: an inset on the frame's own background, as the auction
	-- house's list (user, 2026-12-08: marble was the wrong colour).
	local inset
	ok, inset = pcall(CreateFrame, "Frame", nil, win, "InsetFrameTemplate")
	if not (ok and inset) then inset = CreateFrame("Frame", nil, win) end
	inset:SetPoint("TOPLEFT", 4, INSET_TOP)
	inset:SetPoint("BOTTOMRIGHT", -6, INSET_BOTTOM)
	-- Its marble swapped for the rock, darkened to the colour under the
	-- auction house's lists (measured: 25 23 21; the plain rock 53 48 43).
	local listBg = inset.Bg or inset:CreateTexture(nil, "BACKGROUND")
	listBg:SetAllPoints()
	listBg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
	listBg:SetHorizTile(true)
	listBg:SetVertTile(true)
	listBg:SetVertexColor(0.47, 0.48, 0.49)
	listBg:Show()
	win.headers = CreateFrame("Frame", nil, inset)
	win.headers:SetSize(LIST_W, HEAD_H)
	win.headers:SetPoint("TOPLEFT", 4, -1)
	win.heads = {}
	for _, col in ipairs(COLS) do win.heads[#win.heads + 1] = Header(col) end
	win.list = CreateFrame("Frame", nil, inset)
	win.list:SetSize(LIST_W, ROWS * ROW_H)
	win.list:SetPoint("TOPLEFT", win.headers, "BOTTOMLEFT", 0, -6)
	win.scroll = CreateFrame("ScrollFrame", "JDAAMarketScroll", inset, "FauxScrollFrameTemplate")
	win.scroll:SetPoint("TOPLEFT", win.list, "TOPLEFT")
	win.scroll:SetPoint("BOTTOMRIGHT", win.list, "BOTTOMRIGHT")
	win.scroll:SetScript("OnVerticalScroll", function(self, offset)
		FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, Refresh)
	end)
	win.rows = {}
	for i = 1, ROWS do win.rows[i] = NewRow(i) end
	win.empty = inset:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	win.empty:SetPoint("TOP", win.list, "TOP", 0, -45)
	win.empty:SetWidth(LIST_W - 90)
	local foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	foot:SetPoint("BOTTOMLEFT", 12, 9)
	foot:SetText(("Only items worth %s or more with %d or more on sale; the %d biggest moves each way."):format(
		Short(LIST_MIN_PRICE), LIST_MIN_SUPPLY, LIST_MAX))
	-- Rising and Falling: tabs under the window, as the auction house's.
	win.tabs = {}
	for i, text in ipairs({ "Rising", "Falling" }) do
		local okT, t = pcall(CreateFrame, "Button", "JDAAMarketFrameTab" .. i, win, "PanelTabButtonTemplate")
		if not (okT and t) then
			t = CreateFrame("Button", "JDAAMarketFrameTab" .. i, win, "UIPanelButtonTemplate")
			t:SetSize(110, 22)
		end
		t:SetID(i)
		if i == 1 then
			t:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 20, 2)
		else
			t:SetPoint("LEFT", win.tabs[i - 1], "RIGHT", 3, 0)
		end
		TabText(t, text)
		t:SetScript("OnClick", function(self) SelectTab(self:GetID()) end)
		win.tabs[i] = t
	end
	win.Tabs = win.tabs
	if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, win, 2) end
	if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, win, 1) end
	win:SetScript("OnShow", Refresh)
	win:Hide()
	return win
end

local function Toggle()
	local w = Window()
	if w:IsShown() then
		w:Hide()
		return
	end
	w:Show()
	if not market.ready and DB() then Compute() end
	Refresh()
end

SLASH_JDAAMARKET1 = "/market"
SLASH_JDAAMARKET2 = "/jdmarket"
SlashCmdList.JDAAMARKET = function()
	local ok, err = pcall(Toggle)
	if not ok then Report("Market window", err) end
end

-- A Market button on the auction house window (user, 2026-12-08: where is
-- the window?): under it on the right, level with its tabs and drawn like
-- them (the game's own tab template, as Auctionator's tab). It is not one of
-- the window's tabs: it only opens our window. On a holder of its own, so
-- the game never counts it among its tabs. Only with Auctionator, where the
-- market comes from.
local button
local function AddButton()
	if button or not AuctionHouseFrame then return end
	if not (Auctionator and Auctionator.API) then return end
	local holder = CreateFrame("Frame", nil, AuctionHouseFrame)
	holder:SetAllPoints()
	local ok
	ok, button = pcall(CreateFrame, "Button", "JDAAMarketTab", holder, "AuctionHouseFrameDisplayModeTabTemplate")
	if ok and button then
		button:SetText("Market")
		if PanelTemplates_TabResize then PanelTemplates_TabResize(button, 20, nil, 70) end
		if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(button) end
		-- The game's Buy tab sits 28 below the window's bottom, 20 in.
		button:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -20, -28)
	else
		button = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
		button:SetSize(100, 24)
		button:SetPoint("TOPRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -6, -2)
		button:SetText("Market")
	end
	button:SetScript("OnClick", function()
		local ok, err = pcall(Toggle)
		if not ok then Report("Market window", err) end
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Market moves")
		GameTooltip:AddLine("Items whose price and supply moved, from Auctionator's scans. Also: /market", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- ------------------------------------------------------------ start
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
local namesDue = false
ev:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" then
		if name == "Blizzard_AuctionHouseUI" then
			local ok, err = pcall(AddButton)
			if not ok then Report("Market button", err) end
		end
		return
	end
	if event == "GET_ITEM_INFO_RECEIVED" then
		-- Names come in one by one: the list redrawn once for a batch.
		if win and win:IsShown() and not namesDue then
			namesDue = true
			C_Timer.After(0.3, function()
				namesDue = false
				Refresh()
			end)
		end
		return
	end
	local ok, err = pcall(HookTooltips)
	if not ok then Report("Market tooltips", err) end
	-- The auction house UI may have loaded before us.
	ok, err = pcall(AddButton)
	if not ok then Report("Market button", err) end
	-- A minimap button with the window's coins (user, 2026-12-08), beside
	-- the Quests for you one; only with Auctionator, where the market is from.
	if Auctionator and Auctionator.API and ns.MinimapButton then
		ok, err = pcall(function()
			QuestKillXPDB = type(QuestKillXPDB) == "table" and QuestKillXPDB or {}
			local db = QuestKillXPDB
			db.marketMinimap = type(db.marketMinimap) == "table" and db.marketMinimap or {}
			ns.MinimapButton({
				key = "JDAAMarket", global = "JDAAMarketMinimapButton",
				icon = "Interface\\Icons\\INV_Misc_Coin_01",
				title = "Market moves", hint = "Click: items whose price and supply moved (/market)",
				onClick = function()
					local okT, errT = pcall(Toggle)
					if not okT then Report("Market window", errT) end
				end,
				db = db.marketMinimap, pos = 200,
			})
		end)
		if not ok then Report("Market minimap button", err) end
	end
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if api and api.RegisterForDBUpdate then
		ok, err = pcall(api.RegisterForDBUpdate, CALLER, function()
			local okU, errU = pcall(OnDBUpdate)
			if not okU then Report("Market update", errU) end
		end)
		if not ok then Report("Market register", err) end
	end
end)
