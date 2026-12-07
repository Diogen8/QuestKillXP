-- Bag value (user, 2026-12-06):
--  * With the bags open every item shows what it sells for at a vendor (whole
--    stack) on a strip at its bottom, and the bag's bottom line the sum of all.
--    (First only while Alt was held; always on since the user asked.)
--  * The items sort themselves, the most valuable stack first, the cheapest last,
--    when the bags open or loot arrives. One move at a time, waiting for the game
--    to unlock each slot; stops in combat or if you pick something up.
-- Only PickupContainerItem: nothing protected.
local Container = C_Container or {}

local function LastBag()
	return NUM_BAG_SLOTS or 4
end

local function NumSlots(bag)
	return (Container.GetContainerNumSlots and Container.GetContainerNumSlots(bag)) or 0
end

-- Normal bags only: quivers, ammo pouches and soul bags take only their own items.
local function PlainBag(bag)
	if bag == 0 then return true end
	if not Container.GetContainerNumFreeSlots then return true end
	local ok, _, family = pcall(Container.GetContainerNumFreeSlots, bag)
	return ok and (family == 0 or family == nil)
end

local function Item(bag, slot)
	if not Container.GetContainerItemInfo then return end
	local ok, t = pcall(Container.GetContainerItemInfo, bag, slot)
	if ok and type(t) == "table" and t.itemID then return t end
end

local function SellPrice(id)
	local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not get then return end
	local ok, p = pcall(function() return select(11, get(id)) end)
	if ok and type(p) == "number" then return p end
end

-- Whole stack at a vendor; 0 when it can't be sold, nil while unknown.
local function StackValue(t)
	local p = SellPrice(t.itemID)
	if not p then return nil end
	return p * (t.stackCount or 1)
end

local function Pickup(bag, slot)
	if Container.PickupContainerItem then
		Container.PickupContainerItem(bag, slot)
	elseif PickupContainerItem then
		PickupContainerItem(bag, slot)
	end
end

-- Price for one slot with coin icons as in the item tooltip (user, 2026-12-06).
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:1:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:1:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:1:0|t"
-- Whole price, not rounded (user, 2026-12-06: "1 30" showed as "1"): every
-- coin that is not zero.
local function Short(c)
	local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local out = ""
	if g > 0 then out = out .. g .. GOLD end
	if s > 0 then out = out .. s .. SILVER end
	if k > 0 or out == "" then out = out .. k .. COPPER end
	return out
end

local function Coins(c)
	if GetCoinTextureString then return GetCoinTextureString(c) end
	return Short(c)
end

-- ------------------------------------------------------------ bag buttons
local function BagOf(btn)
	if btn.GetBagID then
		local ok, bag = pcall(btn.GetBagID, btn)
		if ok and bag then return bag end
	end
	local p = btn:GetParent()
	return p and p:GetID()
end

local function BagFrames()
	local list = {}
	if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then
		list[#list + 1] = ContainerFrameCombinedBags
	end
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local f = _G["ContainerFrame" .. i]
		if f and f:IsShown() then list[#list + 1] = f end
	end
	return list
end

-- Every shown item button of the open bags, once each.
local function Buttons()
	local out, seen = {}, {}
	local function Add(btn)
		if type(btn) == "table" and btn.GetID and not seen[btn] and btn:IsShown() then
			seen[btn] = true
			out[#out + 1] = btn
		end
	end
	for _, frame in ipairs(BagFrames()) do
		if frame.EnumerateValidItems then
			local ok, iter, state, start = pcall(frame.EnumerateValidItems, frame)
			if ok and iter then
				for _, btn in iter, state, start do Add(btn) end
			end
		end
		if type(frame.Items) == "table" then
			for _, btn in pairs(frame.Items) do Add(btn) end
		end
		local name = frame:GetName()
		if name then
			for i = 1, 40 do Add(_G[name .. "Item" .. i]) end
		end
	end
	return out
end

-- ------------------------------------------------------------ sections
-- Sections, in this order, each sorted by price (user, 2026-12-06): gear,
-- consumables, crafting materials, everything else, quest items, and last
-- what the Scrap addon will sell.
local GROUP_GEAR, GROUP_USE, GROUP_CRAFT, GROUP_ITEM, GROUP_QUEST, GROUP_JUNK = 1, 2, 3, 4, 5, 6

local function IsJunk(t, bag, slot)
	local S = _G.Scrap
	if type(S) ~= "table" or type(S.IsJunk) ~= "function" then return false end
	local ok, junk = pcall(S.IsJunk, S, t.itemID, bag, slot)
	return ok and junk and true or false
end

local function IsQuest(t, bag, slot)
	if Container.GetContainerItemQuestInfo then
		local ok, info = pcall(Container.GetContainerItemQuestInfo, bag, slot)
		if ok and type(info) == "table" and (info.isQuestItem or info.questID) then return true end
	end
	local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	if instant then
		local ok, classID = pcall(function() return select(6, instant(t.itemID)) end)
		if ok and classID == (Enum and Enum.ItemClass and Enum.ItemClass.Questitem or 12) then return true end
	end
	return false
end

-- Item classes: 0 consumable, 2 weapon, 4 armor (rings, necks, trinkets,
-- shields too), 5 reagent, 7 trade goods.
local function ClassOf(id)
	local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	if not instant then return end
	local ok, classID = pcall(function() return select(6, instant(id)) end)
	if ok then return classID end
end

local function IsCraftingReagent(id)
	local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not get then return false end
	local ok, r = pcall(function() return select(17, get(id)) end)
	return ok and r == true
end

local function Group(t, bag, slot)
	if IsJunk(t, bag, slot) then return GROUP_JUNK end
	if IsQuest(t, bag, slot) then return GROUP_QUEST end
	local class = ClassOf(t.itemID)
	if class == 2 or class == 4 then return GROUP_GEAR end
	if class == 0 then return GROUP_USE end
	if class == 5 or class == 7 or IsCraftingReagent(t.itemID) then return GROUP_CRAFT end
	return GROUP_ITEM
end

-- Frame round the slot and a light tint of the same colour over the icon,
-- per section; Scrap's get a dark veil instead.
local LOOK = {
	[GROUP_GEAR] = { color = { 1, 0.55, 0.1 }, tint = 0.15 },
	[GROUP_USE] = { color = { 0.2, 0.9, 0.85 }, tint = 0.15 },
	[GROUP_CRAFT] = { color = { 0.35, 0.6, 1 }, tint = 0.18 },
	[GROUP_QUEST] = { color = { 1, 0.82, 0 }, tint = 0.15 },
	[GROUP_JUNK] = { color = { 0.75, 0.2, 0.2 }, veil = 0.45 },
}

-- ------------------------------------------------------------ prices
local shownPrices = false
local totalText

-- Height of the price strip under each cell; the rows of the bag are pushed
-- apart by as much (SpreadRows below).
local STRIP = 12

local function PriceLabel(btn)
	if btn.jdPrice then return btn.jdPrice end
	-- The icon keeps the whole cell; the price goes on a strip UNDER it, in the
	-- room made by pushing the next row down (user, 2026-12-06).
	-- On a frame of its own above the button, so the button's own textures
	-- never draw over it.
	local holder = CreateFrame("Frame", nil, btn)
	holder:SetAllPoints(btn)
	holder:SetFrameLevel(btn:GetFrameLevel() + 5)
	local bg = holder:CreateTexture(nil, "BACKGROUND")
	bg:SetColorTexture(0, 0, 0, 0.85)
	bg:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, 0)
	bg:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, 0)
	bg:SetHeight(STRIP - 1)
	bg:SetDrawLayer("BACKGROUND", 1)
	local fs = holder:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	fs:SetPoint("CENTER", bg, "CENTER", 0, 0)
	-- Section look: a tint or dark veil over the icon and a 2 px frame round
	-- the cell and its strip.
	local dim = holder:CreateTexture(nil, "BACKGROUND", nil, 0)
	dim:SetColorTexture(0, 0, 0, 1)
	dim:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
	dim:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
	dim:Hide()
	local edges = {}
	local low = -(STRIP - 1)
	for i, pts in ipairs({
		{ "TOPLEFT", 0, "TOPRIGHT", 0, true }, { "BOTTOMLEFT", low, "BOTTOMRIGHT", low, true },
		{ "TOPLEFT", 0, "BOTTOMLEFT", low, false }, { "TOPRIGHT", 0, "BOTTOMRIGHT", low, false },
	}) do
		local e = holder:CreateTexture(nil, "BORDER")
		e:SetPoint(pts[1], btn, pts[1], 0, pts[2])
		e:SetPoint(pts[3], btn, pts[3], 0, pts[4])
		if pts[5] then e:SetHeight(2) else e:SetWidth(2) end
		e:Hide()
		edges[i] = e
	end
	btn.jdPrice = { fs = fs, bg = bg, dim = dim, edges = edges }
	return btn.jdPrice
end

local function Decorate(label, group, faint)
	local look = group and LOOK[group]
	if faint then
		label.dim:Hide()
	elseif look and look.veil then
		label.dim:SetColorTexture(0, 0, 0, look.veil)
		label.dim:Show()
	elseif look and look.tint then
		local c = look.color
		label.dim:SetColorTexture(c[1], c[2], c[3], look.tint)
		label.dim:Show()
	else
		label.dim:Hide()
	end
	for _, e in ipairs(label.edges) do
		if look then
			local c = look.color
			e:SetColorTexture(c[1], c[2], c[3], faint and 0.35 or 0.95)
			e:Show()
		else
			e:Hide()
		end
	end
end

local function HideLabel(label)
	label.fs:Hide()
	label.bg:Hide()
	Decorate(label, nil)
end

local function HidePrices()
	for _, btn in ipairs(Buttons()) do
		if btn.jdPrice then HideLabel(btn.jdPrice) end
	end
	-- Buttons of bags closed meanwhile too.
	if ContainerFrameCombinedBags then
		for _, btn in ipairs({ ContainerFrameCombinedBags:GetChildren() }) do
			if btn.jdPrice then HideLabel(btn.jdPrice) end
		end
	end
	if totalText then totalText:Hide() end
	shownPrices = false
end

local function TotalLabel()
	local host = ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() and ContainerFrameCombinedBags
		or BagFrames()[1]
	if not host then return end
	-- On a frame of its own above the bag's money line, which would cover it.
	if not totalText then
		local holder = CreateFrame("Frame", nil, UIParent)
		holder:SetSize(1, 1)
		totalText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		totalText.holder = holder
	end
	local holder = totalText.holder
	holder:SetParent(host)
	holder:SetFrameLevel(host:GetFrameLevel() + 50)
	holder:ClearAllPoints()
	holder:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 16, 13)
	holder:Show()
	totalText:ClearAllPoints()
	totalText:SetPoint("LEFT", holder, "LEFT", 0, 0)
	-- The same font as the game's own money on the right (user, 2026-12-06:
	-- ours was smaller).
	local money = host.MoneyFrame or (host:GetName() and _G[host:GetName() .. "MoneyFrame"])
	local copper = money and (money.CopperButton or (money:GetName() and _G[money:GetName() .. "CopperButton"]))
	local mfs = copper and copper.GetFontString and copper:GetFontString()
	if not mfs and copper and copper:GetName() then mfs = _G[copper:GetName() .. "Text"] end
	local font, size, flags
	if mfs and mfs.GetFont then font, size, flags = mfs:GetFont() end
	if font and size then
		totalText:SetFont(font, size, flags)
	else
		totalText:SetFontObject("NumberFontNormal")
	end
	return totalText
end

-- What the Scrap addon will get for the items it marked to sell (user,
-- 2026-12-06): its own list, through its public Scrap:IterateJunk().
local function JunkValue()
	local S = _G.Scrap
	if type(S) ~= "table" or type(S.IterateJunk) ~= "function" then return end
	local ok, sum = pcall(function()
		local total = 0
		for bag, slot in S:IterateJunk() do
			local t = Item(bag, slot)
			local v = t and StackValue(t)
			if v then total = total + v end
		end
		return total
	end)
	return ok and sum or nil
end

-- ------------------------------------------------------------ bigger slots
-- The bags bigger so the prices fit at full size, the same size in every slot
-- (user, 2026-12-06: "bigger, not smaller"). The game sets the bags' scale
-- itself (to fit the screen); ours multiplies it, from 1.15 up to as much as
-- the longest price needs, at most 1.3 (1.6 was too big, user); past that the
-- prices get smaller, all alike.
local BAG_SCALE = 1.15

local function ScaleBags()
	local frames = { ContainerFrameCombinedBags }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
	for _, fr in pairs(frames) do
		if fr and fr:IsShown() then
			local cur = fr:GetScale() or 1
			-- The game's own scale: what it set since we last did, or what we
			-- multiplied last time.
			if not fr.jdScaled or math.abs(cur - fr.jdScaled) > 0.001 then fr.jdGame = cur end
			local want = (fr.jdGame or cur) * BAG_SCALE
			if math.abs(cur - want) > 0.001 then fr:SetScale(want) end
			fr.jdScaled = want
		end
	end
end

local function WantScale(base, fitted)
	if not (base and fitted and fitted > 0) then return end
	-- Scale zooms the slot and the text alike, so the fitted size stays: the
	-- text on screen is fitted * scale; wanted as big as full size at 1.15.
	local want = math.min(1.3, math.max(1.15, 1.15 * base / fitted))
	if math.abs(want - BAG_SCALE) > 0.02 then
		BAG_SCALE = want
		pcall(ScaleBags)
	end
end

-- The whole price in the slot (user, 2026-12-06: "2 25" ran out of it), and
-- one size for every slot (user: some prices were smaller than others): the
-- biggest size at which the longest of them still fits.
local function FitSize(btn, fs, text)
	local font = fs:GetFont()
	fs.baseSize = fs.baseSize or select(2, fs:GetFont()) or 10
	local room = (btn:GetWidth() or 37) - 3
	local size = math.floor(fs.baseSize + 0.5)
	if not font then return size end
	while size > 6 do
		fs:SetFont(font, size, "OUTLINE")
		fs:SetText(text)
		if (fs:GetStringWidth() or 0) <= room then break end
		size = size - 1
	end
	return size
end

local Plan -- below, with the sorting

local function ShowPrices()
	local total, unknown = 0, false
	local counted = {}
	local shown, minSize = {}, math.huge
	local _, _, blockOf = Plan(false)
	for _, btn in ipairs(Buttons()) do
		local bag, slot = BagOf(btn), btn:GetID()
		local t = bag and slot and Item(bag, slot)
		local label = PriceLabel(btn)
		local v = t and StackValue(t)
		if t and not v then unknown = true end
		if t then
			Decorate(label, Group(t, bag, slot))
		else
			-- An empty cell inside a section's columns: the section's frame, faint.
			Decorate(label, blockOf and bag and blockOf[bag .. ":" .. slot], true)
		end
		-- The strip under every item (the icon sits above it), the price on it
		-- when it sells.
		if t then label.bg:Show() else label.bg:Hide() end
		if v and v > 0 then
			minSize = math.min(minSize, FitSize(btn, label.fs, Short(v)))
			shown[#shown + 1] = label.fs
			label.fs:Show()
			local key = bag .. ":" .. slot
			if not counted[key] then counted[key] = true total = total + v end
		else
			label.fs:Hide()
		end
	end
	for _, fs in ipairs(shown) do
		local font = fs:GetFont()
		if font then fs:SetFont(font, minSize, "OUTLINE") end
	end
	-- Shrunk to fit: the bag grows by as much, so the text is full size on screen.
	local base = shown[1] and shown[1].baseSize
	if base and minSize ~= math.huge then WantScale(base, minSize) end
	local tl = TotalLabel()
	if tl then
		local text = "Total: " .. Coins(total) .. (unknown and " |cff999999+?|r" or "")
		local junk = JunkValue()
		if junk and junk > 0 then text = text .. "    |cffffd200Scrap:|r " .. Coins(junk) end
		tl:SetText(text)
		tl:Show()
	end
	shownPrices = true
end

-- Always on while the bags are open (user, 2026-12-06: not only with Alt).
local function RefreshPrices()
	if #BagFrames() > 0 then
		ShowPrices()
	elseif shownPrices then
		HidePrices()
	end
end

-- ------------------------------------------------------------ sort by price
-- The grid of the Combined Backpack as last seen open, kept for sorting while
-- the bags are closed (user, 2026-12-06: the sorting looked bad on screen).
-- Saved, so it works right after logging in too. Dropped when the bags change.
local function CachedGrid()
	local grid = type(QuestKillXPDB) == "table" and QuestKillXPDB.bagGrid
	if type(grid) ~= "table" or #grid == 0 then return end
	local total = 0
	for bag = 0, LastBag() do
		if PlainBag(bag) then total = total + NumSlots(bag) end
	end
	if total ~= #grid then return end
	for _, s in ipairs(grid) do
		if type(s) ~= "table" or not (s.bag and s.slot and s.top and s.left) or s.slot > NumSlots(s.bag) then return end
	end
	return grid
end

local function SaveGrid(order)
	if type(QuestKillXPDB) ~= "table" then return end
	local grid = {}
	for i, s in ipairs(order) do grid[i] = { bag = s.bag, slot = s.slot, top = s.top, left = s.left } end
	QuestKillXPDB.bagGrid = grid
end

-- The slots of the normal bags in the order you see them: in the Combined
-- Backpack read off the screen (top row first, left to right), or as last seen
-- when it is closed; else bag by bag.
local function SlotOrder()
	local order = {}
	if not (ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown()) then
		local grid = CachedGrid()
		if grid then return grid end
	end
	if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then
		local list = {}
		for _, btn in ipairs(Buttons()) do
			local bag, slot = BagOf(btn), btn:GetID()
			local top, left = btn:GetTop(), btn:GetLeft()
			if bag and slot and slot > 0 and top and left and bag >= 0 and bag <= LastBag() and PlainBag(bag) then
				list[#list + 1] = { bag = bag, slot = slot, top = top, left = left }
			end
		end
		table.sort(list, function(a, b)
			if math.abs(a.top - b.top) > 2 then return a.top > b.top end
			return a.left < b.left
		end)
		local seen = {}
		for _, s in ipairs(list) do
			local k = s.bag .. ":" .. s.slot
			if not seen[k] then seen[k] = true order[#order + 1] = s end
		end
		if #order > 0 then
			SaveGrid(order)
			return order
		end
	end
	for bag = 0, LastBag() do
		if PlainBag(bag) then
			for slot = 1, NumSlots(bag) do order[#order + 1] = { bag = bag, slot = slot } end
		end
	end
	return order
end

local function Key(t)
	return t and ((t.hyperlink or tostring(t.itemID)) .. "#" .. (t.stackCount or 1)) or ""
end

local function ItemOrder(a, b)
	if a.g ~= b.g then return a.g < b.g end
	if a.v ~= b.v then return a.v > b.v end
	if a.t.itemID ~= b.t.itemID then return a.t.itemID < b.t.itemID end
	if (a.t.stackCount or 1) ~= (b.t.stackCount or 1) then return (a.t.stackCount or 1) > (b.t.stackCount or 1) end
	return a.key < b.key
end

-- Where the sorted items go. In the Combined Backpack each section gets whole
-- columns of its own, as many as it needs, filled top to bottom (user,
-- 2026-12-06); blockOf names the section of every cell of its columns. When
-- the sections don't fit in the columns, or bags are open one by one: row by
-- row, as before.
local function Places(order, items)
	if not (order[1] and order[1].left) then return order end
	local cols = {}
	for _, s in ipairs(order) do
		local col
		for _, c in ipairs(cols) do
			if math.abs(c.left - s.left) <= 2 then col = c break end
		end
		if not col then col = { left = s.left } cols[#cols + 1] = col end
		col[#col + 1] = s
	end
	table.sort(cols, function(a, b) return a.left < b.left end)
	for _, c in ipairs(cols) do
		table.sort(c, function(a, b) return a.top > b.top end)
	end
	-- The sections and their sizes, in order.
	local groups, i = {}, 1
	while i <= #items do
		local g, n = items[i].g, 0
		while items[i + n] and items[i + n].g == g do n = n + 1 end
		groups[#groups + 1] = { g = g, n = n }
		i = i + n
	end
	-- Fewest columns for each, side by side.
	local col = 1
	for _, gr in ipairs(groups) do
		local room, c = 0, 0
		while room < gr.n and col <= #cols do
			room = room + #cols[col]
			col, c = col + 1, c + 1
		end
		if room < gr.n then return order end
		gr.cols = c
	end
	-- The columns left over shared out by section size (user, 2026-12-06):
	-- whole parts first, then the biggest remainders.
	local spare, total = #cols - (col - 1), #items
	if spare > 0 and total > 0 then
		local given = 0
		for _, gr in ipairs(groups) do
			local share = spare * gr.n / total
			gr.extra = math.floor(share)
			gr.rest = share - gr.extra
			given = given + gr.extra
		end
		local byRest = {}
		for k, gr in ipairs(groups) do byRest[k] = gr end
		table.sort(byRest, function(a, b)
			if a.rest ~= b.rest then return a.rest > b.rest end
			return a.n > b.n
		end)
		for k = 1, spare - given do byRest[k].extra = byRest[k].extra + 1 end
	end
	local places, used, blockOf = {}, {}, {}
	col, i = 1, 1
	for _, gr in ipairs(groups) do
		local block = {}
		for _ = 1, gr.cols + (gr.extra or 0) do
			if cols[col] then
				for _, s in ipairs(cols[col]) do block[#block + 1] = s end
			end
			col = col + 1
		end
		if #block < gr.n then return order end
		for k, s in ipairs(block) do
			local key = s.bag .. ":" .. s.slot
			blockOf[key] = gr.g
			if k <= gr.n then places[#places + 1] = s used[key] = true end
		end
	end
	for _, s in ipairs(order) do
		if not used[s.bag .. ":" .. s.slot] then places[#places + 1] = s end
	end
	return places, blockOf
end

-- The plan: slots in the order the sorted items fill them, the sorted items,
-- and the sections' columns. nil while the game is moving something, if
-- stopOnLock.
function Plan(stopOnLock)
	local order = SlotOrder()
	local items = {}
	for _, s in ipairs(order) do
		local t = Item(s.bag, s.slot)
		if t then
			if t.isLocked and stopOnLock then return nil end
			items[#items + 1] = { t = t, v = StackValue(t) or -1, key = Key(t), g = Group(t, s.bag, s.slot) }
		end
	end
	table.sort(items, ItemOrder)
	local places, blockOf = Places(order, items)
	return places, items, blockOf
end

local sorting, sortTicker, sortSteps, sortQuiet
local autoBroken -- a run hit MAX_STEPS: no more automatic runs this session
local MAX_STEPS = 400

local function StopSort(msg)
	sorting = false
	if sortTicker then sortTicker:Cancel() sortTicker = nil end
	if msg and not sortQuiet and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffffd200Bags:|r " .. msg) end
	C_Timer.After(0.2, RefreshPrices)
end

-- One move; false when nothing is left to do.
local function SortStep()
	-- Wanted: by section, then stack value, high to low; unknown and
	-- unsellable last. order: the slots in the order they get filled.
	local order, items = Plan(true)
	if not order then return true end -- the game is still moving something
	local cur = {}
	for i, s in ipairs(order) do cur[i] = Item(s.bag, s.slot) or false end
	for i = 1, #items do
		local want = items[i]
		if Key(cur[i] or nil) ~= want.key then
			local j
			for k = i + 1, #order do
				if cur[k] and Key(cur[k]) == want.key then j = k break end
			end
			if not j then return false end
			local a, b = order[i], order[j]
			local here = cur[i]
			if here and here.itemID == want.t.itemID then
				-- Same item, other stack: dropping on it would merge them. Move
				-- the one in the way to an empty slot first.
				local e
				for k = #order, i + 1, -1 do
					if not cur[k] then e = k break end
				end
				if not e then return false end
				Pickup(a.bag, a.slot)
				Pickup(order[e].bag, order[e].slot)
			else
				Pickup(b.bag, b.slot)
				Pickup(a.bag, a.slot) -- empty: a move; taken: a swap
			end
			if GetCursorInfo() then ClearCursor() end
			return true
		end
	end
	return false
end

-- quiet: the automatic run; no chat lines, leaves the cursor alone.
local function StartSort(quiet)
	if sorting then
		if not quiet then sortQuiet = false StopSort("sorting stopped.") end
		return
	end
	sortQuiet = quiet and true or false
	if InCombatLockdown() then StopSort("not in combat.") return end
	if GetCursorInfo() then
		if quiet then return end
		ClearCursor()
	end
	sorting, sortSteps = true, 0
	sortTicker = C_Timer.NewTicker(0.12, function()
		local ok, err = pcall(function()
			if InCombatLockdown() then StopSort("stopped: combat.") return end
			if GetCursorInfo() then StopSort("stopped.") return end
			sortSteps = sortSteps + 1
			if sortSteps > MAX_STEPS then
				if sortQuiet then autoBroken = true end
				StopSort("stopped after " .. MAX_STEPS .. " moves.")
				return
			end
			if not SortStep() then StopSort() end
		end)
		if not ok then
			StopSort()
			if QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue sort", err) end
		end
	end)
end

-- ------------------------------------------------------------ automatic sort
-- Always on, no button (user, 2026-12-06: "auto-sort, why the icon"). Only
-- while the bags are closed, so the moving is never seen (user): when they
-- close, when loot lands in them, after combat and after a vendor, mailbox,
-- bank, auction house or trade closes (never while one is open).
local function Shown(name)
	local f = _G[name]
	return f and f.IsShown and f:IsShown()
end

local function Busy()
	if InCombatLockdown() or GetCursorInfo() then return true end
	for _, n in ipairs({ "MerchantFrame", "MailFrame", "BankFrame", "AuctionFrame", "AuctionHouseFrame",
		"TradeFrame", "GuildBankFrame", "SendMailFrame" }) do
		if Shown(n) then return true end
	end
	return false
end

-- Off in the options (QuestKillXPDB.noBagSort): prices stay, no moving.
local function AutoSortOff()
	return type(QuestKillXPDB) == "table" and QuestKillXPDB.noBagSort and true or false
end

local function AutoSort()
	if AutoSortOff() then return end
	if autoBroken or sorting or #BagFrames() > 0 or Busy() then return end
	-- The Combined Backpack seen once at least, so the layout is known.
	if CachedGrid() == nil and (not GetCVarBool or GetCVarBool("combinedBags") ~= false) then return end
	StartSort(true)
end

local autoPending
local function SoonAutoSort(delay)
	if autoPending or sorting then return end
	autoPending = true
	C_Timer.After(delay or 0.6, function()
		autoPending = false
		local ok, err = pcall(AutoSort)
		if not ok and QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue auto", err) end
	end)
end

-- ------------------------------------------------------------ rows apart
-- Room for the price strips: every row of a bag moves down by STRIP times its
-- number (the top row stays), the bag grows by as much (user, 2026-12-06).
-- The game lays the buttons out again now and then; each time we read where
-- it put them and redo it. Out of combat only.
local function FrameButtons(frame)
	local out, seen = {}, {}
	local function Add(btn)
		if type(btn) == "table" and btn.GetID and btn.GetPoint and not seen[btn] and btn:IsShown() then
			seen[btn] = true
			out[#out + 1] = btn
		end
	end
	if frame.EnumerateValidItems then
		local ok, iter, state, start = pcall(frame.EnumerateValidItems, frame)
		if ok and iter then
			for _, btn in iter, state, start do Add(btn) end
		end
	end
	if type(frame.Items) == "table" then
		for _, btn in pairs(frame.Items) do Add(btn) end
	end
	local name = frame:GetName()
	if name then
		for i = 1, 40 do Add(_G[name .. "Item" .. i]) end
	end
	return out
end

local function Ours(btn, frame)
	local m = btn.jdMine
	if not m or btn:GetNumPoints() ~= 1 then return false end
	local p, rel, rp, x, y = btn:GetPoint(1)
	return p == "TOPLEFT" and rel == frame and rp == "TOPLEFT"
		and math.abs((x or 0) - m.x) < 0.01 and math.abs((y or 0) - m.y) < 0.01
end

local function SpreadFrame(frame)
	if not (frame and frame:IsShown()) or InCombatLockdown() then return end
	local btns = FrameButtons(frame)
	if #btns == 0 then return end
	local allOurs = true
	for _, b in ipairs(btns) do
		if not Ours(b, frame) then allOurs = false break end
	end
	local h = frame:GetHeight() or 0
	local heightOurs = frame.jdH and math.abs(h - frame.jdH) < 0.01
	if allOurs and heightOurs then return end
	if not allOurs then
		-- Put ours back where the game had them, then read every button's place.
		for _, b in ipairs(btns) do
			if Ours(b, frame) then
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", frame, "TOPLEFT", b.jdBase.x, b.jdBase.y)
			end
		end
		local fl, ft = frame:GetLeft(), frame:GetTop()
		if not (fl and ft) then return end
		for _, b in ipairs(btns) do
			local l, t = b:GetLeft(), b:GetTop()
			if not (l and t) then return end
			b.jdBase = { x = l - fl, y = t - ft }
		end
	end
	-- Rows from the top, by the game's places.
	local tops = {}
	for _, b in ipairs(btns) do
		local y, found = b.jdBase.y, false
		for _, t in ipairs(tops) do
			if math.abs(t - y) <= 2 then found = true break end
		end
		if not found then tops[#tops + 1] = y end
	end
	table.sort(tops, function(a, b) return a > b end)
	local function Row(y)
		for i, t in ipairs(tops) do
			if math.abs(t - y) <= 2 then return i - 1 end
		end
		return 0
	end
	for _, b in ipairs(btns) do
		local x, y = b.jdBase.x, b.jdBase.y - Row(b.jdBase.y) * STRIP
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
		b.jdMine = { x = x, y = y }
	end
	local base = heightOurs and frame.jdBaseH or h
	frame.jdBaseH = base
	frame.jdH = base + #tops * STRIP
	frame:SetHeight(frame.jdH)
end

local function SpreadRows()
	for _, fr in ipairs(BagFrames()) do
		local ok, err = pcall(SpreadFrame, fr)
		if not ok and QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue rows", err) end
	end
end

local spreadPending
local function SoonSpread()
	if spreadPending then return end
	spreadPending = true
	C_Timer.After(0, function()
		spreadPending = false
		SpreadRows()
	end)
end

-- ------------------------------------------------------------ wiring
local function OnBagShow()
	pcall(ScaleBags)
	SoonSpread()
	-- Opened mid-sort: let it finish out of sight next time instead.
	if sorting and sortQuiet then StopSort() end
	C_Timer.After(0, RefreshPrices)
end

local function OnBagHide()
	C_Timer.After(0, function()
		if #BagFrames() == 0 then
			HidePrices()
			SoonAutoSort(0.1)
		else
			RefreshPrices()
		end
	end)
end

local function WatchBagFrames()
	local frames = { ContainerFrameCombinedBags }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
	for _, f in pairs(frames) do
		if f then
			f:HookScript("OnShow", OnBagShow)
			f:HookScript("OnHide", OnBagHide)
		end
	end
end

local pendingRefresh
local function SoonRefresh()
	if pendingRefresh then return end
	pendingRefresh = true
	C_Timer.After(0.1, function()
		pendingRefresh = false
		RefreshPrices()
	end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "MERCHANT_CLOSED", "MAIL_CLOSED", "BANKFRAME_CLOSED",
	"AUCTION_HOUSE_CLOSED", "TRADE_CLOSED", "PLAYER_ENTERING_WORLD" }) do
	pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, event)
	local ok, err = pcall(function()
		if event == "PLAYER_LOGIN" then
			WatchBagFrames()
			if type(UpdateContainerFrameAnchors) == "function" then
				hooksecurefunc("UpdateContainerFrameAnchors", function() pcall(ScaleBags) SoonSpread() end)
			end
			-- The game laying the buttons out again: rows apart again.
			local frames = { ContainerFrameCombinedBags }
			for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
			for _, fr in pairs(frames) do
				for _, m in ipairs({ "UpdateItemLayout", "UpdateFrameSize", "Update" }) do
					if fr and type(fr[m]) == "function" then hooksecurefunc(fr, m, SoonSpread) end
				end
			end
			-- Marking or unmarking an item in Scrap changes its sum and moves
			-- the item into or out of the Scrap section.
			if type(_G.Scrap) == "table" and type(_G.Scrap.ToggleJunk) == "function" then
				hooksecurefunc(_G.Scrap, "ToggleJunk", function()
					SoonRefresh()
					SoonAutoSort(0.3)
				end)
			end
		elseif event == "BAG_UPDATE_DELAYED" or event == "GET_ITEM_INFO_RECEIVED" then
			SoonRefresh()
			SoonSpread()
			-- Something new in the bags (not our own moves).
			if event == "BAG_UPDATE_DELAYED" and not sorting then SoonAutoSort() end
		else
			-- Combat over, a vendor or mailbox closed: catch up, out of sight.
			SoonSpread()
			SoonAutoSort(1)
		end
	end)
	if not ok and QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue", err) end
end)
