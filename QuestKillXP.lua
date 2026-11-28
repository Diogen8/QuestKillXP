-- Quest Kill XP: for every quest in the log, the XP its mobs gave.
-- A quest's mobs are the ones it asks to kill and the ones that drop its
-- items (from Questie's data; without Questie, the "X slain: 1/6" lines).
-- A kill counts while the part of the quest that mob is for is not done,
-- so the count stops at "6/6 slain" or once the items are all collected.
-- XP comes from the chat line "<mob> dies, you gain N experience." (the
-- combat log is closed to addons on Forever). Inside dungeons the game may
-- hide that line; those kills are not counted.

local GRACE = 2 -- seconds: the kill that finished an objective still counts

local DB
local log, state = {}, {}
local panel, rows = nil, {}

local function Plain(v)
	if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
	return v
end

local function Clock() return GetTime and GetTime() or 0 end

local function Key(name)
	name = Plain(name)
	if type(name) ~= "string" or name == "" then return nil end
	return (name:lower():gsub("\226\128\153", "'"))
end

local function Num(n)
	n = math.floor(tonumber(n) or 0)
	if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
	return tostring(n)
end

-- A game format string ("%s dies, you gain %d experience.") as a pattern
-- matching the start of the line; captures in argument order.
local function MakePattern(fmt)
	if type(fmt) ~= "string" or fmt == "" then return nil end
	local out, order, i = {}, {}, 1
	while i <= #fmt do
		local c = fmt:sub(i, i)
		if c == "%" then
			local pos, conv = fmt:match("^%%(%d)%$([sd])", i)
			local skip = 4
			if not conv then conv = fmt:match("^%%([sd])", i); skip = 2 end
			if conv then
				order[#order + 1] = tonumber(pos) or (#order + 1)
				out[#out + 1] = conv == "d" and "([%d%.,]+)" or "(.-)"
				i = i + skip
			else
				out[#out + 1] = "%%"
				i = i + (fmt:sub(i + 1, i + 1) == "%" and 2 or 1)
			end
		elseif c:find("[%(%)%.%+%-%*%?%[%]%^%$]") then
			out[#out + 1] = "%" .. c
			i = i + 1
		else
			out[#out + 1] = c
			i = i + 1
		end
	end
	return { pattern = "^" .. table.concat(out), order = order }
end

local function Match(p, text)
	if not p or type(text) ~= "string" then return nil end
	local caps = { text:match(p.pattern) }
	if #caps == 0 then
		local clean = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		caps = { clean:match(p.pattern) }
		if #caps == 0 then return nil end
	end
	local args = {}
	for k, argIndex in ipairs(p.order) do args[argIndex] = caps[k] end
	return args
end

local xpPattern, slainPattern
local function ParseXP(text)
	xpPattern = xpPattern or MakePattern(_G.COMBATLOG_XPGAIN_FIRSTPERSON or "%s dies, you gain %d experience.")
	local args = Match(xpPattern, text)
	if not args then return nil end
	local amount = tonumber((tostring(args[2] or ""):gsub("[^%d]", "")))
	if type(args[1]) ~= "string" or not amount or amount <= 0 then return nil end
	return args[1], amount
end

local function MonsterName(text)
	slainPattern = slainPattern or MakePattern(_G.QUEST_MONSTERS_KILLED or "%s slain: %d/%d")
	local args = Match(slainPattern, text)
	return args and args[1]
end

-- ------------------------------------------------------------ quest log
local function ReadLog()
	local list = {}
	if GetNumQuestLogEntries and GetQuestLogTitle then
		local ok, n = pcall(GetNumQuestLogEntries)
		for i = 1, (ok and tonumber(n) or 0) do
			local ok2, title, level, _, isHeader, _, isComplete, _, questID = pcall(GetQuestLogTitle, i)
			questID = ok2 and Plain(questID)
			if ok2 and not isHeader and type(questID) == "number" and questID > 0 then
				list[questID] = { title = Plain(title), level = Plain(level), index = i,
					complete = isComplete == 1 or isComplete == true }
			end
		end
	elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
		local ok, n = pcall(C_QuestLog.GetNumQuestLogEntries)
		for i = 1, (ok and tonumber(n) or 0) do
			local ok2, info = pcall(C_QuestLog.GetInfo, i)
			local questID = ok2 and type(info) == "table" and Plain(info.questID)
			if questID and not info.isHeader and questID > 0 then
				list[questID] = { title = Plain(info.title), level = Plain(info.level), index = i }
			end
		end
	end
	-- Ready to hand in: the game's own answer where it has one (its quest
	-- info record has no such field, as Questie's compat layer notes).
	if C_QuestLog and C_QuestLog.IsComplete then
		for q, info in pairs(list) do
			local ok, v = pcall(C_QuestLog.IsComplete, q)
			if ok and Plain(v) ~= nil then info.complete = Plain(v) and true or false end
		end
	end
	-- A quest with no objectives ("Find one of the Desolace marauders",
	-- "Deliver the crate to ...") is complete to the game from the moment it
	-- is taken; to us it is not done until handed in (user, 2026-11-28).
	for q, info in pairs(list) do
		if info.complete then
			local n
			if C_QuestLog and C_QuestLog.GetQuestObjectives then
				local ok, objs = pcall(C_QuestLog.GetQuestObjectives, q)
				if ok and type(objs) == "table" then n = #objs end
			end
			if n == nil and GetNumQuestLeaderBoards and info.index then
				local ok, v = pcall(GetNumQuestLeaderBoards, info.index)
				n = ok and tonumber(Plain(v)) or nil
			end
			if n == 0 then info.complete, info.noObjectives = false, true end
		end
	end
	return list
end

local function Objectives(questID, logIndex)
	local out = {}
	if C_QuestLog and C_QuestLog.GetQuestObjectives then
		local ok, objs = pcall(C_QuestLog.GetQuestObjectives, questID)
		if ok and type(objs) == "table" and #objs > 0 then
			for i, o in ipairs(objs) do
				out[i] = { finished = Plain(o.finished) and true or false, text = Plain(o.text), type = Plain(o.type) }
			end
			return out
		end
	end
	if logIndex and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
		local ok, n = pcall(GetNumQuestLeaderBoards, logIndex)
		for i = 1, (ok and tonumber(n) or 0) do
			local ok2, text, kind, finished = pcall(GetQuestLogLeaderBoard, i, logIndex)
			if ok2 then out[i] = { finished = Plain(finished) and true or false, text = Plain(text), type = Plain(kind) } end
		end
	end
	return out
end

-- ------------------------------------------------------------ records
local function Record(q)
	local rec = DB.quests[q]
	if not rec then
		rec = { xp = 0, kills = 0, mobs = {} }
		DB.quests[q] = rec
	end
	return rec
end

local function AddMob(q, name, idx)
	local key = Key(name)
	if not key then return end
	local rec = Record(q)
	rec.mobs[key] = rec.mobs[key] or {}
	rec.mobs[key][tonumber(idx) or 0] = true
end

-- Mobs from Questie: its tooltip keys "m_<npcID>" for the quests in the log
-- (kill objectives and the mobs that drop the quest's items).
local npcNames = {}
local function Questie()
	local L = _G.QuestieLoader
	if type(L) ~= "table" or type(L.ImportModule) ~= "function" then return end
	local ok, tt = pcall(L.ImportModule, L, "QuestieTooltips")
	local ok2, qdb = pcall(L.ImportModule, L, "QuestieDB")
	if not ok or type(tt) ~= "table" then return end
	return tt, ok2 and qdb or nil
end

-- The objective's entry for that NPC. Questie marks the ones that are
-- fought as Hostile (kill targets, mobs dropping the item); vendors selling
-- the item and other friendly sources are not, and are left out.
local function SpawnEntry(npc, key, objective)
	local list = type(objective) == "table" and objective.spawnList
	if type(list) ~= "table" then return end
	local s = list[npc]
	if type(s) == "table" and s.TooltipKey == key then return s end
	for _, v in pairs(list) do
		if type(v) == "table" and v.TooltipKey == key then return v end
	end
end

local function NpcName(npc, entry, qdb)
	if npcNames[npc] then return npcNames[npc] end
	local name = entry and entry.Name
	if not name and type(qdb) == "table" and type(qdb.QueryNPCSingle) == "function" then
		local ok, n = pcall(qdb.QueryNPCSingle, npc, "name")
		if ok then name = n end
	end
	if type(name) == "string" and name ~= "" then npcNames[npc] = name return name end
end

-- NPCs friendly to the player's faction (Questie's friendlyToFaction: "A",
-- "H" or "AH") are not fought, even when Questie lists them as a source.
local function Friendly(npc, qdb)
	if type(qdb) ~= "table" or type(qdb.QueryNPCSingle) ~= "function" then return false end
	local ok, f = pcall(qdb.QueryNPCSingle, npc, "friendlyToFaction")
	if not ok or type(f) ~= "string" then return false end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local letter = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
	return letter ~= nil and f:find(letter, 1, true) ~= nil
end

local function LearnFromQuestie()
	local tt, qdb = Questie()
	if not tt or type(tt.lookupKeysByQuestId) ~= "table" or type(tt.lookupByKey) ~= "table" then return end
	for q in pairs(log) do
		local n = state[q] and state[q].n or 0
		for _, key in pairs(tt.lookupKeysByQuestId[q] or {}) do
			local npc = type(key) == "string" and tonumber(key:match("^m_(%d+)$"))
			if npc then
				for _, e in pairs(tt.lookupByKey[key] or {}) do
					-- Only the objectives the quest log lists (Questie's own
					-- extra objectives are numbered 64 and up).
					local idx = type(e) == "table" and type(e.objective) == "table" and tonumber(e.objective.Index)
					if idx and idx >= 1 and idx <= n and e.questId == q then
						local entry = SpawnEntry(npc, key, e.objective)
						if entry and entry.Hostile and not Friendly(npc, qdb) then
							local name = NpcName(npc, entry, qdb)
							if name then AddMob(q, name, e.objective.Index) end
						end
					end
				end
			end
		end
	end
end

-- The quest log now: which objectives are done, and since when.
local function Refresh()
	local now = Clock()
	log = ReadLog()
	for q, info in pairs(log) do
		local st = state[q] or { obj = {} }
		state[q] = st
		local objs = Objectives(q, info.index)
		for i, o in ipairs(objs) do
			local s = st.obj[i]
			if not s then
				st.obj[i] = { done = o.finished, at = 0 }
			elseif o.finished and not s.done then
				s.done, s.at = true, now
			elseif not o.finished then
				s.done = false
			end
			if o.type == "monster" and o.text then
				local mob = MonsterName(o.text)
				if mob then AddMob(q, mob, i) end
			end
		end
		st.n = #objs
	end
	LearnFromQuestie()
	-- Quests no longer in the log (only when the log has been read at all):
	-- records with counted kills stay for good (user: all time, never wipe);
	-- only empty ones go.
	if next(log) then
		for q, rec in pairs(DB.quests) do
			if log[q] then
				if log[q].title then rec.title = log[q].title end
			elseif (rec.xp or 0) <= 0 then
				DB.quests[q] = nil
			end
		end
	end
end

local function ObjectiveOpen(s, now)
	return s and (not s.done or (now - (s.at or 0)) <= GRACE)
end

-- Does a kill for objective idx of quest q still count?
local function Open(q, idx, now)
	local st = state[q]
	if not st or not st.n or st.n == 0 then return false end
	local s = idx and idx > 0 and st.obj[idx]
	if s then return ObjectiveOpen(s, now) end
	for i = 1, st.n do
		if ObjectiveOpen(st.obj[i], now) then return true end
	end
	return false
end

local function Counting(q)
	local rec = DB.quests[q]
	if not rec then return false end
	local now = Clock()
	for _, idxs in pairs(rec.mobs) do
		for idx in pairs(idxs) do
			if Open(q, idx, now) then return true end
		end
	end
	return false
end

-- ------------------------------------------------------------ panel
local function SavePoint()
	local point, _, rel, x, y = panel:GetPoint(1)
	DB.pos = { point, rel, x, y }
end

local function PlacePanel()
	panel:ClearAllPoints()
	local p = DB.pos
	if type(p) == "table" and p[1] then
		panel:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
	else
		panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -280, -300)
	end
end

local function Row(i)
	local r = rows[i]
	if r then return r end
	r = {}
	r.left = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.left:SetJustifyH("LEFT")
	r.left:SetWordWrap(false)
	r.right = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.right:SetJustifyH("RIGHT")
	rows[i] = r
	return r
end

-- Is the quest on the tracker? Questie's answer (its own tracker or the
-- game's), else the game's quest watch.
local function Tracked(q, info)
	local L = _G.QuestieLoader
	local qq = L and L._modules and L._modules.QuestieQuest
	if qq and type(qq.IsQuestTracked) == "function" then
		local ok, v = pcall(qq.IsQuestTracked, qq, q)
		if ok then return v and true or false end
	end
	if C_QuestLog and C_QuestLog.GetQuestWatchType then
		local ok, v = pcall(C_QuestLog.GetQuestWatchType, q)
		if ok then return v ~= nil end
	end
	if IsQuestWatched and info and info.index then
		local ok, v = pcall(IsQuestWatched, info.index)
		if ok then return v and true or false end
	end
	return true
end

local function UpdatePanel()
	if not panel then return end
	local list = {}
	for q, rec in pairs(DB.quests) do
		local info = log[q]
		if info and (next(rec.mobs) or (rec.xp or 0) > 0) and Tracked(q, info) then
			list[#list + 1] = { q = q, info = info, rec = rec, on = Counting(q) }
		end
	end
	table.sort(list, function(a, b) return (a.info.index or 0) < (b.info.index or 0) end)
	if DB.hidden or #list == 0 then panel:Hide() return end

	local leftW, rightW, y = 0, 0, -28
	local total = 0
	for i, item in ipairs(list) do
		total = total + (item.rec.xp or 0)
		local r = Row(i)
		local title = item.info.title or ("Quest " .. item.q)
		if item.info.level then title = "[" .. item.info.level .. "] " .. title end
		r.left:SetText(title)
		r.right:SetText(Num(item.rec.xp))
		if item.on then
			r.left:SetTextColor(1, 0.82, 0)
			r.right:SetTextColor(0.5, 1, 0.5)
		else
			r.left:SetTextColor(0.55, 0.55, 0.55)
			r.right:SetTextColor(0.55, 0.55, 0.55)
		end
		leftW = math.max(leftW, math.min(r.left:GetStringWidth(), 230))
		rightW = math.max(rightW, r.right:GetStringWidth())
		r.left:Show() r.right:Show()
	end
	for i = #list + 1, #rows do rows[i].left:Hide() rows[i].right:Hide() end
	for i = 1, #list do
		local r = rows[i]
		r.left:ClearAllPoints()
		r.left:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y - (i - 1) * 14)
		r.left:SetWidth(leftW)
		r.right:ClearAllPoints()
		r.right:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, y - (i - 1) * 14)
	end

	-- Total of the quests in the list (all still in the log).
	local ty = y - #list * 14 - 6
	panel.line:ClearAllPoints()
	panel.line:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, ty + 3)
	panel.line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, ty + 3)
	panel.totalLabel:ClearAllPoints()
	panel.totalLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, ty)
	panel.total:ClearAllPoints()
	panel.total:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, ty)
	panel.total:SetText(Num(total))
	rightW = math.max(rightW, panel.total:GetStringWidth())

	panel:SetWidth(math.max(160, leftW + rightW + 32))
	panel:SetHeight(-ty + 20)
	panel:Show()
end

local function MakePanel()
	panel = CreateFrame("Frame", "QuestKillXPPanel", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	panel:SetFrameStrata("LOW")
	panel:SetClampedToScreen(true)
	if panel.SetBackdrop then
		panel:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		panel:SetBackdropColor(0, 0, 0, 0.6)
		panel:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.8)
	end
	-- Header: a band of its own above the quests.
	local head = panel:CreateTexture(nil, "BORDER")
	head:SetPoint("TOPLEFT", 4, -4)
	head:SetPoint("TOPRIGHT", -4, -4)
	head:SetHeight(18)
	head:SetColorTexture(0.45, 0.32, 0.08, 0.85)
	local headLine = panel:CreateTexture(nil, "ARTWORK")
	headLine:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
	headLine:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
	headLine:SetHeight(1)
	headLine:SetColorTexture(1, 0.82, 0, 0.6)
	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", head, "LEFT", 6, 0)
	title:SetText("Kill XP")

	-- Total under the list.
	panel.line = panel:CreateTexture(nil, "ARTWORK")
	panel.line:SetHeight(1)
	panel.line:SetColorTexture(1, 0.82, 0, 0.4)
	panel.totalLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	panel.totalLabel:SetText("Total")
	panel.total = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.total:SetJustifyH("RIGHT")
	panel:SetMovable(true)
	panel:EnableMouse(true)
	panel:RegisterForDrag("LeftButton")
	panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
	panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SavePoint() end)
	panel:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Kill XP")
		GameTooltip:AddLine("Drag to move", 1, 1, 1)
		GameTooltip:Show()
	end)
	panel:SetScript("OnLeave", function() GameTooltip:Hide() end)
	PlacePanel()
	panel:Hide()
end

-- ------------------------------------------------------------ ready quests
-- The XP a quest gives when handed in (Questie's table, for this level).
-- The game's own reward XP for a quest in the log (what its page shows, "XP 9,400"): Questie's
-- table has none for Forever's own quests (e.g. 96984/96986/96988, the Dalaran dungeon ones).
-- On Forever's modern client asked by quest ID; on an old client (SelectQuestLogEntry, which reads
-- the selected quest only) by selecting its log line for a moment, the old selection put back.
-- Kept per quest and level; a miss is asked again after 30 s, not every tick.
local gameXP = {}
local function GameRewardXP(q)
	local lvl = UnitLevel("player")
	local c = gameXP[q]
	if c and c.level == lvl and (c.xp or GetTime() - c.at < 30) then return c.xp or nil end
	local xp
	if GetQuestLogRewardXP and C_QuestLog and C_QuestLog.SetSelectedQuest then
		-- Forever's modern client (no SelectQuestLogEntry): GetQuestLogRewardXP takes the quest ID,
		-- as ForeverDungeonJournal reads it (Core\Journal.lua GetLiveQuestXP).
		local ok, v = pcall(GetQuestLogRewardXP, q)
		xp = ok and tonumber(Plain(v)) or nil
	elseif GetQuestLogRewardXP then
		local info = log[q]
		if info and info.index and SelectQuestLogEntry and GetQuestLogSelection then
			local okS, old = pcall(GetQuestLogSelection)
			pcall(SelectQuestLogEntry, info.index)
			local ok2, v2 = pcall(GetQuestLogRewardXP)
			xp = ok2 and tonumber(Plain(v2)) or nil
			if okS and old then pcall(SelectQuestLogEntry, old) end
		end
	end
	if not (xp and xp > 0) then xp = nil end
	gameXP[q] = { level = lvl, xp = xp, at = GetTime() }
	return xp
end

local function QuestRewardXP(q)
	local L = _G.QuestieLoader
	local qxp = L and L._modules and L._modules.QuestXP
	if qxp and type(qxp.GetQuestLogRewardXP) == "function" then
		local ok, xp = pcall(qxp.GetQuestLogRewardXP, qxp, q, false)
		if ok and tonumber(xp) and xp > 0 then return xp end
	end
	if log[q] then return GameRewardXP(q) end
end

-- XP waiting in the log: `ready` from quests that can be handed in now,
-- `pending` from tracked quests not done yet.
local function ReadyXP()
	local ready, pending = 0, 0
	-- Tracked quests only, both colours (user: the bar's green = the
	-- tracker's "Ready", not every finished quest in the log).
	for q, info in pairs(log) do
		if Tracked(q, info) then
			local xp = QuestRewardXP(q) or 0
			if info.complete then ready = ready + xp else pending = pending + xp end
		end
	end
	return ready, pending
end

-- ------------------------------------------------------------ kill XP bar
-- A thin bar on the game's XP bar: the XP of this level that came from
-- killing mobs, nothing from quests. Kills are the "dies, you gain" chat
-- lines; inside instances, where the game may hide those lines, any XP
-- gain that no chat line and no quest turn-in explains counts as a kill.
local killBar, xpBar
local chatCredit, chatClock, questCredit, questClock = 0, 0, 0, 0
local lastXP, lastMax, lastLevel
local xpQueue = {}

local function PlayerXP()
	local xp, max, lvl = Plain(UnitXP("player")), Plain(UnitXPMax("player")), Plain(UnitLevel("player"))
	if type(xp) ~= "number" or type(max) ~= "number" or type(lvl) ~= "number" then return end
	return xp, max, lvl
end

local function KillState()
	local _, _, lvl = PlayerXP()
	if type(DB.kill) ~= "table" then DB.kill = { level = lvl, xp = 0 } end
	if lvl and DB.kill.level ~= lvl then DB.kill = { level = lvl, xp = 0 } end
	return DB.kill
end

-- A colour square for text, as the bar draws that colour.
local function Swatch(r, g, b)
	return ("|TInterface\\Buttons\\WHITE8X8:10:10:0:0:8:8:0:8:0:8:%d:%d:%d|t"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- What each part of our XP bar is, left to right, with this moment's
-- numbers (hover tooltip and the Experience window).
local function BarLegend()
	local xp, max = PlayerXP()
	if not xp then return {} end
	local kills = math.min(KillState().xp, xp)
	local rested = GetXPExhaustion and Plain(GetXPExhaustion())
	rested = type(rested) == "number" and rested or 0
	local ready, pending = ReadyXP()
	local list = {
		{ key = "xp", c = { 0.58, 0.0, 0.55 }, text = "Purple: this level's XP, of " .. Num(max), value = Num(xp) },
		{ key = "kills", c = { 0.95, 0.45, 0.1 }, text = "Orange: this level's XP from kills", value = Num(kills) },
		{ key = "ready", c = { 0.3, 1, 0.3 }, text = "Green: ready quests, XP on hand-in", value = "+" .. Num(ready) },
		{ key = "pending", c = { 1, 0.82, 0.1 }, text = "Yellow: tracked quests not done yet", value = "+" .. Num(pending) },
		{ key = "rested", c = { 0.0, 0.39, 0.88 }, text = "Blue: rested, kill XP doubled up to here", value = Num(rested) },
		{ key = "left", c = { 0.3, 0.25, 0.3 }, text = "Dark: XP still needed for the level", value = Num(max - xp) },
	}
	-- Which one lies under the cursor on the bar (none when not hovered).
	local at
	if killBar and killBar:IsMouseOver() and max > 0 then
		local x = GetCursorPosition() / (killBar:GetEffectiveScale() or 1)
		local left, width = killBar:GetLeft(), killBar:GetWidth()
		if left and width and width > 2 then
			local v = (x - left - 1) / (width - 2) * max
			if v <= kills then at = "kills"
			elseif v <= xp then at = "xp"
			elseif v <= xp + ready then at = "ready"
			elseif v <= xp + ready + pending then at = "pending"
			elseif v <= xp + rested then at = "rested"
			else at = "left" end
		end
	end
	for _, e in ipairs(list) do e.hot = (e.key == at) end
	return list, at
end

-- The game's XP bar: a visible status bar holding the player's XP now.
local function FindXPBar()
	for _, name in ipairs({ "MainMenuExpBar", "MainStatusTrackingBarContainer" }) do
		local f = _G[name]
		if f and f.IsVisible and f:IsVisible() then return f end
	end
	local xp, max = PlayerXP()
	if not xp or not EnumerateFrames then return end
	local f = EnumerateFrames()
	while f do
		local okT, kind = pcall(f.GetObjectType, f)
		local okV, shown = pcall(f.IsVisible, f)
		local okP, parent = pcall(f.GetParent, f)
		local ours = killBar and okP and parent == killBar
		if okT and kind == "StatusBar" and okV and shown and not ours then
			local ok, _, hi = pcall(f.GetMinMaxValues, f)
			local ok2, v = pcall(f.GetValue, f)
			if ok and ok2 and Plain(hi) == max and Plain(v) == xp and max > 0 then return f end
		end
		f = EnumerateFrames(f)
	end
end

-- ------------------------------------------------------------ XP stats
-- XP from mobs and from quests, kept apart: per character level, per zone
-- (where the XP came in; a quest counts where it was handed in) and all
-- time. Counted from the moment the addon was installed.
local function Stats()
	if type(DB.stats) ~= "table" then DB.stats = {} end
	local s = DB.stats
	s.total = type(s.total) == "table" and s.total or {}
	s.levels = type(s.levels) == "table" and s.levels or {}
	s.zones = type(s.zones) == "table" and s.zones or {}
	return s
end

local function ZoneName()
	local z = GetRealZoneText and Plain(GetRealZoneText())
	if type(z) ~= "string" or z == "" then z = GetZoneText and Plain(GetZoneText()) end
	if type(z) ~= "string" or z == "" then return "Unknown" end
	return z
end

local statsWin, statLines = nil, {}

local function StatLine(i)
	local l = statLines[i]
	if l then return l end
	local c = statsWin.content
	local function FS(justify)
		local f = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f:SetJustifyH(justify)
		f:SetWordWrap(false)
		return f
	end
	-- Name | Mobs, its % | Quests, its % — each number in its own column so
	-- they line up (with "(37%)" in the same string they wandered: user).
	l = { name = FS("LEFT"), mobs = FS("RIGHT"), mobsPct = FS("RIGHT"),
		quests = FS("RIGHT"), questsPct = FS("RIGHT"),
		bg = c:CreateTexture(nil, "BACKGROUND"), lines = {} }
	for k = 1, 5 do l.lines[k] = c:CreateTexture(nil, "BORDER") end
	statLines[i] = l
	return l
end

local function HideStatLine(l)
	for _, f in ipairs({ l.name, l.mobs, l.mobsPct, l.quests, l.questsPct, l.bg }) do f:Hide() end
	for _, t in ipairs(l.lines) do t:Hide() end
end

local function FillStats()
	if not statsWin then return end
	local s = Stats()
	local _, _, curLevel = PlayerXP()
	local curZone = ZoneName()
	local rows = {}
	local function Head(text)
		rows[#rows + 1] = { head = true, name = text }
	end
	local function Add(name, t, current)
		t = t or {}
		rows[#rows + 1] = { name = name, mobs = t.mobs or 0, quests = t.quests or 0, current = current }
	end

	Head("All time")
	Add("Everywhere", s.total)

	Head("Zones")
	local zones = {}
	for name, t in pairs(s.zones) do zones[#zones + 1] = { name = name, t = t } end
	table.sort(zones, function(a, b)
		return ((a.t.mobs or 0) + (a.t.quests or 0)) > ((b.t.mobs or 0) + (b.t.quests or 0))
	end)
	for _, z in ipairs(zones) do Add(z.name, z.t, z.name == curZone) end

	Head("Levels")
	local levels = {}
	for lvl in pairs(s.levels) do levels[#levels + 1] = lvl end
	table.sort(levels, function(a, b) return a > b end)
	for _, lvl in ipairs(levels) do Add("Level " .. lvl, s.levels[lvl], lvl == curLevel) end

	-- What the XP bar's colours are, with this moment's numbers.
	local legend = BarLegend()
	if #legend > 0 then
		rows[#rows + 1] = { head = true, name = "Bar colours", plain = true }
		for _, e in ipairs(legend) do
			rows[#rows + 1] = { legend = true, name = Swatch(e.c[1], e.c[2], e.c[3]) .. " " .. e.text, value = e.value }
		end
	end

	-- A table with borders: a gold band per section head, striped rows, grid
	-- lines; every number right-aligned in its own column.
	local c = statsWin.content
	local X_NAME, SEP1, MOBS, MOBSP, SEP2, QUESTS, QUESTSP, RIGHT = 6, 178, 234, 276, 282, 338, 378, 384
	local LINE = { 0.6, 0.45, 0.15, 0.45 }
	local y, stripe = 0, 0
	for i, r in ipairs(rows) do
		local l = StatLine(i)
		if r.head and i > 1 then y = y + 8 end
		local h = r.head and 18 or 15
		local cy = -(y + h / 2)
		l.bg:ClearAllPoints()
		l.bg:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
		l.bg:SetSize(RIGHT, h)
		if r.head then
			l.bg:SetColorTexture(0.45, 0.32, 0.08, 0.6)
			stripe = 0
		else
			stripe = stripe + 1
			l.bg:SetColorTexture(1, 1, 1, stripe % 2 == 0 and 0.06 or 0)
		end
		l.bg:Show()
		-- Grid: left edge, name | mobs (not in the colour rows, whose text
		-- spans both), mobs | quests, right edge; a line under the row.
		local xs = { 0, (not r.legend) and SEP1 or false, SEP2, RIGHT - 1 }
		for k = 1, 4 do
			local t = l.lines[k]
			if xs[k] then
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", c, "TOPLEFT", xs[k], -y)
				t:SetSize(1, h)
				t:SetColorTexture(unpack(LINE))
				t:Show()
			else
				t:Hide()
			end
		end
		local under = l.lines[5]
		under:ClearAllPoints()
		under:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -(y + h - 1))
		under:SetSize(RIGHT, 1)
		under:SetColorTexture(unpack(LINE))
		under:Show()

		for _, f in ipairs({ l.name, l.mobs, l.mobsPct, l.quests, l.questsPct }) do f:ClearAllPoints() f:SetText("") end
		l.name:SetPoint("LEFT", c, "TOPLEFT", X_NAME, cy)
		l.mobs:SetPoint("RIGHT", c, "TOPLEFT", MOBS, cy)
		l.mobsPct:SetPoint("RIGHT", c, "TOPLEFT", MOBSP, cy)
		l.quests:SetPoint("RIGHT", c, "TOPLEFT", QUESTS, cy)
		l.questsPct:SetPoint("RIGHT", c, "TOPLEFT", QUESTSP, cy)
		l.name:SetWidth(r.legend and (SEP2 - X_NAME - 6) or (SEP1 - X_NAME - 4))
		if r.head then
			l.name:SetFontObject("GameFontNormal")
			l.name:SetText(r.name)
			-- Column heads over the number and its % together.
			l.mobsPct:SetText(r.plain and "" or "Mobs")
			l.questsPct:SetText(r.plain and "" or "Quests")
			if r.plain then l.quests:SetText("XP") end
			for _, f in ipairs({ l.mobsPct, l.quests, l.questsPct }) do f:SetTextColor(0.9, 0.8, 0.5) end
		elseif r.legend then
			l.name:SetFontObject("GameFontHighlightSmall")
			l.name:SetTextColor(1, 1, 1)
			l.name:SetText(r.name)
			l.quests:SetText(r.value)
			l.quests:SetTextColor(1, 1, 1)
		else
			l.name:SetFontObject("GameFontHighlightSmall")
			l.name:SetText(r.name)
			if r.current then l.name:SetTextColor(0.4, 1, 0.4) else l.name:SetTextColor(1, 1, 1) end
			-- Each with its share of the row's whole (mobs + quests).
			local all = r.mobs + r.quests
			l.mobs:SetText(Num(r.mobs))
			l.quests:SetText(Num(r.quests))
			if all > 0 then
				l.mobsPct:SetText(math.floor(r.mobs / all * 100 + 0.5) .. "%")
				l.questsPct:SetText(math.floor(r.quests / all * 100 + 0.5) .. "%")
			end
			l.mobs:SetTextColor(1, 0.65, 0.3)
			l.quests:SetTextColor(1, 0.82, 0)
			l.mobsPct:SetTextColor(0.6, 0.6, 0.6)
			l.questsPct:SetTextColor(0.6, 0.6, 0.6)
		end
		for _, f in ipairs({ l.name, l.mobs, l.mobsPct, l.quests, l.questsPct }) do f:Show() end
		y = y + h
	end
	for i = #rows + 1, #statLines do HideStatLine(statLines[i]) end
	statsWin.content:SetHeight(math.max(10, y))
	-- The window as tall as its list; a scroll bar only when it doesn't fit.
	local MAX_LIST = 480
	local fits = y <= MAX_LIST
	local scroll = statsWin.scroll
	local bar = scroll.ScrollBar or _G["QuestKillXPStatsScrollScrollBar"]
	if bar then bar:SetShown(not fits) end
	if fits then scroll:SetVerticalScroll(0) end
	statsWin:SetSize(fits and 404 or 432, 30 + math.max(14, math.min(y, MAX_LIST)) + 10)
	scroll:SetPoint("BOTTOMRIGHT", fits and -10 or -30, 10)
end

local function MakeStatsWin()
	statsWin = CreateFrame("Frame", "QuestKillXPStats", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	statsWin:SetSize(432, 420)
	statsWin:SetPoint("CENTER", 0, 40)
	statsWin:SetFrameStrata("DIALOG")
	statsWin:SetToplevel(true)
	statsWin:SetClampedToScreen(true)
	statsWin:EnableMouse(true)
	statsWin:SetMovable(true)
	statsWin:RegisterForDrag("LeftButton")
	statsWin:SetScript("OnDragStart", statsWin.StartMoving)
	statsWin:SetScript("OnDragStop", statsWin.StopMovingOrSizing)
	if statsWin.SetBackdrop then
		statsWin:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		statsWin:SetBackdropColor(0, 0, 0, 0.85)
		statsWin:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
	end
	local head = statsWin:CreateTexture(nil, "BORDER")
	head:SetPoint("TOPLEFT", 4, -4)
	head:SetPoint("TOPRIGHT", -4, -4)
	head:SetHeight(20)
	head:SetColorTexture(0.45, 0.32, 0.08, 0.85)
	local title = statsWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", head, "LEFT", 6, 0)
	title:SetText("Experience: mobs and quests")
	local close = CreateFrame("Button", nil, statsWin, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	-- The template's click goes through HideUIPanel, which the game blocks
	-- in combat ("Interface action failed because of an AddOn"): hide directly.
	close:SetScript("OnClick", function() statsWin:Hide() end)

	local scroll = CreateFrame("ScrollFrame", "QuestKillXPStatsScroll", statsWin, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -30)
	scroll:SetPoint("BOTTOMRIGHT", -30, 10)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(384, 10)
	scroll:SetScrollChild(content)
	statsWin.content, statsWin.scroll = content, scroll
	statsWin:SetScript("OnShow", FillStats)
	tinsert(UISpecialFrames, "QuestKillXPStats")
	statsWin:Hide()
end

local function ToggleStats()
	if not statsWin then MakeStatsWin() end
	if statsWin:IsShown() then statsWin:Hide() else statsWin:Show() end
end

local function AddStat(kind, amount)
	amount = tonumber(amount)
	if not amount or amount <= 0 then return end
	local s = Stats()
	local _, _, lvl = PlayerXP()
	s.total[kind] = (s.total[kind] or 0) + amount
	if lvl then
		s.levels[lvl] = s.levels[lvl] or {}
		s.levels[lvl][kind] = (s.levels[lvl][kind] or 0) + amount
	end
	local z = ZoneName()
	s.zones[z] = s.zones[z] or {}
	s.zones[z][kind] = (s.zones[z][kind] or 0) + amount
	if statsWin and statsWin:IsShown() then FillStats() end
end

-- The bar's tooltip, our own frame so the numbers stand in columns:
-- XP now, rested, then Mobs | Quests for this level, this zone, all time.
local tip
local function TipCell(justify, font)
	local fs = tip:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH(justify)
	fs:SetWordWrap(false)
	return fs
end

local function MakeTip()
	tip = CreateFrame("Frame", "QuestKillXPTip", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	tip:SetFrameStrata("TOOLTIP")
	tip:SetClampedToScreen(true)
	if tip.SetBackdrop then
		tip:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		tip:SetBackdropColor(0.06, 0.06, 0.1, 0.92)
		tip:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
	end
	tip.title = TipCell("LEFT", "GameFontNormalLarge")
	tip.title:SetText("Experience")
	-- XP of the level, right of the title.
	tip.titleRight = TipCell("RIGHT")
	tip.lines = {}
	tip.hint = TipCell("LEFT", "GameFontDisableSmall")
	tip.hint:SetText("Click: all zones and levels, what the bar shows")
	tip:Hide()
end

-- One table line: a band behind it, the label, three right-aligned numbers.
local function TipLine(i)
	local l = tip.lines[i]
	if l then return l end
	l = { bg = tip:CreateTexture(nil, "BORDER"), label = TipCell("LEFT"),
		c = { TipCell("RIGHT"), TipCell("RIGHT"), TipCell("RIGHT") } }
	tip.lines[i] = l
	return l
end

-- The bar's tooltip, a real table (user: numbers aligned under each other):
--   title                      XP x / y (n%)
--   [band]            Mobs   Quests    Total
--   Level 37 / zone / All time (striped rows)
--   [band] Bar                            XP
--   one row per bar colour (the one under the cursor lit), its amount in
--   the Total column.
local function StatsTooltip(owner)
	if not tip then MakeTip() end
	local s = Stats()
	local xp, max, lvl = PlayerXP()
	local ORANGE, GOLD, WHITE, GREY = { 1, 0.65, 0.3 }, { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.65, 0.65, 0.65 }
	local HEAD = { 0.9, 0.8, 0.5 }

	local rows = {}
	rows[#rows + 1] = { kind = "head", label = "", c = { "Mobs", "Quests", "Total" } }
	local function Add(label, t)
		t = t or {}
		local m, q = t.mobs or 0, t.quests or 0
		rows[#rows + 1] = { kind = "row", label = label, c = { Num(m), Num(q), Num(m + q) },
			colors = { ORANGE, GOLD, WHITE } }
	end
	Add("Level " .. tostring(lvl or "?"), lvl and s.levels[lvl])
	local z = ZoneName()
	Add(z, s.zones[z])
	Add("All time", s.total)
	local legend = BarLegend()
	if #legend > 0 then
		rows[#rows + 1] = { kind = "head", label = "Bar", c = { "", "", "XP" }, gapBefore = true }
		for _, e in ipairs(legend) do
			rows[#rows + 1] = { kind = "legend", label = Swatch(e.c[1], e.c[2], e.c[3]) .. "  " .. e.text,
				c = { "", "", e.value }, hot = e.hot }
		end
	end

	tip.titleRight:SetText(xp and max > 0 and (Num(xp) .. " / " .. Num(max) .. "  |cff999999("
		.. math.floor(xp / max * 100) .. "%)|r") or "")

	-- Column widths: the label column from the table rows; the three number
	-- columns from every row; the bar rows' labels span the first two.
	local wl, w, wLeg = 0, { 0, 0, 0 }, 0
	for i, r in ipairs(rows) do
		local l = TipLine(i)
		l.label:SetText(r.label)
		for j = 1, 3 do l.c[j]:SetText(r.c[j]) end
		if r.kind == "legend" then
			wLeg = math.max(wLeg, l.label:GetStringWidth())
		else
			wl = math.max(wl, l.label:GetStringWidth())
		end
		for j = 1, 3 do w[j] = math.max(w[j], l.c[j]:GetStringWidth()) end
	end
	local PAD, GAP = 12, 18
	local inner = math.max(wl + GAP + w[1] + GAP + w[2] + GAP + w[3], wLeg + GAP + w[3],
		tip.title:GetStringWidth() + 24 + tip.titleRight:GetStringWidth(), tip.hint:GetStringWidth())
	local x3 = PAD + inner
	local x2 = x3 - w[3] - GAP
	local x1 = x2 - w[2] - GAP
	local width = inner + 2 * PAD

	tip.title:ClearAllPoints()
	tip.title:SetPoint("TOPLEFT", PAD, -10)
	tip.titleRight:ClearAllPoints()
	tip.titleRight:SetPoint("BOTTOMRIGHT", tip, "TOPLEFT", x3, -10 - (tip.title:GetStringHeight() or 16) + 2)
	tip.titleRight:SetTextColor(1, 1, 1)

	local y, stripe = -34, 0
	for i, r in ipairs(rows) do
		local l = TipLine(i)
		if r.gapBefore then y = y - 8 end
		local h = r.kind == "head" and 17 or 15
		l.bg:ClearAllPoints()
		l.bg:SetPoint("TOPLEFT", tip, "TOPLEFT", 5, y + 1)
		l.bg:SetSize(width - 10, h)
		if r.kind == "head" then
			l.bg:SetColorTexture(0.45, 0.32, 0.08, 0.55)
			stripe = 0
		elseif r.hot then
			l.bg:SetColorTexture(1, 0.82, 0, 0.18)
		else
			stripe = stripe + 1
			l.bg:SetColorTexture(1, 1, 1, stripe % 2 == 0 and 0.05 or 0)
		end
		l.bg:Show()
		local ty = y - (h - 12) / 2
		l.label:ClearAllPoints()
		l.label:SetPoint("TOPLEFT", tip, "TOPLEFT", PAD, ty)
		for j, x in ipairs({ x1, x2, x3 }) do
			l.c[j]:ClearAllPoints()
			l.c[j]:SetPoint("TOPRIGHT", tip, "TOPLEFT", x, ty)
		end
		if r.kind == "head" then
			l.label:SetTextColor(unpack(GOLD))
			for j = 1, 3 do l.c[j]:SetTextColor(unpack(HEAD)) end
		elseif r.kind == "legend" then
			local col = r.hot and WHITE or GREY
			l.label:SetTextColor(unpack(col))
			l.c[3]:SetTextColor(unpack(r.hot and GOLD or GREY))
		else
			l.label:SetTextColor(unpack(WHITE))
			for j = 1, 3 do l.c[j]:SetTextColor(unpack(r.colors[j])) end
		end
		l.label:Show()
		for j = 1, 3 do l.c[j]:Show() end
		y = y - h
	end
	for i = #rows + 1, #tip.lines do
		local l = tip.lines[i]
		l.bg:Hide() l.label:Hide()
		for j = 1, 3 do l.c[j]:Hide() end
	end
	tip.hint:ClearAllPoints()
	tip.hint:SetPoint("TOPLEFT", tip, "TOPLEFT", PAD, y - 6)
	tip:SetSize(width, -y + 26)
	tip:ClearAllPoints()
	tip:SetPoint("BOTTOM", owner, "TOP", 0, 6)
	tip:Show()
end

local function HideStatsTooltip()
	if tip then tip:Hide() end
end

-- Our own XP bar, drawn over the game's one at twice its height (half of
-- the extra above it, half below, into the gaps to the action buttons):
-- blue = rested, purple = this level's XP, orange = the part of it from
-- kills; "Kills ..." on the left, "XP: x / y" in the middle.
-- ---- action bars raised for a taller XP bar (user 2026-11-28: the bar
-- taller, the buttons above it moved up so it does not cover them). Only
-- out of combat; the buttons' frames are put back when the bar is off.
-- Our bar's height: x the game bar's. 3 looked like two rows (user: "one row,
-- the rest dashed over it"): now one row, the parts drawn as dashes on it.
-- In a do-block: the file's main chunk may hold at most 200 locals (Lua's
-- limit; at 201 the whole file failed to load, 2026-11-28). Only
-- PlaceKillBar and RaiseTick are seen outside.
local PlaceKillBar, RaiseTick
do
local BAR_TALL = 1.6
local raised, raisePending = {}, false

local function Points(f)
	local t = {}
	for i = 1, (f:GetNumPoints() or 0) do t[i] = { f:GetPoint(i) } end
	return t
end

local function SetPoints(f, pts, dy)
	f:ClearAllPoints()
	for _, p in ipairs(pts) do f:SetPoint(p[1], p[2], p[3], p[4] or 0, (p[5] or 0) + dy) end
end

local function SamePoints(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		local p, q = a[i], b[i]
		if p[1] ~= q[1] or p[2] ~= q[2] or p[3] ~= q[3]
			or math.abs((p[4] or 0) - (q[4] or 0)) > 0.05 or math.abs((p[5] or 0) - (q[5] or 0)) > 0.05 then
			return false
		end
	end
	return true
end

local function Contains(frame, child)
	local p = child
	for _ = 1, 15 do
		if not p then return false end
		if p == frame then return true end
		p = p.GetParent and p:GetParent()
	end
	return false
end

-- Put back what we moved (unless the game has placed it anew meanwhile).
local function LowerBars()
	for f, r in pairs(raised) do
		if SamePoints(Points(f), r.set) then pcall(SetPoints, f, r.points, 0) end
		raised[f] = nil
	end
end

-- Free space from the game XP bar to the nearest action button above and
-- below (screen pixels), and the buttons above it.
local BUTTONS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
	"MultiBarLeftButton", "MultiBarRightButton", "MultiBar5Button", "MultiBar6Button",
	"MultiBar7Button", "PetActionButton", "StanceButton" }
local function Gaps(bar)
	local s = bar:GetEffectiveScale() or 1
	local top, bottom, left, right = bar:GetTop(), bar:GetBottom(), bar:GetLeft(), bar:GetRight()
	if not (top and bottom and left and right) then return end
	top, bottom, left, right = top * s, bottom * s, left * s, right * s
	local gapUp, gapDown, above = nil, nil, {}
	for _, prefix in ipairs(BUTTONS) do
		for i = 1, 12 do
			local b = _G[prefix .. i]
			if b and b.IsVisible and b:IsVisible() and b:GetTop() and b:GetLeft() then
				local bs = b:GetEffectiveScale() or 1
				local bt, bb = b:GetTop() * bs, b:GetBottom() * bs
				local bl, br = b:GetLeft() * bs, b:GetRight() * bs
				if br > left and bl < right then
					if bb >= top - 2 then
						gapUp = math.min(gapUp or math.huge, bb - top)
						above[#above + 1] = b
					elseif bt <= bottom + 2 then
						gapDown = math.min(gapDown or math.huge, bottom - bt)
					end
				end
			end
		end
	end
	return gapUp, gapDown, above, top
end

-- Moves the buttons above the XP bar up by dy screen pixels: for each, the
-- largest frame holding it that lies wholly above the XP bar and does not
-- hold the XP bar; a frame anchored to another moved one follows it.
local function RaiseBars(bar, above, xpTop, dy)
	local movers, order = {}, {}
	for _, b in ipairs(above) do
		local m = b
		for _ = 1, 10 do
			local p = m:GetParent()
			if not p or p == UIParent or Contains(p, bar) then break end
			local pb = p:GetBottom()
			if not pb or pb * (p:GetEffectiveScale() or 1) < xpTop - 2 then break end
			m = p
		end
		if not movers[m] then movers[m] = true order[#order + 1] = m end
	end
	for _, m in ipairs(order) do
		local pts = Points(m)
		local follows = false
		for _, p in ipairs(pts) do
			for o in pairs(movers) do
				if o ~= m and p[2] and Contains(o, p[2]) then follows = true end
			end
		end
		if #pts > 0 and not follows then
			if pcall(SetPoints, m, pts, dy / (m:GetEffectiveScale() or 1)) then
				raised[m] = { points = pts, set = Points(m) }
			end
		end
	end
end

function PlaceKillBar()
	if not killBar then return end
	xpBar = xpBar or FindXPBar()
	killBar:ClearAllPoints()
	if xpBar then
		local h = xpBar:GetHeight() or 12
		killBar:SetParent(xpBar)
		-- Wanted: BAR_TALL x the game bar's height. Below it grows into the
		-- free gap to the lower buttons (half the extra at most); the rest goes
		-- up, and the buttons above are raised to make room. Never over a
		-- button: each side is capped by the gap measured afterwards.
		local s = xpBar:GetEffectiveScale() or 1
		local inCombat = InCombatLockdown and InCombatLockdown()
		if not inCombat then LowerBars() end
		local gapUp, gapDown, above, xpTop = Gaps(xpBar)
		local down = h * (BAR_TALL - 1) / 2
		if gapDown then down = math.min(down, math.max(0, gapDown - 1) / s) end
		local up = h * BAR_TALL - h - down
		if gapUp and gapUp < up * s + 2 and not DB.noBar then
			if inCombat then
				raisePending = true
			else
				RaiseBars(xpBar, above, xpTop, up * s + 2 - gapUp)
				gapUp = Gaps(xpBar)
			end
		end
		if gapUp then up = math.min(up, math.max(0, gapUp - 1) / s) end
		killBar:SetPoint("TOPLEFT", xpBar, "TOPLEFT", 0, up)
		killBar:SetPoint("BOTTOMRIGHT", xpBar, "BOTTOMRIGHT", 0, -down)
		killBar:SetFrameLevel(xpBar:GetFrameLevel() + 20)
		-- Text: twice the small font, but no taller than the bar allows.
		local total = h + up + down
		for _, fs in ipairs(killBar.texts or {}) do
			local font = fs:GetFont()
			if font and fs.baseSize then
				local size = math.min(fs.baseSize * 2, math.floor(total * 0.7)) * (fs.sizeFactor or 1)
				fs:SetFont(font, math.max(8, math.floor(size + 0.5)), "OUTLINE")
			end
		end
	else
		killBar:SetParent(UIParent)
		killBar:SetSize(600, 16)
		killBar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 100)
	end
	killBar.holder:SetFrameLevel(killBar:GetFrameLevel() + 10)
end

-- Out of combat: true when the buttons should be raised again (left
-- unmoved by a fight, or put back by the game).
function RaiseTick()
	if InCombatLockdown and InCombatLockdown() then return false end
	local redo = raisePending
	for f, r in pairs(raised) do
		if not SamePoints(Points(f), r.set) then redo = true end
	end
	raisePending = false
	return redo
end
end -- do (action bars raised)

local function UpdateKillBar()
	if not killBar then return end
	local xp, max = PlayerXP()
	if DB.noBar or not xp or max <= 0 then killBar:Hide() return end
	local kills = math.min(KillState().xp, xp)
	local rested = GetXPExhaustion and Plain(GetXPExhaustion())
	rested = type(rested) == "number" and rested or 0
	local ready, pending = ReadyXP()
	for _, b in ipairs({ killBar.rest, killBar.pending, killBar.ready, killBar.xp, killBar.bar }) do
		b:SetMinMaxValues(0, max)
	end
	-- Purple XP (and blue rested behind it) solid at full height. Orange
	-- kills (a part of the purple), green ready and yellow tracked quests:
	-- see-through dashes over it, full height (user: one row, not two).
	for _, b in ipairs({ killBar.bar, killBar.ready, killBar.pending }) do b:Hide() end
	local dl = killBar.dashLayer
	dl:SetFrameLevel(killBar.xp:GetFrameLevel() + 2)
	if killBar.holder:GetFrameLevel() <= dl:GetFrameLevel() then
		killBar.holder:SetFrameLevel(dl:GetFrameLevel() + 2)
	end
	do
		-- Each part: a faint wash of its colour over the full height, and a
		-- thin dashed line of it along the bottom edge (full-height stripes
		-- at 0.55 looked solid and rough: user, 2026-11-28).
		local DASH, GAP, LINE, WASH = 4, 3, 2, 0.18
		local w = (killBar:GetWidth() or 0) - 2
		local hgt = math.max(1, (killBar:GetHeight() or 0) - 2)
		local n = 0
		local function Tex()
			n = n + 1
			local t = killBar.dashTex[n]
			if not t then
				t = dl:CreateTexture(nil, "ARTWORK")
				killBar.dashTex[n] = t
			end
			t:ClearAllPoints()
			t:Show()
			return t
		end
		local function Dashes(from, to, r, g, b)
			from, to = math.max(0, math.min(from, max)), math.max(0, math.min(to, max))
			if to <= from or w <= 0 then return end
			local x, x2 = w * from / max, w * to / max
			local wash = Tex()
			wash:SetColorTexture(r, g, b, WASH)
			wash:SetPoint("TOPLEFT", killBar, "TOPLEFT", 1 + x, -1)
			wash:SetSize(math.max(1, x2 - x), hgt)
			while x < x2 and n < 500 do
				local t = Tex()
				t:SetColorTexture(r, g, b, 0.9)
				t:SetPoint("BOTTOMLEFT", killBar, "BOTTOMLEFT", 1 + x, 1)
				t:SetSize(math.max(1, math.min(DASH, x2 - x)), LINE)
				x = x + DASH + GAP
			end
		end
		Dashes(0, kills, 0.95, 0.45, 0.1)
		Dashes(xp, xp + ready, 0.3, 1, 0.3)
		Dashes(xp + ready, xp + ready + pending, 1, 0.82, 0.1)
		for i = n + 1, #killBar.dashTex do killBar.dashTex[i]:Hide() end
	end
	killBar.rest:SetValue(math.min(max, xp + rested))
	-- After the XP: green = ready quests handed in, then yellow = the
	-- tracked quests not done yet.
	killBar.ready:SetValue(math.min(max, xp + ready))
	killBar.pending:SetValue(math.min(max, xp + ready + pending))
	killBar.xp:SetValue(xp)
	killBar.bar:SetValue(kills)
	-- Just the number, in orange (user: no word, no percent; the tooltip says what it is).
	killBar.text:SetText(Num(kills))
	killBar.xpText:SetText(("XP: %s / %s"):format(Num(xp), Num(max)))
	-- Each "+N" in the middle of its own stretch: green over the green,
	-- yellow over the yellow (that one may run past the level's end; then
	-- it sits at the bar's right end). Never over the "XP: x / y" text.
	local inner = (killBar:GetWidth() or 0) - 2
	local half = (killBar.xpText:GetStringWidth() or 0) / 2 + 6
	local xpL, xpR = (inner + 2) / 2 - half, (inner + 2) / 2 + half
	-- Nor over "Kills N (x%)" on the left (at a level's start the green
	-- stretch begins under it).
	local floor = 15 + (killBar.text:GetStringWidth() or 0) + 8
	local function Put(fs, amount, from, to)
		if amount <= 0 or inner <= 0 then fs:Hide() return end
		fs:SetText("+" .. Num(amount))
		local w = fs:GetStringWidth() or 0
		local a = 1 + inner * math.min(from, max) / max
		local b = 1 + inner * math.min(to, max) / max
		local x = (a + b) / 2 - w / 2
		x = math.min(x, inner + 1 - w - 4)
		x = math.max(x, floor)
		if x < xpR and x + w > xpL then x = xpR end
		fs:ClearAllPoints()
		fs:SetPoint("LEFT", killBar.holder, "LEFT", x, 1)
		fs:Show()
		floor = x + w + 6
	end
	Put(killBar.readyText, ready, xp, xp + ready)
	Put(killBar.pendingText, pending, xp + ready, xp + ready + pending)
	killBar.kills, killBar.max = kills, max
	killBar:Show()
end

local function MakeKillBar()
	killBar = CreateFrame("Frame", "QuestKillXPBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	if killBar.SetBackdrop then
		killBar:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			edgeSize = 1,
		})
		killBar:SetBackdropColor(0.05, 0.03, 0.06, 1)
		killBar:SetBackdropBorderColor(0, 0, 0, 1)
	end
	local function Fill(r, g, b, a)
		local s = CreateFrame("StatusBar", nil, killBar)
		s:SetPoint("TOPLEFT", 1, -1)
		s:SetPoint("BOTTOMRIGHT", -1, 1)
		s:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		s:SetStatusBarColor(r, g, b, a)
		return s
	end
	killBar.rest = Fill(0.0, 0.39, 0.88, 0.6)
	-- At 0.4 the yellow looked olive on the dark backing (user: "nothing
	-- yellow there"); both are nearly solid now.
	killBar.pending = Fill(1, 0.82, 0.1, 0.85) -- yellow: tracked, not done
	killBar.ready = Fill(0.3, 1, 0.3, 0.7)     -- green: ready to hand in
	killBar.xp = Fill(0.58, 0.0, 0.55, 1)
	killBar.bar = Fill(0.95, 0.45, 0.1, 1)
	killBar.pending:SetFrameLevel(killBar.rest:GetFrameLevel() + 1)
	killBar.ready:SetFrameLevel(killBar.pending:GetFrameLevel() + 1)
	killBar.xp:SetFrameLevel(killBar.ready:GetFrameLevel() + 1)
	killBar.bar:SetFrameLevel(killBar.xp:GetFrameLevel() + 1)
	-- The dashes (kills, ready, tracked quests): over the purple, under the texts.
	killBar.dashLayer = CreateFrame("Frame", nil, killBar)
	killBar.dashLayer:SetAllPoints(killBar)
	killBar.dashTex = {}
	-- The texts: a frame above the fills.
	local holder = CreateFrame("Frame", nil, killBar)
	holder:SetAllPoints(killBar)
	local text = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	-- 1 up: at 2x height the bar's bottom went under the lower button row's
	-- frame and the text looked low; at 1.3x most of that is gone.
	-- 15 in (user's number): the bar's left end lies under the action
	-- bar's corner art.
	text:SetPoint("LEFT", holder, "LEFT", 15, 1)
	text:SetTextColor(1, 0.75, 0.45)
	local xpText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	xpText:SetPoint("CENTER", holder, "CENTER", 0, 1)
	text:SetJustifyV("MIDDLE")
	xpText:SetJustifyV("MIDDLE")
	local readyText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	readyText:SetTextColor(0.4, 1, 0.4)
	local pendingText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pendingText:SetTextColor(1, 0.82, 0)
	-- Twice the small font's size, as the bar went twice as tall (user);
	-- PlaceKillBar caps it to the bar's real height.
	killBar.texts = { text, xpText, readyText, pendingText }
	for _, fs in ipairs(killBar.texts) do
		local font, size = fs:GetFont()
		fs.baseSize = size or 10
		if font then fs:SetFont(font, fs.baseSize * 2, "OUTLINE") end
	end
	-- Kills and the two "+N": 30% smaller than "XP: x / y" (user's test, 2026-11-28).
	text.sizeFactor, readyText.sizeFactor, pendingText.sizeFactor = 0.7, 0.7, 0.7
	killBar.holder, killBar.text, killBar.xpText = holder, text, xpText
	killBar.readyText, killBar.pendingText = readyText, pendingText
	killBar:SetScript("OnSizeChanged", function() UpdateKillBar() end)
	killBar:EnableMouse(true)
	killBar:SetScript("OnEnter", function(self) self.tipAt = 0 StatsTooltip(self) end)
	killBar:SetScript("OnLeave", HideStatsTooltip)
	-- The colour under the cursor is lit in the tooltip: follow the cursor.
	killBar:SetScript("OnUpdate", function(self, elapsed)
		if not (tip and tip:IsShown() and self:IsMouseOver()) then return end
		self.tipAt = (self.tipAt or 0) + elapsed
		if self.tipAt > 0.15 then
			self.tipAt = 0
			StatsTooltip(self)
		end
	end)
	killBar:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then ToggleStats() end
	end)
	killBar:Hide()
	PlaceKillBar()
	UpdateKillBar()
	-- Buttons left unmoved by a fight, or put back by the game: raise again.
	if C_Timer.NewTicker then
		C_Timer.NewTicker(1, function()
			if RaiseTick() then
				pcall(PlaceKillBar)
				pcall(UpdateKillBar)
			end
		end)
	end
end

local function AddKillXP(amount)
	amount = tonumber(amount)
	if not amount or amount <= 0 then return end
	local st = KillState()
	st.xp = st.xp + amount
	AddStat("mobs", amount)
	UpdateKillBar()
end

-- XP gains not explained by a kill line or a quest: kills inside instances.
local function ProcessXP()
	local now = Clock()
	if now - chatClock > 3 then chatCredit = 0 end
	if now - questClock > 3 then questCredit = 0 end
	while #xpQueue > 0 do
		local amount = table.remove(xpQueue, 1)
		local used = math.min(amount, chatCredit)
		chatCredit, amount = chatCredit - used, amount - used
		used = math.min(amount, questCredit)
		questCredit, amount = questCredit - used, amount - used
		if amount > 0 and IsInInstance and IsInInstance() then AddKillXP(amount) end
	end
	UpdateKillBar()
end

local function OnXPUpdate()
	local xp, max, lvl = PlayerXP()
	if not xp then return end
	if lastXP then
		local delta
		if lvl > lastLevel then
			delta = (lastMax - lastXP) + xp
		elseif lvl == lastLevel and xp < lastXP then
			-- Level-up seen before the level number changes.
			delta = (lastMax - lastXP) + xp
			lvl = lvl + 1
		elseif lvl == lastLevel then
			delta = xp - lastXP
		end
		if delta and delta > 0 then
			xpQueue[#xpQueue + 1] = delta
			C_Timer.After(0.5, ProcessXP)
		end
	end
	lastXP, lastMax, lastLevel = xp, max, math.max(lvl, lastLevel or lvl)
	UpdateKillBar()
end

local function OnKillLine(amount)
	local now = Clock()
	if now - chatClock > 3 then chatCredit = 0 end
	chatCredit, chatClock = chatCredit + amount, now
	AddKillXP(amount)
end

local function OnQuestXP(xp)
	xp = tonumber(Plain(xp))
	if not xp or xp <= 0 then return end
	local now = Clock()
	if now - questClock > 3 then questCredit = 0 end
	questCredit, questClock = questCredit + xp, now
	AddStat("quests", xp)
end

-- ------------------------------------------------------------ tracker XP
-- On the game's quest tracker: the XP each quest that is ready to hand in
-- gives, right of its title line, and their total under the list. The
-- tracker's inner frames are not known here: its title lines are found by
-- their text (the quest's title), and our labels sit over it on UIParent.
local trackLabels, trackTotal, trackHolder = {}, nil, nil

-- Tracker parts of ready quests drawn at half alpha (restored when no longer).
local trackDimmed = {}

local function IsUnder(obj, frame)
	local p = obj and obj.GetParent and obj:GetParent()
	for _ = 1, 5 do
		if not p then return false end
		if p == frame then return true end
		p = p.GetParent and p:GetParent()
	end
	return false
end

-- Our labels' frame: on the tracker's strata, above its frames.
local function TrackHolder(tracker)
	if not trackHolder then
		trackHolder = CreateFrame("Frame", nil, UIParent)
		trackHolder:SetAllPoints(UIParent)
	end
	if tracker then
		trackHolder:SetFrameStrata(tracker:GetFrameStrata())
		trackHolder:SetFrameLevel(math.min(10000, tracker:GetFrameLevel() + 50))
	end
	return trackHolder
end

local function TrackLabel(i)
	local l = trackLabels[i]
	if l then return l end
	l = TrackHolder():CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	l:SetTextColor(0.75, 0.55, 1)
	l:SetJustifyH("RIGHT")
	trackLabels[i] = l
	return l
end

-- Every shown FontString under a frame, with its text.
local function CollectTexts(frame, out, depth)
	if depth > 12 then return end
	local okR, regions = pcall(function() return { frame:GetRegions() } end)
	for _, r in ipairs(okR and regions or {}) do
		local okT, kind = pcall(r.GetObjectType, r)
		if okT and kind == "FontString" and r:IsVisible() then
			local okX, text = pcall(r.GetText, r)
			text = okX and Plain(text)
			if type(text) == "string" and text ~= "" then out[#out + 1] = { fs = r, text = text } end
		end
	end
	local okC, children = pcall(function() return { frame:GetChildren() } end)
	for _, c in ipairs(okC and children or {}) do
		local okV, shown = pcall(c.IsVisible, c)
		if okV and shown then CollectTexts(c, out, depth + 1) end
	end
end

local function UpdateTrackerXP()
	local tracker = _G.ObjectiveTrackerFrame
	local n = 0
	local total, lowest, right = 0, nil, nil
	local pendingTotal = 0
	local dimNow = {}
	if tracker and tracker:IsVisible() and not DB.noTrackerXP then
		-- Every quest of the log with XP: green when it can be handed in,
		-- yellow while not done (the tracker only lists tracked ones).
		local ready = {}
		for q, info in pairs(log) do
			if type(info.title) == "string" then
				local xp = QuestRewardXP(q)
				-- Only quests on the tracker (watched) can be lines of it.
				local watched = true
				if C_QuestLog and C_QuestLog.GetQuestWatchType then
					local ok, v = pcall(C_QuestLog.GetQuestWatchType, q)
					if ok then watched = Plain(v) ~= nil end
				end
				if xp and watched then ready[#ready + 1] = { title = info.title, xp = xp, done = info.complete } end
			end
		end
		TrackHolder(tracker)
		local texts = {}
		CollectTexts(tracker, texts, 0)
		local scale = tracker:GetEffectiveScale() / UIParent:GetEffectiveScale()
		right = (tracker:GetRight() or 0) * scale - 34
		-- Lines top to bottom; which are quest titles (with their XP).
		local rows = {}
		for _, t in ipairs(texts) do
			local top, bottom = t.fs:GetTop(), t.fs:GetBottom()
			if top and bottom then
				if not lowest or bottom * scale < lowest then lowest = bottom * scale end
				rows[#rows + 1] = t
				t.top = top * scale
				-- Where its text ends: wrapped text fills the whole width.
				local w = math.min(t.fs:GetStringWidth() or 0, t.fs:GetWidth() or 0)
				t.textRight = ((t.fs:GetLeft() or 0) + w) * scale
				-- A title line: the whole line is the title, give or take a
				-- "[31] " level in front and a " (Elite)" after. A title only
				-- inside a line no longer counts ("Bring Roon's Kodo Horn to ...
				-- in Stranglethorn" got a second 1,000 XP, the total doubled).
				if not t.text:find("^%s*%-") then
					local bare = t.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
						:gsub("^%s*%[[^%]]*%]%s*", ""):gsub("%s+$", "")
					local short = bare:gsub("%s*%([^%)]*%)$", "")
					for _, r in ipairs(ready) do
						if not r.used and (bare == r.title or short == r.title) then
							r.used = true
							t.quest = r
							break
						end
					end
				end
			end
		end
		table.sort(rows, function(a, b) return a.top > b.top end)
		for i, t in ipairs(rows) do
			local r = t.quest
			if r then
				n = n + 1
				local l = TrackLabel(n)
				l:SetText(Num(r.xp) .. " XP")
				if r.done then l:SetTextColor(0.4, 1, 0.4) else l:SetTextColor(1, 0.82, 0) end
				l:SetAlpha((r.done and not DB.noTrackerSort) and 0.5 or 1)
				-- A long title runs under the XP: put it on the first line
				-- below (this quest's objectives) whose text ends before it.
				local labelLeft = right - (l:GetStringWidth() or 0) - 6
				local at = t
				local j = i
				while at.textRight > labelLeft do
					j = j + 1
					local nextRow = rows[j]
					if not nextRow or nextRow.quest or j > i + 4 then at = t break end
					at = nextRow
				end
				l:ClearAllPoints()
				l:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, at.top)
				l:Show()
				if r.done then total = total + r.xp else pendingTotal = pendingTotal + r.xp end
			end
		end
		-- Ready quests at half alpha: the quest's own block (title, lines, icon)
		-- when its title sits in a frame holding only this quest; else just its
		-- text lines (title down to the next quest's title).
		if not DB.noTrackerSort then
			local titles, perParent = {}, {}
			for i, t in ipairs(rows) do
				if t.quest then
					titles[#titles + 1] = i
					local p = t.fs:GetParent()
					if p then perParent[p] = (perParent[p] or 0) + 1 end
				end
			end
			for k, i in ipairs(titles) do
				local t = rows[i]
				if t.quest.done then
					local last = math.min((titles[k + 1] or (#rows + 1)) - 1, i + 6)
					local p = t.fs:GetParent()
					local whole = p and p ~= tracker and perParent[p] == 1
						and (last == i or IsUnder(rows[i + 1].fs, p))
					if whole then
						dimNow[p] = true
					else
						for j = i, last do dimNow[rows[j].fs] = true end
					end
				end
			end
		end
	end
	-- Not in combat (the tracker may hold secure item buttons): keep as is.
	if not (InCombatLockdown and InCombatLockdown()) then
		for obj in pairs(trackDimmed) do
			if not dimNow[obj] then pcall(obj.SetAlpha, obj, 1) end
		end
		for obj in pairs(dimNow) do pcall(obj.SetAlpha, obj, 0.5) end
		trackDimmed = dimNow
	end
	for i = n + 1, #trackLabels do trackLabels[i]:Hide() end
	if not trackTotal then
		trackTotal = TrackHolder():CreateFontString(nil, "OVERLAY", "GameFontNormal")
		trackTotal:SetJustifyH("RIGHT")
		-- The line that sets the total apart from the list.
		trackTotal.line = TrackHolder():CreateTexture(nil, "ARTWORK")
		trackTotal.line:SetHeight(1)
		trackTotal.line:SetColorTexture(1, 0.82, 0, 0.5)
		-- A dark plate under the totals, like the tracker's header band,
		-- so the numbers read over a bright world.
		trackTotal.plate = TrackHolder():CreateTexture(nil, "BACKGROUND")
		trackTotal.plate:SetColorTexture(0.08, 0.06, 0.03, 0.85)
	end
	if n > 0 and lowest then
		local left = (tracker:GetLeft() or 0) * (tracker:GetEffectiveScale() / UIParent:GetEffectiveScale()) + 30
		local line = trackTotal.line
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, lowest - 4)
		line:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right + 20, lowest - 4)
		line:Show()
		-- Two totals: ready to hand in (green), tracked and not done (yellow).
		local lines = {}
		if total > 0 then lines[#lines + 1] = "Ready: |cff66ff66" .. Num(total) .. " XP|r" end
		if pendingTotal > 0 then lines[#lines + 1] = "In progress: |cffffd100" .. Num(pendingTotal) .. " XP|r" end
		trackTotal:SetText(table.concat(lines, "\n"))
		trackTotal:ClearAllPoints()
		trackTotal:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, lowest - 9)
		trackTotal:Show()
		local plate = trackTotal.plate
		plate:ClearAllPoints()
		-- As wide as the tracker's header bands: its own left and right edges.
		local k = tracker:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local tl, tr = (tracker:GetLeft() or 0) * k, (tracker:GetRight() or 0) * k
		if tr <= tl then tl, tr = left - 30, right + 20 end
		plate:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", tl, lowest - 5)
		plate:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", tr,
			lowest - 9 - (trackTotal:GetStringHeight() or 24) - 5)
		plate:SetShown(#lines > 0)
	else
		trackTotal:Hide()
		trackTotal.line:Hide()
		trackTotal.plate:Hide()
	end
end

-- ------------------------------------------------------------ damage table
-- Damage done by the player and the pet, each spell with its share: the
-- last fight and all time. Facts from this client (saved diagnostics):
-- the combat log event is closed to addons, and the Combat Log tab's
-- damage lines reach addons only as hidden "|K...|k" references, not text.
-- So the numbers come from the game's own damage meter (C_DamageMeter):
-- after each fight its Current session (the fight just over) is read once,
-- retried while its values are still secret.
local dmgWin, dmgRows = nil, {}

local function SpellName(id)
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, id)
		if ok and type(n) == "string" then return n end
	end
	return "Spell " .. tostring(id)
end

local function Secret(v) return type(issecretvalue) == "function" and issecretvalue(v) end

local function DamageDB()
	if type(DB.damage) ~= "table" then DB.damage = {} end
	local d = DB.damage
	d.total = type(d.total) == "table" and d.total or { me = {}, pet = {} }
	d.last = type(d.last) == "table" and d.last or { me = {}, pet = {} }
	d.icons = type(d.icons) == "table" and d.icons or {}   -- spell name -> icon
	return d
end

local UpdateDamage
local fightToRead = false   -- a fight ended and is not in the table yet
local dmgDirty = false

-- What the meter gave, saved (no UI) so the SavedVariables file shows it.
local function Diag()
	if type(DB.dmgDiag) ~= "table" then DB.dmgDiag = {} end
	return DB.dmgDiag
end

-- The fight just over, by who and spell name; nil + why when unreadable.
local function ReadCurrentFight()
	local M = C_DamageMeter
	if not (M and M.GetCombatSessionFromType and M.GetCombatSessionSourceFromType) then return nil, "no api" end
	local ST = (Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current) or 1
	local DT = (Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone) or 0
	local ok, session = pcall(M.GetCombatSessionFromType, ST, DT)
	if not ok then return nil, "session error: " .. tostring(session) end
	if type(session) ~= "table" then return nil, "no session" end
	if Secret(session.combatSources) then return nil, "secret" end
	local petName = Plain(UnitName("pet"))
	local fight = { me = {}, pet = {} }
	local nSources, nSpells = 0, 0
	local function Add(who, spellID, amount)
		if Secret(spellID) or Secret(amount) then return false end
		amount = tonumber(amount)
		if not amount or amount <= 0 then return true end
		local name = SpellName(spellID)
		fight[who][name] = (fight[who][name] or 0) + amount
		nSpells = nSpells + 1
		local icons = DamageDB().icons
		if not icons[name] then
			local tex
			if C_Spell and C_Spell.GetSpellTexture then
				local okT, t = pcall(C_Spell.GetSpellTexture, spellID)
				tex = okT and t or nil
			elseif GetSpellTexture then
				local okT, t = pcall(GetSpellTexture, spellID)
				tex = okT and t or nil
			end
			icons[name] = tex
		end
		return true
	end
	-- Facts about what the meter returned, for the SavedVariables file.
	local function Show(v)
		if Secret(v) then return "SECRET" end
		return tostring(v)
	end
	local g = Diag()
	g.sources = {}
	local myGUID = Plain(UnitGUID("player"))
	for _, src in ipairs(session.combatSources or {}) do
		nSources = nSources + 1
		local rec = {
			isLocalPlayer = Show(src.isLocalPlayer), name = Show(src.name), sourceGUID = Show(src.sourceGUID),
			sourceCreatureID = Show(src.sourceCreatureID), classFilename = Show(src.classFilename),
			totalAmount = Show(src.totalAmount),
		}
		g.sources[#g.sources + 1] = rec
		local guid = Plain(src.sourceGUID)
		local mine = (not Secret(src.isLocalPlayer) and src.isLocalPlayer == true)
			or (myGUID ~= nil and guid == myGUID)
		local name = Plain(src.name)
		-- The pet, should the meter list it as a source of its own.
		local isPetSource = not mine and petName and name == petName
		if mine or isPetSource then
			local ok2, detail = pcall(M.GetCombatSessionSourceFromType, ST, DT, src.sourceGUID, src.sourceCreatureID)
			if not ok2 then return nil, "source error: " .. tostring(detail) end
			if type(detail) ~= "table" or Secret(detail.combatSpells) then return nil, "source secret" end
			rec.spells = type(detail.combatSpells) == "table" and #detail.combatSpells or Show(detail.combatSpells)
			rec.detailTotal = Show(detail.totalAmount)
			local first = type(detail.combatSpells) == "table" and detail.combatSpells[1]
			if type(first) == "table" then
				rec.firstSpell = { spellID = Show(first.spellID), totalAmount = Show(first.totalAmount),
					creatureName = Show(first.creatureName), details = type(first.combatSpellDetails) }
			end
			-- In game (saved diagnostics): the player's source holds the pet's
			-- spells too, each spell's creatureName is who cast it ("Piecemaker"
			-- for Auto Attack 6603), and its totalAmount is the damage; the
			-- per-unit details gave no amounts. So: creatureName other than the
			-- player's name = the pet.
			local me = Plain(UnitName("player"))
			for _, sp in ipairs(detail.combatSpells or {}) do
				local caster = Plain(sp.creatureName)
				local isPet = isPetSource
					or (type(caster) == "string" and caster ~= "" and caster ~= me and caster ~= name)
				if not Add(isPet and "pet" or "me", sp.spellID, sp.totalAmount) then return nil, "spell secret" end
			end
		end
	end
	return fight, ("ok: %d sources, %d spells"):format(nSources, nSpells)
end

local function Merge(into, from)
	for who, spells in pairs(from) do
		into[who] = into[who] or {}
		for name, amount in pairs(spells) do into[who][name] = (into[who][name] or 0) + amount end
	end
end

-- Once per finished fight (called twice a second until it succeeds).
local function ReadFinishedFight()
	if not fightToRead or (InCombatLockdown and InCombatLockdown()) then return end
	local fight, why = ReadCurrentFight()
	local g = Diag()
	g.lastRead = why
	g.tries = (g.tries or 0) + 1
	if not fight then return end
	fightToRead = false
	if next(fight.me) or next(fight.pet) then
		local d = DamageDB()
		d.last = fight
		Merge(d.total, fight)
		dmgDirty = true
	end
end

-- The window, in the style of the game's meters: a bar per line, filled by
-- its share; the player and the pet in their colours, their spells under
-- them with icons, a bar each. "Last fight" / "All time" are tabs in the
-- header (click to switch), so one amount and one share per line, in two
-- fixed right-hand columns.
local WIN_W, ROW_H, HEAD_H = 250, 16, 22

local function ClassColor()
	local _, class = UnitClass("player")
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return 0.67, 0.83, 0.45
end

local function DmgRow(i)
	local r = dmgRows[i]
	if r then return r end
	r = CreateFrame("StatusBar", nil, dmgWin)
	r:SetHeight(ROW_H)
	r:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints(r)
	r.bg:SetColorTexture(0, 0, 0, 0.35)
	r.icon = r:CreateTexture(nil, "OVERLAY")
	r.icon:SetSize(ROW_H - 2, ROW_H - 2)
	r.icon:SetPoint("LEFT", r, "LEFT", 1, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r.pct = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.pct:SetJustifyH("RIGHT")
	r.pct:SetWidth(34)
	r.pct:SetPoint("RIGHT", r, "RIGHT", -3, 0)
	r.amount = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.amount:SetJustifyH("RIGHT")
	r.amount:SetWidth(56)
	r.amount:SetPoint("RIGHT", r.pct, "LEFT", -2, 0)
	r.name:SetPoint("RIGHT", r.amount, "LEFT", -4, 0)
	dmgRows[i] = r
	return r
end

local function ShowTabs()
	local last = (DB.dmgMode or "last") == "last"
	dmgWin.tabLast.text:SetTextColor(last and 1 or 0.55, last and 0.82 or 0.55, last and 0 or 0.55)
	dmgWin.tabAll.text:SetTextColor(last and 0.55 or 1, last and 0.55 or 0.82, last and 0.55 or 0)
end

-- Names in the player's / the pet's spellbook. The meter also credits us
-- with damage of group buffs (Retribution Aura, Windfury Totem): those are
-- not our spells and are left out of the table (the data itself stays).
local function SpellBookNames(pet)
	local set, n = {}, 0
	local function Put(name) if type(name) == "string" and name ~= "" then set[name] = true; n = n + 1 end end
	local SB = C_SpellBook
	if SB and SB.GetSpellBookItemName and Enum and Enum.SpellBookSpellBank then
		local bank = pet and Enum.SpellBookSpellBank.Pet or Enum.SpellBookSpellBank.Player
		local count = 0
		if pet then
			local ok, c = pcall(SB.HasPetSpells)
			count = ok and tonumber(c) or 0
		elseif SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo then
			local ok, lines = pcall(SB.GetNumSpellBookSkillLines)
			for l = 1, (ok and tonumber(lines) or 0) do
				local ok2, info = pcall(SB.GetSpellBookSkillLineInfo, l)
				if ok2 and type(info) == "table" then
					count = math.max(count, (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0))
				end
			end
		end
		for i = 1, count do
			local ok, name = pcall(SB.GetSpellBookItemName, i, bank)
			if ok then Put(Plain(name)) end
		end
	end
	if n == 0 and GetSpellBookItemName then
		local book = pet and (BOOKTYPE_PET or "pet") or (BOOKTYPE_SPELL or "spell")
		local count = 0
		if pet then
			local ok, c = pcall(HasPetSpells)
			count = ok and tonumber(c) or 0
		elseif GetNumSpellTabs and GetSpellTabInfo then
			for t = 1, GetNumSpellTabs() do
				local _, _, offset, num = GetSpellTabInfo(t)
				count = math.max(count, (offset or 0) + (num or 0))
			end
		end
		for i = 1, count do
			local ok, name = pcall(GetSpellBookItemName, i, book)
			if ok then Put(Plain(name)) end
		end
	end
	if pet then
		-- The pet's spellbook gave nothing in game (Retribution Aura stayed
		-- in the pet's list), so the pet bar's spells too, and every pet
		-- spell ever seen is remembered for when there is no pet.
		if GetPetActionInfo then
			for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
				local ok, name, _, isToken = pcall(GetPetActionInfo, i)
				if ok and not isToken then Put(Plain(name)) end
			end
		end
		if type(DB.petSpells) ~= "table" then DB.petSpells = {} end
		for name in pairs(set) do DB.petSpells[name] = true end
		for name in pairs(DB.petSpells) do Put(name) end
	end
	return n > 0 and set or nil
end

UpdateDamage = function()
	if not dmgWin then return end
	if not (DB.personal and DB.personal.damage) then dmgWin:Hide() return end
	ShowTabs()
	local d = DamageDB()
	local raw = ((DB.dmgMode or "last") == "last") and d.last or d.total
	-- Only spells of the hunter / the pet; melee (6603) and Auto Shot (75)
	-- always. No spellbook read at all: show everything.
	local data = {}
	local always = { [SpellName(6603)] = true, [SpellName(75)] = true }
	for _, who in ipairs({ "me", "pet" }) do
		local book = SpellBookNames(who == "pet")
		data[who] = {}
		for n, v in pairs(raw[who] or {}) do
			if not book or book[n] or always[n] then data[who][n] = v end
		end
	end
	local function Sum(t) local s = 0 for _, v in pairs(t or {}) do s = s + v end return s end
	local meT, petT = Sum(data.me), Sum(data.pet)
	local all = meT + petT
	local rows = {}
	local function Group(who, label, r, g, b, total)
		rows[#rows + 1] = { group = true, name = label, value = total, of = all, r = r, g = g, b = b }
		local list = {}
		for n, v in pairs(data[who] or {}) do if v > 0 then list[#list + 1] = n end end
		table.sort(list, function(x, y) return data[who][x] > data[who][y] end)
		for _, n in ipairs(list) do
			-- No icon kept yet (spells recorded before icons were): ask the game by
		-- the spell's name; the next fight with that spell fills it otherwise.
		if not d.icons[n] then
			local get = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
			if get then
				local okT, t = pcall(get, n)
				if okT and t then d.icons[n] = t end
			end
		end
		rows[#rows + 1] = { name = n, value = data[who][n], of = total, r = r, g = g, b = b,
				icon = d.icons[n] }
		end
	end
	local cr, cg, cb = ClassColor()
	Group("me", Plain(UnitName("player")) or "Me", cr, cg, cb, meT)
	Group("pet", Plain(UnitName("pet")) or "Pet", 1, 0.6, 0.25, petT)

	-- Collapsed (header clicked): the header alone.
	if DB.dmgCollapsed then
		for i = 1, #dmgRows do dmgRows[i]:Hide() end
		dmgWin:SetSize(WIN_W, HEAD_H + 4)
		dmgWin:Show()
		return
	end

	local y = -HEAD_H - 2
	for i, row in ipairs(rows) do
		local r = DmgRow(i)
		local indent = row.group and 0 or 12
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", dmgWin, "TOPLEFT", 5 + indent, y)
		r:SetPoint("TOPRIGHT", dmgWin, "TOPRIGHT", -5, y)
		r:SetMinMaxValues(0, math.max(1, row.of))
		r:SetValue(row.value)
		if row.group then
			r:SetStatusBarColor(row.r, row.g, row.b, 0.85)
			r.name:SetFontObject("GameFontHighlight")
			r.icon:Hide()
			r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
		else
			r:SetStatusBarColor(row.r * 0.6, row.g * 0.6, row.b * 0.6, 0.75)
			r.name:SetFontObject("GameFontHighlightSmall")
			r.icon:SetTexture(row.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			r.icon:Show()
			r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
		end
		r.name:SetText(row.name)
		r.amount:SetText(Num(row.value))
		r.pct:SetText(row.of > 0 and (math.floor(row.value / row.of * 100 + 0.5) .. "%") or "")
		r:Show()
		y = y - ROW_H - (rows[i + 1] and rows[i + 1].group and 4 or 1)
	end
	for i = #rows + 1, #dmgRows do dmgRows[i]:Hide() end
	dmgWin:SetSize(WIN_W, -y + 4)
	dmgWin:Show()
end

-- The 1.5x windows are moved by hand, not with StartMoving: on this client a scaled frame
-- dragged with StartMoving runs away from the cursor. Here the window's top-left moves by
-- exactly the cursor's movement, converted to the window's own scale, and stays on screen.
local dragDriver = CreateFrame("Frame")
local dragging
local function StopHandDrag()
	if not dragging then return end
	local d = dragging
	dragging = nil
	dragDriver:SetScript("OnUpdate", nil)
	if d.onStop then d.onStop() end
end
local function StartHandDrag(frame, onStop)
	local l, t = frame:GetLeft(), frame:GetTop()
	if not (l and t) then return end
	local cx, cy = GetCursorPosition()
	dragging = { frame = frame, onStop = onStop, cx = cx, cy = cy, l = l, t = t }
	dragDriver:SetScript("OnUpdate", function()
		if not IsMouseButtonDown("LeftButton") then StopHandDrag() return end
		local d = dragging
		local s = frame:GetEffectiveScale()
		local x, y = GetCursorPosition()
		local nl = d.l + (x - d.cx) / s
		local nt = d.t + (y - d.cy) / s
		local ps = UIParent:GetEffectiveScale() / s
		nl = math.max(0, math.min(nl, UIParent:GetWidth() * ps - frame:GetWidth()))
		nt = math.max(frame:GetHeight(), math.min(nt, UIParent:GetHeight() * ps))
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", nl, nt)
	end)
end

-- The damage window, like "Quests for you", is drawn 1.5x (the user found it too small).
local DMG_SCALE = 1.5

local function SaveDmgPoint()
	local point, _, rel, x, y = dmgWin:GetPoint(1)
	DB.dmgPos = { point, rel, x, y }
end

local function PlaceDamage()
	if not dmgWin then return end
	dmgWin:ClearAllPoints()
	local p = DB.dmgPos or DB.pos
	-- The window is drawn 1.5x since 2026-11-27 and its offsets count in its own scale: a place
	-- saved before is divided once, so the window stays where it was on screen.
	if type(p) == "table" and p[1] and not DB.dmgPosScaled then
		DB.dmgPos = { p[1], p[2], (p[3] or 0) / DMG_SCALE, (p[4] or 0) / DMG_SCALE }
		p = DB.dmgPos
	end
	DB.dmgPosScaled = true
	if type(p) == "table" and p[1] then
		dmgWin:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
	else
		dmgWin:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -20)
	end
end

local function Tab(text, mode)
	local b = CreateFrame("Button", nil, dmgWin)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetSize(b.text:GetStringWidth() + 8, HEAD_H - 4)
	b:SetScript("OnClick", function()
		DB.dmgMode = mode
		UpdateDamage()
	end)
	return b
end

local function MakeDamage()
	dmgWin = CreateFrame("Frame", "QuestKillXPDamage", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	dmgWin:SetScale(DMG_SCALE)
	dmgWin:SetFrameStrata("LOW")
	dmgWin:SetClampedToScreen(true)
	if dmgWin.SetBackdrop then
		dmgWin:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		dmgWin:SetBackdropColor(0.05, 0.05, 0.08, 0.8)
		dmgWin:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.9)
	end
	local head = dmgWin:CreateTexture(nil, "BORDER")
	head:SetPoint("TOPLEFT", 4, -4)
	head:SetPoint("TOPRIGHT", -4, -4)
	head:SetHeight(HEAD_H - 4)
	head:SetColorTexture(0.45, 0.32, 0.08, 0.85)
	local title = dmgWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", head, "LEFT", 6, 0)
	title:SetText("Damage")
	-- Click on the header: collapse to the header / open again. Dragging it
	-- still moves the window.
	local fold = CreateFrame("Button", nil, dmgWin)
	fold:SetAllPoints(head)
	fold:RegisterForClicks("LeftButtonUp")
	fold:RegisterForDrag("LeftButton")
	fold:SetScript("OnDragStart", function() fold.dragged = true StartHandDrag(dmgWin, SaveDmgPoint) end)
	fold:SetScript("OnDragStop", StopHandDrag)
	fold:SetScript("OnClick", function()
		if fold.dragged then fold.dragged = false return end
		DB.dmgCollapsed = not DB.dmgCollapsed
		UpdateDamage()
	end)
	fold:SetScript("OnMouseDown", function() fold.dragged = false end)
	dmgWin.tabAll = Tab("All time", "all")
	dmgWin.tabAll:SetPoint("RIGHT", head, "RIGHT", -2, 0)
	dmgWin.tabLast = Tab("Last fight", "last")
	dmgWin.tabLast:SetPoint("RIGHT", dmgWin.tabAll, "LEFT", -2, 0)
	dmgWin.tabAll:SetFrameLevel(fold:GetFrameLevel() + 2)
	dmgWin.tabLast:SetFrameLevel(fold:GetFrameLevel() + 2)
	dmgWin:SetMovable(true)
	dmgWin:EnableMouse(true)
	dmgWin:RegisterForDrag("LeftButton")
	dmgWin:SetScript("OnDragStart", function(self) StartHandDrag(self, SaveDmgPoint) end)
	dmgWin:SetScript("OnDragStop", StopHandDrag)
	PlaceDamage()
	-- Diagnostics: a fresh record each login, so the file shows this run.
	DB.dmgDiag = nil
	local g = Diag()
	g.loaded = date and date("%H:%M:%S") or true
	UpdateDamage()
end

-- ------------------------------------------------------------ quest zones
-- A round button by the minimap opens a window with two tabs. Zones: every
-- zone with quests for the player whose level is within 5 of theirs, lowest
-- first. Dungeons: every dungeon with quests the player can do, any level.
-- Data from Questie: a quest's zone is its zoneOrSort (sub-zones folded into
-- their zone, as Questie's own Journey does), "for me" is QuestieDB.IsDoable
-- (race, class, not done, pre-quests, reputation, profession...). Quests in
-- the log count too; how many of them is shown in grey.
local LEVEL_SPAN = 5
-- Levels below / above the player's to list (set with the cogwheel).
local function Span(which)
	local v = tonumber(DB[which == "below" and "zoneBelow" or "zoneAbove"]) or LEVEL_SPAN
	v = math.max(0, math.min(60, math.floor(v)))
	-- Below: no further than level 1.
	if which == "below" then v = math.min(v, math.max(0, (UnitLevel("player") or 1) - 1)) end
	return v
end
-- The minimap button: a quest scroll (the map icon was the same as Spoken_Order's and read as a broken one).
local ZONE_ICON = "Interface\\Icons\\INV_Scroll_03"
local zoneWin, zoneRows = nil, {}

local function QModule(name)
	local L = _G.QuestieLoader
	if type(L) ~= "table" or type(L.ImportModule) ~= "function" then return end
	local ok, m = pcall(L.ImportModule, L, name)
	if ok and type(m) == "table" then return m end
end

local function Try(f, ...)
	local ok, v = pcall(f, ...)
	if ok then return v end
end

-- Colour by difficulty the way the quest log / Questie do it: Forever's
-- plain GetQuestDifficultyColor(level) uses other thresholds (a level 24
-- quest at 31 came out grey, green in the log). Questie asks the game per
-- quest ID when it can, else uses the classic level rules.
local function LevelHex(level, questId)
	local r, g, b = 1, 1, 1
	local lib = QModule("QuestieLib")
	if lib and lib.GetDifficultyColorPercent then
		local ok, rr, gg, bb = pcall(lib.GetDifficultyColorPercent, lib, level, questId)
		if ok and type(rr) == "number" then
			return ("|cff%02x%02x%02x"):format(math.floor(rr * 255), math.floor(gg * 255), math.floor(bb * 255))
		end
	end
	if GetQuestDifficultyColor then
		local c = Try(GetQuestDifficultyColor, level)
		if type(c) == "table" and c.r then r, g, b = c.r, c.g, c.b end
	end
	return ("|cff%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

local function OnQuest(q)
	if C_QuestLog and C_QuestLog.IsOnQuest then return Try(C_QuestLog.IsOnQuest, q) and true or false end
	return log[q] ~= nil
end

-- Capitals are not listed (user's wish): a quest given in one goes to the
-- zone it sends you to instead.
local CAPITALS = {
	[1497] = true, [1519] = true, [1537] = true, [1637] = true, [1638] = true, [1657] = true, -- UC, SW, IF, Org, TB, Darn
	[3487] = true, [3557] = true, [3703] = true, [4395] = true, -- Silvermoon, Exodar, Shattrath, Dalaran
}

-- Where a quest sends you: the zone holding most spawns of what its
-- objectives need (mobs, objects, item droppers); with no objectives, where
-- the one who takes it in stands. Capitals don't count; nil if nothing else.
local function QuestDestination(q, qdb, zdb)
	local Q = qdb.QueryQuestSingle
	local tally = {}
	local function AddSpawns(spawns)
		if type(spawns) ~= "table" then return end
		for zone, points in pairs(spawns) do
			if type(zone) == "number" then
				local area = Try(zdb.GetParentZoneId, zdb, zone) or zone
				if not CAPITALS[area] then
					tally[area] = (tally[area] or 0) + (type(points) == "table" and math.max(1, #points) or 1)
				end
			end
		end
	end
	local function NPC(id) if type(id) == "number" then AddSpawns(Try(qdb.QueryNPCSingle, id, "spawns")) end end
	local function Obj(id) if type(id) == "number" then AddSpawns(Try(qdb.QueryObjectSingle, id, "spawns")) end end
	local obj = Try(Q, q, "objectives")
	if type(obj) == "table" then
		for _, o in pairs(obj[1] or {}) do if type(o) == "table" then NPC(o[1]) end end
		for _, o in pairs(obj[2] or {}) do if type(o) == "table" then Obj(o[1]) end end
		for _, o in pairs(obj[3] or {}) do
			if type(o) == "table" and type(o[1]) == "number" and qdb.QueryItemSingle then
				local n = 0
				for _, npc in pairs(Try(qdb.QueryItemSingle, o[1], "npcDrops") or {}) do
					n = n + 1
					if n > 20 then break end
					NPC(npc)
				end
				for _, ob in pairs(Try(qdb.QueryItemSingle, o[1], "objectDrops") or {}) do Obj(ob) end
			end
		end
		if type(obj[5]) == "table" then
			for _, c in pairs(obj[5]) do
				if type(c) == "table" then
					NPC(c[2])
					for _, id in pairs(type(c[1]) == "table" and c[1] or {}) do NPC(id) end
				end
			end
		end
	end
	if not next(tally) then
		local fin = Try(Q, q, "finishedBy")
		if type(fin) == "table" then
			for _, id in pairs(fin[1] or {}) do NPC(id) end
			for _, id in pairs(fin[2] or {}) do Obj(id) end
		end
	end
	local best, most = nil, 0
	for area, n in pairs(tally) do
		if n > most then best, most = area, n end
	end
	return best
end

-- Two lists (zones, dungeons) of { name, min, max, taken, quests = {...} },
-- lowest level first; nil when Questie's data is not there.
-- Alterac Valley, Warsong Gulch, Arathi Basin, Eye of the Storm,
-- Strand of the Ancients, Isle of Conquest.
local BATTLEGROUNDS = { [2597] = true, [3277] = true, [3358] = true, [3820] = true, [4384] = true, [4710] = true }

local function CollectQuestZones()
	local qdb, zdb = QModule("QuestieDB"), QModule("ZoneDB")
	if not (qdb and zdb and type(qdb.QuestPointers) == "table" and qdb.QueryQuestSingle and qdb.IsDoable
		and zdb.GetParentZoneId and zdb.IsDungeonZone) then return nil end
	local Q = qdb.QueryQuestSingle
	local my = UnitLevel("player") or 1
	local below, above = Span("below"), Span("above")
	local byArea = {}
	for q in pairs(qdb.QuestPointers) do
		local zos = Try(Q, q, "zoneOrSort")
		if type(zos) == "number" and zos > 0 then
			local area = Try(zdb.GetParentZoneId, zdb, zos) or zos
			local level = Try(Q, q, "questLevel")
			if type(level) ~= "number" or level <= 0 then level = Try(Q, q, "requiredLevel") end
			if type(level) ~= "number" or level <= 0 then level = my end
			-- Within 5 levels of the player, in zones and dungeons alike.
			local doable = level >= my - below and level <= my + above and Try(qdb.IsDoable, q)
			if doable and CAPITALS[area] then area = QuestDestination(q, qdb, zdb) end
			-- Battlegrounds are not dungeons (Questie counts them as such): out.
			if area and BATTLEGROUNDS[area] then area = nil end
			local dungeon = area and Try(zdb.IsDungeonZone, area) and true or false
			if area and doable then
				local z = byArea[area]
				if not z then
					local name = dungeon and zdb.GetLocalizedDungeonName and Try(zdb.GetLocalizedDungeonName, zdb, area)
					if not name and C_Map and C_Map.GetAreaInfo then name = Try(C_Map.GetAreaInfo, area) end
					z = { area = area, name = name or ("Zone " .. area), dungeon = dungeon, min = level, max = level, taken = 0, quests = {} }
					byArea[area] = z
				end
				local taken = OnQuest(q)
				z.quests[#z.quests + 1] = { id = q, name = Try(Q, q, "name") or ("Quest " .. q), level = level, taken = taken }
				if level <= z.min or not z.minId then z.min, z.minId = level, q end
				if level >= z.max or not z.maxId then z.max, z.maxId = level, q end
				if taken then z.taken = z.taken + 1 end
			end
		end
	end
	-- Rows the player unticked (DB.zoneOff): dimmed and put last.
	local off = type(DB.zoneOff) == "table" and DB.zoneOff or {}
	for area, z in pairs(byArea) do z.hidden = off[area] and true or nil end
	local zones, dungeons = {}, {}
	-- Also by name, should this client number a battleground differently.
	local bgNames = { ["Warsong Gulch"] = true, ["Arathi Basin"] = true, ["Alterac Valley"] = true,
		["Eye of the Storm"] = true, ["Strand of the Ancients"] = true, ["Isle of Conquest"] = true }
	for area, z in pairs(byArea) do
		if bgNames[z.name] then byArea[area] = nil end
	end
	for _, z in pairs(byArea) do
		table.sort(z.quests, function(a, b)
			if a.level ~= b.level then return a.level < b.level end
			return a.name < b.name
		end)
		local list = z.dungeon and dungeons or zones
		list[#list + 1] = z
	end
	local function ByLevel(a, b)
		if (a.hidden or false) ~= (b.hidden or false) then return not a.hidden end
		if a.min ~= b.min then return a.min < b.min end
		if a.max ~= b.max then return a.max < b.max end
		return a.name < b.name
	end
	table.sort(zones, ByLevel)
	table.sort(dungeons, ByLevel)
	return zones, dungeons
end

local function ZoneRowTip(self)
	local z = self.zone
	if not z then return end
	-- The clickable quest list is open beside the table: no tooltip over it.
	if zoneWin and zoneWin.quests and zoneWin.quests:IsShown() then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(z.name)
	GameTooltip:AddLine("Click: quest list with details   Right-click: map", 0.5, 0.8, 1)
	local shown = 0
	for _, q in ipairs(z.quests) do
		shown = shown + 1
		if shown > 30 then
			GameTooltip:AddLine(("... %d more"):format(#z.quests - 30), 0.6, 0.6, 0.6)
			break
		end
		GameTooltip:AddDoubleLine(LevelHex(q.level, q.id) .. "[" .. q.level .. "] " .. q.name .. "|r",
			q.taken and "in log" or "", 1, 1, 1, 0.6, 0.6, 0.6)
	end
	GameTooltip:Show()
end

-- The table's columns, in x from the list's left edge (340 wide): zone | levels | quests | in log.
local ZT_W, ZT_ROW, ZT_HEAD = 340, 18, 18
local ZT_SPLIT = { 176, 252, 296 }      -- the column borders
local ZT_LVL_MID = (ZT_SPLIT[1] + ZT_SPLIT[2]) / 2

-- Thin vertical lines on the column borders of a row (or the header).
local function ColumnLines(f, alpha)
	for _, x in ipairs(ZT_SPLIT) do
		local l = f:CreateTexture(nil, "BORDER")
		l:SetColorTexture(1, 1, 1, alpha)
		l:SetWidth(1)
		l:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
		l:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 0)
	end
end

-- A text centred in the column between x1 and x2.
local function Cell(f, font, x1, x2)
	local s = f:CreateFontString(nil, "OVERLAY", font)
	s:SetPoint("LEFT", f, "LEFT", x1, 0)
	s:SetWidth(x2 - x1)
	s:SetJustifyH("CENTER")
	s:SetWordWrap(false)
	return s
end

-- A row's checkbox: unticked, the zone (or dungeon) is only dimmed and put at the bottom of THIS
-- table (DB.zoneOff[area]); Questie is not touched (user: hide it in our table, not in Questie).
local function SetZoneShown(z, show)
	if not (z and z.area) then return end
	DB.zoneOff = type(DB.zoneOff) == "table" and DB.zoneOff or {}
	DB.zoneOff[z.area] = (not show) or nil
	if zoneWin and zoneWin.Refresh then zoneWin.Refresh() end
end

-- The first version of the checkbox hid the row's quests in Questie (DB.zoneHidden): those are shown
-- in Questie again, once, and the rows stay unticked in our table.
local function UndoQuestieZoneHide()
	if type(DB.zoneHidden) ~= "table" then return end
	local QQ = QModule("QuestieQuest")
	local Q = _G.Questie
	local hidden = type(Q) == "table" and Q.db and Q.db.char and Q.db.char.hidden
	DB.zoneOff = type(DB.zoneOff) == "table" and DB.zoneOff or {}
	for area, rec in pairs(DB.zoneHidden) do
		DB.zoneOff[area] = true
		for _, id in ipairs(type(rec) == "table" and rec.ids or {}) do
			if type(hidden) == "table" then hidden[id] = nil end
			if QQ and type(QQ.UnhideQuest) == "function" then pcall(QQ.UnhideQuest, QQ, id) end
		end
	end
	DB.zoneHidden = nil
end

-- ------------------------------------------------------------ a row's quests
-- Click a row: its quests in a list beside the table. Click a quest there: its page with
-- objectives, description, rewards and the Wowhead link (QuestWowhead.lua). Right-click a row,
-- or "Map": the world map on that zone (a dungeon: the zone with its entrance).

local function OpenZoneMap(z)
	local zdb = QModule("ZoneDB")
	if not (z and zdb and zdb.GetUiMapIdByAreaId and WorldMapFrame) then return end
	local area = z.area
	if z.dungeon and zdb.GetDungeonLocation then
		local loc = Try(zdb.GetDungeonLocation, zdb, z.area)
		local first = type(loc) == "table" and loc[1]
		if type(first) == "table" and type(first[1]) == "number" then area = first[1] end
	end
	local map = Try(zdb.GetUiMapIdByAreaId, zdb, area)
	if not map then
		print("|cffffcc00Quests for you:|r no map for " .. tostring(z.name))
		return
	end
	-- The table would cover the map: it steps aside and comes back when the map closes.
	local wasShown = zoneWin and zoneWin:IsShown()
	if wasShown then
		zoneWin.backAfterMap = true
		zoneWin:Hide()
		if not zoneWin.mapHooked then
			zoneWin.mapHooked = true
			WorldMapFrame:HookScript("OnHide", function()
				if zoneWin.backAfterMap then
					zoneWin.backAfterMap = nil
					zoneWin:Show()
				end
			end)
		end
	end
	if not WorldMapFrame:IsShown() then
		if ToggleWorldMap then pcall(ToggleWorldMap) else pcall(WorldMapFrame.Show, WorldMapFrame) end
	end
	if WorldMapFrame:IsShown() then
		pcall(WorldMapFrame.SetMapID, WorldMapFrame, map)
	elseif wasShown then
		zoneWin.backAfterMap = nil
		zoneWin:Show()
	end
end

local QL_W, QL_LINE, QL_MAX = 250, 16, 22   -- list width, line height, lines before it scrolls

local function MakeZoneQuests()
	local p = CreateFrame("Frame", nil, zoneWin, BackdropTemplateMixin and "BackdropTemplate" or nil)
	p:SetWidth(QL_W)
	p:EnableMouse(true)
	if p.SetBackdrop then
		p:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		p:SetBackdropColor(0, 0, 0, 0.9)
		p:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
	end
	p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	p.title:SetPoint("TOPLEFT", 10, -10)
	p.title:SetWidth(QL_W - 90)
	p.title:SetJustifyH("LEFT")
	p.title:SetWordWrap(false)
	local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("TOPLEFT", 10, -28)
	hint:SetText("Click a quest: description, rewards")
	local map = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
	map:SetSize(44, 18)
	map:SetText("Map")
	map:SetPoint("TOPRIGHT", -26, -6)
	map:SetScript("OnClick", function() OpenZoneMap(p.zone) end)
	local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", 0, -2)
	close:SetScript("OnClick", function() p:Hide() end)
	local scroll = CreateFrame("ScrollFrame", "QuestKillXPZoneQuestsScroll", p, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 8, -44)
	scroll:SetPoint("BOTTOMRIGHT", -8, 8)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(QL_W - 16, 10)
	scroll:SetScrollChild(content)
	p.scroll, p.content, p.lines = scroll, content, {}
	p:Hide()
	return p
end

local function QuestLine(p, i)
	local b = p.lines[i]
	if b then return b end
	b = CreateFrame("Button", nil, p.content)
	b:SetHeight(QL_LINE)
	b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("LEFT", 2, 0)
	b.text:SetPoint("RIGHT", -40, 0)
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	b.log = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.log:SetPoint("RIGHT", -2, 0)
	b.log:SetTextColor(0.6, 0.6, 0.6)
	b:SetScript("OnClick", function(self)
		local show = _G.QuestKillXP_ShowQuest
		if self.quest and type(show) == "function" then show(self.quest) end
	end)
	p.lines[i] = b
	return b
end

local function FillZoneQuests(z)
	local p = zoneWin.quests
	p.zone = z
	p.title:SetText(z.name)
	local y = 0
	for i, q in ipairs(z.quests) do
		local b = QuestLine(p, i)
		b.quest = q.id
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", p.content, "TOPLEFT", 0, -y)
		b:SetPoint("TOPRIGHT", p.content, "TOPRIGHT", 0, -y)
		b.text:SetText(LevelHex(q.level, q.id) .. "[" .. q.level .. "] " .. q.name .. "|r")
		b.log:SetText(q.taken and "in log" or "")
		b:Show()
		y = y + QL_LINE
	end
	for i = #z.quests + 1, #p.lines do p.lines[i]:Hide() end
	local fits = #z.quests <= QL_MAX
	local bar = p.scroll.ScrollBar or _G["QuestKillXPZoneQuestsScrollScrollBar"]
	if bar then bar:SetShown(not fits) end
	if fits then p.scroll:SetVerticalScroll(0) end
	p.scroll:SetPoint("BOTTOMRIGHT", fits and -8 or -28, 8)
	p.content:SetSize(QL_W - (fits and 16 or 36), math.max(10, y))
	p:SetHeight(44 + math.min(#z.quests, QL_MAX) * QL_LINE + 10)
	-- Right of the table, or left of it when there is no room on the right.
	p:ClearAllPoints()
	local right = zoneWin:GetRight()
	local screen = UIParent:GetWidth() * UIParent:GetEffectiveScale() / zoneWin:GetEffectiveScale()
	if right and right + QL_W + 2 > screen then
		p:SetPoint("TOPRIGHT", zoneWin, "TOPLEFT", -2, 0)
	else
		p:SetPoint("TOPLEFT", zoneWin, "TOPRIGHT", 2, 0)
	end
	p:Show()
end

local function ShowZoneQuests(z)
	if not (zoneWin and z) then return end
	zoneWin.quests = zoneWin.quests or MakeZoneQuests()
	local p = zoneWin.quests
	if p:IsShown() and p.zone and p.zone.area == z.area then p:Hide() return end
	GameTooltip:Hide()
	FillZoneQuests(z)
end

local function ZoneRow(i)
	local r = zoneRows[i]
	if r then return r end
	local c = zoneWin.content
	r = CreateFrame("Button", nil, c)
	r:SetHeight(ZT_ROW)
	r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	-- Every other row a shade lighter, so the eye keeps its line across.
	r.stripe = r:CreateTexture(nil, "BACKGROUND")
	r.stripe:SetAllPoints(r)
	r.stripe:SetColorTexture(1, 1, 1, 0.06)
	r.stripe:SetShown(i % 2 == 0)
	r.under = r:CreateTexture(nil, "BORDER")
	r.under:SetColorTexture(1, 1, 1, 0.07)
	r.under:SetHeight(1)
	r.under:SetPoint("BOTTOMLEFT")
	r.under:SetPoint("BOTTOMRIGHT")
	ColumnLines(r, 0.12)
	r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
	r.check:SetSize(18, 18)
	r.check:SetPoint("LEFT", 1, 0)
	r.check:SetHitRectInsets(0, 0, 0, 0)
	r.check:SetScript("OnClick", function(self) SetZoneShown(r.zone, self:GetChecked() and true or false) end)
	r.check:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(self:GetChecked() and "Dim in this list" or "Show normally")
		GameTooltip:Show()
	end)
	r.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", 22, 0)
	r.name:SetWidth(ZT_SPLIT[1] - 26)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	-- Levels "26 - 28": the dash on the column's middle, the numbers either side of it.
	r.lvMin = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.lvMin:SetPoint("RIGHT", r, "LEFT", ZT_LVL_MID - 6, 0)
	r.lvMin:SetJustifyH("RIGHT")
	r.lvDash = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.lvDash:SetPoint("CENTER", r, "LEFT", ZT_LVL_MID, 0)
	r.lvDash:SetText("-")
	r.lvMax = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.lvMax:SetPoint("LEFT", r, "LEFT", ZT_LVL_MID + 6, 0)
	r.lvMax:SetJustifyH("LEFT")
	r.lvOne = Cell(r, "GameFontHighlightSmall", ZT_SPLIT[1], ZT_SPLIT[2])
	r.count = Cell(r, "GameFontHighlightSmall", ZT_SPLIT[2], ZT_SPLIT[3])
	r.inLog = Cell(r, "GameFontHighlightSmall", ZT_SPLIT[3], ZT_W)
	r.inLog:SetTextColor(0.6, 0.6, 0.6)
	r:SetScript("OnEnter", ZoneRowTip)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r:SetScript("OnClick", function(self, button)
		if button == "RightButton" then OpenZoneMap(self.zone) else ShowZoneQuests(self.zone) end
	end)
	zoneRows[i] = r
	return r
end

local function FillZones()
	if not zoneWin then return end
	local mode = DB.zoneTab or "zones"
	local sel, off = { 1, 0.82, 0 }, { 0.55, 0.55, 0.55 }
	local a, b = mode == "zones" and sel or off, mode == "zones" and off or sel
	zoneWin.tabZones.text:SetTextColor(a[1], a[2], a[3])
	zoneWin.tabDungeons.text:SetTextColor(b[1], b[2], b[3])
	zoneWin.headZone:SetText(mode == "zones" and "Zone" or "Dungeon")

	local my = UnitLevel("player") or 1
	pcall(UndoQuestieZoneHide)
	local zones, dungeons = CollectQuestZones()
	local list = (mode == "zones" and zones or dungeons) or {}
	if not zones then
		zoneWin.sub:SetText("Questie data is not loaded yet.")
	elseif mode == "zones" then
		zoneWin.sub:SetText(("Quest levels %d-%d (you: %d)"):format(math.max(1, my - Span("below")), my + Span("above"), my))
	else
		zoneWin.sub:SetText(("Dungeon quest levels %d-%d (you: %d)"):format(math.max(1, my - Span("below")), my + Span("above"), my))
	end
	local here = GetRealZoneText and Plain(GetRealZoneText())
	local y = 0
	for i, z in ipairs(list) do
		local r = ZoneRow(i)
		r.zone = z
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", zoneWin.content, "TOPLEFT", 0, -y)
		r:SetPoint("TOPRIGHT", zoneWin.content, "TOPRIGHT", 0, -y)
		r.name:SetText(z.name)
		r.check:SetChecked(not z.hidden)
		if z.hidden then
			r.name:SetTextColor(0.5, 0.5, 0.5)
		elseif z.name == here then
			r.name:SetTextColor(0.4, 1, 0.4)
		else
			r.name:SetTextColor(1, 1, 1)
		end
		-- An unticked row is barely visible, all of it.
		r:SetAlpha(z.hidden and 0.3 or 1)
		local one = z.min == z.max
		r.lvOne:SetText(one and (LevelHex(z.min, z.minId) .. z.min .. "|r") or "")
		r.lvMin:SetText(one and "" or (LevelHex(z.min, z.minId) .. z.min .. "|r"))
		r.lvMax:SetText(one and "" or (LevelHex(z.max, z.maxId) .. z.max .. "|r"))
		r.lvDash:SetShown(not one)
		r.count:SetText(#z.quests)
		r.inLog:SetText(z.taken > 0 and z.taken or "")
		r:Show()
		y = y + ZT_ROW
	end
	for i = #list + 1, #zoneRows do zoneRows[i]:Hide() end
	zoneWin.content:SetHeight(math.max(10, y))
	-- The game gives a quest's own difficulty (the log's colours) only once
	-- it has the quest's data; ask for the listed ones it lacks, once each.
	-- When they arrive (QUEST_DATA_LOAD_RESULT) the window is redrawn.
	if C_QuestLog and C_QuestLog.RequestLoadQuestByID and HaveQuestData then
		zoneWin.asked = zoneWin.asked or {}
		for _, z in ipairs(list) do
			for _, q in ipairs(z.quests) do
				if not zoneWin.asked[q.id] and not Try(HaveQuestData, q.id) then
					zoneWin.asked[q.id] = true
					pcall(C_QuestLog.RequestLoadQuestByID, q.id)
				end
			end
		end
	end
	-- The window as tall as its list; a scroll bar only when it doesn't fit.
	local MAX_LIST = 400            -- x1.5 scale: about 600 on screen
	local fits = y <= MAX_LIST
	local scroll = zoneWin.scroll
	local bar = scroll.ScrollBar or _G["QuestKillXPZonesScrollScrollBar"]
	if bar then bar:SetShown(not fits) end
	if fits then scroll:SetVerticalScroll(0) end
	zoneWin:SetSize(fits and 360 or 385, 64 + math.max(ZT_ROW, math.min(y, MAX_LIST)) + 10)
	scroll:SetPoint("BOTTOMRIGHT", fits and -10 or -30, 10)
	-- The open quest list follows the redrawn rows (closed when its row is gone, e.g. other tab).
	local p = zoneWin.quests
	if p and p:IsShown() then
		local again
		for _, z in ipairs(list) do
			if p.zone and z.area == p.zone.area then again = z break end
		end
		if again then FillZoneQuests(again) else p:Hide() end
	end
end

local function ZoneTab(text, mode)
	local b = CreateFrame("Button", nil, zoneWin)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetSize(b.text:GetStringWidth() + 10, 16)
	b:SetScript("OnClick", function()
		DB.zoneTab = mode
		FillZones()
	end)
	return b
end

local function MakeZoneWin()
	zoneWin = CreateFrame("Frame", "QuestKillXPZones", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	zoneWin:SetSize(380, 420)
	-- Everything 1.5x (rows, fonts, header): the user found the table too small to read.
	zoneWin:SetScale(1.5)
	zoneWin:SetPoint("CENTER", 0, 20)
	zoneWin:SetFrameStrata("DIALOG")
	zoneWin:SetToplevel(true)
	zoneWin:SetClampedToScreen(true)
	zoneWin:EnableMouse(true)
	zoneWin:SetMovable(true)
	zoneWin:RegisterForDrag("LeftButton")
	zoneWin:SetScript("OnDragStart", function(self) StartHandDrag(self) end)
	zoneWin:SetScript("OnDragStop", StopHandDrag)
	if zoneWin.SetBackdrop then
		zoneWin:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		zoneWin:SetBackdropColor(0, 0, 0, 0.85)
		zoneWin:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
	end
	local head = zoneWin:CreateTexture(nil, "BORDER")
	head:SetPoint("TOPLEFT", 4, -4)
	head:SetPoint("TOPRIGHT", -4, -4)
	head:SetHeight(20)
	head:SetColorTexture(0.45, 0.32, 0.08, 0.85)
	local title = zoneWin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", head, "LEFT", 6, 0)
	title:SetText("Quests for you")
	local close = CreateFrame("Button", nil, zoneWin, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	-- Not HideUIPanel (blocked in combat): hide directly.
	close:SetScript("OnClick", function() zoneWin:Hide() end)
	-- Cogwheel: the level range (levels below / above the player's).
	local gear = CreateFrame("Button", nil, zoneWin)
	gear:SetSize(16, 16)
	gear:SetPoint("RIGHT", head, "RIGHT", -30, 0)
	local gi = gear:CreateTexture(nil, "ARTWORK")
	gi:SetAllPoints(gear)
	if not (gi.SetAtlas and pcall(gi.SetAtlas, gi, "OptionsIcon-Brown", false)) then
		gi:SetTexture("Interface\\Buttons\\UI-OptionsButton")
	end
	gi:SetAlpha(0.8)
	gear:SetScript("OnEnter", function(self)
		gi:SetAlpha(1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Level range, hidden quests")
		GameTooltip:Show()
	end)
	gear:SetScript("OnLeave", function() gi:SetAlpha(0.8) GameTooltip:Hide() end)

	local set = CreateFrame("Frame", nil, zoneWin, BackdropTemplateMixin and "BackdropTemplate" or nil)
	set:SetSize(180, 58)
	set:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
	set:SetFrameLevel(zoneWin:GetFrameLevel() + 20)
	if set.SetBackdrop then
		set:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		set:SetBackdropColor(0.1, 0.08, 0.04, 0.95)
		set:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
	end
	set:EnableMouse(true)
	set:Hide()
	local function Stepper(y, label, key)
		local l = set:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		l:SetPoint("TOPLEFT", 10, y)
		l:SetText(label)
		local v = set:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		v:SetPoint("TOPRIGHT", set, "TOPRIGHT", -36, y + 1)
		v:SetWidth(24)
		v:SetJustifyH("CENTER")
		local function Show() v:SetText(Span(key)) end
		local function Btn(text, dx, delta)
			local b = CreateFrame("Button", nil, set, "UIPanelButtonTemplate")
			b:SetSize(20, 18)
			b:SetText(text)
			b:SetPoint("TOPRIGHT", set, "TOPRIGHT", dx, y + 3)
			b:SetScript("OnClick", function()
				DB[key == "below" and "zoneBelow" or "zoneAbove"] = math.max(0, math.min(60, Span(key) + delta))
				Show()
				FillZones()
			end)
		end
		Btn("-", -60, -1)
		Btn("+", -10, 1)
		set:HookScript("OnShow", Show)
	end
	Stepper(-10, "Levels below", "below")
	Stepper(-32, "Levels above", "above")

	-- Questie's quests hidden by hand (Questie.db.char.hidden), all shown again in one click:
	-- Questie itself unhides one at a time (My Journey) or by resetting all its settings.
	-- Read from Questie.db.char.hidden AND straight from its saved table QuestieConfig.char[this
	-- character] (Forever keys it "Name Surname"): in game the first gave 0 while the save held 14.
	-- Where they were found is kept in DB.hiddenDiag (no text in the UI).
	local function HiddenTables()
		local out, seen, diag = {}, {}, {}
		local function Add(t, where)
			if type(t) == "table" and not seen[t] then
				seen[t] = true
				out[#out + 1] = t
				local n = 0
				for _ in pairs(t) do n = n + 1 end
				diag[#diag + 1] = where .. "=" .. n
			end
		end
		-- The addon object by _G: "Questie" in this file is our own local function (line 170).
		local Q = _G.Questie
		local db = type(Q) == "table" and Q.db
		Add(db and db.char and db.char.hidden, "db.char")
		local sv = type(_G.QuestieConfig) == "table" and QuestieConfig.char
		if type(sv) == "table" then
			local key = db and db.keys and db.keys.char
			if key and type(sv[key]) == "table" then Add(sv[key].hidden, "sv[" .. tostring(key) .. "]") end
			local name = (UnitNameUnmodified and UnitNameUnmodified("player")) or UnitName("player")
			for k, v in pairs(sv) do
				if type(k) == "string" and type(v) == "table" and name
					and (k == name or k:sub(1, #name + 1) == name .. " " or k:sub(1, #name + 3) == name .. " - ") then
					Add(v.hidden, "sv[" .. k .. "]")
				end
			end
		end
		DB.hiddenDiag = { key = db and db.keys and tostring(db.keys.char), found = table.concat(diag, ", ") }
		return out
	end
	local function HiddenIds()
		local ids, seen = {}, {}
		for _, t in ipairs(HiddenTables()) do
			for id in pairs(t) do
				if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
			end
		end
		return ids
	end
	local unhide = CreateFrame("Button", nil, set, "UIPanelButtonTemplate")
	unhide:SetSize(164, 20)
	unhide:SetPoint("BOTTOM", set, "BOTTOM", 0, 8)
	-- Its own label, set at once and on every opening (the template's text stayed empty in game).
	local label = unhide:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("CENTER", 0, 1)
	label:SetDrawLayer("OVERLAY", 7)
	label:SetText("Show hidden quests")
	local function ShowCount()
		local ok, ids = pcall(HiddenIds)
		local n = ok and #ids or 0
		label:SetText(("Show hidden quests (%d)"):format(n))
		label:SetTextColor(1, n > 0 and 0.82 or 0.5, n > 0 and 0 or 0.5)
	end
	ShowCount()
	unhide:SetScript("OnClick", function()
		local L = _G.QuestieLoader
		local QQ = L and L._modules and L._modules.QuestieQuest
		local ok, ids = pcall(HiddenIds)
		if not ok then
			DB.hiddenErr = tostring(ids)
			print("|cffffd200Quest Kill XP:|r hidden quests not read: " .. tostring(ids))
		end
		ids = ok and ids or {}
		local okT, tables = pcall(HiddenTables)
		for _, id in ipairs(ids) do
			-- Out of every list it is in first (so a failing redraw can't leave it hidden), then Questie redraws.
			for _, t in ipairs(okT and tables or {}) do t[id] = nil end
			if QQ and type(QQ.UnhideQuest) == "function" then pcall(QQ.UnhideQuest, QQ, id) end
		end
		print(("|cffffd200Quest Kill XP:|r %d hidden quests shown again."):format(#ids))
		ShowCount()
		FillZones()
	end)
	set:HookScript("OnShow", ShowCount)
	set:SetHeight(88)
	gear:SetScript("OnClick", function() set:SetShown(not set:IsShown()) end)

	zoneWin.tabDungeons = ZoneTab("Dungeons", "dungeons")
	zoneWin.tabDungeons:SetPoint("RIGHT", gear, "LEFT", -6, 0)
	zoneWin.tabZones = ZoneTab("Zones", "zones")
	zoneWin.tabZones:SetPoint("RIGHT", zoneWin.tabDungeons, "LEFT", -4, 0)

	zoneWin.sub = zoneWin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	zoneWin.sub:SetPoint("TOPLEFT", 12, -30)
	zoneWin.sub:SetTextColor(0.8, 0.8, 0.8)
	-- The table's header: a band with the column names, lines on the column borders and under it.
	local th = CreateFrame("Frame", nil, zoneWin)
	th:SetSize(ZT_W, ZT_HEAD)
	th:SetPoint("TOPLEFT", zoneWin, "TOPLEFT", 10, -44)
	local thBg = th:CreateTexture(nil, "BACKGROUND")
	thBg:SetAllPoints(th)
	thBg:SetColorTexture(0.3, 0.22, 0.06, 0.9)
	local thLine = th:CreateTexture(nil, "BORDER")
	thLine:SetColorTexture(0.85, 0.65, 0.2, 0.7)
	thLine:SetHeight(1)
	thLine:SetPoint("BOTTOMLEFT")
	thLine:SetPoint("BOTTOMRIGHT")
	ColumnLines(th, 0.25)
	local hZone = th:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hZone:SetPoint("LEFT", 22, 0)
	hZone:SetText("Zone")
	Cell(th, "GameFontNormalSmall", ZT_SPLIT[1], ZT_SPLIT[2]):SetText("Levels")
	Cell(th, "GameFontNormalSmall", ZT_SPLIT[2], ZT_SPLIT[3]):SetText("Quests")
	Cell(th, "GameFontNormalSmall", ZT_SPLIT[3], ZT_W):SetText("In log")
	zoneWin.headZone = hZone

	local scroll = CreateFrame("ScrollFrame", "QuestKillXPZonesScroll", zoneWin, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -64)
	scroll:SetPoint("BOTTOMRIGHT", -30, 10)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(340, 10)
	scroll:SetScrollChild(content)
	zoneWin.scroll = scroll
	zoneWin.content = content
	zoneWin:SetScript("OnShow", FillZones)
	zoneWin.Refresh = FillZones
	-- Quest data asked for above came in: redraw once the burst is over.
	local redraw
	pcall(zoneWin.RegisterEvent, zoneWin, "QUEST_DATA_LOAD_RESULT")
	zoneWin:SetScript("OnEvent", function(self, _, questId, ok)
		if not (ok and self:IsShown() and self.asked and self.asked[questId]) or redraw then return end
		redraw = true
		C_Timer.After(0.5, function()
			redraw = false
			if zoneWin:IsShown() then FillZones() end
		end)
	end)
	tinsert(UISpecialFrames, "QuestKillXPZones")
	zoneWin:Hide()
end

local function ToggleZones()
	if not zoneWin then MakeZoneWin() end
	if zoneWin:IsShown() then zoneWin:Hide() else zoneWin:Show() end
end

-- The button: through LibDBIcon (Questie brings it) so it sits on the
-- minimap ring like the other addon buttons and can be dragged around it.
local function MakeMinimapButton()
	DB.minimap = type(DB.minimap) == "table" and DB.minimap or {}
	local LS = _G.LibStub
	local ldb = LS and LS("LibDataBroker-1.1", true)
	local dbi = LS and LS("LibDBIcon-1.0", true)
	if ldb and dbi then
		local obj = ldb:GetDataObjectByName("QuestKillXPZones") or ldb:NewDataObject("QuestKillXPZones", {
			type = "launcher",
			icon = ZONE_ICON,
			label = "Quests for you",
			OnClick = function() ToggleZones() end,
			OnTooltipShow = function(tt)
				tt:AddLine("Quests for you")
				tt:AddLine("Click: zones and dungeons with quests", 1, 1, 1)
			end,
		})
		if obj and not dbi:IsRegistered("QuestKillXPZones") then dbi:Register("QuestKillXPZones", obj, DB.minimap) end
		return
	end
	-- No LibDBIcon: a plain round button on the minimap's edge, draggable.
	local b = CreateFrame("Button", "QuestKillXPMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(20, 20)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetPoint("TOPLEFT", 7, -5)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(17, 17)
	icon:SetTexture(ZONE_ICON)
	icon:SetPoint("TOPLEFT", 7, -6)
	local ring = b:CreateTexture(nil, "OVERLAY")
	ring:SetSize(53, 53)
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	ring:SetPoint("TOPLEFT")
	local function Place()
		local a = math.rad(DB.minimap.minimapPos or 225)
		local r = (Minimap:GetWidth() / 2) + 5
		b:ClearAllPoints()
		b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
	end
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local s = Minimap:GetEffectiveScale()
			DB.minimap.minimapPos = math.deg(math.atan2(cy / s - my, cx / s - mx)) % 360
			Place()
		end)
	end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnClick", ToggleZones)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Quests for you")
		GameTooltip:AddLine("Click: zones and dungeons with quests", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	Place()
end

-- ------------------------------------------------------------ drop forecast
-- Under Questie's "[14%]" in a mob tooltip: kills still needed at that drop
-- chance (items left / chance) and the XP those kills give. XP per kill is
-- the last kill line for that mob name at the current level, without the
-- rested bonus; until one is seen, the classic kill-XP rules by level.

-- Classic: mobs this far below you give reduced XP (zero difference).
local function ZeroDiff(p)
	if p <= 7 then return 5 elseif p <= 9 then return 6 elseif p <= 11 then return 7
	elseif p <= 15 then return 8 elseif p <= 19 then return 9 elseif p <= 29 then return 11
	elseif p <= 39 then return 12 elseif p <= 44 then return 13 elseif p <= 49 then return 14
	elseif p <= 54 then return 15 elseif p <= 59 then return 16 end
	return 17
end

local function GrayLevel(p)
	if p <= 5 then return 0 elseif p <= 39 then return p - math.floor(p / 10) - 5
	elseif p <= 59 then return p - math.floor(p / 5) - 1 end
	return p - 9
end

local function RuleXP(p, m, elite)
	if not p or not m or m <= 0 then return nil end
	local base = p * 5 + 45
	local xp
	if m >= p then
		xp = base * (1 + 0.05 * (math.min(m, p + 4) - p))
	elseif m <= GrayLevel(p) then
		xp = 0
	else
		xp = base * (1 - (p - m) / ZeroDiff(p))
	end
	if elite then xp = xp * 2 end
	return math.floor(xp + 0.5)
end

-- Remember the XP of a kill: "<mob> dies, you gain N experience. (+R exp Rested bonus)".
local function LearnMobXP(name, amount, text)
	local key = Key(name)
	if not key or not amount then return end
	local bonus = tonumber(((type(text) == "string" and text:match("%(%+?([%d,%.]+)") or ""):gsub("[^%d]", "")))
	local base = amount - (bonus or 0)
	DB.mobXP = type(DB.mobXP) == "table" and DB.mobXP or {}
	local rec = type(DB.mobXP[key]) == "table" and DB.mobXP[key] or {}
	DB.mobXP[key] = rec
	-- All time for this mob name: kills and the XP they gave (rested included).
	rec.kills = (rec.kills or 0) + 1
	rec.total = (rec.total or 0) + amount
	if base > 0 then rec.xp, rec.level = base, UnitLevel("player") end
end

local function KillXPFor(name, unit)
	local key = Key(name)
	local rec = key and type(DB.mobXP) == "table" and DB.mobXP[key]
	local p = UnitLevel("player")
	if rec and rec.level == p and (rec.xp or 0) > 0 then return rec.xp end
	if not unit then return nil end
	local m = Plain(UnitLevel(unit))
	local cls = Plain(UnitClassification(unit))
	return RuleXP(p, tonumber(m), cls == "elite" or cls == "rareelite" or cls == "worldboss")
end

local function DropProgress(q, objective)
	local idx = tonumber(objective.Index)
	if idx and C_QuestLog and C_QuestLog.GetQuestObjectives then
		local objs = Try(C_QuestLog.GetQuestObjectives, q)
		local o = type(objs) == "table" and objs[idx]
		if type(o) == "table" then
			local have, need = tonumber(Plain(o.numFulfilled)), tonumber(Plain(o.numRequired))
			if have and need then return have, need end
		end
	end
	return tonumber(objective.Collected), tonumber(objective.Needed)
end

-- Own drop counts, per mob name: DB.drops[key] = { kills, items = { [itemID] = n } }.
-- kills = its kill lines while one of its quests' objectives was open;
-- items = what was looted from its corpses (each corpse/item once).
local function DropStats(key, create)
	DB.drops = type(DB.drops) == "table" and DB.drops or {}
	local d = DB.drops[key]
	if not d and create then
		d = { kills = 0, items = {} }
		DB.drops[key] = d
	end
	return d
end

-- Width of a text in the tooltip's font, and padding with spaces to a width.
local measure
local function TextWidth(s)
	if not measure then
		measure = UIParent:CreateFontString(nil, "OVERLAY")
		measure:SetFontObject(GameTooltipText)
		measure:Hide()
	end
	measure:SetText(s or "")
	return measure:GetStringWidth() or 0
end

-- Trailing spaces may not count in a string's width: measure with a
-- character after them and take that character's width off.
local function PadTo(s, width)
	local x = TextWidth("x")
	for _ = 1, 40 do
		if TextWidth(s .. "x") - x >= width - 1 then break end
		s = s .. " "
	end
	return s
end

local lootSeen = {}
local function OnLoot()
	if not (GetNumLootItems and GetLootSlotLink and GetLootSourceInfo) then return end
	local qdb = QModule("QuestieDB")
	local n = tonumber(Plain(Try(GetNumLootItems))) or 0
	for slot = 1, n do
		local link = Plain(Try(GetLootSlotLink, slot))
		local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
		if itemID then
			local src = { pcall(GetLootSourceInfo, slot) }
			if src[1] then
				for i = 2, #src, 2 do
					local guid = Plain(src[i])
					local qty = tonumber(Plain(src[i + 1])) or 1
					local kind, npcID
					if type(guid) == "string" then
						local k, _, _, _, _, id = strsplit("-", guid)
						kind, npcID = k, tonumber(id)
					end
					if kind == "Creature" and npcID and not lootSeen[guid .. ":" .. itemID] then
						lootSeen[guid .. ":" .. itemID] = true
						local name = qdb and Try(qdb.QueryNPCSingle, npcID, "name")
						-- Only mobs whose kills are counted (quest mobs).
						local d = Key(name) and DropStats(Key(name))
						if d then d.items[itemID] = (d.items[itemID] or 0) + qty end
					end
				end
			end
		end
	end
end

local function AddDropForecast(tooltip, data)
	if tooltip ~= GameTooltip or DB.noDropForecast then return end
	if IsInInstance and IsInInstance() then return end
	local guid = type(data) == "table" and Plain(data.guid)
	if type(guid) ~= "string" then return end
	local kind, _, _, _, _, npcId = strsplit("-", guid)
	npcId = tonumber(npcId)
	if (kind ~= "Creature" and kind ~= "Vehicle") or not npcId then return end
	local name, unit = tooltip:GetUnit()
	name, unit = Plain(name), Plain(unit)
	-- No quest line of ours for this mob (quest handed in, or none): its
	-- all-time kills and XP, if any were seen.
	local function AllTime()
		local key = Key(name)
		if not key then return end
		-- Quests no longer in the log (handed in) whose mobs include this
		-- one: their whole count since the addon exists.
		-- The quest's count is what its mobs gave while it was open: it stops
		-- at hand-in. "All time" is this mob's own count and keeps growing.
		-- Per handed-in quest: only THIS mob's part of it (rec.byMob, kept
		-- since 2026-11-26 evening); the quest's whole count spans all its mob
		-- kinds and read as bigger than the mob's "All time". Older kills have
		-- no such split, so a quest without one has no row here.
		local rows = {}
		for q, rec in pairs(DB.quests or {}) do
			local b = not log[q] and type(rec.byMob) == "table" and rec.byMob[key]
			if type(b) == "table" and (b.kills or 0) > 0 then
				local title = rec.title or Try(C_QuestLog.GetTitleForQuestID, q)
				if not title then
					local qdb = QModule("QuestieDB")
					title = qdb and Try(qdb.QueryQuestSingle, q, "name")
				end
				rows[#rows + 1] = { label = (title or ("Quest " .. q)) .. ":",
					kills = Num(b.kills) .. " |cff999999kills,|r", xp = Num(b.xp or 0) .. " |cff999999XP|r" }
			end
		end
		-- All time = this mob's own count (kept since the per-mob counter came,
		-- on quest or not) + the quests counted before that counter existed
		-- (their kills are in no per-mob count, so nothing is counted twice).
		local m = type(DB.mobXP) == "table" and DB.mobXP[key]
		local allK = type(m) == "table" and (m.kills or 0) or 0
		local allX = type(m) == "table" and (m.total or 0) or 0
		for q, rec in pairs(DB.quests or {}) do
			if rec.legacy and type(rec.mobs) == "table" and rec.mobs[key] then
				allK, allX = allK + (rec.kills or 0), allX + (rec.xp or 0)
			end
		end
		if allK > 0 then
			rows[#rows + 1] = { label = "All time:",
				kills = Num(allK) .. " |cff999999kills,|r", xp = Num(allX) .. " |cff999999XP|r" }
		end
		local w1, w2 = 0, 0
		for _, l in ipairs(rows) do
			w1 = math.max(w1, TextWidth(l.label))
			w2 = math.max(w2, TextWidth(l.kills))
		end
		for _, l in ipairs(rows) do
			tooltip:AddLine("   |cff999999" .. PadTo(l.label, w1) .. "|r " .. PadTo(l.kills, w2) .. " " .. l.xp, 1, 1, 1)
		end
	end

	local tt, qdb = QModule("QuestieTooltips"), QModule("QuestieDB")
	local entries = tt and type(tt.lookupByKey) == "table" and tt.lookupByKey["m_" .. npcId]
	if type(entries) ~= "table" or not qdb or type(qdb.GetItemDroprate) ~= "function" then AllTime() return end

	local perKill = KillXPFor(name, unit)
	local own = Key(name) and type(DB.drops) == "table" and DB.drops[Key(name)]
	local lines, seen, doneShown = {}, {}, {}
	for _, e in pairs(entries) do
		local o, q = type(e) == "table" and e.objective, type(e) == "table" and e.questId
		if not e.name and type(o) == "table" and q and o.Id and o.Index and not seen[q .. ":" .. o.Index] then
			seen[q .. ":" .. o.Index] = true
			-- Questie's data did not link Stone Tokens (556) to the Dalaran mobs
			-- (its spawn flags didn't pass LearnFromQuestie). The tooltip is
			-- proof enough: Questie shows this objective on a mob the game says
			-- we can attack -> it is one of the quest's mobs.
			local idx = tonumber(o.Index)
			if log[q] and unit and idx and idx >= 1 and idx <= ((state[q] and state[q].n) or 0)
				and Plain(UnitCanAttack("player", unit)) then
				AddMob(q, name, idx)
			end
			local rate = Try(qdb.GetItemDroprate, o.Id, npcId)
			rate = type(rate) == "table" and tonumber(rate[1])
			-- Our own count for this mob, once it has a kill: items looted from
			-- it / its kills while one of its quests was open. It replaces
			-- Questie's "[x%]" on the objective line; no drop yet = no forecast.
			if rate and type(own) == "table" and (own.kills or 0) > 0 then
				local got = type(own.items) == "table" and own.items[o.Id] or 0
				rate = got > 0 and (got / own.kills * 100) or nil
				local mine = ("[%d%% %d/%d]"):format(math.floor(got / own.kills * 100 + 0.5), got, own.kills)
				for i = 1, tooltip:NumLines() do
					local fs = _G["GameTooltipTextLeft" .. i]
					local t = fs and Plain(fs:GetText())
					if type(t) == "string" and o.Description and t:find(o.Description, 1, true)
						and t:find("%[[%d%.]+%%%]") then
						fs:SetText((t:gsub("%[[%d%.]+%%%]", (mine:gsub("%%", "%%%%")), 1)))
						break
					end
				end
			end
			local have, need = DropProgress(q, o)
			local rec = type(DB.quests) == "table" and DB.quests[q]
			-- Always (open or done), once per quest: what this quest's mobs
			-- gave so far, kills and XP (the per-quest count since install).
			if log[q] and rec and not doneShown[q] then
				doneShown[q] = true
				local finished = have and need and need > 0 and have >= need
				lines[#lines + 1] = { q = q, total = true, finished = finished, label = "Killed:",
					kills = Num(rec.kills or 0) .. " |cff999999kills,|r", xp = Num(rec.xp or 0) .. " |cff999999XP|r" }
			end
			-- Still open: the forecast, labelled so it is not taken for a count.
			if rate and rate > 0 and have and need and need > have then
				local kills = math.ceil((need - have) / (rate / 100))
				local withXP = perKill and perKill > 0
				lines[#lines + 1] = { q = q, label = "Left:", desc = o.Description,
					kills = Num(kills) .. " |cff999999kills" .. (withXP and "," or "") .. "|r",
					xp = withXP and (Num(kills * perKill) .. " |cff999999XP|r") or "" }
			end
		end
	end
	local forecasts = 0
	for _, l in ipairs(lines) do if not l.total then forecasts = forecasts + 1 end end
	if forecasts > 1 then
		for _, l in ipairs(lines) do if not l.total and l.desc then l.label = l.desc .. ":" end end
	end
	if #lines > 0 then
		-- A table: labels in one column, kills in the next, XP in the last,
		-- lined up by padding with spaces to the widest cell (measured in the
		-- tooltip's own font). A blank line keeps it apart from the count.
		local w1, w2 = 0, 0
		for _, l in ipairs(lines) do
			w1 = math.max(w1, TextWidth(l.label))
			w2 = math.max(w2, TextWidth(l.kills))
		end
		tooltip:AddLine(" ")
		for _, l in ipairs(lines) do
			local r, g, b = 1, 1, 1
			if l.finished then r, g, b = 0.4, 1, 0.4 end
			tooltip:AddLine("   |cff999999" .. PadTo(l.label, w1) .. "|r " .. PadTo(l.kills, w2) .. " " .. l.xp, r, g, b)
		end
	end
	if #lines == 0 then AllTime() end
end

-- After Questie's own tooltip hook, so the line lands under its "[x%]".
local function HookDropForecast()
	if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
	local tries = 0
	local function Register()
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
			pcall(AddDropForecast, tooltip, data)
		end)
	end
	local function Wait()
		tries = tries + 1
		if (_G.Questie and _G.Questie.started) or tries > 60 then Register() else C_Timer.After(1, Wait) end
	end
	Wait()
end

-- ------------------------------------------------------------ /way marks
-- "/way 57 55 [note]": a temporary mark at those coordinates of the zone
-- you are in, on the world map and the minimap (HereBeDragons-Pins, which
-- Questie loads). Right-click a mark to remove it; "/way clear" removes
-- all. Marks are not saved: gone after /reload or logout.
local wayRef, wayMarks = {}, {}

-- Questie keeps its HereBeDragons-Pins as a Questie module ("HBDPins"), not
-- in LibStub; a LibStub copy (e.g. GatherMate2's) only when that addon is on.
local function WayPins()
	local p = QModule("HBDPins")
	if p and p.AddWorldMapIconMap then return p end
	local LS = _G.LibStub
	return LS and LS("HereBeDragons-Pins-2.0", true)
end

-- The game's own map pin and its tracking arrow (one at a time) on a mark.
local function NativeWay(mark)
	for _, m in ipairs(wayMarks) do m.native = nil end
	if not (mark and C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
	if C_Map.CanSetUserWaypointOnMap and not Try(C_Map.CanSetUserWaypointOnMap, mark.mapID) then return end
	local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mark.mapID, mark.x / 100, mark.y / 100))
	if ok then
		mark.native = true
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
			pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
		end
	end
end

local function RemoveWay(mark)
	local pins = WayPins()
	if pins then
		pins:RemoveWorldMapIcon(wayRef, mark.map)
		pins:RemoveMinimapIcon(wayRef, mark.mini)
	end
	mark.map:Hide()
	mark.mini:Hide()
	for i, m in ipairs(wayMarks) do
		if m == mark then table.remove(wayMarks, i) break end
	end
	-- The game's pin was on this mark: move it to the newest one left, or clear it.
	if mark.native then
		if wayMarks[#wayMarks] then
			NativeWay(wayMarks[#wayMarks])
		elseif C_Map and C_Map.ClearUserWaypoint then
			pcall(C_Map.ClearUserWaypoint)
		end
	end
	GameTooltip:Hide()
end

local function WayPin(mark, size)
	local b = CreateFrame("Button", nil, UIParent)
	b:SetSize(size, size)
	local t = b:CreateTexture(nil, "OVERLAY")
	t:SetAllPoints()
	t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1") -- yellow star
	-- The star sits among Questie's own pins: hovering a Questie icon walks all of them
	-- and reports "iconData is nil" for a pin without .data / .texture. An empty data
	-- table (no Type, Id or objective) makes Questie skip the star quietly.
	b.data = {}
	b.texture = t
	b:EnableMouse(true)
	b:RegisterForClicks("RightButtonUp")
	b:SetScript("OnClick", function(_, button)
		if button == "RightButton" then RemoveWay(mark) end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(mark.note ~= "" and mark.note or "Waypoint")
		GameTooltip:AddLine(("%s  %.1f, %.1f"):format(mark.zone or "", mark.x, mark.y), 1, 1, 1)
		GameTooltip:AddLine("Right-click: remove", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

local function AddWay(msg)
	msg = strtrim(msg or "")
	if msg:lower() == "clear" then
		for i = #wayMarks, 1, -1 do RemoveWay(wayMarks[i]) end
		return
	end
	local x, rest = msg:match("^([%d%.]+)[%s,]+(.*)$")
	local y, note
	if rest then y, note = rest:match("^([%d%.]+)%s*(.*)$") end
	x, y = tonumber(x), tonumber(y)
	if not x or not y or x < 0 or x > 100 or y < 0 or y > 100 then
		print("|cffffd100/way|r 57 55 [note]  —  /way clear")
		return
	end
	local pins = WayPins()
	local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if not pins or not mapID then
		print("|cffffd100/way|r: no map here.")
		return
	end
	local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
	local mark = { x = x, y = y, note = note or "", zone = info and info.name, mapID = mapID }
	mark.map = WayPin(mark, 20)
	mark.mini = WayPin(mark, 14)
	-- On the zone map and up to the continent map.
	pins:AddWorldMapIconMap(wayRef, mark.map, mapID, x / 100, y / 100, HBD_PINS_WORLDMAP_SHOW_CONTINENT or 2)
	pins:AddMinimapIconMap(wayRef, mark.mini, mapID, x / 100, y / 100, true, true)
	wayMarks[#wayMarks + 1] = mark
	NativeWay(mark)
	print(("|cffffd100/way|r %s %.1f, %.1f%s — right-click the star to remove."):format(
		mark.zone or "", x, y, mark.note ~= "" and (" (" .. mark.note .. ")") or ""))
end

-- Our own arrow (the game's pin shows on the map, but Forever draws no
-- arrow for it): turns toward the newest mark as you turn, metres under it.
-- Drag to move; right-click removes the mark; within 10 yards the mark is
-- reached and removed. Open world only (no position inside instances).
local arrow

-- What the arrow points at: the newest /way mark, else the game's own map
-- pin (Ctrl-click on the world map puts one there).
local function ArrowTarget()
	if wayMarks[#wayMarks] then return wayMarks[#wayMarks] end
	if C_Map and C_Map.HasUserWaypoint and Try(C_Map.HasUserWaypoint) and C_Map.GetUserWaypoint then
		local p = Try(C_Map.GetUserWaypoint)
		local pos = type(p) == "table" and p.position
		if p and p.uiMapID and pos then
			local x, y = pos.x, pos.y
			if type(pos.GetXY) == "function" then x, y = pos:GetXY() end
			if x and y then return { x = x * 100, y = y * 100, mapID = p.uiMapID, note = "", game = true } end
		end
	end
end

local function DropTarget(mark)
	if mark.game then
		if C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
	else
		RemoveWay(mark)
	end
end

local function MakeArrow()
	arrow = CreateFrame("Button", "QuestKillXPArrow", UIParent)
	arrow:SetSize(56, 70)
	arrow:SetFrameStrata("MEDIUM")
	arrow:SetMovable(true)
	arrow:SetClampedToScreen(true)
	arrow:EnableMouse(true)
	arrow:RegisterForDrag("LeftButton")
	arrow:RegisterForClicks("RightButtonUp")
	arrow:SetScript("OnDragStart", arrow.StartMoving)
	arrow:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		DB.arrowPos = { p, rp, x, y }
	end)
	local pos = type(DB.arrowPos) == "table" and DB.arrowPos
	if pos then arrow:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else arrow:SetPoint("TOP", UIParent, "TOP", 0, -120) end
	local tex = arrow:CreateTexture(nil, "ARTWORK")
	tex:SetSize(48, 48)
	tex:SetPoint("TOP")
	tex:SetTexture("Interface\\Minimap\\MinimapArrow")
	arrow.tex = tex
	local dist = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	dist:SetPoint("TOP", tex, "BOTTOM", 0, 2)
	arrow.dist = dist
	local note = arrow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	note:SetPoint("TOP", dist, "BOTTOM", 0, -1)
	arrow.note = note
	arrow:SetScript("OnClick", function(_, button)
		local mark = ArrowTarget()
		if button == "RightButton" and mark then DropTarget(mark) end
	end)
	-- The game's pin set / moved / cleared on the map.
	pcall(arrow.RegisterEvent, arrow, "USER_WAYPOINT_UPDATED")
	arrow:SetScript("OnEvent", function()
		C_Timer.After(0, function() if ArrowTarget() then arrow:Show() else arrow:Hide() end end)
	end)
	local wait = 0
	arrow:SetScript("OnUpdate", function(self, elapsed)
		wait = wait - elapsed
		if wait > 0 then return end
		wait = 0.05
		local mark = ArrowTarget()
		local hbd = QModule("HBD")
		if not mark or not hbd then self:Hide() return end
		local px, py, pInst = hbd:GetPlayerWorldPosition()
		local tx, ty, tInst = hbd:GetWorldCoordinatesFromZone(mark.x / 100, mark.y / 100, mark.mapID)
		local facing = Plain(GetPlayerFacing and GetPlayerFacing())
		if not (px and tx and pInst == tInst and type(facing) == "number") then
			self.tex:SetAlpha(0.3)
			self.dist:SetText("?")
			return
		end
		local angle, yards = hbd:GetWorldVector(tInst, px, py, tx, ty)
		if not angle then return end
		if yards < 10 then DropTarget(mark) return end
		self.tex:SetAlpha(1)
		self.tex:SetRotation(angle - facing)
		-- Green when straight ahead, gold otherwise.
		local off = math.abs(((angle - facing + math.pi) % (2 * math.pi)) - math.pi)
		if off < 0.3 then self.tex:SetVertexColor(0.3, 1, 0.3) else self.tex:SetVertexColor(1, 0.82, 0) end
		self.dist:SetText(Num(yards * 0.9144) .. " m")
		self.note:SetText(mark.note ~= "" and mark.note or "")
	end)
	arrow:Hide()
end

local function ShowArrow()
	if not arrow then MakeArrow() end
	if ArrowTarget() then arrow:Show() else arrow:Hide() end
end

-- After adding or removing a mark: the arrow follows the newest one.
local AddWayCore = AddWay
AddWay = function(msg)
	AddWayCore(msg)
	ShowArrow()
end
local RemoveWayCore = RemoveWay
RemoveWay = function(mark)
	RemoveWayCore(mark)
	ShowArrow()
end

SLASH_QUESTKILLXPWAY1 = "/way"
SlashCmdList.QUESTKILLXPWAY = AddWay

-- ------------------------------------------------------------ options
local RefreshSoon -- defined with the events below; the options call it

local function MakeOptions()
	if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
	local f = CreateFrame("Frame")
	local head = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	head:SetPoint("TOPLEFT", 16, -16)
	head:SetText("Quest Kill XP")

	-- The damage table is personal (DB.personal): no switch here. An empty
	-- anchor keeps the checkboxes below in place.
	local cb = CreateFrame("Frame", nil, f)
	cb:SetSize(1, 1)
	cb:SetPoint("TOPLEFT", head, "BOTTOMLEFT", -2, -10)

	local function Check(anchor, text, get, set)
		local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
		c:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
		local l = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		l:SetPoint("LEFT", c, "RIGHT", 4, 0)
		l:SetText(text)
		c:SetScript("OnShow", function(self) self:SetChecked(get()) end)
		c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
		c:SetChecked(get())
		return c
	end
	local barCb = Check(cb, "Kill XP bar", function() return not DB.noBar end,
		function(v) DB.noBar = not v; PlaceKillBar(); UpdateKillBar() end)
	local trackCb = Check(barCb, "XP of ready quests on the tracker", function() return not DB.noTrackerXP end,
		function(v) DB.noTrackerXP = not v; UpdateTrackerXP() end)
	local dropCb = Check(trackCb, "Kills and XP to finish in mob tooltips", function() return not DB.noDropForecast end,
		function(v) DB.noDropForecast = not v end)
	local sortCb = Check(dropCb, "Tracker: not done first, lowest level on top, ready dimmed", function() return not DB.noTrackerSort end,
		function(v) DB.noTrackerSort = not v; if v then RefreshSoon() end; UpdateTrackerXP() end)

	local reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	reset:SetSize(120, 22)
	reset:SetPoint("TOPLEFT", sortCb, "BOTTOMLEFT", 2, -10)
	reset:SetText("Reset position")
	reset:SetScript("OnClick", function()
		DB.pos, DB.dmgPos = nil, nil
		PlaceDamage()
	end)


	-- Other authors' addons this one uses: on (green) or off / not installed
	-- (red), with what each one gives here. Checked each time the page opens.
	local needHead = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	needHead:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", -2, -22)
	needHead:SetText("Needed addons")
	local NEEDED = {
		{ "Questie", "Questie", "map icons and clicks, quest mobs and XP, Quests for you, /way" },
		{ "QuestieDB", "QuestieDB", "Questie's quest data for this server" },
	}
	local needRows = {}
	for i, n in ipairs(NEEDED) do
		local state = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		-- Fixed row steps: an empty text has no height to stack on.
		state:SetPoint("TOPLEFT", needHead, "BOTTOMLEFT", 0, -8 - (i - 1) * 20)
		state:SetWidth(40)
		state:SetJustifyH("LEFT")
		local name = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		name:SetPoint("LEFT", state, "RIGHT", 6, 0)
		name:SetWidth(110)
		name:SetJustifyH("LEFT")
		name:SetText(n[2])
		local what = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		what:SetPoint("LEFT", name, "RIGHT", 6, 0)
		what:SetJustifyH("LEFT")
		what:SetTextColor(0.7, 0.7, 0.7)
		what:SetText(n[3])
		needRows[i] = { addon = n[1], state = state }
	end
	local function ShowNeeded()
		local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
		for _, r in ipairs(needRows) do
			local on = loaded and Try(loaded, r.addon)
			if on then
				r.state:SetText("On")
				r.state:SetTextColor(0.3, 1, 0.3)
			else
				r.state:SetText("Off")
				r.state:SetTextColor(1, 0.3, 0.3)
			end
		end
	end
	ShowNeeded()
	f:HookScript("OnShow", ShowNeeded)
	-- Hidden until the Options window shows it: then OnShow runs on every opening
	-- (a frame made visible never got it, so checkboxes and On/Off stayed blank).
	f:Hide()

	local cat = Settings.RegisterCanvasLayoutCategory(f, "Quest Kill XP")
	Settings.RegisterAddOnCategory(cat)
end

-- ------------------------------------------------------------ tracker order
-- The game's tracker lists the watched quests in the order they were
-- watched. Ours: quests not done first, lowest level (greenest) on top;
-- quests ready to hand in below, in the same order. A quest moves by being
-- watched again (removed, then added back at the end, with its watch type).
-- Never in combat. The game's watch list (GetQuestIDForQuestWatchIndex) is
-- NOT in tracker order (a first version re-watched only from the first
-- "misplaced" quest by that list and then stopped: new quests landed on top),
-- so all watches are set again whenever the wanted order differs from the
-- one we set last. In a do-block (the 200-locals limit of the main chunk).
local SortTracker
do
local sortApplied = ""

local function Watches()
	local QL, out = C_QuestLog, {}
	for i = 1, (tonumber(Plain(Try(QL.GetNumQuestWatches))) or 0) do
		local id = tonumber(Plain(Try(QL.GetQuestIDForQuestWatchIndex, i)))
		if id and id > 0 then out[#out + 1] = id end
	end
	return out
end

function SortTracker()
	local QL = C_QuestLog
	if DB.noTrackerSort then sortApplied = "" return end
	if not (QL and QL.GetNumQuestWatches and QL.GetQuestIDForQuestWatchIndex
		and QL.AddQuestWatch and QL.RemoveQuestWatch) then return end
	if InCombatLockdown and InCombatLockdown() then return end
	local cur = Watches()
	if #cur < 2 then return end
	local items = {}
	for pos, id in ipairs(cur) do
		local info = log[id]
		items[pos] = { id = id, pos = pos, done = (info and info.complete) and true or false,
			lvl = tonumber(info and info.level) or 0 }
	end
	table.sort(items, function(a, b)
		if a.done ~= b.done then return not a.done end
		if a.lvl ~= b.lvl then return a.lvl < b.lvl end
		return a.id < b.id
	end)
	local ids = {}
	for i, it in ipairs(items) do ids[i] = it.id end
	local key = table.concat(ids, ",")
	if key == sortApplied then return end
	local super = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and Try(C_SuperTrack.GetSuperTrackedQuestID)
	for _, it in ipairs(items) do
		it.type = Plain(Try(QL.GetQuestWatchType, it.id))
		Try(QL.RemoveQuestWatch, it.id)
	end
	-- The tracker shows the newest watch on top (seen in game 2026-11-28):
	-- watch from the bottom of the wanted order up.
	for i = #items, 1, -1 do
		local it = items[i]
		if it.type ~= nil then Try(QL.AddQuestWatch, it.id, it.type) else Try(QL.AddQuestWatch, it.id) end
	end
	if super and super ~= 0 and C_SuperTrack.SetSuperTrackedQuestID
		and Try(C_SuperTrack.GetSuperTrackedQuestID) ~= super then
		Try(C_SuperTrack.SetSuperTrackedQuestID, super)
	end
	sortApplied = key
end
end -- do (tracker order)

-- ------------------------------------------------------------ events
local pending
function RefreshSoon()
	if pending then return end
	pending = true
	C_Timer.After(0.3, function()
		pending = false
		Refresh()
		UpdatePanel()
		UpdateKillBar()   -- ready quests may have changed
		local ok, err = pcall(SortTracker)
		if not ok and type(QuestKillXP_ReportError) == "function" then QuestKillXP_ReportError("tracker order", err) end
	end)
end

local function OnXP(text)
	text = Plain(text)
	if type(text) ~= "string" then return end
	local name, amount = ParseXP(text)
	if not amount then return end
	OnKillLine(amount)
	LearnMobXP(name, amount, text)
	local key = Key(name)
	if not key then return end
	Refresh()
	local now = Clock()
	local onQuest = false
	for q, rec in pairs(DB.quests) do
		local idxs = log[q] and rec.mobs[key]
		if idxs then
			for idx in pairs(idxs) do
				if Open(q, idx, now) then
					rec.xp = rec.xp + amount
					rec.kills = rec.kills + 1
					-- This mob's part of the quest's count (the quest's own
					-- total spans all its mob kinds).
					rec.byMob = type(rec.byMob) == "table" and rec.byMob or {}
					local b = rec.byMob[key] or { kills = 0, xp = 0 }
					b.kills, b.xp = b.kills + 1, b.xp + amount
					rec.byMob[key] = b
					onQuest = true
					break
				end
			end
		end
	end
	-- Own drop rate: a kill of this mob while its quest needs it.
	if onQuest then
		local d = DropStats(key, true)
		d.kills = d.kills + 1
	end
	UpdatePanel()
end

local function OnTurnIn(q, questXP)
	q = tonumber(Plain(q))
	-- The quest's kill count is kept after hand-in (all time); mark it done.
	local rec = q and DB.quests[q]
	if rec then
		rec.done = true
		if log[q] and log[q].title then rec.title = log[q].title end
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, ...)
	if event == "PLAYER_LOGIN" then
		QuestKillXPDB = type(QuestKillXPDB) == "table" and QuestKillXPDB or {}
		DB = QuestKillXPDB
		DB.quests = type(DB.quests) == "table" and DB.quests or {}
		-- v2: vendors and other friendly item sources were taken for quest
		-- mobs; forget the learned mobs (the XP counted stays) and relearn.
		-- v3: also not friendly NPCs, nor Questie's extra objectives.
		-- Once: quest counts made before the per-mob counter existed. The
		-- saved data from just before it (2026-11-26 14:41) had kills in one
		-- quest only, Souvenirs of Death (546): 103 kills, 8,831 XP. Every
		-- other quest's kills came later and are in the per-mob counts too.
		if not DB.legacyMarked then
			if DB.quests[546] and (DB.quests[546].kills or 0) > 0 then DB.quests[546].legacy = true end
			DB.legacyMarked = true
		end
		if DB.mobsVersion ~= 3 then
			for _, rec in pairs(DB.quests) do rec.mobs = {} end
			DB.mobsVersion = 3
		end
		-- Personal parts (the damage table, Ukrainian quest text): off on a new
		-- install and not in the settings. The install that existed on
		-- 2026-11-28 keeps them as they were.
		if type(DB.personal) ~= "table" then
			-- Also on for a new character on the owner's PC: his own local addons are there.
			local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
			local owner = loaded and (Try(loaded, "Spoken_Order") or Try(loaded, "LoreCard_ukUA"))
			local existing = next(DB.quests) ~= nil or DB.stats ~= nil or DB.damage ~= nil or owner and true or false
			DB.personal = { damage = existing and not DB.noDamage, ua = existing }
		end
		-- Each part on its own: one failing no longer takes the rest (the minimap icon)
		-- with it, and its error is printed in chat (Errors.lua).
		local function Step(name, f)
			local ok, err = pcall(f)
			if not ok and type(QuestKillXP_ReportError) == "function" then QuestKillXP_ReportError(name, err) end
		end
		-- The per-quest Kill XP list is gone (user: not needed); the damage
		-- table takes its place.
		Step("damage window", MakeDamage)
		Step("XP bar", MakeKillBar)
		-- Once: the stats table started later than the orange bar's counter
		-- (mob XP of this level since the bar was added, which includes all
		-- the stats counted since). Bring the level and all-time mob XP up to
		-- it; the zone can't be known for those older kills.
		if not DB.statsSeeded then
			local k = type(DB.kill) == "table" and DB.kill
			local _, _, lvl = PlayerXP()
			if k and lvl and k.level == lvl and (k.xp or 0) > 0 then
				local s = Stats()
				s.levels[lvl] = s.levels[lvl] or {}
				local had = s.levels[lvl].mobs or 0
				if k.xp > had then
					s.levels[lvl].mobs = k.xp
					s.total.mobs = (s.total.mobs or 0) + (k.xp - had)
				end
			end
			DB.statsSeeded = true
		end
		-- Once more: the older kills taken over above had no zone. All of
		-- them were in the one zone the stats hold so far (the user started
		-- counting in Thousand Needles), so that zone gets them too.
		if not DB.statsSeededZone then
			local s = Stats()
			local only, n = nil, 0
			for name in pairs(s.zones) do only, n = name, n + 1 end
			if n == 1 and (s.total.mobs or 0) > (s.zones[only].mobs or 0) then
				s.zones[only].mobs = s.total.mobs
			end
			DB.statsSeededZone = true
		end
		Step("options", MakeOptions)
		Step("minimap button", MakeMinimapButton)
		Step("drop forecast", HookDropForecast)
		-- The arrow exists from login: it listens for the game's map pin.
		Step("arrow", ShowArrow)
		lastXP, lastMax, lastLevel = PlayerXP()
		for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN",
			"QUEST_REMOVED", "CHAT_MSG_COMBAT_XP_GAIN", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP",
			"QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE", "UPDATE_EXHAUSTION",
			"PLAYER_REGEN_ENABLED", "UNIT_PET", "LOOT_OPENED" }) do
			pcall(self.RegisterEvent, self, e)
		end
		-- After a fight: read it from the meter (retried until readable).
		if C_Timer.NewTicker then
			C_Timer.NewTicker(0.5, function()
				pcall(ReadFinishedFight)
				if dmgDirty then dmgDirty = false pcall(UpdateDamage) end
			end)
		end
		-- The XP bar may not be laid out yet at login: look again.
		C_Timer.After(2, function() xpBar = nil; PlaceKillBar(); UpdateKillBar() end)
		C_Timer.After(10, function() if not xpBar then PlaceKillBar() UpdateKillBar() end end)
		C_Timer.After(3, RefreshSoon)
		-- The tracker lays itself out on its own: follow it twice a second.
		if C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() pcall(UpdateTrackerXP) end) end
		-- Questie builds its data a few seconds after login.
		C_Timer.After(15, RefreshSoon)
	elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
		OnXP((...))
	elseif event == "LOOT_OPENED" then
		pcall(OnLoot)
	elseif event == "PLAYER_REGEN_ENABLED" then
		-- A fight is over: the ticker reads it from the meter.
		fightToRead = true
		-- The tracker is not re-sorted in combat: catch up now.
		RefreshSoon()
	elseif event == "UNIT_PET" then
		if (...) == "player" then UpdateDamage() end
	elseif event == "PLAYER_XP_UPDATE" then
		OnXPUpdate()
	elseif event == "UPDATE_EXHAUSTION" then
		UpdateKillBar()
	elseif event == "PLAYER_LEVEL_UP" then
		-- The level itself may update a moment later: redraw then.
		C_Timer.After(1, UpdateKillBar)
	elseif event == "QUEST_TURNED_IN" then
		local q, xp = ...
		OnQuestXP(xp)
		OnTurnIn(q, xp)
		RefreshSoon()
	else
		RefreshSoon()
		-- Questie adds a new quest's mobs a moment after the game does.
		if event == "QUEST_ACCEPTED" then C_Timer.After(3, RefreshSoon) end
	end
end)
