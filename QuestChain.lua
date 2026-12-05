-- Quest Kill XP: quest chains and dungeon marks in the "Quests for you"
-- window (user, 2026-12-05, from a player's wish: "show if quests are part
-- of a quest chain, especially if it leads to a dungeon quest").
-- * A skull before a dungeon quest; a dim skull before a quest whose chain
--   leads to one, so the chain's first quests already tell it.
-- * Hover a quest in the list: its whole chain, the current quest framed.
-- Data from Questie: pre-quests (preQuestSingle, preQuestGroup), the next
-- quest (nextQuestInChain), breadcrumbs (breadcrumbForQuestId). The way
-- forward is the pre-quests read backwards: an index built once, on first use.
-- A dungeon quest: its zone (zoneOrSort) or where its objectives are
-- (ns.QuestDestination) is a dungeon in Questie's ZoneDB, or the game tags
-- it as one (QuestieDB.IsDungeonQuest).
local _, ns = ...

local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local MARK_DUNGEON = "|T" .. SKULL .. ":12:12:0:0|t "
-- The same skull, darker: the dungeon is further down the chain.
local MARK_LEADS = "|T" .. SKULL .. ":12:12:0:0:64:64:0:64:0:64:110:110:110|t "
local ICON_DONE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t "
local ICON_LOG = "|TInterface\\GossipFrame\\ActiveQuestIcon:12:12:0:0|t "
local ICON_TODO = "|TInterface\\GossipFrame\\AvailableQuestIcon:12:12:0:0:16:16:0:16:0:16:120:120:120|t "

-- Alterac Valley, Warsong Gulch, Arathi Basin, Eye of the Storm,
-- Strand of the Ancients, Isle of Conquest: Questie counts them as dungeons.
local BATTLEGROUNDS = { [2597] = true, [3277] = true, [3358] = true, [3820] = true, [4384] = true, [4710] = true }
local MAX_NODES, MAX_DEPTH, MAX_LINES = 60, 40, 20

local nextOf, prevOf            -- [quest] = { [quest] = true }: the chain index
local direct, leads, allowed = {}, {}, {}   -- caches for the session

local function Mods()
	local qdb, zdb = ns.QModule("QuestieDB"), ns.QModule("ZoneDB")
	if qdb and qdb.QueryQuestSingle and type(qdb.QuestPointers) == "table" then return qdb, zdb end
end

local function Field(qdb, q, key)
	return ns.Try(qdb.QueryQuestSingle, q, key)
end

local function Level(qdb, q)
	local l = Field(qdb, q, "questLevel")
	if type(l) ~= "number" or l <= 0 then l = Field(qdb, q, "requiredLevel") end
	return type(l) == "number" and l > 0 and l or nil
end

-- For this character's race and class (other factions' copies of a chain out).
local function Allowed(qdb, q)
	local v = allowed[q]
	if v ~= nil then return v end
	v = qdb.QuestPointers[q] ~= nil
	local qp = ns.QModule("QuestiePlayer")
	if v and qp then
		if qp.HasRequiredRace then v = ns.Try(qp.HasRequiredRace, Field(qdb, q, "requiredRaces")) ~= false end
		if v and qp.HasRequiredClass then v = ns.Try(qp.HasRequiredClass, Field(qdb, q, "requiredClasses")) ~= false end
	end
	allowed[q] = v
	return v
end

local function Link(from, to)
	if type(from) ~= "number" or type(to) ~= "number" or from <= 0 or to <= 0 or from == to then return end
	local n = nextOf[from]
	if not n then n = {}; nextOf[from] = n end
	n[to] = true
	local p = prevOf[to]
	if not p then p = {}; prevOf[to] = p end
	p[from] = true
end

local function LinkPre(qdb, q, key)
	local pre = Field(qdb, q, key)
	if type(pre) ~= "table" then return end
	-- A negative ID in preQuestGroup is still a pre-quest (Questie: no exclusiveTo check).
	for _, p in ipairs(pre) do
		if type(p) == "number" then Link(math.abs(p), q) end
	end
end

local function BuildIndex(qdb)
	if nextOf then return end
	nextOf, prevOf = {}, {}
	for q in pairs(qdb.QuestPointers) do
		LinkPre(qdb, q, "preQuestSingle")
		LinkPre(qdb, q, "preQuestGroup")
		Link(q, Field(qdb, q, "nextQuestInChain"))
		Link(q, Field(qdb, q, "breadcrumbForQuestId"))
	end
end

-- The dungeon of a dungeon quest: its area ID (0: a dungeon by the game's
-- tag, area unknown), false if it is no dungeon quest.
local function Direct(qdb, zdb, q)
	local v = direct[q]
	if v ~= nil then return v end
	local function Dungeon(area)
		if not (zdb and zdb.IsDungeonZone) or type(area) ~= "number" or area <= 0 then return nil end
		area = (zdb.GetParentZoneId and ns.Try(zdb.GetParentZoneId, zdb, area)) or area
		if not BATTLEGROUNDS[area] and ns.Try(zdb.IsDungeonZone, area) then return area end
	end
	v = Dungeon(Field(qdb, q, "zoneOrSort"))
	if not v and ns.QuestDestination then v = Dungeon(ns.Try(ns.QuestDestination, q, qdb, zdb)) end
	if not v and qdb.IsDungeonQuest and ns.Try(qdb.IsDungeonQuest, q) then v = 0 end
	direct[q] = v or false
	return direct[q]
end

local function DungeonName(zdb, area)
	local name = area and area > 0 and zdb and zdb.GetLocalizedDungeonName and ns.Try(zdb.GetLocalizedDungeonName, zdb, area)
	if not name and area and area > 0 and C_Map and C_Map.GetAreaInfo then name = ns.Try(C_Map.GetAreaInfo, area) end
	return name or "a dungeon"
end

-- The nearest dungeon quest further down the chain: { steps, area }, or false.
local function Leads(qdb, zdb, q)
	local v = leads[q]
	if v ~= nil then return v end
	BuildIndex(qdb)
	v = false
	local dist, queue, head = { [q] = 0 }, { q }, 1
	while head <= #queue and not v do
		local cur = queue[head]
		head = head + 1
		for n in pairs(nextOf[cur] or {}) do
			if not dist[n] and Allowed(qdb, n) then
				dist[n] = dist[cur] + 1
				local area = Direct(qdb, zdb, n)
				if area then
					v = { steps = dist[n], area = area }
					break
				end
				if #queue < MAX_NODES and dist[n] < MAX_DEPTH then queue[#queue + 1] = n end
			end
		end
	end
	leads[q] = v
	return v
end

local function Done(q)
	local Q = _G.Questie
	local c = type(Q) == "table" and type(Q.db) == "table" and type(Q.db.char) == "table" and Q.db.char.complete
	if type(c) == "table" and c[q] then return true end
	local f = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
	return f and ns.Try(f, q) and true or false
end

local function InLog(q)
	if C_QuestLog and C_QuestLog.IsOnQuest then return ns.Try(C_QuestLog.IsOnQuest, q) and true or false end
	return type(ns.log) == "table" and ns.log[q] ~= nil
end

-- Every quest before (or after) q along the edges, with its step count from
-- q: the longest way, so a quest needing two others comes after both.
local function Walk(qdb, q, edges)
	local dist, list = { [q] = 0 }, {}
	local queue, head = { q }, 1
	while head <= #queue and #queue < 500 do
		local cur = queue[head]
		head = head + 1
		for n in pairs(edges[cur] or {}) do
			local d = dist[cur] + 1
			if n ~= q and d <= MAX_DEPTH and (dist[n] or 0) < d and Allowed(qdb, n) then
				if not dist[n] then
					if #list >= MAX_NODES then break end
					list[#list + 1] = n
				end
				dist[n] = d
				queue[#queue + 1] = n
			end
		end
	end
	return list, dist
end

-- The chain through q in order: rows, q's row, q's step, steps in all; nil
-- for a quest on its own.
local function Chain(qdb, q)
	BuildIndex(qdb)
	local before, db = Walk(qdb, q, prevOf)
	local after, da = Walk(qdb, q, nextOf)
	if #before == 0 and #after == 0 then return nil end
	local function Order(dist, far)
		return function(a, b)
			if dist[a] ~= dist[b] then
				if far then return dist[a] > dist[b] end
				return dist[a] < dist[b]
			end
			local la, lb = Level(qdb, a) or 0, Level(qdb, b) or 0
			if la ~= lb then return la < lb end
			return a < b
		end
	end
	table.sort(before, Order(db, true))
	table.sort(after, Order(da, false))
	local rows, maxB, maxA = {}, 0, 0
	for _, x in ipairs(before) do
		rows[#rows + 1] = x
		maxB = math.max(maxB, db[x])
	end
	rows[#rows + 1] = q
	local cur = #rows
	for _, x in ipairs(after) do
		rows[#rows + 1] = x
		maxA = math.max(maxA, da[x])
	end
	return rows, cur, maxB + 1, maxB + 1 + maxA
end

-- ------------------------------------------------------------ the frame
-- A thin gold frame round the current quest's line in the tooltip.
local box
local function Box()
	if box then return box end
	box = CreateFrame("Frame", nil, GameTooltip)
	box:SetFrameLevel(GameTooltip:GetFrameLevel() + 2)
	local function Edge()
		local t = box:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(1, 0.82, 0, 0.9)
		return t
	end
	local top, bottom, left, right = Edge(), Edge(), Edge(), Edge()
	top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(1)
	left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(1)
	right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(1)
	box:Hide()
	-- Gone with our tooltip: when it hides or is filled anew by anyone.
	local function Off() box:Hide() end
	GameTooltip:HookScript("OnHide", Off)
	pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", Off)
	return box
end

local function QuestText(qdb, zdb, x)
	local lvl = Level(qdb, x)
	local done = Done(x)
	local icon = done and ICON_DONE or InLog(x) and ICON_LOG or ICON_TODO
	local skull = Direct(qdb, zdb, x) and MARK_DUNGEON or ""
	local colour = done and "|cff808080" or (lvl and ns.LevelHex and ns.LevelHex(lvl, x)) or "|cffffffff"
	return icon .. skull .. colour .. "[" .. (lvl or "?") .. "] " .. (Field(qdb, x, "name") or ("Quest " .. x)) .. "|r"
end

local function ShowTip(owner, q)
	local qdb, zdb = Mods()
	if not qdb then return end
	local area = Direct(qdb, zdb, q)
	local lead = not area and Leads(qdb, zdb, q)
	local rows, cur, step, total = Chain(qdb, q)
	-- A quest on its own, no dungeon: no tooltip (the list says it all).
	if not (area or lead or rows) then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(Field(qdb, q, "name") or ("Quest " .. q), 1, 0.82, 0)
	if area then
		GameTooltip:AddLine(MARK_DUNGEON .. "Dungeon quest: " .. DungeonName(zdb, area), 1, 0.55, 0.55)
	elseif lead then
		GameTooltip:AddLine(MARK_LEADS .. ("The chain leads to %s: %d %s on"):format(DungeonName(zdb, lead.area),
			lead.steps, lead.steps == 1 and "quest" or "quests"), 1, 0.55, 0.55)
	end
	local framed
	if rows then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(("Quest chain: step %d of %d"):format(step, total), 0.5, 0.8, 1)
		local first, last = 1, #rows
		if #rows > MAX_LINES then
			first = math.max(1, math.min(cur - 8, #rows - MAX_LINES + 1))
			last = first + MAX_LINES - 1
		end
		if first > 1 then GameTooltip:AddLine(("... %d before"):format(first - 1), 0.6, 0.6, 0.6) end
		for i = first, last do
			GameTooltip:AddLine(QuestText(qdb, zdb, rows[i]), 1, 1, 1)
			if i == cur then framed = GameTooltip:NumLines() end
		end
		if last < #rows then GameTooltip:AddLine(("... %d more"):format(#rows - last), 0.6, 0.6, 0.6) end
	end
	GameTooltip:AddLine("Click: description, rewards", 0.5, 0.8, 1)
	GameTooltip:Show()
	local fs = framed and _G["GameTooltipTextLeft" .. framed]
	if fs then
		local b = Box()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", fs, "TOPLEFT", -3, 2)
		b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 3, -2)
		b:Show()
	end
end

local function Mark(q, inDungeonList)
	local qdb, zdb = Mods()
	if not qdb then return "" end
	-- In the Dungeons tab every quest is one: no skull there.
	if Direct(qdb, zdb, q) then return inDungeonList and "" or MARK_DUNGEON end
	if Leads(qdb, zdb, q) then return MARK_LEADS end
	return ""
end

local function Report(err)
	if type(QuestKillXP_ReportError) == "function" then QuestKillXP_ReportError("quest chain", err) end
end

-- ------------------------------------------------------------ for ZoneQuests.lua
-- The mark before a quest's name ("" for none).
function ns.QuestMark(q, inDungeonList)
	local ok, s = pcall(Mark, q, inDungeonList)
	if not ok then Report(s) end
	return ok and s or ""
end

-- The chain tooltip for a quest line (none for a quest on its own).
function ns.ShowQuestChainTip(owner, q)
	local ok, err = pcall(ShowTip, owner, q)
	if not ok then
		if box then box:Hide() end
		Report(err)
	end
end
