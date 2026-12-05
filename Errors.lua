-- Loaded first. Any Lua error from this addon's files (a file that fails to load included)
-- is also printed in chat, red, once each: the game's error popups are off here, so a broken
-- load was invisible (user: the minimap icon just vanished). Kept in QuestKillXPDB.lastErrors.
local errors = {}
local prev = geterrorhandler and geterrorhandler()

local function Say(s)
	if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4040Addon error:|r " .. s) end
end

if seterrorhandler then
	seterrorhandler(function(msg, ...)
		local s = tostring(msg)
		-- Our other local addons too (Spoken_Order's "+" vanished with no sign why).
		local ours = s:find("JohnDezzerAdventurerAssistant", 1, true) or s:find("QuestKillXP", 1, true) or s:find("Spoken_Order", 1, true)
			or s:find("Spoken_ukUA_LoreForever", 1, true) or s:find("LoreCard_ukUA", 1, true)
		if ours and not errors[s] then
			errors[s] = true
			errors[#errors + 1] = s
			pcall(Say, s)
		end
		if prev then return prev(msg, ...) end
	end)
end

-- Errors from loading time printed again once the chat is surely up, and saved.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		for _, s in ipairs(errors) do Say(s) end
	elseif type(QuestKillXPDB) == "table" then
		QuestKillXPDB.lastErrors = #errors > 0 and { unpack(errors, 1, math.min(#errors, 10)) } or nil
	end
end)

-- The other files report their own login steps here.
function QuestKillXP_ReportError(step, err)
	local s = tostring(step) .. ": " .. tostring(err)
	if errors[s] then return end
	errors[s] = true
	errors[#errors + 1] = s
	Say(s)
end
