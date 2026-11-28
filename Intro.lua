-- Quest Kill XP: the first-run tour. Once per account (QuestKillXPGlobal),
-- a few seconds after login, out of combat: the screen is dimmed around one
-- part of the addon at a time, a card beside it says what it does, an arrow
-- points at it. Back / Next / Skip. Settings has "Show intro again".
-- Its own file: the main one is near Lua's 200-locals limit.
local _, ns = ...

local PAD = 6                         -- room around the lit part
local CARD_W = 320
local LINE = { 0.6, 0.45, 0.15, 0.9 }  -- as the addon's tables, a bit stronger

local tour                            -- the overlay and its parts, made on first use
local cur                             -- the step shown (nil: no tour)
local openedZones                     -- the tour opened "Quests for you"

local function Visible(f)
	if f and f.IsVisible and f:IsVisible() and f:GetLeft() and f:GetTop() then return f end
end

local function MinimapButton()
	local LS = _G.LibStub
	local dbi = LS and LS("LibDBIcon-1.0", true)
	local b = dbi and dbi.GetMinimapButton and dbi:GetMinimapButton("QuestKillXPZones")
	return b or _G.LibDBIcon10_QuestKillXPZones or _G.QuestKillXPMinimapButton
end

local function CloseZones()
	if openedZones and ns.ShowZones then ns.ShowZones(false) end
	openedZones = nil
end

-- The steps. target: the frame to light (none, or not on screen: the card in
-- the middle). enter / leave: run when the step opens / is left.
local STEPS = {
	{ title = "Quest Kill XP",
	  text = "A short tour of what the addon does.\nNext to go on, Skip to close it." },
	{ title = "XP bar",
	  target = function() return Visible(_G.QuestKillXPBar) end,
	  text = "Purple: this level's XP. Orange: the part from kills. Blue: rested.\n"
		.. "Green: XP of ready quests. Yellow: XP of tracked quests not done yet.\n"
		.. "Hover: XP by level and zone. Click: every zone and level." },
	{ title = "Quests for you",
	  target = function() return Visible(MinimapButton()) end,
	  text = "Zones and dungeons with quests in your level range.\nClick this button to open the list." },
	{ title = "Quests for you",
	  enter = function() if ns.ShowZones and not Visible(_G.QuestKillXPZones) then openedZones = ns.ShowZones(true) end end,
	  leave = CloseZones,
	  target = function() return Visible(_G.QuestKillXPZones) end,
	  text = "Click a zone: its quests. Click a quest: details, rewards, Wowhead link.\n"
		.. "Right-click a zone: the map. Cogwheel: levels below and above yours.\n"
		.. "Untick a row to dim it." },
	{ title = "Quest details on the map",
	  text = "Open the world map and click a Questie quest icon, even for a quest you haven't taken: "
		.. "objectives, description, rewards, Wowhead link.\n"
		.. "The quest log has a Wowhead button next to the quest title." },
	{ title = "Quest tracker",
	  target = function() return Visible(_G.ObjectiveTrackerFrame) end,
	  text = "XP of every tracked quest, and the totals under the list.\n"
		.. "Unfinished quests on top, lowest level first. Ready quests below, dimmed." },
	{ title = "Mobs and /way",
	  text = "Mob tooltips: kills for the quest so far, kills still needed, and their XP.\n"
		.. "/way 57 55 puts a star on the map and an arrow that leads you there." },
	{ title = "That's it",
	  text = "Settings: Esc > Options > AddOns > Quest Kill XP.\nThis tour can be shown again from there." },
}

local function Done(seen)
	if seen then
		QuestKillXPGlobal = type(QuestKillXPGlobal) == "table" and QuestKillXPGlobal or {}
		QuestKillXPGlobal.introDone = true
	end
	local s = cur and STEPS[cur]
	if s and s.leave then pcall(s.leave) end
	cur = nil
	if tour then tour:Hide() end
end

-- The lit part's rectangle on UIParent's scale, padded; nil when none.
local function Rect(f)
	if not f then return end
	local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local l, r, t, b = f:GetLeft() * k, f:GetRight() * k, f:GetTop() * k, f:GetBottom() * k
	return l - PAD, b - PAD, r + PAD, t + PAD
end

local function Layout()
	local s = cur and STEPS[cur]
	if not s then return end
	local f = s.target and s.target()
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local l, b, r, t = Rect(f)
	local d = tour.dims
	for _, x in ipairs(d) do x:ClearAllPoints() end
	local hl = tour.lit
	if not l then
		-- Nothing to light: the whole screen dimmed, the card in the middle.
		d[1]:SetAllPoints(tour)
		for i = 2, 4 do d[i]:Hide() end
		d[1]:Show()
		for _, e in ipairs(hl) do e:Hide() end
		tour.arrow:Hide()
		tour.card:ClearAllPoints()
		tour.card:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
		return
	end
	l, b = math.max(0, l), math.max(0, b)
	r, t = math.min(W, r), math.min(H, t)
	-- Dimmed all around the lit part: above, below, left, right.
	d[1]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", 0, t)
	d[1]:SetPoint("TOPRIGHT", tour, "TOPRIGHT", 0, 0)
	d[2]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", 0, 0)
	d[2]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", W, b)
	d[3]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", 0, b)
	d[3]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", l, t)
	d[4]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", r, b)
	d[4]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", W, t)
	for _, x in ipairs(d) do x:Show() end
	-- A gold frame around it.
	hl[1]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", l, t - 2)
	hl[1]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", r, t)
	hl[2]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", l, b)
	hl[2]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", r, b + 2)
	hl[3]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", l, b)
	hl[3]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", l + 2, t)
	hl[4]:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT", r - 2, b)
	hl[4]:SetPoint("TOPRIGHT", tour, "BOTTOMLEFT", r, t)
	for _, e in ipairs(hl) do e:Show() end
	-- The card above the lit part when it is low on the screen, else below;
	-- the arrow between them, pointing at it.
	local card, arrow = tour.card, tour.arrow
	local ch = card:GetHeight() or 120
	local cx = math.max(CARD_W / 2 + 10, math.min(W - CARD_W / 2 - 10, (l + r) / 2))
	card:ClearAllPoints()
	arrow:ClearAllPoints()
	local ax = math.max(l + 12, math.min(r - 12, (l + r) / 2))
	if (t + b) / 2 < H / 2 then
		local y = math.min(H - ch - 10, t + 48)
		card:SetPoint("BOTTOM", tour, "BOTTOMLEFT", cx, y)
		arrow:SetPoint("BOTTOM", tour, "BOTTOMLEFT", ax, t + 4)
		arrow:SetRotation(math.pi)          -- pointing down
	else
		local y = math.max(ch + 10, b - 48)
		card:SetPoint("TOP", tour, "BOTTOMLEFT", cx, y)
		arrow:SetPoint("TOP", tour, "BOTTOMLEFT", ax, b - 4)
		arrow:SetRotation(0)                -- pointing up
	end
	arrow:Show()
end

local Show

local function MakeTour()
	tour = CreateFrame("Frame", "QuestKillXPIntro", UIParent)
	tour:SetAllPoints(UIParent)
	tour:SetFrameStrata("FULLSCREEN_DIALOG")
	tour.dims = {}
	for i = 1, 4 do
		-- Frames, not textures: they catch clicks outside the lit part.
		local f = CreateFrame("Frame", nil, tour)
		f:EnableMouse(true)
		local tx = f:CreateTexture(nil, "BACKGROUND")
		tx:SetAllPoints(f)
		tx:SetColorTexture(0, 0, 0, 0.55)
		tour.dims[i] = f
	end
	-- The gold frame and the arrow on a layer above the dimming (a frame's own
	-- textures draw under its child frames).
	local top = CreateFrame("Frame", nil, tour)
	top:SetAllPoints(tour)
	top:SetFrameLevel(tour:GetFrameLevel() + 5)
	tour.lit = {}
	for i = 1, 4 do
		local tx = top:CreateTexture(nil, "OVERLAY")
		tx:SetColorTexture(1, 0.82, 0, 1)
		tour.lit[i] = tx
	end
	local arrow = top:CreateTexture(nil, "OVERLAY")
	arrow:SetSize(36, 36)
	arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
	arrow:SetVertexColor(1, 0.82, 0)
	tour.arrow = arrow

	local card = CreateFrame("Frame", nil, tour, BackdropTemplateMixin and "BackdropTemplate" or nil)
	card:SetWidth(CARD_W)
	card:SetFrameLevel(tour:GetFrameLevel() + 10)
	card:EnableMouse(true)
	if card.SetBackdrop then
		card:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		card:SetBackdropColor(0, 0, 0, 0.92)
		card:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
	end
	local head = card:CreateTexture(nil, "BORDER")
	head:SetPoint("TOPLEFT", 4, -4)
	head:SetPoint("TOPRIGHT", -4, -4)
	head:SetHeight(20)
	head:SetColorTexture(0.45, 0.32, 0.08, 0.85)
	card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	card.title:SetPoint("LEFT", head, "LEFT", 8, 0)
	card.count = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	card.count:SetPoint("RIGHT", head, "RIGHT", -8, 0)
	card.count:SetTextColor(0.9, 0.8, 0.5)
	card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	card.text:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 6, -10)
	card.text:SetWidth(CARD_W - 28)
	card.text:SetJustifyH("LEFT")
	card.text:SetSpacing(3)
	local line = card:CreateTexture(nil, "BORDER")
	line:SetColorTexture(unpack(LINE))
	line:SetHeight(1)
	card.line = line
	local function Btn(text, onClick)
		local b = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
		b:SetSize(70, 22)
		b:SetText(text)
		b:SetScript("OnClick", onClick)
		return b
	end
	card.skip = Btn("Skip", function() Done(true) end)
	card.back = Btn("Back", function() Show(cur - 1, -1) end)
	card.next = Btn("Next", function()
		if cur >= #STEPS then Done(true) else Show(cur + 1, 1) end
	end)
	card.next:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 10)
	card.back:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
	card.skip:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 10, 10)
	line:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 6, 40)
	line:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -6, 40)
	tour.card = card

	-- Follows the lit part (a window may move), and the gold frame pulses.
	local wait, clock = 0, 0
	tour:SetScript("OnUpdate", function(_, elapsed)
		clock = clock + elapsed
		local a = 0.55 + 0.45 * math.abs(math.sin(clock * 2.5))
		for _, e in ipairs(tour.lit) do e:SetAlpha(a) end
		tour.arrow:SetAlpha(a)
		wait = wait - elapsed
		if wait <= 0 then
			wait = 0.25
			Layout()
		end
	end)
	tour:Hide()
end

-- Step i; dir: +1 / -1 skips a step whose part is not there in that direction.
Show = function(i, dir)
	if not tour then MakeTour() end
	local old = cur and STEPS[cur]
	if old and old.leave and cur ~= i then pcall(old.leave) end
	dir = dir or 1
	while STEPS[i] do
		local s = STEPS[i]
		if s.enter then pcall(s.enter) end
		if not s.target or s.target() then break end
		if s.leave then pcall(s.leave) end
		i = i + dir
	end
	if not STEPS[i] then
		if dir < 0 then return Show(1, 1) end
		return Done(true)
	end
	cur = i
	local s = STEPS[i]
	local card = tour.card
	card.title:SetText(s.title)
	card.count:SetText(i .. " / " .. #STEPS)
	card.text:SetText(s.text)
	card.back:SetEnabled(i > 1)
	card.next:SetText(i == #STEPS and "Done" or "Next")
	card:SetHeight(20 + 10 + (card.text:GetStringHeight() or 40) + 16 + 40)
	tour:Show()
	Layout()
end

local function Start()
	if InCombatLockdown and InCombatLockdown() then return end
	Show(1, 1)
end

-- ------------------------------------------------------------ for QuestKillXP.lua
ns.StartIntro = Start

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
local pausedAt
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		QuestKillXPGlobal = type(QuestKillXPGlobal) == "table" and QuestKillXPGlobal or {}
		if not QuestKillXPGlobal.introDone then
			-- After the addon's own parts are placed (the XP bar at +2 s).
			C_Timer.After(6, function() if not cur then Start() end end)
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- A fight: out of the way, back where it was afterwards.
		if cur and tour and tour:IsShown() then
			pausedAt = cur
			local s = STEPS[cur]
			if s and s.leave then pcall(s.leave) end
			tour:Hide()
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pausedAt then
			local i = pausedAt
			pausedAt = nil
			cur = nil
			Show(i, 1)
		end
	end
end)
