-- Bag value (user, 2026-12-06):
--  * With the bags open every item shows what it sells for at a vendor (whole
--    stack) on a strip at its bottom, and the bag's bottom line the sum of all.
--    (First only while Alt was held; always on since the user asked.)
--  * The items sort themselves, the most valuable stack first, the cheapest last,
--    when the bags open or loot arrives. One move at a time, waiting for the game
--    to unlock each slot; stops in combat or if you pick something up.
-- Only PickupContainerItem: nothing protected.
local _, ns = ...
local Container = C_Container or {}

local function LastBag()
	return NUM_BAG_SLOTS or 4
end

local function NumSlots(bag)
	return (Container.GetContainerNumSlots and Container.GetContainerNumSlots(bag)) or 0
end

local REAGENT_BAG = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5

-- The reagent bag shown inside the Combined Backpack, its items in their
-- sections, its empty slots in Crafting (user, 2026-12-07).
local function Absorbed()
	local cb = ContainerFrameCombinedBags
	return (cb and cb:IsShown() and NumSlots(REAGENT_BAG) > 0) and true or false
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
-- drop: leave out the smallest coins (1: copper, 2: copper and silver) when
-- a bigger one is there; only for a price too long for its cell (FitPrice).
local function Short(c, drop)
	drop = drop or 0
	local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local out = ""
	if g > 0 then out = out .. g .. GOLD end
	if s > 0 and not (drop >= 2 and g > 0) then out = out .. s .. SILVER end
	if (k > 0 and not (drop >= 1 and (g > 0 or s > 0))) or out == "" then out = out .. k .. COPPER end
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

-- The reagent bag's own window, when open.
local function ReagentFrame()
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local f = _G["ContainerFrame" .. i]
		if f and f:IsShown() and f:GetID() == REAGENT_BAG then return f end
	end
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
-- Recipes: a section of their own after crafting (user, 2026-12-07).
local GROUP_GEAR, GROUP_USE, GROUP_CRAFT, GROUP_RECIPE, GROUP_ITEM, GROUP_QUEST, GROUP_JUNK = 1, 2, 3, 4, 5, 6, 7
-- The hearthstone: a place of its own, not among the other items (user,
-- 2026-12-07); sorted first, laid out apart (Places).
local GROUP_HOME = 0
local HEARTHSTONE = 6948
-- Hunters' arrows and bullets, warlocks' soul shards: sections of their own,
-- between Use and Crafting (user, 2026-12-07: their bags' slots hung in rows
-- under the grid). The quiver's and pouch's empty slots go into Ammo, the
-- soul bag's into Shards, as the reagent bag's go into Crafting.
local GROUP_AMMO, GROUP_SOUL = 2.3, 2.6
-- Their bags hold nothing else: no other empty slots drawn among them (user,
-- 2026-12-07: a 14-slot soul bag showed a 15th cell).
local function OwnSlots(g) return g == GROUP_AMMO or g == GROUP_SOUL end
local SOUL_SHARD = 6265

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

local hearthSpell
local function IsHearthstone(id)
	if id == HEARTHSTONE then return true end
	-- Other items that cast the same spell (Forever's own hearthstones).
	if not GetItemSpell then return false end
	if not hearthSpell then
		local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
		local ok, name = pcall(get, 8690)
		hearthSpell = ok and name or nil
	end
	if not hearthSpell then return false end
	local ok, name = pcall(GetItemSpell, id)
	return ok and name == hearthSpell
end

local function IsCrate(t)
	local name = t.hyperlink and t.hyperlink:match("%[(.-)%]")
	return (name and name:find("Waylaid Crate", 1, true) == 1) and true or false
end

local function Group(t, bag, slot)
	if IsHearthstone(t.itemID) then return GROUP_HOME end
	if t.itemID == SOUL_SHARD then return GROUP_SOUL end
	-- Incendicite Ore: Other, by hand (user, 2026-12-08); the game calls it
	-- a quest item.
	if t.itemID == 3340 or (t.hyperlink and t.hyperlink:find("[Incendicite Ore]", 1, true)) then return GROUP_ITEM end
	if IsJunk(t, bag, slot) then return GROUP_JUNK end
	if IsQuest(t, bag, slot) then return GROUP_QUEST end
	-- Waylaid Crates are filled with crafting goods: Crafting, not Use
	-- (user, 2026-12-07).
	if IsCrate(t) then return GROUP_CRAFT end
	local class = ClassOf(t.itemID)
	if class == 6 then return GROUP_AMMO end
	if class == 2 or class == 4 then return GROUP_GEAR end
	if class == 0 then return GROUP_USE end
	if class == 9 then return GROUP_RECIPE end
	if class == 5 or class == 7 or IsCraftingReagent(t.itemID) then return GROUP_CRAFT end
	-- Ore the game files under something else (Incendicite Ore): Crafting
	-- too (user, 2026-12-07).
	local name = t.hyperlink and t.hyperlink:match("%[(.-)%]")
	if name and name:find(" Ore$") then return GROUP_CRAFT end
	return GROUP_ITEM
end

ns.bagGroup = Group

-- Section colours: one frame per section in the Combined
-- Backpack (ShowLabels); in single bags a frame and tint per item. Scrap's
-- items get a dark veil.
local LOOK = {
	[GROUP_GEAR] = { color = { 1, 0.55, 0.1 }, tint = 0.15 },
	[GROUP_USE] = { color = { 0.2, 0.9, 0.85 }, tint = 0.15 },
	[GROUP_AMMO] = { color = { 0.85, 0.7, 0.45 }, tint = 0.15 },
	[GROUP_SOUL] = { color = { 0.95, 0.35, 0.65 }, tint = 0.15 },
	[GROUP_CRAFT] = { color = { 0.35, 0.6, 1 }, tint = 0.18 },
	[GROUP_RECIPE] = { color = { 0.85, 0.4, 1 }, tint = 0.15 },
	-- Everything without a section of its own: "Other", white (user, 2026-12-07).
	[GROUP_ITEM] = { color = { 0.85, 0.85, 0.85 }, tint = 0.08 },
	[GROUP_QUEST] = { color = { 1, 0.82, 0 }, tint = 0.15 },
	[GROUP_JUNK] = { color = { 0.75, 0.2, 0.2 }, veil = 0.45 },
}
ns.bagLook = LOOK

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
	btn.jdPrice = { fs = fs, bg = bg, dim = dim, edges = edges, holder = holder }
	return btn.jdPrice
end

-- boxed: the Combined Backpack in sections, each with one frame of its own
-- (ShowLabels); its items then keep the game's quality border, no frame or
-- tint of ours, only Scrap's veil (user, 2026-12-07).
local function Decorate(label, group, faint, boxed)
	local look = group and LOOK[group]
	if boxed then
		if look and look.veil and not faint then
			label.dim:SetColorTexture(0, 0, 0, look.veil)
			label.dim:Show()
		else
			label.dim:Hide()
		end
		for _, e in ipairs(label.edges) do e:Hide() end
		return
	end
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
	if label.trend then label.trend:Hide() end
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

-- The font of the game's money line in a bag window.
local function MoneyFont(host)
	if not host then return end
	local money = host.MoneyFrame or (host:GetName() and _G[host:GetName() .. "MoneyFrame"])
	local copper = money and (money.CopperButton or (money:GetName() and _G[money:GetName() .. "CopperButton"]))
	local mfs = copper and copper.GetFontString and copper:GetFontString()
	if not mfs and copper and copper:GetName() then mfs = _G[copper:GetName() .. "Text"] end
	if mfs and mfs.GetFont then return mfs:GetFont() end
end
-- The bank view's totals in the same font (BankView).
ns.bagMoneyFont = function() return MoneyFont(ContainerFrameCombinedBags) end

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
	-- In the money line's row, on its empty left side (user, 2026-12-08:
	-- not in the row under it).
	local money = host.MoneyFrame or (host:GetName() and _G[host:GetName() .. "MoneyFrame"])
	-- The Combined Backpack only: a single backpack is too narrow for both.
	if host == ContainerFrameCombinedBags and money and money:IsShown() then
		holder:SetPoint("LEFT", money, "LEFT", 8, 0)
	else
		holder:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 16, 13)
	end
	holder:Show()
	totalText:ClearAllPoints()
	totalText:SetPoint("LEFT", holder, "LEFT", 0, 0)
	-- The same font as the game's own money on the right (user, 2026-12-06:
	-- ours was smaller).
	local font, size, flags = MoneyFont(host)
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
-- Then the whole window and all in it 15% smaller (user, 2026-12-07: 33%
-- was too much), the prices with it.
local BAG_SIZE = 0.85

local function ScaleBags()
	local frames = { ContainerFrameCombinedBags }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
	for _, fr in pairs(frames) do
		if fr and fr:IsShown() then
			local cur = fr:GetScale() or 1
			-- The game's own scale: what it set since we last did, or what we
			-- multiplied last time.
			if not fr.jdScaled or math.abs(cur - fr.jdScaled) > 0.001 then fr.jdGame = cur end
			local want = (fr.jdGame or cur) * BAG_SCALE * BAG_SIZE
			if math.abs(cur - want) > 0.001 then
				fr:SetScale(want)
				-- A dragged window stays where it was on screen.
				if ns.bagPlaceMoved then pcall(ns.bagPlaceMoved, fr) end
			end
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
-- The price at the font's full size, always the same size (user, 2026-12-07:
-- shrinking every price to fit the longest made them all tiny). A price too
-- long for its cell (gold items) leaves out copper, then silver; the item's
-- tooltip has the exact price.
-- No vendor price: the auction price Auctionator keeps (one item), shown
-- light blue; none either: a grey dash, it does not sell (user, 2026-12-07:
-- "where is the price?").
local function AuctionPrice(id, link)
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if not api then return end
	local ok, p
	if link and api.GetAuctionPriceByItemLink then
		ok, p = pcall(api.GetAuctionPriceByItemLink, "JohnDezzerAdventurerAssistant", link)
	end
	if not (ok and type(p) == "number" and p > 0) and id and api.GetAuctionPriceByItemID then
		ok, p = pcall(api.GetAuctionPriceByItemID, "JohnDezzerAdventurerAssistant", id)
	end
	if ok and type(p) == "number" and p > 0 then return p end
end
ns.bagAuctionPrice = AuctionPrice
local NO_SALE = "|cff808080-|r"
ns.bagNoSale = NO_SALE

local function FitPrice(btn, fs, value)
	local font = fs:GetFont()
	fs.baseSize = fs.baseSize or select(2, fs:GetFont()) or 10
	if font then fs:SetFont(font, math.floor(fs.baseSize + 0.5), "OUTLINE") end
	local room = (btn:GetWidth() or 37) - 2
	for drop = 0, 2 do
		fs:SetText(Short(value, drop))
		if (fs:GetStringWidth() or 0) <= room then return end
	end
end

-- For the Bank and Guild bank tabs (BankView.lua).
ns.bagSellPrice, ns.bagShort, ns.bagCoins, ns.bagStrip = SellPrice, Short, Coins, STRIP

local Plan -- below, with the sorting
local VisualPlan -- below, before the layout
local LABEL_H, ShowLabels -- below, with the layout

local function ShowPrices()
	local total, unknown = 0, false
	local counted = {}
	local shown = {}
	local _, blockOf = VisualPlan()
	for _, btn in ipairs(Buttons()) do
		local bag, slot = BagOf(btn), btn:GetID()
		local t = bag and slot and Item(bag, slot)
		local label = PriceLabel(btn)
		local v = t and StackValue(t)
		if t and not v then unknown = true end
		local cb = ContainerFrameCombinedBags
		local boxed = (cb and cb.jdBoxed and btn:GetParent() == cb)
			or (btn.jdInBox and bag == ((Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5))
		if t then
			Decorate(label, Group(t, bag, slot), nil, boxed)
		else
			-- An empty cell inside a section's columns: the section's frame, faint.
			Decorate(label, blockOf and bag and blockOf[bag .. ":" .. slot], true, boxed)
		end
		-- The strip under every item (the icon sits above it), the price on it
		-- when it sells.
		-- None under ammo and shards in the Combined Backpack's rows
		-- (LayoutCombined: their rows have no room for it).
		if t and not btn.jdHalf and not btn.jdNoStrip then label.bg:Show() else label.bg:Hide() end
		-- Dimmed by the bag search: no price on it (user, 2026-12-07); the
		-- total still counts it.
		local ov = btn.searchOverlay
		local filtered = t and (t.isFiltered or (ov and ov.IsShown and ov:IsShown()))
		if v and v > 0 then
			local key = bag .. ":" .. slot
			if not counted[key] then counted[key] = true total = total + v end
		end
		if v and v > 0 and not filtered and not btn.jdHalf and not btn.jdNoStrip then
			label.fs:SetTextColor(1, 1, 1)
			FitPrice(btn, label.fs, v)
			shown[#shown + 1] = label.fs
			label.fs:Show()
		elseif v == 0 and not filtered and not btn.jdHalf then
			local a = AuctionPrice(t.itemID, t.hyperlink)
			if a then
				label.fs:SetTextColor(0.45, 0.8, 1)
				FitPrice(btn, label.fs, a * (t.stackCount or 1))
			else
				label.fs:SetTextColor(1, 1, 1)
				label.fs:SetText(NO_SALE)
			end
			label.fs:Show()
		else
			label.fs:Hide()
		end
		-- Its auction price moved a lot: an arrow in the corner (Market.lua).
		if ns.marketMark then
			ns.marketMark(label, (t and not filtered and not btn.jdHalf) and t or nil)
		end
	end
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
-- The bag's layout is ours (LayoutCombined below draws it): the slots of the
-- normal bags bag by bag, row after row in the Combined Backpack's number of
-- columns, every row full from the top, the short one at the bottom (user,
-- 2026-12-07). The hearthstone, if any, is the first slot, drawn as one cell
-- outside, left of the grid. Worked out from the bags alone, so sorting works
-- on any character right away, bags never opened (user: a new character
-- was not sorted).
local function Combined()
	return not (GetCVarBool and GetCVarBool("combinedBags") == false)
end

local function Columns()
	local n = type(QuestKillXPDB) == "table" and QuestKillXPDB.bagCols
		or type(QuestKillXPGlobal) == "table" and QuestKillXPGlobal.bagCols
	return (type(n) == "number" and n >= 4 and n <= 30) and n or 10
end

local function SlotOrder()
	local list = {}
	for bag = 0, LastBag() do
		if PlainBag(bag) then
			for slot = 1, NumSlots(bag) do list[#list + 1] = { bag = bag, slot = slot } end
		end
	end
	if not Combined() or #list == 0 then return list end
	local hasHome = false
	for _, s in ipairs(list) do
		local t = Item(s.bag, s.slot)
		if t and IsHearthstone(t.itemID) then hasHome = true break end
	end
	local C, order, start = Columns(), {}, 1
	if hasHome and #list > 1 then
		order[1] = { bag = list[1].bag, slot = list[1].slot, home = true }
		start = 2
	end
	for i = start, #list do
		local k = i - start
		order[#order + 1] = { bag = list[i].bag, slot = list[i].slot, row = math.floor(k / C), col = k % C }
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

-- Sections side by side over the given columns, each with as many columns
-- as it needs plus a share of the spare ones by its size (user, 2026-12-06).
-- Adds to places/used/blockOf; false when they don't fit.
local function LayOut(cols, groups, total, places, used, blockOf)
	local col = 1
	for _, gr in ipairs(groups) do
		local room, c = 0, 0
		while room < gr.n and col <= #cols do
			room = room + #cols[col]
			col, c = col + 1, c + 1
		end
		if room < gr.n then return false end
		gr.cols, gr.extra = c, 0
	end
	-- The spare columns: whole parts first, then the biggest remainders.
	local spare = #cols - (col - 1)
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
	col = 1
	for _, gr in ipairs(groups) do
		local block = {}
		for _ = 1, gr.cols + gr.extra do
			if cols[col] then
				for _, s in ipairs(cols[col]) do block[#block + 1] = s end
			end
			col = col + 1
		end
		if #block < gr.n then return false end
		for k, s in ipairs(block) do
			local key = s.bag .. ":" .. s.slot
			blockOf[key] = gr.g
			if k <= gr.n then places[#places + 1] = s used[key] = true end
		end
	end
	return true
end

-- Where the sorted items go: the hearthstone into its own cell; each section
-- whole columns of its own, filled top to bottom (user, 2026-12-06). blockOf
-- names the section of every cell. When they don't fit, or the bags are not
-- combined: one after another, as before.
local function Places(order, items)
	local home, byCol = nil, {}
	for _, s in ipairs(order) do
		if s.home then
			home = s
		elseif s.col then
			byCol[s.col + 1] = byCol[s.col + 1] or {}
			table.insert(byCol[s.col + 1], s)
		end
	end
	local cols = {}
	for c = 1, #byCol do
		if byCol[c] then
			table.sort(byCol[c], function(a, b) return a.row < b.row end)
			cols[#cols + 1] = byCol[c]
		end
	end
	if #cols == 0 then return order end
	local groups, i = {}, 1
	while i <= #items do
		local g, n = items[i].g, 0
		while items[i + n] and items[i + n].g == g do n = n + 1 end
		groups[#groups + 1] = { g = g, n = n }
		i = i + n
	end
	local places, used, blockOf = {}, {}, {}
	local first, total = 1, #items
	if home and groups[1] and groups[1].g == GROUP_HOME then
		places[1] = home
		used[home.bag .. ":" .. home.slot] = true
		first, total = 2, total - groups[1].n
	end
	local rest = {}
	for k = first, #groups do rest[#rest + 1] = groups[k] end
	if not LayOut(cols, rest, total, places, used, blockOf) then
		-- Too many sections for whole columns each (user, 2026-12-07: then it
		-- went row by row, all mixed): down each column in turn, one section
		-- right after the other, so they still read as vertical bands.
		for key in pairs(blockOf) do blockOf[key] = nil end
		for key in pairs(used) do used[key] = nil end
		for k = #places, first, -1 do places[k] = nil end
		local cells = {}
		for _, c in ipairs(cols) do
			for _, cell in ipairs(c) do cells[#cells + 1] = cell end
		end
		local n = 0
		for _, gr in ipairs(rest) do
			for _ = 1, gr.n do
				n = n + 1
				local cell = cells[n]
				if not cell then return order end
				local key = cell.bag .. ":" .. cell.slot
				places[#places + 1] = cell
				used[key] = true
				blockOf[key] = gr.g
			end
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
	local homeCell = order[1] and order[1].home
	local homeTaken = false
	for _, s in ipairs(order) do
		local t = Item(s.bag, s.slot)
		if t then
			if t.isLocked and stopOnLock then return nil end
			local g = Group(t, s.bag, s.slot)
			-- One hearthstone in its own cell; any other is an ordinary item.
			if g == GROUP_HOME then
				if homeCell and not homeTaken then homeTaken = true else g = GROUP_ITEM end
			end
			items[#items + 1] = { t = t, v = StackValue(t) or -1, key = Key(t), g = g }
		end
	end
	table.sort(items, ItemOrder)
	local places, blockOf = Places(order, items)
	return places, items, blockOf
end

local sorting, sortTicker, sortSteps, sortQuiet
local autoBroken -- a run hit MAX_STEPS: no more automatic runs this session
local MAX_STEPS = 400

-- Every sort run and why it ended, for the debug dump (user, 2026-12-07:
-- "stop guessing"). The last 30 lines.
local sortLog, stepWhy = {}, nil
local function LogSort(text)
	sortLog[#sortLog + 1] = date("%H:%M:%S") .. " " .. text
	while #sortLog > 30 do table.remove(sortLog, 1) end
end

local function StopSort(msg)
	if sorting then
		LogSort("stop: " .. (msg or stepWhy or "done") .. ", moves " .. tostring(sortSteps)
			.. (sortQuiet and " (auto)" or ""))
	end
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
			if not j then
				stepWhy = "item " .. i .. " (" .. tostring(want.t.itemID) .. ") not found further on"
				return false
			end
			local a, b = order[i], order[j]
			local here = cur[i]
			if here and here.itemID == want.t.itemID then
				-- Same item, other stack: dropping on it would merge them. Move
				-- the one in the way to an empty slot first.
				local e
				for k = #order, i + 1, -1 do
					if not cur[k] then e = k break end
				end
				if not e then
					stepWhy = "no empty slot to unmerge item " .. i
					return false
				end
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
	sorting, sortSteps, stepWhy = true, 0, nil
	LogSort("start" .. (quiet and " (auto)" or ""))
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

-- Sections as rows instead of columns ("Rows" under the bag's tabs, BankView).
local function RowsOn()
	-- Rows unless turned off (user, 2026-12-07: rows by default).
	return not (type(QuestKillXPDB) == "table" and QuestKillXPDB.bagRows == false)
end

-- Items are no longer moved (user, 2026-12-07: moving them only while the
-- bags were closed left them mixed every time the layout changed): the
-- Combined Backpack shows every cell where its item belongs (VisualPlan).
local function AutoSort()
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

-- ------------------------------------------------------------ the bag's plan
-- Where each slot of the normal bags is drawn, by what is in it (user,
-- 2026-12-07): the hearthstone alone in the corner; each section in whole
-- columns of its own, filled top to bottom, most valuable first, never
-- sharing a column; as few rows as that needs (the bag grows a row rather
-- than mix sections); the spare columns shared out by section size; the
-- empty slots spread over the sections' free cells by their size. Returns
-- pos (slot -> {row, col} or {home}), blockOf (slot -> section, for the
-- faint frames), rows.
VisualPlan = function()
	local C = Columns()
	local items, empties, home = {}, {}, nil
	local ammoEmpty, soulEmpty = {}, {}
	for bag = 0, LastBag() do
		if not PlainBag(bag) then
			-- Quiver, ammo pouch (families 1, 2) or soul bag (4).
			local ok, _, family = pcall(Container.GetContainerNumFreeSlots, bag)
			local soul = ok and type(family) == "number" and math.floor(family / 4) % 2 == 1
			for slot = 1, NumSlots(bag) do
				local cell = { bag = bag, slot = slot, key = bag .. ":" .. slot }
				local t = Item(bag, slot)
				if t then
					local g = Group(t, bag, slot)
					if g == GROUP_HOME then g = GROUP_ITEM end
					items[#items + 1] = { cell = cell, t = t, v = StackValue(t) or -1, key = Key(t), g = g }
				elseif soul then
					soulEmpty[#soulEmpty + 1] = cell
				else
					ammoEmpty[#ammoEmpty + 1] = cell
				end
			end
		else
			for slot = 1, NumSlots(bag) do
				local cell = { bag = bag, slot = slot, key = bag .. ":" .. slot }
				local t = Item(bag, slot)
				if t then
					local g = Group(t, bag, slot)
					if g == GROUP_HOME and not home and not AutoSortOff() then
						home = cell
					else
						if g == GROUP_HOME then g = GROUP_ITEM end
						items[#items + 1] = { cell = cell, t = t, v = StackValue(t) or -1, key = Key(t), g = g }
					end
				else
					empties[#empties + 1] = cell
				end
			end
		end
	end
	-- The reagent bag: its items like any other, its empty slots only in
	-- Crafting (nothing else fits in them).
	local reagentEmpty = {}
	local absorbed = Absorbed()
	if absorbed then
		for slot = 1, NumSlots(REAGENT_BAG) do
			local cell = { bag = REAGENT_BAG, slot = slot, key = REAGENT_BAG .. ":" .. slot }
			local t = Item(REAGENT_BAG, slot)
			if t then
				local g = Group(t, REAGENT_BAG, slot)
				if g == GROUP_HOME then g = GROUP_ITEM end
				items[#items + 1] = { cell = cell, t = t, v = StackValue(t) or -1, key = Key(t), g = g }
			else
				reagentEmpty[#reagentEmpty + 1] = cell
			end
		end
	end
	local pos, blockOf = {}, {}
	if home then pos[home.key] = { home = true } end
	local N = #items + #empties + #reagentEmpty + #ammoEmpty + #soulEmpty
	if N == 0 then return pos, blockOf, 0 end
	-- Sorting off: the game's order, row after row.
	if AutoSortOff() then
		local k = 0
		for bag = 0, LastBag() do
			for slot = 1, NumSlots(bag) do
				pos[bag .. ":" .. slot] = { row = math.floor(k / C), col = k % C }
				k = k + 1
			end
		end
		if absorbed then
			for slot = 1, NumSlots(REAGENT_BAG) do
				pos[REAGENT_BAG .. ":" .. slot] = { row = math.floor(k / C), col = k % C }
				k = k + 1
			end
		end
		return pos, blockOf, math.ceil(k / C)
	end
	table.sort(items, ItemOrder)
	local groups = {}
	for _, it in ipairs(items) do
		local last = groups[#groups]
		if not last or last.g ~= it.g then
			last = { g = it.g, list = {} }
			groups[#groups + 1] = last
		end
		last.list[#last.list + 1] = it
	end
	for _, part in ipairs({ { GROUP_AMMO, ammoEmpty }, { GROUP_SOUL, soulEmpty }, { GROUP_CRAFT, reagentEmpty } }) do
		local g, blanks = part[1], part[2]
		if #blanks > 0 then
			local into
			for _, gr in ipairs(groups) do
				if gr.g == g then into = gr end
			end
			if not into then
				into = { g = g, list = {} }
				local at = #groups + 1
				for i, gr in ipairs(groups) do
					if gr.g > g then at = i break end
				end
				table.insert(groups, at, into)
			end
			for _, cell in ipairs(blanks) do into.list[#into.list + 1] = { cell = cell, blank = true } end
		end
	end
	-- Waylaid Crates in Crafting: columns of their own after the other
	-- crafting goods (user, 2026-12-07). The list: goods, crates, then the
	-- reagent bag's empty slots.
	for _, gr in ipairs(groups) do
		local reg, cr, bl = {}, {}, {}
		for _, it in ipairs(gr.list) do
			if it.blank then
				bl[#bl + 1] = it
			elseif IsCrate(it.t) then
				cr[#cr + 1] = it
			else
				reg[#reg + 1] = it
			end
		end
		if #reg > 0 and #cr > 0 then
			gr.reg, gr.cr = #reg, #cr
			local list = {}
			for _, part in ipairs({ reg, cr, bl }) do
				for _, it in ipairs(part) do list[#list + 1] = it end
			end
			gr.list = list
		end
	end
	-- Rows (user, 2026-12-07: "test horizontal rows"): each section a band
	-- across the whole width, its label above it, items row after row; the
	-- empty slots first fill each section's last row, the rest in rows of
	-- their own at the bottom. band: how many labels are above the cell.
	if RowsOn() then
		-- The empty slots shared by section size (user, 2026-12-07: not in
		-- order, Use got them all), each no more than it takes to fill its
		-- last row; Ammo and Shards none. What is left: rows at the bottom.
		local open, left = {}, #empties
		for _, gr in ipairs(groups) do
			gr.empty = 0
			gr.free = (C - #gr.list % C) % C
			if gr.free > 0 and not OwnSlots(gr.g) then open[#open + 1] = gr end
		end
		while left > 0 and #open > 0 do
			local size = 0
			for _, gr in ipairs(open) do size = size + #gr.list end
			local rest, filled = {}, 0
			for _, gr in ipairs(open) do
				if left * #gr.list / size >= gr.free then
					gr.empty = gr.free
					filled = filled + gr.free
				else
					rest[#rest + 1] = gr
				end
			end
			if filled == 0 then
				local given = 0
				for _, gr in ipairs(open) do
					local share = left * #gr.list / size
					gr.empty = math.floor(share)
					gr.rest = share - gr.empty
					given = given + gr.empty
				end
				table.sort(rest, function(x, y)
					if x.rest ~= y.rest then return x.rest > y.rest end
					return #x.list > #y.list
				end)
				for k = 1, left - given do rest[k].empty = rest[k].empty + 1 end
				left = 0
			else
				left = left - filled
			end
			open = rest
		end
		local row, regions, e = 0, {}, 1
		for band, gr in ipairs(groups) do
			local k = 0
			local function At(cell)
				pos[cell.key] = { row = row + math.floor(k / C), col = k % C, band = band - 1 }
				k = k + 1
			end
			for _, it in ipairs(gr.list) do
				At(it.cell)
				if it.blank then blockOf[it.cell.key] = gr.g end
			end
			for _ = 1, gr.empty do
				if not empties[e] then break end
				blockOf[empties[e].key] = gr.g
				At(empties[e])
				e = e + 1
			end
			local rows = math.max(1, math.ceil(k / C))
			regions[#regions + 1] = { g = gr.g, col0 = 0, cols = C, row0 = row, rows = rows, band = band - 1 }
			row = row + rows
		end
		local k = 0
		while empties[e] do
			pos[empties[e].key] = { row = row + math.floor(k / C), col = k % C, band = #groups }
			k, e = k + 1, e + 1
		end
		if k > 0 then row = row + math.ceil(k / C) end
		return pos, blockOf, row, regions
	end
	-- Columns a section needs at R rows; with crates, the goods' last column
	-- is padded (empty slots may fill it) and the crates start a new one.
	local function ColsFor(gr, R)
		if not gr.reg then return math.ceil(#gr.list / R) end
		local padTo = math.ceil(gr.reg / R) * R
		local blanks = #gr.list - gr.reg - gr.cr
		return math.ceil((padTo + gr.cr + math.max(0, blanks - (padTo - gr.reg))) / R)
	end
	local listed = 0
	for _, gr in ipairs(groups) do listed = listed + #gr.list end
	-- Fewest rows with whole columns for every section.
	local R = math.max(1, math.ceil(N / C))
	local need
	while true do
		need = 0
		for _, gr in ipairs(groups) do need = need + ColsFor(gr, R) end
		if need <= C or R >= N then break end
		R = R + 1
	end
	if need > C or #groups == 0 then
		-- More sections than columns: one after another, row after row.
		local k = 0
		for _, it in ipairs(items) do
			pos[it.cell.key] = { row = math.floor(k / C), col = k % C }
			k = k + 1
		end
		for _, list in ipairs({ empties, reagentEmpty }) do
			for _, e in ipairs(list) do
				pos[e.key] = { row = math.floor(k / C), col = k % C }
				k = k + 1
			end
		end
		return pos, blockOf, math.ceil(k / C)
	end
	-- Spare columns by section size: whole parts, then the biggest remainders.
	local spare = C - need
	local given = 0
	for _, gr in ipairs(groups) do
		gr.cols = ColsFor(gr, R)
		local share = spare * #gr.list / listed
		gr.extra = math.floor(share)
		gr.rest = share - gr.extra
		given = given + gr.extra
	end
	local byRest = {}
	for k, gr in ipairs(groups) do byRest[k] = gr end
	table.sort(byRest, function(a, b)
		if a.rest ~= b.rest then return a.rest > b.rest end
		return #a.list > #b.list
	end)
	for k = 1, spare - given do byRest[k].extra = byRest[k].extra + 1 end
	-- The items, column after column.
	local col, free = 0, 0
	for _, gr in ipairs(groups) do
		gr.col0 = col
		col = col + gr.cols + gr.extra
		-- Items at their cells; the rest of the section's cells, in order, are
		-- open: the reagent bag's empty slots first, then other empty slots.
		local used, blanks = {}, {}
		for i, it in ipairs(gr.list) do
			if it.blank then
				blanks[#blanks + 1] = it
			else
				local k = i - 1
				if gr.reg and i > gr.reg then k = math.ceil(gr.reg / R) * R + (i - 1 - gr.reg) end
				used[k] = true
				pos[it.cell.key] = { row = k % R, col = gr.col0 + math.floor(k / R) }
			end
		end
		gr.open = {}
		for k = 0, (gr.cols + gr.extra) * R - 1 do
			if not used[k] then gr.open[#gr.open + 1] = k end
		end
		for b, it in ipairs(blanks) do
			local k = gr.open[b]
			if k then
				pos[it.cell.key] = { row = k % R, col = gr.col0 + math.floor(k / R) }
				blockOf[it.cell.key] = gr.g
			end
		end
		gr.nblank = #blanks
		gr.free = (gr.cols + gr.extra) * R - #gr.list
		free = free + gr.free
	end
	local regions = {}
	for _, gr in ipairs(groups) do
		regions[#regions + 1] = { g = gr.g, col0 = gr.col0, cols = gr.cols + gr.extra }
	end
	-- The empty slots shared by section size, how many items each has (user,
	-- 2026-12-07), no more than its free cells: a section whose share fills
	-- its free cells takes them all, the rest is shared again by size.
	local left, open = #empties, {}
	for _, gr in ipairs(groups) do
		gr.empty = 0
		if gr.free > 0 and not OwnSlots(gr.g) then open[#open + 1] = gr end
	end
	while left > 0 and #open > 0 do
		local size = 0
		for _, gr in ipairs(open) do size = size + #gr.list end
		local rest, filled = {}, 0
		for _, gr in ipairs(open) do
			if left * #gr.list / size >= gr.free then
				gr.empty = gr.free
				filled = filled + gr.free
			else
				rest[#rest + 1] = gr
			end
		end
		if filled == 0 then
			-- Whole parts, then the biggest remainders.
			local given = 0
			for _, gr in ipairs(open) do
				local share = left * #gr.list / size
				gr.empty = math.floor(share)
				gr.rest = share - gr.empty
				given = given + gr.empty
			end
			table.sort(rest, function(x, y)
				if x.rest ~= y.rest then return x.rest > y.rest end
				return #x.list > #y.list
			end)
			for k = 1, left - given do rest[k].empty = rest[k].empty + 1 end
			left = 0
		else
			left = left - filled
		end
		open = rest
	end
	local e = 0
	for _, gr in ipairs(groups) do
		for j = 1, gr.empty do
			e = e + 1
			local cell = empties[e]
			if not cell then break end
			local k = gr.open[gr.nblank + j]
			if k then
				pos[cell.key] = { row = k % R, col = gr.col0 + math.floor(k / R) }
				blockOf[cell.key] = gr.g
			end
		end
	end
	return pos, blockOf, R, regions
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

local lastLayout

-- Small labels over each section's columns, on a strip of the section's
-- colour (user, 2026-12-07).
LABEL_H = 12
local LABEL_TEXT = {
	[GROUP_GEAR] = "Gear", [GROUP_USE] = "Use", [GROUP_CRAFT] = "Crafting", [GROUP_RECIPE] = "Recipes",
	[GROUP_AMMO] = "Ammo", [GROUP_SOUL] = "Shards",
	[GROUP_ITEM] = "Other", [GROUP_QUEST] = "Quest", [GROUP_JUNK] = "Scrap",
}
ns.bagLabels = LABEL_TEXT

-- With them, one frame round each section's columns, instead of a frame per
-- item (user, 2026-12-07); no fill behind them (user, 2026-12-08).
function ShowLabels(frame, regions, x0, gy, dx, gap, step, cellH, btnLevel)
	frame.jdLabels = frame.jdLabels or {}
	local pool = frame.jdLabels
	local n = 0
	for _, r in ipairs(regions or {}) do
		local look, text = LOOK[r.g], LABEL_TEXT[r.g]
		if look and text then
			n = n + 1
			local l = pool[n]
			if not l then
				l = CreateFrame("Frame", nil, frame)
				l.bg = l:CreateTexture(nil, "BACKGROUND")
				l.bg:SetAllPoints()
				l.line = l:CreateTexture(nil, "BORDER")
				l.line:SetPoint("BOTTOMLEFT")
				l.line:SetPoint("BOTTOMRIGHT")
				l.line:SetHeight(1)
				l.fs = l:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
				l.fs:SetPoint("CENTER", 0, 0)
				pool[n] = l
			end
			local c = look.color
			-- Rows: the name at the left, as in All (user, 2026-12-08); columns:
			-- in the middle.
			l.fs:ClearAllPoints()
			if r.row0 then l.fs:SetPoint("LEFT", 4, 0) else l.fs:SetPoint("CENTER", 0, 0) end
			l:SetFrameLevel(frame:GetFrameLevel() + 5)
			l:ClearAllPoints()
			l:SetPoint("TOPLEFT", frame, "TOPLEFT", x0 + r.col0 * dx, gy - (r.y or 0) + LABEL_H + 3)
			l:SetSize(r.cols * dx - gap, LABEL_H)
			l.bg:SetColorTexture(c[1] * 0.45, c[2] * 0.45, c[3] * 0.45, 0.9)
			l.line:SetColorTexture(c[1], c[2], c[3], 1)
			l.fs:SetTextColor(math.min(1, c[1] * 0.5 + 0.6), math.min(1, c[2] * 0.5 + 0.6), math.min(1, c[3] * 0.5 + 0.6))
			-- The biggest size at which this word fits; all labels then take
			-- the smallest of those, one size for all (user, 2026-12-07).
			local font, size = l.fs:GetFont()
			l.baseSize = l.baseSize or size or 10
			l.fit = 7
			for sz = math.floor(l.baseSize + 0.5), 7, -1 do
				if font then l.fs:SetFont(font, sz, "") end
				l.fs:SetText(text)
				if (l.fs:GetStringWidth() or 0) <= r.cols * dx - gap - 2 then l.fit = sz break end
			end
			l:Show()
			if not l.box then
				local b = CreateFrame("Frame", nil, frame)
				b.bg = b:CreateTexture(nil, "BACKGROUND")
				b.bg:SetAllPoints()
				b.edges = {}
				for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
					{ "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
					local e = b:CreateTexture(nil, "BORDER")
					e:SetPoint(pts[1])
					e:SetPoint(pts[2])
					if pts[3] then e:SetHeight(1) else e:SetWidth(1) end
					b.edges[i] = e
				end
				l.box = b
			end
			-- Round the label and every row the section uses, price strips
			-- included; a little out into the gap between columns.
			local b, pad = l.box, math.max(0, math.min(2, math.floor((gap - 1) / 2)))
			local top = gy - (r.y or 0) + LABEL_H + 3 + 1
			-- Rows with no price strip (ammo, shards): only the items.
			local rowStep, strip = step, STRIP - 1
			if r.short then rowStep, strip = cellH, 0 end
			local bottom = gy - (r.y or 0) - math.max(0, (r.rows or 1) - 1) * rowStep - cellH - strip - pad
			b:SetFrameLevel(math.max(frame:GetFrameLevel() + 1, btnLevel or 0))
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", frame, "TOPLEFT", x0 + r.col0 * dx - pad, top)
			b:SetSize(r.cols * dx - gap + 2 * pad, top - bottom)
			b.bg:Hide() -- frame only, no fill: it was too loud (user, 2026-12-08)
			for _, e in ipairs(b.edges) do e:SetColorTexture(c[1], c[2], c[3], 0.9) end
			b:Show()
		end
	end
	frame.jdBoxed = n > 0
	local size = math.huge
	for i = 1, n do size = math.min(size, pool[i].fit) end
	for i = 1, n do
		local font = pool[i].fs:GetFont()
		if font then pool[i].fs:SetFont(font, size, "") end
	end
	for i = n + 1, #pool do
		pool[i]:Hide()
		if pool[i].box then pool[i].box:Hide() end
	end
end

-- The Combined Backpack drawn our way (SlotOrder): cells at the game's own
-- spacing, rows apart by STRIP for the prices, every row full from the top;
-- the hearthstone one cell left of the grid, outside it; quiver and ammo
-- pouch slots in rows of their own under the grid.
local function LayoutCombined(frame)
	if not (frame and frame:IsShown()) or InCombatLockdown() then return end
	local btns = FrameButtons(frame)
	if #btns == 0 then return end
	local reset = false
	for _, b in ipairs(btns) do
		if not Ours(b, frame) then reset = true break end
	end
	if reset then
		-- The hearthstone's half size off first: places are read at full size.
		for _, b in ipairs(btns) do
			if b.jdHalf then b:SetScale(1) b.jdHalf = nil end
		end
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
	-- The game's grid: columns, rows, spacing, top-left cell.
	local xs, ys = {}, {}
	local function AddTo(list, v)
		for _, u in ipairs(list) do
			if math.abs(u - v) <= 2 then return end
		end
		list[#list + 1] = v
	end
	for _, b in ipairs(btns) do
		AddTo(xs, b.jdBase.x)
		AddTo(ys, b.jdBase.y)
	end
	table.sort(xs)
	table.sort(ys, function(a, b) return a > b end)
	local C = #xs
	local dx = C > 1 and (xs[2] - xs[1]) or ((btns[1]:GetWidth() or 37) + 5)
	local pitch = #ys > 1 and (ys[1] - ys[2]) or ((btns[1]:GetHeight() or 37) + 5)
	local x0, y0 = xs[1], ys[1]
	-- The bank view's cells the same size (BankView).
	ns.bagCell = { w = btns[1]:GetWidth() or 37, dx = dx, pitch = pitch }
	-- Our columns follow the game's count (kept, for sorting while closed).
	if C >= 4 and C ~= Columns() then
		if type(QuestKillXPDB) == "table" then QuestKillXPDB.bagCols = C end
		if type(QuestKillXPGlobal) == "table" then QuestKillXPGlobal.bagCols = C end
	end
	local pos, _, _, regions = VisualPlan()
	local labelRoom = (regions and #regions > 0) and (LABEL_H + 3) or 0
	local rows, extra = 0, {}
	local function Put(b, x, y)
		if b.jdHalf then b:SetScale(1) b.jdHalf = nil end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
		b.jdMine = { x = x, y = y }
	end
	-- The search row (user, 2026-12-07): the search box half as tall again,
	-- the hearthstone as tall as it and level with it, left of it; above and
	-- below the row a margin of half its height, the grid right under that.
	local cellH = btns[1]:GetHeight() or 37
	local sb = BagItemSearchBox
	local fl, ft = frame:GetLeft(), frame:GetTop()
	local rowTop, rowH, homeL, homeR
	if sb and sb:IsVisible() and fl and ft and sb:GetLeft() and sb:GetRight() and sb:GetTop() then
		local k = (sb:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1)
		sb.jdOrigH = sb.jdOrigH or sb:GetHeight()
		-- Where the game put it, unless the place is our own.
		local p, rel, rp, px, py = sb:GetPoint(1)
		local mine = sb.jdMine and sb:GetNumPoints() == 1 and p == "TOPLEFT" and rel == frame and rp == "TOPLEFT"
			and math.abs((px or 0) - sb.jdMine.x) < 0.01 and math.abs((py or 0) - sb.jdMine.y) < 0.01
		if not mine or not sb.jdGame then
			sb.jdGame = { l = sb:GetLeft() * k - fl, r = sb:GetRight() * k - fl, t = sb:GetTop() * k - ft }
		end
		local g = sb.jdGame
		rowH = sb.jdOrigH * 1.5 * k
		local margin = rowH / 2
		-- The margin above from the title bar's bottom; no title bar: the
		-- box's top stays where the game had it.
		local tc = frame.TitleContainer
		local tb = tc and tc:IsShown() and tc:GetBottom()
		local top = tb and (tb * (tc:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1) - ft) or (g.t + margin)
		rowTop = top - margin
		local x, y = g.l / k, rowTop / k
		sb:ClearAllPoints()
		sb:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
		sb:SetWidth((g.r - g.l) / k)
		sb:SetHeight(sb.jdOrigH * 1.5)
		sb.jdMine = { x = x, y = y }
		for _, key in ipairs({ "Left", "Middle", "Right" }) do
			if sb[key] and sb[key].SetHeight then sb[key]:SetHeight(sb.jdOrigH * 1.5) end
		end
		-- The sort button beside it, level with it, at the game's gap.
		local ab = BagItemAutoSortButton
		if ab and ab:IsVisible() then
			local ka = (ab:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1)
			local _, arel = ab:GetPoint(1)
			if arel ~= sb and ab:GetLeft() then ab.jdGap = ab:GetLeft() * ka - fl - g.r end
			if ab.jdGap then
				ab:ClearAllPoints()
				ab:SetPoint("LEFT", sb, "RIGHT", ab.jdGap / ka, 0)
			end
		end
		homeL, homeR = x0, g.l - 6
	end
	local gy
	if rowTop then
		gy = rowTop - rowH - rowH / 2 - labelRoom
	else
		gy = y0 - labelRoom
	end
	local shift = y0 - gy
	-- Rows: each label below the first takes a band of height of its own.
	-- Rows with no margin (user, 2026-12-08): a price strip right under
	-- its item and the next row's items right under the strip.
	local STEP = cellH + STRIP - 1
	-- No margin between sections either: the band just so tall that the
	-- next section's frame starts right under this one's (its bottom is pad
	-- under the last price strip, ShowLabels).
	local BAND = labelRoom + 4
	if labelRoom > 0 then
		local gapX = dx - (btns[1]:GetWidth() or 37)
		local pad = math.max(0, math.min(2, math.floor((gapX - 1) / 2)))
		BAND = labelRoom + 1 + pad
	end
	-- Ammo and soul shards show no price (user, 2026-12-08): their rows
	-- without room for a price strip, the next row right under the items.
	local short = {}
	for _, r in ipairs(regions or {}) do
		if r.row0 and OwnSlots(r.g) then
			r.short = true
			for k = r.row0, r.row0 + (r.rows or 1) - 1 do short[k] = true end
		end
	end
	local function Off(row)
		local y = 0
		for k = 0, row - 1 do y = y + (short[k] and cellH or STEP) end
		return y
	end
	local function Y(s) return gy - Off(s.row) - (s.band or 0) * BAND end
	local bands = 0
	for _, v in pairs(pos) do
		if v.band then bands = math.max(bands, v.band) end
	end
	-- How deep each section goes: its deepest cell.
	for _, r in ipairs(regions or {}) do
		if r.row0 then
			r.y = Off(r.row0) + r.band * BAND
		else
			r.rows = 0
			for _, v in pairs(pos) do
				if v.col and v.col >= r.col0 and v.col < r.col0 + r.cols then r.rows = math.max(r.rows, v.row + 1) end
			end
		end
	end
	ShowLabels(frame, regions, x0, gy, dx, dx - (btns[1]:GetWidth() or 37), STEP, cellH,
		btns[1]:GetFrameLevel())
	for _, b in ipairs(btns) do
		local s = pos[(BagOf(b) or -1) .. ":" .. b:GetID()]
		b.jdNoStrip = s and s.row and short[s.row] or nil
		if s and s.home then
			-- As tall as the search box, level with it, no price, in the
			-- middle between the grid's left and the box (user, 2026-12-07).
			local w, h = b:GetWidth() or cellH, b:GetHeight() or cellH
			if rowTop then
				local sc = rowH / h
				local cx, cy = (homeL + homeR) / 2, rowTop - rowH / 2
				Put(b, (cx - w * sc / 2) / sc, (cy + h * sc / 2) / sc)
				b:SetScale(sc)
				b.jdHalf = true
			else
				Put(b, x0 - dx - 4, y0)
			end
		elseif s and s.col then
			Put(b, x0 + s.col * dx, Y(s))
			rows = math.max(rows, s.row + 1)
		else
			extra[#extra + 1] = b
		end
	end
	-- The reagent bag's buttons, their window kept out of sight (SpreadRows).
	local rf = Absorbed() and ReagentFrame()
	if rf then
		local level = btns[1]:GetFrameLevel()
		for _, b in ipairs(FrameButtons(rf)) do
			local s = pos[REAGENT_BAG .. ":" .. b:GetID()]
			b.jdInBox = true
			if s and s.col then
				if b:GetFrameLevel() ~= level then b:SetFrameLevel(level) end
				if b.jdPrice then b.jdPrice.fs:GetParent():SetFrameLevel(level + 5) end
				Put(b, x0 + s.col * dx, Y(s))
				b.jdNoStrip = short[s.row] or nil
				rows = math.max(rows, s.row + 1)
			end
		end
	end
	-- Quiver, ammo pouch and the like: rows of their own, in the game's order.
	table.sort(extra, function(a, b)
		if math.abs(a.jdBase.y - b.jdBase.y) > 2 then return a.jdBase.y > b.jdBase.y end
		return a.jdBase.x < b.jdBase.x
	end)
	for k, b in ipairs(extra) do
		local r, c = rows + math.floor((k - 1) / C), (k - 1) % C
		Put(b, x0 + c * dx, Y({ row = r, band = bands }))
	end
	local allRows = rows + math.ceil(#extra / C)
	local h = frame:GetHeight() or 0
	local heightOurs = frame.jdH and math.abs(h - frame.jdH) < 0.01
	local base = heightOurs and frame.jdBaseH or h
	frame.jdBaseH = base
	frame.jdH = base - #ys * pitch + Off(allRows) + shift + bands * BAND
	frame:SetHeight(frame.jdH)
	lastLayout = { at = date("%H:%M:%S"), buttons = #btns, gameCols = C, gameRows = #ys, dx = dx,
		pitch = pitch, rows = rows, extra = #extra, reset = reset, shift = shift }
end

-- The reagent bag in a window of its own: one Crafting frame round
-- all its slots, like the Crafting section of the Combined Backpack, no frame
-- per item (user, 2026-12-07).
local function BoxReagentBag(frame)
	local btns = FrameButtons(frame)
	local isReagent = #btns > 0
	for _, b in ipairs(btns) do
		if BagOf(b) ~= REAGENT_BAG then isReagent = false break end
	end
	for _, b in ipairs(btns) do b.jdInBox = isReagent end
	local fl, ft = frame:GetLeft(), frame:GetTop()
	if not (isReagent and fl and ft) then
		if frame.jdReagentBox then frame.jdReagentBox:Hide() end
		return
	end
	local left, right, top, bottom
	for _, b in ipairs(btns) do
		local l, r, t, bt = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
		if not (l and r and t and bt) then return end
		left, right = math.min(left or l, l), math.max(right or r, r)
		top, bottom = math.max(top or t, t), math.min(bottom or bt, bt)
	end
	local box = frame.jdReagentBox
	if not box then
		box = CreateFrame("Frame", nil, frame)
		box.bg = box:CreateTexture(nil, "BACKGROUND")
		box.bg:SetAllPoints()
		box.edges = {}
		for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
			{ "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
			local e = box:CreateTexture(nil, "BORDER")
			e:SetPoint(pts[1])
			e:SetPoint(pts[2])
			if pts[3] then e:SetHeight(1) else e:SetWidth(1) end
			box.edges[i] = e
		end
		frame.jdReagentBox = box
	end
	local c, pad = LOOK[GROUP_CRAFT].color, 2
	-- The last row's price strips inside too.
	bottom = bottom - (STRIP - 1)
	box:SetFrameLevel(math.max(frame:GetFrameLevel() + 1, btns[1]:GetFrameLevel()))
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", frame, "TOPLEFT", left - fl - pad, top - ft + pad)
	box:SetSize(right - left + 2 * pad, top - bottom + 2 * pad)
	box.bg:Hide() -- frame only, no fill (user, 2026-12-08)
	for _, e in ipairs(box.edges) do e:SetColorTexture(c[1], c[2], c[3], 0.9) end
	box:Show()
end

-- The reagent bag's window, while its slots are in the Combined Backpack: off
-- the screen (its buttons are anchored into the backpack).
local function HideReagentFrame(fr)
	if InCombatLockdown() then return end
	fr:ClearAllPoints()
	fr:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -50, 50)
	if fr.jdReagentBox then fr.jdReagentBox:Hide() end
	local cb = ContainerFrameCombinedBags
	-- One strata up while the backpack is dragged (MakeMovable); a layout
	-- during the drag must not put it back.
	local want = cb and (cb.jdDragReagent and "HIGH" or cb:GetFrameStrata())
	if want and fr:GetFrameStrata() ~= want then fr:SetFrameStrata(want) end
	for _, b in ipairs(FrameButtons(fr)) do b.jdInBox = true end
end

local function SpreadRows()
	-- The game opens the backpack without the reagent bag: open it too.
	-- Once per opening of the backpack, so a bag the game won't open is not
	-- tried over and over.
	local cb = ContainerFrameCombinedBags
	if Absorbed() and not cb.jdReagentTried and not InCombatLockdown() and IsBagOpen and OpenBag
		and not IsBagOpen(REAGENT_BAG) then
		cb.jdReagentTried = true
		pcall(OpenBag, REAGENT_BAG)
	end
	for _, fr in ipairs(BagFrames()) do
		local ok, err
		if fr ~= ContainerFrameCombinedBags and fr:GetID() == REAGENT_BAG and Absorbed() then
			ok, err = pcall(HideReagentFrame, fr)
		else
			ok, err = pcall(fr == ContainerFrameCombinedBags and LayoutCombined or SpreadFrame, fr)
		end
		if not ok and QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue rows", err) end
		if fr ~= ContainerFrameCombinedBags and fr:IsShown() and not (fr:GetID() == REAGENT_BAG and Absorbed()) then
			ok, err = pcall(BoxReagentBag, fr)
			if not ok and QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue reagent", err) end
		end
	end
end

-- The game lays a bag out when it opens; ours comes a frame later. That frame
-- showed the game's order for a moment (user, 2026-12-07: on B the backpack
-- jumped), so a bag that just opened stays unseen until ours is done. (Laying
-- ours out in the same frame left the window too short: the game sets its
-- height after.)
local spreadPending
local hiddenTill = {}
local function ShowAgain()
	for fr in pairs(hiddenTill) do
		hiddenTill[fr] = nil
		-- The Bank or Guild bank tab shown in its place (BankView.lua): stays unseen.
		local away = ns.bagAway and ns.bagAway()
		if fr.SetAlpha then fr:SetAlpha(away and 0 or 1) end
	end
end

-- The reagent bag's buttons, shown in the Combined Backpack, still belong to
-- the reagent bag's window, under ContainerFrameContainer: a top-level frame
-- of its own. The backpack is top-level too, and the game raises it above
-- other windows when it is clicked (drinking water from it) or opened, its
-- background then drawn over the reagent bag's buttons: holes in Crafting
-- (user, 2026-12-08). /fstack showed the buttons in place, shown, alpha 1,
-- only not drawn. So the reagent bag's top-level frame is raised again after
-- every layout and every click.
local function RaiseReagent()
	if not Absorbed() then return end
	local rf = ReagentFrame()
	if not rf then return end
	local top = rf:GetParent()
	if top and top.Raise then pcall(top.Raise, top) end
	pcall(rf.Raise, rf)
end

-- At once, in the same frame as the game's raise, so the holes are never
-- drawn (a frame later they blinked, user 2026-12-08); once more a frame
-- later in case the game raised the backpack after us.
local function KeepReagentUp()
	if not (ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown()) then return end
	pcall(RaiseReagent)
	C_Timer.After(0, RaiseReagent)
end
ns.bagKeepReagentUp = KeepReagentUp

do
	local rr = CreateFrame("Frame")
	pcall(rr.RegisterEvent, rr, "GLOBAL_MOUSE_DOWN")
	pcall(rr.RegisterEvent, rr, "GLOBAL_MOUSE_UP")
	rr:SetScript("OnEvent", KeepReagentUp)
	local cb = ContainerFrameCombinedBags
	if cb then
		-- The game's own Raise (opening, items updated) and a click on the
		-- backpack itself.
		if cb.Raise then hooksecurefunc(cb, "Raise", function() pcall(RaiseReagent) end) end
		cb:HookScript("OnMouseDown", function() pcall(RaiseReagent) end)
	end
end

local function SoonSpread()
	if spreadPending then return end
	spreadPending = true
	C_Timer.After(0, function()
		spreadPending = false
		pcall(RaiseReagent)
		local ok, err = pcall(SpreadRows)
		if ok then ok, err = pcall(RefreshPrices) end
		ShowAgain()
		if not ok and QuestKillXP_ReportError then QuestKillXP_ReportError("BagValue spread", err) end
	end)
end
ns.bagRelayout = SoonSpread

-- ------------------------------------------------------------ wiring
local function OnBagShow(fr)
	pcall(ScaleBags)
	if fr and fr.SetAlpha and not hiddenTill[fr] then
		hiddenTill[fr] = true
		fr:SetAlpha(0)
		C_Timer.After(0.3, ShowAgain)   -- never left unseen, whatever happens
	end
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

-- Bag windows opening and closing, for the debug dump (user, 2026-12-07:
-- the reagent bag stopped opening).
local frameLog = {}
local function FrameState(fr)
	local l, t = fr:GetLeft(), fr:GetTop()
	return string.format("%s id=%s shown=%s at %s,%s scale=%.2f alpha=%.2f w=%s h=%s",
		fr:GetName() or "?", tostring(fr:GetID()), tostring(fr:IsShown()),
		l and math.floor(l) or "-", t and math.floor(t) or "-", fr:GetScale() or 0, fr:GetAlpha() or 0,
		math.floor(fr:GetWidth() or 0), math.floor(fr:GetHeight() or 0))
end
local function LogFrame(fr, what)
	local ok, st = pcall(FrameState, fr)
	frameLog[#frameLog + 1] = date("%H:%M:%S") .. " " .. what .. " " .. (ok and st or tostring(st))
	if #frameLog > 60 then table.remove(frameLog, 1) end
end

-- Bag windows dragged anywhere on screen (user, 2026-12-08), each where it was
-- left: kept per window in screen pixels (our scale changes as prices grow),
-- its top left corner, put back after the game lines the bags up again.
local function BagPos()
	QuestKillXPDB = QuestKillXPDB or {}
	QuestKillXPDB.bagPos = QuestKillXPDB.bagPos or {}
	return QuestKillXPDB.bagPos
end

local function PlaceMoved(fr)
	local name = fr and fr:GetName()
	local p = name and BagPos()[name]
	if not p then return end
	local s = fr:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if s <= 0 then return end
	fr:ClearAllPoints()
	fr:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x / s, p.y / s)
end
ns.bagPlaceMoved = PlaceMoved

local function PlaceAllMoved()
	local frames = { ContainerFrameCombinedBags }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
	for _, fr in pairs(frames) do
		if fr and fr:IsShown() then pcall(PlaceMoved, fr) end
	end
end

local function MakeMovable(fr)
	fr:SetMovable(true)
	fr:RegisterForDrag("LeftButton")
	fr:HookScript("OnDragStart", function(self)
		-- Kept on screen while dragged only: the reagent bag is put off
		-- screen to hide it (HideReagentFrame).
		self:SetClampedToScreen(true)
		if self:IsMovable() then pcall(self.StartMoving, self) end
		-- While the backpack is dragged the game keeps it over the reagent
		-- bag's buttons, raising them again did not help (user, 2026-12-09:
		-- invisible while dragged): the reagent bag one strata up until the
		-- drag ends.
		if self == ContainerFrameCombinedBags and Absorbed() then
			local rf = ReagentFrame()
			if rf then
				pcall(rf.SetFrameStrata, rf, "HIGH")
				self.jdDragReagent = rf
				-- Every frame of the drag: whatever the game or a layout does
				-- meanwhile, the reagent bag stays up.
				self.jdDragWatch = self.jdDragWatch or CreateFrame("Frame")
				self.jdDragWatch:SetScript("OnUpdate", function()
					local r = self.jdDragReagent
					if not r then return end
					if r:GetFrameStrata() ~= "HIGH" then pcall(r.SetFrameStrata, r, "HIGH") end
					pcall(RaiseReagent)
				end)
			end
		end
	end)
	fr:HookScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local rf = self.jdDragReagent
		if self.jdDragWatch then self.jdDragWatch:SetScript("OnUpdate", nil) end
		if rf then
			self.jdDragReagent = nil
			pcall(rf.SetFrameStrata, rf, self:GetFrameStrata())
		end
		pcall(RaiseReagent)
		self:SetClampedToScreen(false)
		-- Ours to keep, not the game's layout cache.
		if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
		local name, left, top = self:GetName(), self:GetLeft(), self:GetTop()
		if not (name and left and top) then return end
		local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
		BagPos()[name] = { x = left * s, y = top * s }
		PlaceMoved(self)
	end)
	-- The bag settings menu on a right click (user, 2026-12-08: a left one
	-- on the title opened it and the window would not drag). The game routes
	-- a press anywhere on the title bar to the portrait's dropdown.
	local function RightOnly(_, button, event)
		return event == "GLOBAL_MOUSE_DOWN" and button == "RightButton"
	end
	local portrait = fr.PortraitButton
	if portrait and portrait.RegisterForMouse then
		portrait:RegisterForMouse("RightButtonDown", "RightButtonUp")
		portrait.HandlesGlobalMouseEvent = RightOnly
	end
	for _, child in ipairs({ fr:GetChildren() }) do
		if child.routeToSibling == "PortraitButton" and child.GetRouteSibling then
			child:SetScript("OnMouseDown", function(self, button)
				if button ~= "RightButton" then return end
				local p = self:GetRouteSibling()
				if p and DropdownButtonMixin and DropdownButtonMixin.OnMouseDown_Intrinsic then
					DropdownButtonMixin.OnMouseDown_Intrinsic(p, button)
				end
			end)
			child.HandlesGlobalMouseEvent = RightOnly
			-- A drag on the title bar moves the window.
			child:RegisterForDrag("LeftButton")
			child:SetScript("OnDragStart", function(self)
				local h = fr:GetScript("OnDragStart")
				if h then h(fr) end
			end)
			child:SetScript("OnDragStop", function(self)
				local h = fr:GetScript("OnDragStop")
				if h then h(fr) end
			end)
		end
	end
end

local function WatchBagFrames()
	local frames = { ContainerFrameCombinedBags }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
	for _, f in pairs(frames) do
		if f then
			pcall(MakeMovable, f)
			-- Opaque (user, 2026-12-08: the quest tracker behind showed
			-- through): a black base under the frame's own background.
			local base = f:CreateTexture(nil, "BACKGROUND", nil, -8)
			base:SetColorTexture(0, 0, 0, 1)
			-- On it the quest log's background picture, as on our quest
			-- windows (user, 2026-12-08: the black was too much), in place
			-- of the game's dark background.
			local pic = f:CreateTexture(nil, "BACKGROUND", nil, -7)
			if ns.QuestBgTexture then ns.QuestBgTexture(pic) else pic:SetColorTexture(0, 0, 0, 0) end
			if f.Bg then
				base:SetAllPoints(f.Bg)
				pic:SetAllPoints(f.Bg)
				f.Bg:SetAlpha(0)
			else
				base:SetPoint("TOPLEFT", 4, -20)
				base:SetPoint("BOTTOMRIGHT", -4, 4)
				pic:SetAllPoints(base)
			end
			f:HookScript("OnShow", OnBagShow)
			f:HookScript("OnHide", OnBagHide)
			f:HookScript("OnShow", function(self) LogFrame(self, "show") end)
			f:HookScript("OnHide", function(self) LogFrame(self, "hide") end)
		end
	end
	-- The reagent bag shut with the backpack it is shown in.
	if ContainerFrameCombinedBags then
		ContainerFrameCombinedBags:HookScript("OnHide", function(self)
			self.jdReagentTried = nil
			if NumSlots(REAGENT_BAG) > 0 and IsBagOpen and CloseBag and IsBagOpen(REAGENT_BAG) then
				pcall(CloseBag, REAGENT_BAG)
			end
		end)
	end
	if type(ToggleBag) == "function" then
		hooksecurefunc("ToggleBag", function(id)
			frameLog[#frameLog + 1] = date("%H:%M:%S") .. " ToggleBag " .. tostring(id)
				.. " open=" .. tostring(IsBagOpen and IsBagOpen(id))
		end)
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
ns.bagRefresh = SoonRefresh -- after an Auctionator scan (Market.lua)

-- ------------------------------------------------------------ debug dump
-- Written into QuestKillXPDB.bagDebug on every /reload and logout, so the
-- bags can be checked from the saved file instead of guessed (user,
-- 2026-12-07): settings, the layout, every item with its section, value and
-- wanted place, which items are not where they should be, the sort log.
local GROUP_NAME = { [0] = "home", "gear", "use", "craft", "recipe", "other", "quest", "junk",
	[GROUP_AMMO] = "ammo", [GROUP_SOUL] = "shards" }

local function ItemName(t)
	local name = t.hyperlink and t.hyperlink:match("%[(.-)%]")
	return name or tostring(t.itemID)
end

local function Dump()
	if type(QuestKillXPDB) ~= "table" then return end
	local d = {
		at = date("%Y-%m-%d %H:%M:%S"),
		combinedBags = GetCVar and GetCVar("combinedBags"),
		columns = Columns(),
		autoOff = AutoSortOff(),
		autoBroken = autoBroken or false,
		sortingNow = sorting or false,
		bagScale = BAG_SCALE,
		layout = lastLayout,
		log = sortLog,
	}
	local bags = {}
	for bag = 0, LastBag() do
		local _, family = 0, nil
		if Container.GetContainerNumFreeSlots then _, family = Container.GetContainerNumFreeSlots(bag) end
		bags[#bags + 1] = bag .. ": " .. NumSlots(bag) .. " slots, family " .. tostring(family)
			.. (PlainBag(bag) and "" or " (not sorted)")
	end
	d.bags = bags
	local pos, blockOf, R = VisualPlan()
	d.rows = R
	local list = {}
	local dumpBags = {}
	for bag = 0, LastBag() do
		dumpBags[#dumpBags + 1] = bag
	end
	if Absorbed() then dumpBags[#dumpBags + 1] = REAGENT_BAG end
	for _, bag in ipairs(dumpBags) do
		do
			for slot = 1, NumSlots(bag) do
				local key = bag .. ":" .. slot
				local t = Item(bag, slot)
				local p = pos[key]
				local where = not p and "NOT PLACED" or p.home and "home" or ("r" .. p.row .. " c" .. p.col)
				if t then
					local g = Group(t, bag, slot)
					list[#list + 1] = string.format("%s %s x%d %s %s at %s", key, ItemName(t), t.stackCount or 1,
						GROUP_NAME[g] or tostring(g), tostring(StackValue(t)), where)
				else
					list[#list + 1] = string.format("%s empty (%s) at %s", key, tostring(GROUP_NAME[blockOf[key]] or "-"), where)
				end
			end
		end
	end
	d.slots = list
	d.frameLog = frameLog
	local frames = {}
	local all = { ContainerFrameCombinedBags }
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do all[#all + 1] = _G["ContainerFrame" .. i] end
	for _, fr in pairs(all) do
		if fr then
			local ok, st = pcall(FrameState, fr)
			frames[#frames + 1] = ok and st or tostring(st)
		end
	end
	d.frames = frames
	d.reagentBag = string.format("id=%s slots=%s open=%s", tostring(REAGENT_BAG), tostring(NumSlots(REAGENT_BAG)),
		tostring(IsBagOpen and IsBagOpen(REAGENT_BAG)))
	QuestKillXPDB.bagDebug = d
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "MERCHANT_CLOSED", "MAIL_CLOSED", "BANKFRAME_CLOSED",
	"AUCTION_HOUSE_CLOSED", "TRADE_CLOSED", "PLAYER_ENTERING_WORLD", "INVENTORY_SEARCH_UPDATE" }) do
	pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, event)
	local ok, err = pcall(function()
		if event == "PLAYER_LOGOUT" then
			Dump()
			return
		end
		if event == "PLAYER_LOGIN" then
			-- Always the Combined Backpack (user, 2026-12-08): the separate
			-- bags piled up over the screen. Turned back on at every login.
			if C_CVar and C_CVar.GetCVarBool and not C_CVar.GetCVarBool("combinedBags") then
				pcall(C_CVar.SetCVar, "combinedBags", "1")
			elseif not C_CVar and GetCVarBool and not GetCVarBool("combinedBags") then
				pcall(SetCVar, "combinedBags", "1")
			end
			-- "Bags by price" (sections and sorting) on by default; turned
			-- back on once for those who had it off (user, 2026-12-08: a
			-- friend's backpack showed no sections).
			if type(QuestKillXPDB) == "table" and not QuestKillXPDB.bagSortOn1 then
				QuestKillXPDB.noBagSort = nil
				QuestKillXPDB.bagSortOn1 = true
			end
			WatchBagFrames()
			if type(UpdateContainerFrameAnchors) == "function" then
				hooksecurefunc("UpdateContainerFrameAnchors", function()
					pcall(ScaleBags)
					PlaceAllMoved()
					local rf = Absorbed() and ReagentFrame()
					if rf then pcall(HideReagentFrame, rf) end
					SoonSpread()
				end)
			end
			-- The game laying the buttons out again: rows apart again.
			local frames = { ContainerFrameCombinedBags }
			for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
			for _, fr in pairs(frames) do
				for _, m in ipairs({ "UpdateItemLayout", "UpdateFrameSize", "Update" }) do
					if fr and type(fr[m]) == "function" then hooksecurefunc(fr, m, SoonSpread) end
				end
				-- Items updated (water made or drunk): the reagent bag over the
				-- backpack again at once, not a frame later.
				for _, m in ipairs({ "UpdateItems", "Update" }) do
					if fr and type(fr[m]) == "function" then
						hooksecurefunc(fr, m, function() pcall(RaiseReagent) end)
					end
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
		elseif event == "INVENTORY_SEARCH_UPDATE" then
			-- Typing in the bag search: prices off the dimmed items.
			SoonRefresh()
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
