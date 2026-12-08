-- Bank and Guild bank tabs on the Combined Backpack (user, 2026-12-07):
--  * Three tabs on its left side: Bag (the backpack as it is), Bank, Guild bank.
--  * The bank and the guild bank are kept from the last visit to each: every
--    item in the game's own order (nothing sorted), with its vendor price.
--  * The bank is one grid, its parts one after another, no tabs of its own
--    (user: "why split it?"); the guild bank keeps its tabs, as in the game.
--  * "All" under the tabs, on every tab: bag, bank and guild bank together,
--    the same item in one cell, in the bag's sections, priciest first.
-- The bank's order is read off the game's own bank window while it is open
-- (where each slot's button sits); until then a plain grid.
local _, ns = ...
local Container = C_Container or {}

-- Cells as big as the bag's and as far apart (user, 2026-12-07: "the same
-- size"); taken from the backpack's own layout (BagValue) each time.
-- VGAP -1: rows with no margin, as in the bags (user, 2026-12-08): the
-- price strip right under its item, the next row right under the strip.
local CELL, GAP, VGAP = 37, 5, -1
local PAD, TOP, SUBTABS, FOOT, HEAD = 10, 30, 34, 22, 14
local MIN_W = 260

local function Sizes()
	local c = ns.bagCell
	if c and c.w and c.w > 10 then
		CELL = c.w
		GAP = math.max(1, (c.dx or c.w + 5) - c.w)
	end
end

local function Strip() return ns.bagStrip or 12 end

local function DB()
	if type(QuestKillXPDB) ~= "table" then QuestKillXPDB = {} end
	return QuestKillXPDB
end

local function Global()
	if type(QuestKillXPGlobal) ~= "table" then QuestKillXPGlobal = {} end
	return QuestKillXPGlobal
end

local function NumSlots(bag)
	if not Container.GetContainerNumSlots then return 0 end
	local ok, n = pcall(Container.GetContainerNumSlots, bag)
	return ok and type(n) == "number" and n or 0
end

local function Item(bag, slot)
	if not Container.GetContainerItemInfo then return end
	local ok, t = pcall(Container.GetContainerItemInfo, bag, slot)
	if ok and type(t) == "table" and t.itemID then return t end
end

local function Report(step, err)
	if QuestKillXP_ReportError then QuestKillXP_ReportError(step, err) end
end

local function AllOn()
	return DB().bagAllInOne and true or false
end

-- ------------------------------------------------------------ the bank
local BANK = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or BANK_CONTAINER or -1

-- Every container the bank may have, in the game's order: the bank itself,
-- then its bags or tabs.
local function BankIDs()
	local ids, seen = {}, {}
	local function Add(id)
		if type(id) == "number" and not seen[id] then
			seen[id] = true
			ids[#ids + 1] = id
		end
	end
	Add(BANK)
	local E = Enum and Enum.BagIndex
	local more = {}
	if E then
		for k, v in pairs(E) do
			if type(k) == "string" and type(v) == "number" and k:find("Bank")
				and not k:find("Account") and not k:find("Warband") then
				more[#more + 1] = v
			end
		end
	end
	if #more == 0 then
		local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or ((NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0))
		for i = 1, (NUM_BANKBAGSLOTS or 7) do more[#more + 1] = last + i end
	end
	table.sort(more, function(a, b)
		if (a < 0) ~= (b < 0) then return a > 0 end
		return math.abs(a) < math.abs(b)
	end)
	for _, v in ipairs(more) do Add(v) end
	if E and E.Reagentbank then Add(E.Reagentbank) end
	return ids
end

local bankOpen, guildOpen = false, false

-- Tab names and icons of the new-style bank, if the game has it.
local function BankTabInfo()
	local out = {}
	if C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType then
		local ok, list = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
		if ok and type(list) == "table" then
			for _, d in ipairs(list) do
				if type(d) == "table" and d.ID then out[d.ID] = { name = d.name, icon = d.icon } end
			end
		end
	end
	return out
end

-- Where the game's bank window puts each slot: the buttons of the open bank,
-- their places turned into columns and rows. Kept per container and per
-- container size (the other tabs of the new bank look the same).
local function ButtonBagSlot(btn)
	local bag, slot
	local name = btn.GetName and btn:GetName()
	local num = name and tonumber(name:match("^BankFrameItem(%d+)$"))
	if num then return BANK, num end
	if btn.GetBankTabID then
		local ok, v = pcall(btn.GetBankTabID, btn)
		if ok then bag = v end
	end
	if bag == nil and btn.GetBagID then
		local ok, v = pcall(btn.GetBagID, btn)
		if ok then bag = v end
	end
	if bag == nil then
		local p = btn:GetParent()
		bag = p and p.GetID and p:GetID()
	end
	if btn.GetContainerSlotID then
		local ok, v = pcall(btn.GetContainerSlotID, btn)
		if ok then slot = v end
	end
	if slot == nil then slot = btn:GetID() end
	return bag, slot
end

local function Walk(frame, depth, out)
	if depth > 6 or not (frame and frame.GetChildren) then return end
	for _, ch in ipairs({ frame:GetChildren() }) do
		if ch.IsVisible and ch:IsVisible() then
			out[#out + 1] = ch
			Walk(ch, depth + 1, out)
		end
	end
end

local function Cluster(list, v)
	for i, u in ipairs(list) do
		if math.abs(u - v) <= 3 then return i end
	end
	list[#list + 1] = v
	return #list
end

local lastScan, lastSeen = {}, {}

-- Returns the containers whose buttons the bank window shows.
local function LearnLayout(sizes)
	local roots = { BankFrame, BankPanel }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local f = _G["ContainerFrame" .. i]
		if f and f:IsShown() and sizes[f:GetID()] then roots[#roots + 1] = f end
	end
	local all, seen = {}, {}
	for _, r in pairs(roots) do
		if r and r.IsVisible and r:IsVisible() then Walk(r, 0, all) end
	end
	local byBag = {}
	lastSeen = {}
	for _, b in ipairs(all) do
		if not seen[b] and b.GetID and b.GetLeft and not b.isBag and (b.icon or b.Icon or b.IconBorder) then
			seen[b] = true
			local ok, bag, slot = pcall(ButtonBagSlot, b)
			if #lastSeen < 12 then
				lastSeen[#lastSeen + 1] = tostring(b:GetName()) .. " bag=" .. tostring(ok and bag) .. " slot=" .. tostring(ok and slot)
			end
			local n = ok and bag and sizes[bag]
			local l, t = b:GetLeft(), b:GetTop()
			if n and type(slot) == "number" and slot >= 1 and slot <= n and l and t then
				byBag[bag] = byBag[bag] or {}
				byBag[bag][slot] = { l = l, t = t }
			end
		end
	end
	local G = Global()
	G.bankLayouts = G.bankLayouts or {}
	lastScan = {}
	for bag, slots in pairs(byBag) do
		local n, count = sizes[bag], 0
		local xs, ys = {}, {}
		for _, p in pairs(slots) do
			count = count + 1
			Cluster(xs, p.l)
			Cluster(ys, p.t)
		end
		lastScan[#lastScan + 1] = "bag " .. bag .. ": " .. count .. " of " .. n .. " buttons, "
			.. #xs .. " columns, " .. #ys .. " rows"
		if count == n and n > 1 then
			table.sort(xs)
			table.sort(ys, function(a, b) return a > b end)
			local pos = {}
			for slot, p in pairs(slots) do
				pos[slot] = { c = Cluster(xs, p.l) - 1, r = Cluster(ys, p.t) - 1 }
			end
			G.bankLayouts["b" .. bag .. ":" .. n] = pos
			G.bankLayouts["n" .. n] = pos
		end
	end
	return byBag
end

local function GuildLayout()
	-- The guild bank: 7 columns of 14, each two narrow columns of 7 slots,
	-- top to bottom.
	local pos = {}
	for s = 1, 98 do pos[s] = { c = math.floor((s - 1) / 7), r = (s - 1) % 7 } end
	return pos
end

local function LayoutFor(bag, n)
	local L = Global().bankLayouts
	local pos = L and (L["b" .. bag .. ":" .. n] or L["n" .. n])
	if pos then return pos end
	if n == 98 then return GuildLayout() end
	pos = {}
	for s = 1, n do pos[s] = { c = (s - 1) % 8, r = math.floor((s - 1) / 8) } end
	return pos
end

local Redraw -- below

local function SaveBank()
	if not bankOpen then return end
	local tabs, list, sizes = BankTabInfo(), {}, {}
	for _, bag in ipairs(BankIDs()) do
		local n = NumSlots(bag)
		if n > 0 then
			sizes[bag] = n
			local info = tabs[bag]
			local c = { bag = bag, n = n, items = {}, name = info and info.name }
			for slot = 1, n do
				local t = Item(bag, slot)
				if t then
					c.items[slot] = { id = t.itemID, n = t.stackCount or 1, link = t.hyperlink, icon = t.iconFileID, q = t.quality }
				end
			end
			list[#list + 1] = c
		end
	end
	if #list == 0 then return end
	local ok, shown = pcall(LearnLayout, sizes)
	if not ok then
		Report("BankView layout", shown)
		shown = {}
	end
	for _, c in ipairs(list) do c.inWindow = shown[c.bag] and true or nil end
	DB().bankSaved = { at = time(), containers = list }
	local ids = {}
	for _, bag in ipairs(BankIDs()) do ids[#ids + 1] = bag .. "=" .. (sizes[bag] or 0) end
	DB().bankDebug = { at = date("%Y-%m-%d %H:%M:%S"), ids = table.concat(ids, " "), scan = lastScan, buttons = lastSeen }
	if Redraw then Redraw() end
end

local bankPending
local function SoonSaveBank(delay)
	if bankPending then return end
	bankPending = true
	C_Timer.After(delay or 0.3, function()
		bankPending = false
		local ok, err = pcall(SaveBank)
		if not ok then Report("BankView save", err) end
	end)
end

-- ------------------------------------------------------------ the guild bank
local function GuildKey()
	if not (IsInGuild and IsInGuild() and GetGuildInfo) then return end
	local g = GetGuildInfo("player")
	if not g then return end
	local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
	return g .. "-" .. realm, g
end

local function GuildBank()
	local key, name = GuildKey()
	if not key then return end
	local G = Global()
	G.guildBanks = G.guildBanks or {}
	local gb = G.guildBanks[key]
	if not gb then
		gb = { name = name, tabs = {} }
		G.guildBanks[key] = gb
	end
	return gb
end

local function SavedGuild()
	local key = GuildKey()
	local gb = key and Global().guildBanks and Global().guildBanks[key]
	if gb and gb.tabs and next(gb.tabs) then return gb end
end

local function SaveGuildMoney(gb)
	if GetGuildBankMoney then
		local ok, m = pcall(GetGuildBankMoney)
		if ok and type(m) == "number" then gb.money = m end
	end
end

-- careful: a tab we asked for; an event for another tab may come first, so
-- it never replaces a kept tab that had items with an empty one.
local function ReadGuildTab(tab, careful)
	local gb = GuildBank()
	if not (gb and GetGuildBankTabInfo and GetGuildBankItemInfo and GetGuildBankItemLink) then return end
	local name, icon, viewable = GetGuildBankTabInfo(tab)
	if not viewable then return end
	local t = { name = name, icon = icon, at = time(), items = {} }
	local any = false
	for slot = 1, (MAX_GUILDBANK_SLOTS_PER_TAB or 98) do
		local link = GetGuildBankItemLink(tab, slot)
		if link then
			any = true
			local tex, count, _, _, q = GetGuildBankItemInfo(tab, slot)
			t.items[slot] = { id = tonumber(link:match("item:(%d+)")), n = count or 1, link = link, icon = tex, q = q }
		end
	end
	local old = gb.tabs[tab]
	if careful and not any and old and old.items and next(old.items) then return end
	gb.tabs[tab] = t
	gb.at = time()
	SaveGuildMoney(gb)
end

-- On opening, every tab the character may see is asked for in turn; each is
-- read when its answer comes, never before (an unanswered tab would read as
-- empty and wipe what was kept).
local queue, waiting, waitTimer = {}, nil, nil

local function NextQuery()
	waiting = nil
	if waitTimer then waitTimer:Cancel() waitTimer = nil end
	if not guildOpen or #queue == 0 then return end
	waiting = table.remove(queue, 1)
	if QueryGuildBankTab then pcall(QueryGuildBankTab, waiting) end
	-- No answer: skip it, keep what was kept.
	waitTimer = C_Timer.NewTimer(2, NextQuery)
end

local function OnGuildOpen()
	guildOpen = true
	local gb = GuildBank()
	if not (gb and GetGuildBankTabInfo) then return end
	local num = GetNumGuildBankTabs and GetNumGuildBankTabs() or 0
	gb.numTabs = num
	for tab in pairs(gb.tabs) do
		if tab > num then gb.tabs[tab] = nil end
	end
	SaveGuildMoney(gb)
	queue = {}
	for tab = 1, num do
		local name, icon, viewable = GetGuildBankTabInfo(tab)
		if viewable then
			queue[#queue + 1] = tab
		else
			gb.tabs[tab] = gb.tabs[tab] or {}
			gb.tabs[tab].name, gb.tabs[tab].icon, gb.tabs[tab].locked = name, icon, true
		end
	end
	C_Timer.After(0.5, NextQuery)
end

local function OnGuildSlots()
	if not guildOpen then return end
	-- The tab on screen is always loaded.
	local cur = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
	if cur and cur > 0 then ReadGuildTab(cur) end
	if waiting then
		if waiting ~= cur then ReadGuildTab(waiting, true) end
		C_Timer.After(0.3, NextQuery)
	end
	if Redraw then Redraw() end
end

-- ------------------------------------------------------------ what to show
local view = "bag"
local sel = { bank = 1, guild = 1 }
local scroll = {}
local holder, panel, allBox, rowsBox
local tabButtons = {}

local function Value(it)
	if not (it and it.id) then return 0, false end
	local p = ns.bagSellPrice and ns.bagSellPrice(it.id)
	if not p then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, it.id) end
		return 0, true
	end
	return p * (it.n or 1), false
end

local function Money(c, unknown)
	local f = ns.bagCoins or tostring
	return f(c) .. (unknown and " |cff999999+?|r" or "")
end

local function When(at)
	if not at then return "" end
	return "saved " .. date("%d.%m %H:%M", at)
end

-- A block: cells at columns and rows, optionally under a section label.
local function GridBlock(items, layout, n)
	local b = { cells = {}, cols = 1, rows = 1 }
	for s = 1, n do
		local p = layout[s]
		if p then
			b.cells[#b.cells + 1] = { c = p.c, r = p.r, it = items[s] }
			b.cols, b.rows = math.max(b.cols, p.c + 1), math.max(b.rows, p.r + 1)
		end
	end
	return b
end

local function BankBlocks()
	local s = DB().bankSaved
	if not (s and s.containers) then return end
	-- What the bank window shows first, in its order; then the bank's other
	-- parts that hold something (an empty part the window never shows is not
	-- the player's: left out).
	local first, rest = {}, {}
	for _, c in ipairs(s.containers) do
		if c.inWindow then
			first[#first + 1] = c
		elseif c.items and next(c.items) then
			rest[#rest + 1] = c
		end
	end
	for _, c in ipairs(rest) do first[#first + 1] = c end
	if #first == 0 then return end
	local blocks = {}
	for _, c in ipairs(first) do blocks[#blocks + 1] = GridBlock(c.items or {}, LayoutFor(c.bag, c.n), c.n) end
	return blocks, s
end

-- Everything together: the bags as they are now, the kept bank and guild
-- bank; one cell per item (gear: per exact item), its count the sum.
local SOURCES = { "bag", "bank", "guild" }
local SOURCE_NAME = { bag = "Bag", bank = "Bank", guild = "Guild bank" }

local function Gear(id)
	local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	if not instant then return false end
	local ok, class = pcall(function() return select(6, instant(id)) end)
	return ok and (class == 2 or class == 4)
end

-- side: the sections side by side in columns of their own, top to bottom,
-- as the bag's "Cols"; else one under another.
local function AllBlocks(C, side)
	local byKey, list = {}, {}
	local sums = { bag = 0, bank = 0, guild = 0 }
	local unknown = {} -- source -> true when a price there is not known yet
	local function Add(src, it, bag, slot)
		if not (it and it.id) then return end
		local key = Gear(it.id) and (it.link or it.id) or it.id
		local e = byKey[key]
		if not e then
			e = { id = it.id, n = 0, link = it.link, icon = it.icon, q = it.q, src = {}, bag = bag, slot = slot }
			byKey[key] = e
			list[#list + 1] = e
		end
		e.n = e.n + (it.n or 1)
		e.src[src] = (e.src[src] or 0) + (it.n or 1)
		local v, u = Value(it)
		sums[src] = sums[src] + v
		if u then unknown[src] = true end
	end
	local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or ((NUM_BAG_SLOTS or 4) + 1)
	for bag = 0, lastBag do
		for slot = 1, NumSlots(bag) do
			local t = Item(bag, slot)
			if t then
				Add("bag", { id = t.itemID, n = t.stackCount or 1, link = t.hyperlink, icon = t.iconFileID, q = t.quality }, bag, slot)
			end
		end
	end
	local s = DB().bankSaved
	for _, c in ipairs(s and s.containers or {}) do
		for _, it in pairs(c.items or {}) do Add("bank", it) end
	end
	local gb = SavedGuild()
	for _, tab in pairs(gb and gb.tabs or {}) do
		for _, it in pairs(tab.items or {}) do Add("guild", it) end
	end
	for _, e in ipairs(list) do
		local g = 5
		if ns.bagGroup then
			local ok, r = pcall(ns.bagGroup, { itemID = e.id, hyperlink = e.link, stackCount = e.n }, e.bag, e.slot)
			if ok and type(r) == "number" then g = r end
		end
		if g == 0 then g = 2 end -- the hearthstone: with Use
		e.g = g
		e.v = Value(e)
	end
	table.sort(list, function(a, b)
		if a.g ~= b.g then return a.g < b.g end
		if a.v ~= b.v then return a.v > b.v end
		if a.id ~= b.id then return a.id < b.id end
		return (a.link or "") < (b.link or "")
	end)
	local blocks = {}
	local i = 1
	while i <= #list do
		local g = list[i].g
		local look = ns.bagLook and ns.bagLook[g]
		local b = { items = {}, label = ns.bagLabels and ns.bagLabels[g] or "Other",
			color = look and look.color or { 0.6, 0.6, 0.6 } }
		while list[i] and list[i].g == g do
			b.items[#b.items + 1] = list[i]
			i = i + 1
		end
		blocks[#blocks + 1] = b
	end
	-- Side by side: the fewest rows at which every section fits in whole
	-- columns of its own.
	local R
	if side and #blocks > 0 and #blocks <= C then
		R = math.max(1, math.ceil(#list / C))
		while true do
			local need = 0
			for _, b in ipairs(blocks) do need = need + math.ceil(#b.items / R) end
			if need <= C or R >= #list then break end
			R = R + 1
		end
	end
	local col = 0
	for _, b in ipairs(blocks) do
		b.cells = {}
		local n = #b.items
		for k, it in ipairs(b.items) do
			if R then
				b.cells[k] = { c = math.floor((k - 1) / R), r = (k - 1) % R, it = it }
			else
				b.cells[k] = { c = (k - 1) % C, r = math.floor((k - 1) / C), it = it }
			end
		end
		if R then
			b.cols, b.rows, b.col0 = math.ceil(n / R), math.min(n, R), col
			col = col + b.cols
		else
			b.cols, b.rows = math.min(n, C), math.ceil(n / C)
		end
	end
	blocks.side = R and true or nil
	return blocks, sums, unknown
end

-- ------------------------------------------------------------ the panel
local TABS = {
	{ key = "bag", icon = "Interface\\Icons\\INV_Misc_Bag_08", label = "Bag" },
	{ key = "bank", icon = "Interface\\Icons\\INV_Box_02", label = "Bank" },
	{ key = "guild", icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01", label = "Guild bank" },
}

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }

-- One strata above the backpack: its buttons, unseen under the view, never
-- take a click.
local function Above(fr)
	local s = fr:GetFrameStrata()
	for i, v in ipairs(STRATA) do
		if v == s then return STRATA[math.min(i + 1, #STRATA - 1)] end
	end
	return "HIGH"
end

local function Edges(f, size, layer)
	local list = {}
	for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
		{ "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
		local e = f:CreateTexture(nil, layer or "OVERLAY")
		e:SetPoint(pts[1])
		e:SetPoint(pts[2])
		if pts[3] then e:SetHeight(size) else e:SetWidth(size) end
		list[i] = e
	end
	return list
end

local function Paint(edges, r, g, b, a)
	for _, e in ipairs(edges) do e:SetColorTexture(r, g, b, a) end
end

local cells, subtabs, heads = {}, {}, {}

local function FitPrice(fs, value)
	local font = fs:GetFont()
	fs.baseSize = fs.baseSize or select(2, fs:GetFont()) or 10
	if font then fs:SetFont(font, math.floor(fs.baseSize + 0.5), "OUTLINE") end
	for drop = 0, 2 do
		fs:SetText(ns.bagShort and ns.bagShort(value, drop) or tostring(value))
		if (fs:GetStringWidth() or 0) <= CELL - 2 then return end
	end
end

local function Cell(i)
	if cells[i] then return cells[i] end
	local b = CreateFrame("Button", nil, panel.content)
	b:SetSize(CELL, CELL)
	b.jdSize = CELL
	b.slot = b:CreateTexture(nil, "BACKGROUND")
	b.slot:SetAllPoints()
	b.slot:SetTexture("Interface\\Buttons\\UI-Slot-Background")
	b.slot:SetTexCoord(0, 0.640625, 0, 0.640625)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.border = Edges(b, 1)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	-- Where it is, in All: B bank, G guild bank (nothing: the bags).
	b.where = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.where:SetPoint("TOPLEFT", 2, -2)
	b.strip = b:CreateTexture(nil, "BACKGROUND")
	b.strip:SetColorTexture(0, 0, 0, 0.85)
	b.strip:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, 0)
	b.strip:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.strip:SetHeight(Strip() - 1)
	b.price = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.price:SetPoint("CENTER", b.strip, "CENTER", 0, 0)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:RegisterForClicks("LeftButtonUp")
	b:EnableMouseWheel(false)
	b:SetScript("OnEnter", function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
		if self.src then
			local parts = {}
			for _, s in ipairs(SOURCES) do
				if self.src[s] then parts[#parts + 1] = SOURCE_NAME[s] .. ": " .. self.src[s] end
			end
			GameTooltip:AddLine(table.concat(parts, "   "), 1, 0.82, 0)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Shift-click links it in chat, Ctrl-click tries it on, as in the bags.
	b:SetScript("OnClick", function(self)
		if self.link and HandleModifiedItemClick then pcall(HandleModifiedItemClick, self.link) end
	end)
	cells[i] = b
	return b
end

local function FillCell(b, it)
	b.link, b.src = it and it.link, it and it.src
	if not it then
		b.icon:Hide()
		b.count:Hide()
		b.where:Hide()
		b.strip:Hide()
		b.price:Hide()
		Paint(b.border, 0, 0, 0, 0)
		return
	end
	local icon = it.icon
	if not icon and it.id then
		icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id)) or (GetItemIcon and GetItemIcon(it.id))
	end
	b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	b.icon:Show()
	if (it.n or 1) > 1 then
		b.count:SetText(it.n)
		b.count:Show()
	else
		b.count:Hide()
	end
	local tag = ""
	if it.src then
		if it.src.bank then tag = tag .. "|cff66aaffB|r" end
		if it.src.guild then tag = tag .. "|cff66ff66G|r" end
	end
	b.where:SetText(tag)
	b.where:SetShown(tag ~= "")
	local col = it.q and it.q >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[it.q]
	if col then Paint(b.border, col.r, col.g, col.b, 0.9) else Paint(b.border, 0, 0, 0, 0) end
	b.strip:Show()
	local v, unknown = Value(it)
	if v > 0 then
		b.price:SetTextColor(1, 1, 1)
		FitPrice(b.price, v)
		b.price:Show()
	elseif not unknown and it.id then
		-- No vendor price: Auctionator's price, light blue; else a dash (BagValue).
		local a = ns.bagAuctionPrice and ns.bagAuctionPrice(it.id, it.link)
		if a then
			b.price:SetTextColor(0.45, 0.8, 1)
			FitPrice(b.price, a * (it.n or 1))
		else
			b.price:SetTextColor(1, 1, 1)
			b.price:SetText(ns.bagNoSale or "-")
		end
		b.price:Show()
	else
		b.price:Hide()
	end
end

-- A section's label strip and the light box round its rows (as in the bag).
local function Head(i)
	if heads[i] then return heads[i] end
	local h = CreateFrame("Frame", nil, panel.content)
	h.bg = h:CreateTexture(nil, "BACKGROUND")
	h.bg:SetAllPoints()
	h.fs = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	h.fs:SetPoint("LEFT", 4, 0)
	h.fs:SetJustifyH("LEFT")
	h.fs:SetWordWrap(false)
	h.box = CreateFrame("Frame", nil, panel.content)
	h.box.bg = h.box:CreateTexture(nil, "BACKGROUND")
	h.box.bg:SetAllPoints()
	h.box.edges = Edges(h.box, 1, "BORDER")
	heads[i] = h
	return h
end

local function SubTab(i)
	if subtabs[i] then return subtabs[i] end
	local b = CreateFrame("Button", nil, panel)
	b:SetSize(28, 28)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetColorTexture(0, 0, 0, 0.8)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 2, -2)
	b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.text:SetPoint("CENTER")
	b.edges = Edges(b, 2)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnClick", function(self)
		sel.guild = self.index
		scroll.guild = 0
		Redraw()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.name or "")
		if self.value then GameTooltip:AddLine(self.value, 1, 1, 1) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	subtabs[i] = b
	return b
end

local function Scale()
	local cb = ContainerFrameCombinedBags
	if not cb then return 1 end
	return (cb:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
end

local function ViewKey()
	return AllOn() and "all" or view
end

local function MakePanel()
	local cb = ContainerFrameCombinedBags
	panel = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	panel:SetFrameLevel(50)
	-- Solid, so nothing behind shows through (user, 2026-12-07).
	local solid = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
	solid:SetPoint("TOPLEFT", 4, -4)
	solid:SetPoint("BOTTOMRIGHT", -4, 4)
	solid:SetColorTexture(0.06, 0.06, 0.06, 1)
	-- The quest log's background picture, as in the bags (user, 2026-12-08).
	local pic = panel:CreateTexture(nil, "BACKGROUND", nil, -7)
	pic:SetAllPoints(solid)
	if ns.QuestBgTexture then ns.QuestBgTexture(pic) else pic:Hide() end
	if panel.SetBackdrop then
		panel:SetBackdrop({
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		panel:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
	end
	panel:EnableMouse(true)
	panel:Hide()
	-- The view only as tall as its rows (user, 2026-12-07: the totals sat at
	-- the bottom of the backpack's height, off the screen); the rest of the
	-- unseen backpack still takes no click.
	panel.blocker = CreateFrame("Frame", nil, UIParent)
	panel.blocker:SetAllPoints(cb)
	panel.blocker:EnableMouse(true)
	panel.blocker:SetFrameLevel(1)
	panel.blocker:Hide()
	panel:SetScript("OnShow", function() panel.blocker:Show() end)
	panel:SetScript("OnHide", function() panel.blocker:Hide() end)
	panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	panel.title:SetPoint("TOPLEFT", PAD, -10)
	panel.when = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panel.when:SetPoint("LEFT", panel.title, "RIGHT", 8, 0)
	panel.close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
	panel.close:SetPoint("TOPRIGHT", 0, 0)
	panel.close:SetScript("OnClick", function()
		if CloseAllBags then CloseAllBags() end
	end)
	panel.msg = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	panel.msg:SetPoint("CENTER")
	panel.total = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.total:SetPoint("BOTTOMLEFT", PAD, 10)
	panel.total:SetJustifyH("LEFT")
	panel.gold = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.gold:SetPoint("BOTTOMRIGHT", -PAD, 10)
	-- All: Bag, Bank, Guild bank, one text each, spread along the bottom line.
	panel.parts = {}
	-- The rows, scrolled with the mouse wheel when taller than the screen.
	panel.clip = CreateFrame("Frame", nil, panel)
	if panel.clip.SetClipsChildren then panel.clip:SetClipsChildren(true) end
	panel.clip:EnableMouseWheel(true)
	panel.content = CreateFrame("Frame", nil, panel.clip)
	panel.content:SetSize(1, 1)
	panel.bar = panel:CreateTexture(nil, "OVERLAY")
	panel.bar:SetColorTexture(1, 0.82, 0, 0.6)
	panel.bar:SetWidth(3)
	panel.clip:SetScript("OnMouseWheel", function(_, delta)
		local key = ViewKey()
		local most = math.max(0, (panel.contentH or 0) - (panel.clipH or 0))
		scroll[key] = math.max(0, math.min(most, (scroll[key] or 0) - delta * (CELL + Strip() + VGAP)))
		Redraw()
	end)
end

local function UpdateTabs()
	for _, b in ipairs(tabButtons) do
		local on = b.key == view
		if on then Paint(b.edges, 1, 0.82, 0, 1) else Paint(b.edges, 0.35, 0.35, 0.35, 1) end
		local has = true
		if b.key == "bank" then
			has = DB().bankSaved ~= nil
		elseif b.key == "guild" then
			has = SavedGuild() ~= nil
		end
		if b.icon.SetDesaturated then b.icon:SetDesaturated(not has) end
		b.icon:SetAlpha(has and 1 or 0.6)
	end
	if allBox then allBox:SetChecked(AllOn()) end
	if rowsBox then
		local rows
		if AllOn() then rows = not DB().allCols else rows = DB().bagRows ~= false end
		rowsBox.rows = rows
		rowsBox:SetChecked(rows)
		rowsBox.text:SetText(rows and "Rows" or "Cols")
		rowsBox:SetShown(AllOn() or view == "bag")
	end
end

local function Anchor()
	local cb = ContainerFrameCombinedBags
	if not (holder and cb) then return end
	local s = Scale()
	holder:SetScale(s)
	holder:SetFrameStrata(Above(cb))
	holder:ClearAllPoints()
	local host = (panel and panel:IsShown()) and panel or cb
	holder:SetPoint("TOPRIGHT", host, "TOPLEFT", 1, -30)
	if panel then
		panel:SetScale(s)
		panel:SetFrameStrata(Above(cb))
		panel.blocker:SetFrameStrata(Above(cb))
	end
end

-- Lays out the blocks in the content frame; returns its width and height.
local function Render(blocks, W)
	local dx, dy = CELL + GAP, CELL + Strip() + VGAP
	if blocks.side then
		local total, deepest = 1, 0
		for _, b in ipairs(blocks) do
			total = math.max(total, b.col0 + b.cols)
			deepest = math.max(deepest, b.rows)
		end
		local gridW = total * dx - GAP
		W = math.max(MIN_W, gridW + 2 * PAD)
		local x0 = math.floor((W - gridW) / 2)
		local n = 0
		for h, b in ipairs(blocks) do
			local bx, w, c = x0 + b.col0 * dx, b.cols * dx - GAP, b.color
			local head = Head(h)
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", panel.content, "TOPLEFT", bx, 0)
			head:SetSize(w, HEAD)
			head.bg:SetColorTexture(c[1] * 0.45, c[2] * 0.45, c[3] * 0.45, 0.9)
			head.fs:SetTextColor(math.min(1, c[1] * 0.5 + 0.6), math.min(1, c[2] * 0.5 + 0.6), math.min(1, c[3] * 0.5 + 0.6))
			head.fs:SetWidth(w - 4)
			head.fs:SetText(b.label)
			head:Show()
			for _, cell in ipairs(b.cells) do
				n = n + 1
				local btn = Cell(n)
				if btn.jdSize ~= CELL then
					btn:SetSize(CELL, CELL)
					btn.jdSize = CELL
				end
				btn:ClearAllPoints()
				btn:SetPoint("TOPLEFT", panel.content, "TOPLEFT", bx + cell.c * dx, -(HEAD + 3 + cell.r * dy))
				FillCell(btn, cell.it)
				btn:Show()
			end
			local box = head.box
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", panel.content, "TOPLEFT", bx - 2, 1)
			box:SetSize(w + 4, HEAD + 3 + b.rows * dy - VGAP + 2)
			box.bg:Hide() -- frame only, as in the bags (user, 2026-12-08)
			Paint(box.edges, c[1], c[2], c[3], 0.9)
			box:Show()
		end
		return W, HEAD + 3 + deepest * dy - VGAP + 2, x0
	end
	local cols = 1
	for _, b in ipairs(blocks) do cols = math.max(cols, b.cols) end
	local gridW = cols * dx - GAP
	-- No black margins (user, 2026-12-07): as wide as the cells.
	W = math.max(MIN_W, gridW + 2 * PAD)
	local x0 = math.floor((W - gridW) / 2)
	local y, n, h = 0, 0, 0
	for bi, b in ipairs(blocks) do
		local top = y
		if b.label then
			h = h + 1
			local head = Head(h)
			local c = b.color
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", panel.content, "TOPLEFT", x0, -y)
			head:SetSize(gridW, HEAD)
			head.fs:SetWidth(gridW - 8)
			head.bg:SetColorTexture(c[1] * 0.45, c[2] * 0.45, c[3] * 0.45, 0.9)
			head.fs:SetTextColor(math.min(1, c[1] * 0.5 + 0.6), math.min(1, c[2] * 0.5 + 0.6), math.min(1, c[3] * 0.5 + 0.6))
			head.fs:SetText(b.label)
			head:Show()
			y = y + HEAD + 3
		end
		for _, cell in ipairs(b.cells) do
			n = n + 1
			local btn = Cell(n)
			if btn.jdSize ~= CELL then
				btn:SetSize(CELL, CELL)
				btn.jdSize = CELL
			end
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", panel.content, "TOPLEFT", x0 + cell.c * dx, -(y + cell.r * dy))
			FillCell(btn, cell.it)
			btn:Show()
		end
		y = y + b.rows * dy
		if b.label then
			local box, c = heads[h].box, b.color
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", panel.content, "TOPLEFT", x0 - 2, -top + 1)
			box:SetSize(gridW + 4, y - top - VGAP + 3)
			box.bg:Hide() -- frame only, as in the bags (user, 2026-12-08)
			Paint(box.edges, c[1], c[2], c[3], 0.9)
			box:Show()
		end
		-- No margin between sections (user, 2026-12-08): the next one's
		-- frame right under this one's.
		if bi < #blocks then y = y + (b.label and (3 - VGAP) or 8) end
	end
	-- The last section's frame reaches 2 below its rows: inside too.
	return W, math.max(y - VGAP + 3, 1), x0
end

Redraw = function()
	UpdateTabs()
	if not (panel and panel:IsShown()) then return end
	local cb = ContainerFrameCombinedBags
	local key = ViewKey()
	for _, b in ipairs(cells) do b:Hide() end
	for _, b in ipairs(subtabs) do b:Hide() end
	for _, h in ipairs(heads) do
		h:Hide()
		h.box:Hide()
	end
	panel.total:SetText("")
	panel.total:ClearAllPoints()
	panel.total:SetPoint("BOTTOMLEFT", PAD, 10)
	panel.gold:SetText("")
	for _, fs in ipairs(panel.parts) do fs:Hide() end
	panel.msg:Hide()
	panel.when:SetText("")
	Sizes()
	-- The totals in the font of the bag's own Total (user, 2026-12-07).
	local font, size, flags
	if ns.bagMoneyFont then font, size, flags = ns.bagMoneyFont() end
	if font and size then
		panel.total:SetFont(font, size, flags)
		panel.gold:SetFont(font, size, flags)
		FOOT = math.max(22, math.ceil(size) + 12)
	end
	local W = cb:GetWidth() or 400
	local blocks, why, title, sub = nil, nil, "", false
	local allParts -- All: "Bag 4g 42s", ... laid out below
	if key == "all" then
		title = "All: bag, bank, guild bank"
		local C = math.max(4, math.floor((W - 2 * PAD + GAP) / (CELL + GAP)))
		local sums, unknown
		blocks, sums, unknown = AllBlocks(C, DB().allCols)
		if #blocks == 0 then why = "Nothing here yet." end
		-- No Total here (user, 2026-12-08): each place's sum alone.
		allParts = {}
		for _, s in ipairs(SOURCES) do
			if sums[s] > 0 then
				allParts[#allParts + 1] = "|cff999999" .. SOURCE_NAME[s] .. "|r " .. Money(sums[s], unknown[s])
			end
		end
	elseif key == "bank" then
		title = "Bank"
		local s
		blocks, s = BankBlocks()
		if blocks then
			panel.when:SetText(When(s.at))
			local total, unknown = 0, false
			for _, c in ipairs(s.containers) do
				for _, it in pairs(c.items or {}) do
					local v, u = Value(it)
					total, unknown = total + v, unknown or u
				end
			end
			panel.total:SetText("Total: " .. Money(total, unknown))
		else
			why = "Visit your bank once: it is kept here."
		end
	elseif key == "guild" then
		local gname = select(2, GuildKey())
		local gb = SavedGuild()
		title = "Guild bank" .. (gname and (": " .. gname) or "")
		if not gname then
			why = "Not in a guild."
		elseif not gb then
			why = "Visit the guild bank once: it is kept here."
		else
			panel.when:SetText(When(gb.at))
			local tabs = {}
			for t = 1, (gb.numTabs or 8) do
				if gb.tabs[t] then tabs[#tabs + 1] = gb.tabs[t] end
			end
			local k = math.max(1, math.min(sel.guild or 1, #tabs))
			sel.guild = k
			local all, allUnknown, cur, curUnknown = 0, false, 0, false
			for i, tab in ipairs(tabs) do
				local v, u = 0, false
				for _, it in pairs(tab.items or {}) do
					local iv, iu = Value(it)
					v, u = v + iv, u or iu
				end
				all, allUnknown = all + v, allUnknown or u
				if i == k then cur, curUnknown = v, u end
				local b = SubTab(i)
				b.index, b.name, b.value = i, tab.name or ("Tab " .. i), Money(v, u)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + (i - 1) * 32, -TOP)
				if tab.icon then
					b.icon:SetTexture(tab.icon)
					b.icon:Show()
					b.text:Hide()
				else
					b.icon:Hide()
					b.text:SetText(i)
					b.text:Show()
				end
				if i == k then Paint(b.edges, 1, 0.82, 0, 1) else Paint(b.edges, 0.35, 0.35, 0.35, 1) end
				b:Show()
			end
			sub = true
			local tab = tabs[k]
			blocks = { GridBlock(tab.items or {}, GuildLayout(), 98) }
			if tab.locked and not (tab.items and next(tab.items)) then why = "This tab is closed to you." end
			panel.total:SetText((#tabs > 1 and ("This tab: " .. Money(cur, curUnknown) .. "    All: ") or "Total: ")
				.. Money(all, allUnknown))
			if gb.money then panel.gold:SetText("Gold: " .. Money(gb.money)) end
		end
	end
	panel.title:SetText(title)
	local top = TOP + (sub and SUBTABS or 4)
	local contentW, contentH = W, 60
	if blocks and #blocks > 0 then
		contentW, contentH = Render(blocks, W)
	end
	if why then
		panel.msg:SetText(why)
		panel.msg:Show()
	end
	W = contentW
	-- The bottom: a line under the rows, room above and below the text
	-- (user, 2026-12-08: it all stuck together).
	local lineH = math.max(panel.total:GetStringHeight() or 0, (size or 10) + 2)
	local BOTTOM, SPACE, MIN_GAP = 9, 5, 12
	panel.total:ClearAllPoints()
	panel.total:SetPoint("BOTTOMLEFT", PAD, BOTTOM)
	panel.gold:ClearAllPoints()
	panel.gold:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
	local hasFoot = (panel.total:GetText() or "") ~= ""
	local extra = 0
	-- All: the places' sums along the bottom, the first at the left edge, the
	-- last at the right, the gaps between them equal (user, 2026-12-08).
	-- Too narrow for that: one under another.
	if allParts and #allParts > 0 then
		hasFoot = true
		local n, widths, sum = #allParts, {}, 0
		for i, text in ipairs(allParts) do
			local fs = panel.parts[i]
			if not fs then
				fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				panel.parts[i] = fs
			end
			if font and size then fs:SetFont(font, size, flags) end
			fs:SetText(text)
			fs:Show()
			widths[i] = fs:GetStringWidth()
			sum = sum + widths[i]
			lineH = math.max(lineH, fs:GetStringHeight() or 0)
		end
		local gap = n > 1 and (W - 2 * PAD - sum) / (n - 1) or 0
		local stacked = n > 1 and gap < MIN_GAP
		local x = PAD
		for i = 1, n do
			local fs = panel.parts[i]
			fs:ClearAllPoints()
			if stacked then
				fs:SetPoint("BOTTOMLEFT", PAD, BOTTOM + (n - i) * (lineH + 2))
			else
				fs:SetPoint("BOTTOMLEFT", x, BOTTOM)
				x = x + widths[i] + gap
			end
		end
		if stacked then extra = (n - 1) * (lineH + 2) end
	end
	local foot = BOTTOM + extra + lineH + 2 * SPACE + 4
	if not panel.sep then
		panel.sep = panel:CreateTexture(nil, "ARTWORK")
		panel.sep:SetColorTexture(0.6, 0.6, 0.6, 0.5)
		panel.sep:SetHeight(1)
	end
	panel.sep:ClearAllPoints()
	panel.sep:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, foot - SPACE)
	panel.sep:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PAD, foot - SPACE)
	panel.sep:SetShown(hasFoot)
	-- No taller than the screen below the backpack's top.
	local most = math.max(120, (cb:GetTop() or 800) - 20 - top - foot)
	local clipH = math.min(contentH, most)
	panel.contentH, panel.clipH = contentH, clipH
	local off = math.max(0, math.min(scroll[key] or 0, contentH - clipH))
	scroll[key] = off
	panel.clip:ClearAllPoints()
	panel.clip:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top)
	panel.clip:SetSize(W, clipH)
	panel.content:ClearAllPoints()
	panel.content:SetPoint("TOPLEFT", panel.clip, "TOPLEFT", 0, off)
	panel.content:SetSize(W, contentH)
	if contentH > clipH then
		panel.bar:ClearAllPoints()
		panel.bar:SetHeight(math.max(10, clipH * clipH / contentH))
		panel.bar:SetPoint("TOPRIGHT", panel.clip, "TOPRIGHT", -5, -(off / contentH) * clipH)
		panel.bar:Show()
	else
		panel.bar:Hide()
	end
	panel:ClearAllPoints()
	panel:SetPoint("TOPRIGHT", cb, "TOPRIGHT", 0, 0)
	panel:SetSize(W, top + clipH + foot)
	Anchor()
end

-- The reagent bag's own window lies off the screen while its buttons sit in
-- the backpack: unseen with it (user, 2026-12-07: they showed through).
local function BagAlpha(a)
	local cb = ContainerFrameCombinedBags
	if cb and cb:IsShown() then cb:SetAlpha(a) end
	local reagent = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local f = _G["ContainerFrame" .. i]
		if f and f:IsShown() and f:GetID() == reagent then f:SetAlpha(a) end
	end
end

local function ShowView()
	local cb = ContainerFrameCombinedBags
	if not (cb and cb:IsShown()) then return end
	if view == "bag" and not AllOn() then
		if panel then panel:Hide() end
		BagAlpha(1)
	else
		if not panel then MakePanel() end
		panel:Show()
		BagAlpha(0)
		Redraw()
	end
	Anchor()
	UpdateTabs()
end

ns.bagAway = function() return panel and panel:IsShown() and true or false end

local function MakeTabs()
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetSize(36, #TABS * 40 + 88)
	holder:Hide()
	for i, def in ipairs(TABS) do
		local b = CreateFrame("Button", nil, holder)
		b.key = def.key
		b:SetSize(36, 36)
		b:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -(i - 1) * 40)
		b.bg = b:CreateTexture(nil, "BACKGROUND")
		b.bg:SetAllPoints()
		b.bg:SetColorTexture(0, 0, 0, 0.85)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetPoint("TOPLEFT", 3, -3)
		b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
		b.icon:SetTexture(def.icon)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.edges = Edges(b, 2)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetScript("OnClick", function()
			view = def.key
			local ok, err = pcall(ShowView)
			if not ok then Report("BankView tab", err) end
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText(def.label)
			if def.key == "bank" then
				local s = DB().bankSaved
				GameTooltip:AddLine(s and When(s.at) or "Visit your bank once.", 0.7, 0.7, 0.7)
			elseif def.key == "guild" then
				local gb = SavedGuild()
				GameTooltip:AddLine(not GuildKey() and "Not in a guild." or gb and When(gb.at) or "Visit the guild bank once.",
					0.7, 0.7, 0.7)
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		tabButtons[#tabButtons + 1] = b
	end
	-- All in one, on every tab.
	allBox = CreateFrame("CheckButton", nil, holder, "UICheckButtonTemplate")
	allBox:SetSize(28, 28)
	allBox:SetPoint("TOP", holder, "TOPRIGHT", -18, -(#TABS * 40) - 2)
	local label = allBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("TOP", allBox, "BOTTOM", 0, 2)
	label:SetText("All")
	allBox:SetScript("OnClick", function(self)
		DB().bagAllInOne = self:GetChecked() and true or nil
		local ok, err = pcall(ShowView)
		if not ok then Report("BankView all", err) end
	end)
	allBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("All in one")
		GameTooltip:AddLine("Bag, bank and guild bank together, in sections, priciest first.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	allBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Rows or Cols, for what is shown: the bag, or All (user, 2026-12-07);
	-- the button says the layout now, a click switches it. Not on the bank
	-- and guild bank: they keep the game's order.
	rowsBox = CreateFrame("CheckButton", nil, holder, "UICheckButtonTemplate")
	rowsBox:SetSize(28, 28)
	rowsBox:SetPoint("TOP", allBox, "BOTTOM", 0, -12)
	-- Its label says the layout now: Rows (ticked) or Cols.
	rowsBox.text = rowsBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	rowsBox.text:SetPoint("TOP", rowsBox, "BOTTOM", 0, 2)
	rowsBox:SetScript("OnClick", function()
		if AllOn() then
			DB().allCols = not DB().allCols or nil
			scroll.all = 0
			pcall(Redraw)
		else
			DB().bagRows = DB().bagRows == false
			if ns.bagRelayout then ns.bagRelayout() end
			UpdateTabs()
		end
	end)
	rowsBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(self.rows and "Rows" or "Cols")
		GameTooltip:AddLine(self.rows and "Sections one under another. Untick: side by side."
			or "Sections side by side. Tick: one under another.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	rowsBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Wire()
	local cb = ContainerFrameCombinedBags
	if not cb then return end
	MakeTabs()
	cb:HookScript("OnShow", function()
		holder:Show()
		local ok, err = pcall(ShowView)
		if not ok then Report("BankView show", err) end
		-- After the game and BagValue set the backpack's scale.
		C_Timer.After(0, function() pcall(Anchor) end)
	end)
	cb:HookScript("OnHide", function()
		view = "bag"
		if panel then panel:Hide() end
		holder:Hide()
		cb:SetAlpha(1)
	end)
	hooksecurefunc(cb, "SetScale", function() pcall(Anchor) end)
	cb:HookScript("OnSizeChanged", function() pcall(Redraw) end)
	if cb:IsShown() then
		holder:Show()
		pcall(ShowView)
	end
end

-- ------------------------------------------------------------ events
local redrawPending
local function SoonRedraw()
	if redrawPending or not (panel and panel:IsShown()) then return end
	redrawPending = true
	C_Timer.After(0.3, function()
		redrawPending = false
		local ok, err = pcall(Redraw)
		if not ok then Report("BankView redraw", err) end
	end)
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
	"PLAYERBANKBAGSLOTS_CHANGED", "BAG_UPDATE_DELAYED", "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED",
	"GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_MONEY", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
	"PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "GET_ITEM_INFO_RECEIVED", "BANK_TABS_CHANGED" }) do
	pcall(f.RegisterEvent, f, e)
end

local PI = Enum and Enum.PlayerInteractionType
f:SetScript("OnEvent", function(_, event, arg)
	local ok, err = pcall(function()
		if event == "PLAYER_LOGIN" then
			Wire()
			if BankPanel and BankPanel.SelectTab then
				hooksecurefunc(BankPanel, "SelectTab", function() SoonSaveBank(0.3) end)
			end
		elseif event == "BANKFRAME_OPENED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and PI and arg == PI.Banker) then
			bankOpen = true
			SoonSaveBank(0.5)
		elseif event == "BANKFRAME_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and PI and arg == PI.Banker) then
			bankOpen = false
		elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED"
			or event == "BAG_UPDATE_DELAYED" or event == "BANK_TABS_CHANGED" then
			if bankOpen then SoonSaveBank(0.3) end
			-- All shows the bags as they are now.
			if event == "BAG_UPDATE_DELAYED" and AllOn() then SoonRedraw() end
		elseif event == "GUILDBANKFRAME_OPENED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and PI and arg == PI.GuildBanker) then
			if not guildOpen then OnGuildOpen() end
		elseif event == "GUILDBANKFRAME_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and PI and arg == PI.GuildBanker) then
			guildOpen = false
			queue = {}
			waiting = nil
			if waitTimer then waitTimer:Cancel() waitTimer = nil end
		elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
			OnGuildSlots()
		elseif event == "GUILDBANK_UPDATE_MONEY" then
			local gb = guildOpen and GuildBank()
			if gb then
				SaveGuildMoney(gb)
				SoonRedraw()
			end
		elseif event == "GET_ITEM_INFO_RECEIVED" then
			-- Prices of items the client had not loaded yet.
			SoonRedraw()
		end
	end)
	if not ok then Report("BankView", err) end
end)
