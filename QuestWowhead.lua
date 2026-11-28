-- Quest Wowhead: Ctrl-click a Questie icon (world map or minimap) and a
-- quest page opens, laid out like the game's quest log on parchment: title,
-- objectives (Questie's database), "Description" (the quest giver's words,
-- English, our copy in Data/QuestDescriptions.lua, made from Spoken's
-- SpokenQuestsText by tools/build_desc.py) and, at the bottom, the Wowhead
-- link already selected: Ctrl+C, then paste it in the browser.
-- The game does not let addons open a browser or fetch web pages.
-- Questie's own Ctrl-click only adds a TomTom waypoint (TomTom not installed).

-- Wowhead's own section for this server (Forever's custom quest IDs, e.g.
-- 97985, are not in the Classic one).
local _, ns = ...   -- ns.uaQuests / uaClass / uaRace: QuestsUA.lua, loaded before this file
local URL = "https://www.wowhead.com/forever/quest="
local WIDTH, HEIGHT = 400, 470
-- Text column inside the box; the width follows the game's quest log (CopyLogLook).
local PAD_L, PAD_R, PAD_T, PAD_B = 22, 22, 30, 66
local TEXT_W = WIDTH - PAD_L - PAD_R

-- Quest log colours on parchment.
local TITLE_R, TITLE_G, TITLE_B = 0, 0, 0
local BODY_R, BODY_G, BODY_B = 0.18, 0.12, 0.06

local box

local function QuestieDB()
	local L = _G.QuestieLoader
	return L and L._modules and L._modules.QuestieDB
end

local function Query(id, field)
	local qdb = QuestieDB()
	if qdb and type(qdb.QueryQuestSingle) == "function" then
		local ok, v = pcall(qdb.QueryQuestSingle, id, field)
		if ok then return v end
	end
end

local function QuestName(id)
	local name = Query(id, "name")
	if type(name) == "string" then return name end
	if C_QuestLog and C_QuestLog.GetTitleForQuestID then
		local ok, n = pcall(C_QuestLog.GetTitleForQuestID, id)
		if ok and type(n) == "string" then return n end
	end
end

-- The game's placeholders for this character: $N name, $C class, $R race,
-- $G male:female; and $B a line break.
local function Fill(text)
	local name = UnitName("player") or ""
	local class = UnitClass("player") or ""
	local race = UnitRace("player") or ""
	local female = UnitSex("player") == 3
	text = text:gsub("%$[Gg]%s*([^:;]*):([^;]*);", function(m, f) return female and f or m end)
	text = text:gsub("%$[Bb]", "\n")
	text = text:gsub("%$[Nn]", name):gsub("%$[Cc]", class:lower()):gsub("%$[Rr]", race)
	return text
end

-- ------------------------------------------------------------ Ukrainian
-- UALL Forever's translation (QuestsUA.lua, a copy made by tools/build_ua.py: UALL keeps its own
-- private), shown while UALL Forever is on, as the game's quest log shows it then.
local function UALLOn()
	-- Personal (QuestKillXP.lua sets DB.personal at login): off on a new install.
	local db = _G.QuestKillXPDB
	if not (type(db) == "table" and type(db.personal) == "table" and db.personal.ua) then return false end
	local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	return type(ns.uaQuests) == "table" and loaded and loaded("UALLF") and true or false
end

-- First letter upper case, Cyrillic too (the game's string.upper knows no Cyrillic). As UALL's.
local function UpperFirst(s)
	if type(s) ~= "string" or s == "" then return s end
	local b1, b2 = s:byte(1, 2)
	if b1 < 128 then return s:sub(1, 1):upper() .. s:sub(2) end
	local u1, u2
	if b1 == 0xD0 and b2 and b2 >= 0xB0 and b2 <= 0xBF then u1, u2 = 0xD0, b2 - 0x20
	elseif b1 == 0xD1 and b2 and b2 >= 0x80 and b2 <= 0x8F then u1, u2 = 0xD0, b2 + 0x20
	elseif b1 == 0xD1 and (b2 == 0x94 or b2 == 0x96 or b2 == 0x97) then u1, u2 = 0xD0, b2 - 0x10
	elseif b1 == 0xD2 and b2 == 0x91 then u1, u2 = 0xD2, 0x90
	end
	if not u1 then return s end
	return string.char(u1, u2) .. s:sub(3)
end

-- $C / $R: the vocative after ", " and before a stop or at a sentence's start before a comma,
-- capitalised at a sentence's start, else the nominative. UALL's rule (Core.lua ApplyPlayerForm).
local function PlayerForm(text, token, nom, voc)
	text = text:gsub("(, )%$" .. token .. "([%.%,%!%?%;%:])", function(pre, post) return pre .. voc .. post end)
	text = text:gsub("(, )%$" .. token .. "$", function(pre) return pre .. voc end)
	text = text:gsub("^%$" .. token .. ",", function() return UpperFirst(voc) .. "," end)
	text = text:gsub("([%.%!%?]%s+)%$" .. token .. ",", function(pre) return pre .. UpperFirst(voc) .. "," end)
	text = text:gsub("(\n)%$" .. token .. ",", function(pre) return pre .. UpperFirst(voc) .. "," end)
	text = text:gsub("^%$" .. token, function() return UpperFirst(nom) end)
	text = text:gsub("([%.%!%?]%s+)%$" .. token, function(pre) return pre .. UpperFirst(nom) end)
	text = text:gsub("(\n)%$" .. token, function(pre) return pre .. UpperFirst(nom) end)
	return (text:gsub("%$" .. token, function() return nom end))
end

-- UALL's placeholders filled for this character, as its ns.Localize does.
local function FillUA(text)
	if type(text) ~= "string" or not (text:find("%$") or text:find("{class", 1, true)) then return text end
	local name = UnitName("player") or ""
	local race, raceFile = UnitRace("player")
	local raceForms = (ns.uaRace and ns.uaRace[raceFile or ""]) or { race or "", race or "" }
	local guild = (GetGuildInfo and GetGuildInfo("player")) or ""
	local female = UnitSex("player") == 3
	local className, classFile = UnitClass("player")
	local forms = classFile and ns.uaClass and ns.uaClass[classFile]
	forms = forms and (female and forms.f or forms.m) or { className or "", className or "" }
	text = text:gsub("%$GUILD", function() return guild end)
	text = text:gsub("%$[Pp]%(([^:%)]*):([^%)]*)%)", function(m, f) return female and f or m end)
	text = text:gsub("%$[Gg]%s*([^:;]*):([^;]*);", function(m, f) return female and f or m end)
	text = text:gsub("{class:v}", function() return forms[2] end)
	text = text:gsub("{classv}", function() return forms[2] end)
	text = text:gsub("{class}", function() return forms[1] end)
	text = text:gsub("%$[Bb]", "\n")
	text = text:gsub("%$[Nn]", function() return name end)
	text = PlayerForm(text, "[Cc]", forms[1], forms[2])
	return (PlayerForm(text, "[Rr]", raceForms[1], raceForms[2]))
end

-- The Ukrainian field `key` (t, o, d) of quest `id`, filled; nil where UALL has none or is off.
local function UA(id, key)
	if not UALLOn() then return nil end
	local q = ns.uaQuests[id]
	local text = q and q[key]
	if type(text) == "string" and text ~= "" then return FillUA(text) end
end

local function Description(id)
	local ua = UA(id, "d")
	if ua then return ua end
	-- Our own copy (Data/QuestDescriptions.lua): no other addon needed.
	local own = type(ns.questDesc) == "table" and ns.questDesc[id]
	if type(own) == "string" and own ~= "" then return Fill(own) end
	local texts = type(_G.SpokenQuestsText) == "table" and _G.SpokenQuestsText[id]
	local accept = type(texts) == "table" and texts.accept
	if type(accept) == "string" and accept ~= "" then return Fill(accept) end
end

local function Objectives(id)
	local ua = UA(id, "o")
	if ua then return ua end
	local objectives = Query(id, "objectivesText")
	if type(objectives) ~= "table" then return end
	local lines = {}
	for _, line in ipairs(objectives) do
		if type(line) == "string" and line ~= "" then lines[#lines + 1] = Fill(line) end
	end
	if #lines > 0 then return table.concat(lines, "\n") end
end

-- ------------------------------------------------------------ rewards
-- XP: Questie's table (any quest, scaled to the character's level).
-- Items and money: the game tells them only for quests in the log.
local function Number(n)
	n = math.floor(tonumber(n) or 0)
	if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
	return tostring(n)
end

local function RewardXP(id, inLog)
	local L = _G.QuestieLoader
	local qxp = L and L._modules and L._modules.QuestXP
	if qxp and type(qxp.GetQuestLogRewardXP) == "function" then
		local ok, xp = pcall(qxp.GetQuestLogRewardXP, qxp, id, false)
		if ok and tonumber(xp) and xp > 0 then return xp end
	end
	-- Forever's own quests are missing from Questie's table: the game knows them once in the log.
	if inLog and GetQuestLogRewardXP and C_QuestLog and C_QuestLog.SetSelectedQuest then
		local ok, xp = pcall(GetQuestLogRewardXP, id)
		if ok and tonumber(xp) and xp > 0 then return xp end
	end
end

local function LogIndex(id)
	if not (GetNumQuestLogEntries and GetQuestLogTitle) then return end
	local ok, n = pcall(GetNumQuestLogEntries)
	for i = 1, (ok and tonumber(n) or 0) do
		local ok2, _, _, _, isHeader, _, _, _, questID = pcall(GetQuestLogTitle, i)
		if ok2 and not isHeader and questID == id then return i end
	end
end

local function ItemLine(name, texture, count)
	if type(name) ~= "string" or name == "" then return nil end
	local icon = texture and ("|T" .. texture .. ":18:18:0:0|t ") or ""
	local n = tonumber(count)
	return icon .. name .. ((n and n > 1) and (" x" .. n) or "")
end

-- The quest log's reward lists, read with the quest selected (the old
-- selection is put back).
local function InLog(id)
	if C_QuestLog and C_QuestLog.IsOnQuest then
		local ok, on = pcall(C_QuestLog.IsOnQuest, id)
		if ok then return on and true or false end
	end
	return LogIndex(id) ~= nil
end

-- Forever's client selects by quest ID (C_QuestLog.SetSelectedQuest) and has no
-- SelectQuestLogEntry; older clients select by log line. The quest ID is passed to the
-- reward calls too (newer clients take it, older ones ignore it).
local function LogRewards(id)
	if not InLog(id) then return end
	local restore
	if C_QuestLog and C_QuestLog.SetSelectedQuest then
		local old = C_QuestLog.GetSelectedQuest and select(2, pcall(C_QuestLog.GetSelectedQuest))
		pcall(C_QuestLog.SetSelectedQuest, id)
		restore = function() if tonumber(old) and old > 0 then pcall(C_QuestLog.SetSelectedQuest, old) end end
	elseif SelectQuestLogEntry then
		local index = LogIndex(id)
		if not index then return end
		local old = GetQuestLogSelection and GetQuestLogSelection()
		pcall(SelectQuestLogEntry, index)
		restore = function() if old and old > 0 then pcall(SelectQuestLogEntry, old) end end
	else
		return
	end
	local choices, fixed, money = {}, {}, 0
	local ok, n = pcall(GetNumQuestLogChoices, id)
	for i = 1, (ok and tonumber(n) or 0) do
		local ok2, name, texture, count = pcall(GetQuestLogChoiceInfo, i)
		local line = ok2 and ItemLine(name, texture, count)
		if line then choices[#choices + 1] = line end
	end
	ok, n = pcall(GetNumQuestLogRewards, id)
	for i = 1, (ok and tonumber(n) or 0) do
		local ok2, name, texture, count = pcall(GetQuestLogRewardInfo, i)
		local line = ok2 and ItemLine(name, texture, count)
		if line then fixed[#fixed + 1] = line end
	end
	if GetQuestLogRewardMoney then
		local ok2, m = pcall(GetQuestLogRewardMoney, id)
		money = ok2 and tonumber(m) or 0
	end
	-- The giver's words as the log shows them (used when Spoken has no text for the quest).
	local desc
	if GetQuestLogQuestText then
		local ok3, d = pcall(GetQuestLogQuestText, id)
		if ok3 and type(d) == "string" and d ~= "" then desc = d end
	end
	restore()
	return choices, fixed, money, desc
end

local function Rewards(id)
	local lines = {}
	local choices, fixed, money, logDesc = LogRewards(id)
	if choices and #choices > 0 then
		lines[#lines + 1] = (_G.REWARD_CHOICES or "You will be able to choose one of these rewards:")
		for _, l in ipairs(choices) do lines[#lines + 1] = "   " .. l end
	end
	local also = {}
	for _, l in ipairs(fixed or {}) do also[#also + 1] = "   " .. l end
	local xp = RewardXP(id, choices ~= nil)
	if xp then also[#also + 1] = "   Experience: " .. Number(xp) end
	if money and money > 0 then
		-- Gold / silver / copper with coin icons, as the log shows it (not a raw copper sum).
		local coins = (GetMoneyString and GetMoneyString(money)) or (GetCoinTextureString and GetCoinTextureString(money))
		if not coins or coins == "" then
			local parts = {}
			local g, s, c = math.floor(money / 10000), math.floor(money / 100) % 100, money % 100
			if g > 0 then parts[#parts + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
			if s > 0 then parts[#parts + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
			if c > 0 then parts[#parts + 1] = c .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
			coins = table.concat(parts, " ")
		end
		also[#also + 1] = "   " .. coins
	end
	if #also > 0 then
		local head = (#lines > 0) and (_G.REWARD_ITEMS or "You will also receive:")
			or (_G.REWARD_ITEMS_ONLY or "You will receive:")
		lines[#lines + 1] = head
		for _, l in ipairs(also) do lines[#lines + 1] = l end
	end
	if not choices then
		-- Same dark ink as the rest: the old pale brown washed out on the parchment.
		lines[#lines + 1] = " "
		lines[#lines + 1] = "Items and money: shown once the quest is in your log."
	end
	return table.concat(lines, "\n"), logDesc
end

local function Font(parent, template, r, g, b)
	local fs = parent:CreateFontString(nil, "OVERLAY", template)
	fs:SetWidth(TEXT_W)
	fs:SetJustifyH("LEFT")
	fs:SetJustifyV("TOP")
	fs:SetTextColor(r, g, b)
	fs:SetShadowColor(0, 0, 0, 0)
	return fs
end

local function MakeBox()
	box = CreateFrame("Frame", "QuestWowheadBox", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	box:SetSize(WIDTH, HEIGHT)
	box:SetPoint("TOP", UIParent, "TOP", 0, -120)
	box:SetFrameStrata("FULLSCREEN_DIALOG")
	box:SetToplevel(true)
	box:EnableMouse(true)
	box:SetMovable(true)
	box:SetClampedToScreen(true)
	box:RegisterForDrag("LeftButton")
	box:SetScript("OnDragStart", box.StartMoving)
	box:SetScript("OnDragStop", box.StopMovingOrSizing)
	if box.SetBackdrop then
		box:SetBackdrop({
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			edgeSize = 24,
			insets = { left = 6, right = 6, top = 6, bottom = 6 },
		})
	end
	local parchment = box:CreateTexture(nil, "BACKGROUND")
	parchment:SetPoint("TOPLEFT", 6, -6)
	parchment:SetPoint("BOTTOMRIGHT", -6, 6)
	parchment:SetTexture("Interface\\QuestFrame\\QuestBG")
	-- The paper fills only the top-left part of the file (about 58% x 65%,
	-- measured on the in-game screenshot): stretch just that part.
	parchment:SetTexCoord(0, 0.575, 0, 0.645)
	box.parchment = parchment

	local close = CreateFrame("Button", nil, box, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -3)

	-- The page: no scroll, the box grows to fit the text (Layout).
	local content = CreateFrame("Frame", nil, box)
	content:SetPoint("TOPLEFT", PAD_L, -PAD_T)
	content:SetSize(TEXT_W, 10)

	box.title = Font(content, "QuestTitleFont", TITLE_R, TITLE_G, TITLE_B)
	box.objectives = Font(content, "QuestFont", BODY_R, BODY_G, BODY_B)
	box.descHeader = Font(content, "QuestTitleFont", TITLE_R, TITLE_G, TITLE_B)
	box.descHeader:SetText(_G.QUEST_DESCRIPTION or "Description")
	box.desc = Font(content, "QuestFont", BODY_R, BODY_G, BODY_B)
	box.rewardsHeader = Font(content, "QuestTitleFont", TITLE_R, TITLE_G, TITLE_B)
	box.rewardsHeader:SetText(_G.QUEST_REWARDS or "Rewards")
	box.rewards = Font(content, "QuestFont", BODY_R, BODY_G, BODY_B)
	box.rewards:SetSpacing(3)
	box.content = content

	local hint = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hint:SetPoint("BOTTOMLEFT", 22, 44)
	hint:SetTextColor(BODY_R, BODY_G, BODY_B)
	hint:SetShadowColor(0, 0, 0, 0)
	hint:SetText("Wowhead  (Ctrl+C)")

	local edit = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
	edit:SetPoint("BOTTOMLEFT", 26, 16)
	edit:SetPoint("BOTTOMRIGHT", -20, 16)
	edit:SetHeight(24)
	edit:SetAutoFocus(false)
	edit:SetScript("OnEscapePressed", function() box:Hide() end)
	edit:SetScript("OnEnterPressed", function() box:Hide() end)
	-- Typing would change the link: put it back.
	edit:SetScript("OnTextChanged", function(self, user)
		if user and box.url and self:GetText() ~= box.url then
			self:SetText(box.url)
			self:HighlightText()
		end
	end)
	edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
	edit:SetScript("OnKeyUp", function(self, key)
		if key == "C" and IsControlKeyDown() then
			UIErrorsFrame:AddMessage("Link copied", 0.4, 1, 0.4)
		end
	end)
	box.edit = edit

	box:SetScript("OnHide", function() edit:ClearFocus() end)
	tinsert(UISpecialFrames, "QuestWowheadBox")
	box:Hide()
end

-- Look of the game's own quest log, read from its parts (nothing hardcoded):
-- font file, size and ink of each text, and the paper behind the details.
local function Like(fs, src, withColor)
	if not (fs and src and src.GetFont) then return end
	local ok, file, size, flags = pcall(src.GetFont, src)
	-- Size as given: scaling it by the map's scale made everything huge (in game).
	if ok and file and tonumber(size) and size > 0 then pcall(fs.SetFont, fs, file, size, flags or "") end
	if withColor and src.GetTextColor then
		local r, g, b = src:GetTextColor()
		-- White means the log has not drawn a quest yet (or it is the light text on the
		-- dark rewards band): unreadable on paper, so keep ours.
		if r and (r + g + b) < 1.5 then
			fs:SetTextColor(r, g, b)
			-- The log's headings look bold from their shadow: take it too.
			if src.GetShadowColor and src.GetShadowOffset then
				local sr, sg, sb, sa = src:GetShadowColor()
				local sx, sy = src:GetShadowOffset()
				if sr then fs:SetShadowColor(sr, sg, sb, sa or 1) end
				if sx then fs:SetShadowOffset(sx, sy) end
			end
		end
	end
end

local function BiggestTexture(frame, depth)
	local best, bestArea
	local function Scan(f, d)
		if not (f and f.GetRegions) then return end
		for _, r in ipairs({ f:GetRegions() }) do
			if r.GetObjectType and r:GetObjectType() == "Texture" and r:GetDrawLayer() == "BACKGROUND" then
				local a = (r:GetWidth() or 0) * (r:GetHeight() or 0)
				local tex = (r.GetAtlas and r:GetAtlas()) or r:GetTexture()
				if tex and a > (bestArea or 0) then best, bestArea = r, a end
			end
		end
		if d > 0 and f.GetChildren then
			for _, c in ipairs({ f:GetChildren() }) do Scan(c, d - 1) end
		end
	end
	Scan(frame, depth)
	return best
end

-- The "Description" heading the map's quest log really shows (its title uses the
-- same font): found by its text, since this client's log is not the QuestInfo one.
local function ShownHeading(frame, text, depth)
	if not (frame and frame.GetRegions) then return end
	for _, r in ipairs({ frame:GetRegions() }) do
		if r.GetObjectType and r:GetObjectType() == "FontString" and r:GetText() == text then return r end
	end
	if depth > 0 and frame.GetChildren then
		for _, c in ipairs({ frame:GetChildren() }) do
			local found = ShownHeading(c, text, depth - 1)
			if found then return found end
		end
	end
end

local function CopyLogLook()
	local rf = _G.QuestInfoRewardsFrame
	local dt = _G.QuestInfoDescriptionText
	local w = dt and dt.GetWidth and tonumber(dt:GetWidth())
	if w and w > 150 then box.textW = w end
	local details = _G.QuestMapFrame and _G.QuestMapFrame.DetailsFrame
	if details and not box.headSrc then
		box.headSrc = ShownHeading(details, _G.QUEST_DESCRIPTION or "Description", 8)
	end
	local head = box.headSrc or _G.QuestInfoDescriptionHeader
	Like(box.title, box.headSrc or _G.QuestInfoTitleHeader, true)
	Like(box.objectives, _G.QuestInfoObjectivesText, true)
	Like(box.descHeader, head, true)
	Like(box.desc, _G.QuestInfoDescriptionText, true)
	-- The log's "Rewards" is light text on a dark band: its font, but our paper's ink.
	Like(box.rewardsHeader, head, true)
	Like(box.rewards, (rf and rf.ItemReceiveText) or _G.QuestInfoItemReceiveText or _G.QuestInfoDescriptionText)
	if box.paperCopied then return end
	local src = details and BiggestTexture(details, 2)
	if not src then return end
	local atlas = src.GetAtlas and src:GetAtlas()
	if atlas then
		box.parchment:SetTexCoord(0, 1, 0, 1)
		box.parchment:SetAtlas(atlas)
	else
		box.parchment:SetTexture(src:GetTexture())
		box.parchment:SetTexCoord(src:GetTexCoord())
	end
	box.paperCopied = true
end

-- Title, objectives, "Description", description: one under the other.
local function Layout()
	local y = 0
	local w = box.textW or TEXT_W
	box.content:SetWidth(w)
	box:SetWidth(w + PAD_L + PAD_R)
	local function Place(fs, gap)
		if not fs:IsShown() then return end
		fs:SetWidth(w)
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", box.content, "TOPLEFT", 0, -y)
		y = y + fs:GetStringHeight() + (gap or 0)
	end
	Place(box.title, 10)
	Place(box.objectives, 16)
	Place(box.descHeader, 8)
	Place(box.desc, 16)
	Place(box.rewardsHeader, 8)
	Place(box.rewards, 4)
	box.content:SetHeight(math.max(10, y))
	-- Exactly as tall as the text (never taller than the screen).
	box:SetHeight(math.min(y + PAD_T + PAD_B, UIParent:GetHeight() * UIParent:GetEffectiveScale() / box:GetEffectiveScale() - 20))
end

local function Show(id)
	if not box then MakeBox() end
	local name = UA(id, "t") or QuestName(id)
	local level = tonumber(Query(id, "questLevel"))
	box.url = URL .. id
	box.title:SetText(((level and level > 0) and ("[" .. level .. "] ") or "") .. (name or "Quest"))

	local objectives = Objectives(id)
	box.objectives:SetText(objectives or "")
	box.objectives:SetShown(objectives ~= nil)

	local rewards, logDesc = Rewards(id)
	box.desc:SetText(Description(id) or (logDesc and Fill(logDesc)) or "No description.")

	box.rewards:SetText(rewards)
	box.rewards:SetShown(rewards ~= "")
	box.rewardsHeader:SetShown(rewards ~= "")

	pcall(CopyLogLook)
	box:Show()
	box:Raise()
	Layout()
	-- Lines with item / coin icons get their real height a frame later: fit again,
	-- or the last reward line ran over the Wowhead label.
	if C_Timer and C_Timer.After then C_Timer.After(0, function() if box:IsShown() then Layout() end end) end
	box.edit:SetText(box.url)
	box.edit:SetFocus()
	box.edit:SetCursorPosition(0)
	box.edit:HighlightText()
end

-- The "Quests for you" table opens this page when a quest in its list is clicked.
_G.QuestKillXP_ShowQuest = Show
-- The quest's Ukrainian title (UALL's, while UALL Forever is on), or nil: Spoken_Order's quest tab.
_G.QuestKillXP_QuestTitleUA = function(id) return UA(tonumber(id), "t") end

-- ------------------------------------------------------------ link only
-- A "Wowhead" button right of the quest's title on the game's quest pages
-- (the quest log's details and the quest giver's dialog; their text is
-- already there): it opens a small box with just the link, selected.
local linkBox
local function MakeLinkBox()
	linkBox = CreateFrame("Frame", "QuestWowheadLinkBox", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	linkBox:SetSize(380, 74)
	linkBox:SetPoint("TOP", UIParent, "TOP", 0, -140)
	linkBox:SetFrameStrata("FULLSCREEN_DIALOG")
	linkBox:SetToplevel(true)
	linkBox:EnableMouse(true)
	linkBox:SetMovable(true)
	linkBox:SetClampedToScreen(true)
	linkBox:RegisterForDrag("LeftButton")
	linkBox:SetScript("OnDragStart", linkBox.StartMoving)
	linkBox:SetScript("OnDragStop", linkBox.StopMovingOrSizing)
	if linkBox.SetBackdrop then
		linkBox:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true, tileSize = 32, edgeSize = 24,
			insets = { left = 6, right = 6, top = 6, bottom = 6 },
		})
	end
	linkBox.title = linkBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	linkBox.title:SetPoint("TOPLEFT", 16, -14)
	linkBox.title:SetPoint("TOPRIGHT", -34, -14)
	linkBox.title:SetJustifyH("LEFT")
	linkBox.title:SetWordWrap(false)
	local close = CreateFrame("Button", nil, linkBox, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)
	local edit = CreateFrame("EditBox", nil, linkBox, "InputBoxTemplate")
	edit:SetPoint("BOTTOMLEFT", 22, 14)
	edit:SetPoint("BOTTOMRIGHT", -16, 14)
	edit:SetHeight(24)
	edit:SetAutoFocus(false)
	edit:SetScript("OnEscapePressed", function() linkBox:Hide() end)
	edit:SetScript("OnEnterPressed", function() linkBox:Hide() end)
	edit:SetScript("OnTextChanged", function(self, user)
		if user and linkBox.url and self:GetText() ~= linkBox.url then
			self:SetText(linkBox.url)
			self:HighlightText()
		end
	end)
	edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
	edit:SetScript("OnKeyUp", function(self, key)
		if key == "C" and IsControlKeyDown() then
			UIErrorsFrame:AddMessage("Link copied", 0.4, 1, 0.4)
		end
	end)
	linkBox.edit = edit
	linkBox:SetScript("OnHide", function() edit:ClearFocus() end)
	tinsert(UISpecialFrames, "QuestWowheadLinkBox")
	linkBox:Hide()
end

local function ShowLink(id)
	if not linkBox then MakeLinkBox() end
	linkBox.url = URL .. id
	linkBox.title:SetText((QuestName(id) or "Quest") .. "  |cff999999Ctrl+C|r")
	linkBox:Show()
	linkBox:Raise()
	linkBox.edit:SetText(linkBox.url)
	linkBox.edit:SetFocus()
	linkBox.edit:SetCursorPosition(0)
	linkBox.edit:HighlightText()
end

local function SelectedQuest()
	if C_QuestLog and C_QuestLog.GetSelectedQuest then
		local ok, q = pcall(C_QuestLog.GetSelectedQuest)
		if ok and tonumber(q) and q > 0 then return q end
	end
	if GetQuestLogSelection and GetQuestLogTitle then
		local okS, index = pcall(GetQuestLogSelection)
		if okS and tonumber(index) and index > 0 then
			local ok, _, _, _, _, _, _, _, q = pcall(GetQuestLogTitle, index)
			if ok and tonumber(q) and q > 0 then return q end
		end
	end
end

local titleButtons = {}
-- After QuestInfo_Display(template, parent): the button by the title, when
-- the title was laid out in `parent`.
local function TitleButton(template, parent)
	local title = _G.QuestInfoTitleHeader
	if type(template) ~= "table" or not (title and parent and title.GetParent) or title:GetParent() ~= parent then return end
	local id
	if template.questLog then
		id = SelectedQuest()
	elseif GetQuestID then
		local ok, q = pcall(GetQuestID)
		id = ok and tonumber(q) or nil
	end
	local b = titleButtons[parent]
	if not b then
		b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		b:SetSize(70, 18)
		b:SetText("Wowhead")
		local fs = b:GetFontString()
		if fs then fs:SetFontObject("GameFontNormalSmall") end
		b:SetScript("OnClick", function(self) if self.quest then ShowLink(self.quest) end end)
		titleButtons[parent] = b
	end
	b.quest = id
	if not id or id <= 0 then b:Hide() return end
	-- Right after the title's text (kept inside the title's width).
	local width = title:GetWidth() or 0
	local x = math.min((title:GetStringWidth() or 0) + 8, math.max(0, width - 70))
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", title, "TOPLEFT", x, 1)
	b:Show()
end

-- Map before Questie's own click handler runs: Questie's plain click on a world-map icon
-- only zooms the map to the icon's zone when another map is shown.
local function OnIconPreClick(self)
	self.qkxMapBefore = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID() or nil
end

-- Quest page on a Questie quest icon (a quest not taken yet included):
-- Ctrl-click anywhere, or a plain click when Questie would not use it
-- (the icon's zone is already on the world map, or the minimap icon).
local function OnIconClick(self, button)
	if button ~= "LeftButton" then return end
	local data = self.data
	if type(data) ~= "table" then return end
	local quest = type(data.QuestData) == "table" and data.QuestData
	local id = tonumber((quest and quest.Id) or (quest and data.Id))
	if not (id and id > 0) then return end
	if IsControlKeyDown() then Show(id) return end
	if IsModifierKeyDown() then return end
	if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
	if self.miniMapIcon or not self.UiMapID or self.qkxMapBefore == self.UiMapID then Show(id) end
end

local hooked = {}
local function Hook(frame)
	if frame and not hooked[frame] and frame.HookScript then
		hooked[frame] = true
		frame:HookScript("PreClick", OnIconPreClick)
		frame:HookScript("OnClick", OnIconClick)
	end
end

-- Icons Questie made before this file ran, then every new one.
local function HookAll()
	local i = 1
	while _G["QuestieFrame" .. i] do
		Hook(_G["QuestieFrame" .. i])
		i = i + 1
	end
end

local L = _G.QuestieLoader
local QF = L and L._modules and L._modules.QuestieFrame
if QF and type(QF.CreateIconFrame) == "function" then
	local create = QF.CreateIconFrame
	QF.CreateIconFrame = function(...)
		local frame = create(...)
		Hook(frame)
		return frame
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
	HookAll()
	if hooksecurefunc and _G.QuestInfo_Display then
		hooksecurefunc("QuestInfo_Display", function(template, parent) pcall(TitleButton, template, parent) end)
	end
	-- In case icons are made some other way: check again whenever the map opens.
	if WorldMapFrame then WorldMapFrame:HookScript("OnShow", HookAll) end
end)
