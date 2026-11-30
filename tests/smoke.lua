--[[
Smoke test with a mocked WoW API (Lua 5.1). Run from the repository root:
    lua5.1 tests/smoke.lua
Loads every file from the TOC in order, fires the login events and runs the slash commands.
This catches runtime errors (nil calls, wrong fields) - it does NOT prove anything works or
looks right in the real client.
]]

local failures = 0
local function check(name, cond, detail)
	print((cond and "  ok   " or "  FAIL ") .. name .. ((not cond and detail) and ("  -> " .. tostring(detail)) or ""))
	if not cond then failures = failures + 1 end
end

-------------------------------------------------------------------------------
-- Generic frame mock: unknown methods are no-ops, the important ones are recorded.
-------------------------------------------------------------------------------

local eventFrames = {}
local Frame = {}

local function newFrame(kind, name)
	local f = { __kind = kind, __shown = true, __scripts = {}, __events = {} }
	setmetatable(f, Frame)
	if name then _G[name] = f end
	return f
end

Frame.__index = function(_, key)
	if type(key) ~= "string" or key:sub(1, 2) == "__" then return nil end
	if key == "SetScript" then return function(s, n, fn) s.__scripts[n] = fn end end
	if key == "GetScript" then return function(s, n) return s.__scripts[n] end end
	if key == "RegisterEvent" then
		return function(s, e) s.__events[e] = true eventFrames[s] = true end
	end
	if key == "UnregisterEvent" then return function(s, e) s.__events[e] = nil end end
	if key == "Show" then return function(s) s.__shown = true end end
	if key == "Hide" then return function(s) s.__shown = false end end
	if key == "IsShown" then return function(s) return s.__shown end end
	if key == "SetFont" then return function(s, path, size) s.__font = { path, size } return true end end
	if key == "CreateTexture" or key == "CreateFontString" or key == "CreateAnimationGroup" then
		return function(s) local c = newFrame(key) c.__parent = s return c end
	end
	if key == "SetText" then return function(s, t) s.__text = t end end
	if key == "GetText" then return function(s) return s.__text end end
	if key == "SetHeight" then return function(s, h) s.__h = h end end
	if key == "GetHeight" then return function(s) return s.__h or 20 end end
	if key == "SetWidth" then return function(s, w) s.__w = w end end
	if key == "GetWidth" then return function(s) return s.__w or 100 end end
	if key == "SetSize" then return function(s, w, h) s.__w, s.__h = w, h end end
	if key == "GetStringWidth" then return function(s) return #(s.__text or "") * 6 end end
	if key == "GetStringHeight" then return function() return 14 end end
	if key == "SetShown" then return function(s, v) s.__shown = v and true or false end end
	if key == "EnableMouse" then return function(s, v) s.__mouse = v or nil end end
	if key == "SetAlpha" then return function(s, a) s.__alpha = a end end
	if key == "GetAlpha" then return function(s) return s.__alpha or 1 end end
	if key == "SetChecked" then return function(s, v) s.__checked = v end end
	if key == "GetChecked" then return function(s) return s.__checked end end
	if key == "GetVerticalScrollRange" then return function() return 0 end end
	if key == "GetVerticalScroll" then return function() return 0 end end
	if key == "SetFrameLevel" then return function(s, l) s.__level = l end end
	if key == "GetFrameLevel" then return function(s) return s.__level or 1 end end
	if key == "GetLeft" then return function(s) return s.__left or 100 end end
	if key == "GetTop" then return function(s) return s.__top or 900 end end
	if key == "GetEffectiveScale" then return function() return 1 end end
	if key == "GetPoint" then return function() return "CENTER", nil, "CENTER", 12, 34 end end
	if key == "HookScript" then
		return function(s, n, fn)
			local old = s.__scripts[n]
			s.__scripts[n] = old and function(...) old(...) fn(...) end or fn
		end
	end
	if key == "GetFont" then
		return function(s)
			local f = rawget(s, "__font")
			if f then return f[1], f[2], "" end
			return "Fonts\\FRIZQT__.TTF", 12, ""
		end
	end
	return function() return nil end
end

_G.CreateFrame = function(kind, name)
	-- our own tooltip records its lines like the GameTooltip mock
	if name == "RunRecapTooltip" then return _G.RunRecapTooltipMock end
	return newFrame(kind, name)
end
_G.CreateFont = function(name) return newFrame("Font", name) end
_G.GameFontHighlightSmall = newFrame("Font")
_G.GameFontNormal = newFrame("Font")
_G.UIParent = newFrame("Frame")
local tip = { lines = {} }
_G.GameTooltip = setmetatable({}, { __index = function(_, k)
	if k == "SetOwner" or k == "ClearLines" then return function() tip.lines = {} end end
	if k == "SetText" or k == "AddLine" then return function(_, t) tip.lines[#tip.lines + 1] = tostring(t) end end
	if k == "AddDoubleLine" then return function(_, a, b) tip.lines[#tip.lines + 1] = tostring(a) .. " | " .. tostring(b) end end
	if k == "SetHyperlink" then return function(_, l) tip.lines[#tip.lines + 1] = "LINK " .. tostring(l) end end
	if k == "Show" then return function() tip.shown = true end end
	if k == "Hide" then return function() tip.shown = false end end
	return function() end
end })
_G.RunRecapTooltipMock = setmetatable({ own = true, CreateTexture = function() return newFrame("Texture") end },
	{ __index = getmetatable(_G.GameTooltip).__index })
local function tipHas(text)
	for _, l in ipairs(tip.lines) do if l:find(text, 1, true) then return true end end
	return false
end
local clock = 5000
_G.time = function() return clock end
local shiftDown, combat = false, false
_G.IsShiftKeyDown = function() return shiftDown end
_G.InCombatLockdown = function() return combat end
_G.RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41, colorStr = "fffff569" } }
local unitNames = { player = "Ibona Hexfang", party1 = "Tarosh Dolchhieb" }
local deadUnits = {}
_G.UnitName = function(u) return unitNames[u] end
_G.UnitExists = function(u) return unitNames[u] ~= nil end
_G.UnitClass = function(u) if unitNames[u] then return "X", u == "player" and "WARLOCK" or "ROGUE" end end
_G.UnitIsDeadOrGhost = function(u) return deadUnits[u] or false end
_G.UnitGUID = function() return "Creature-0-6939-389-4711-11318-0000ABC" end
_G.GetPlayerInfoByGUID = function() return "Schurke", "ROGUE" end
_G.GetLootRollItemLink = function() return "|cnIQ3:|Hitem:272999::::::::13:1490::1:::::::|h[Barbarische Armbrust]|h|r" end
_G.GetItemIcon = function() return 134400 end

local chat = {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) chat[#chat + 1] = msg end }
_G.GetLocale = function() return "deDE" end
_G.GetBuildInfo = function() return "1.60.1", "70707", "Nov 4 2026", 16001 end
_G.SlashCmdList = {}
_G.unpack = _G.unpack or table.unpack
_G.strmatch = string.match
_G.strsplit = function(sep, str)
	local out = {}
	for part in (str .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
	return unpack(out)
end
_G.GetTime = function() return 1234.5 end
_G.GetInstanceInfo = function() return "The Deadmines", "party", 1, "Normal", 5, 0, false, 36 end
_G.GetNumLootItems = function() return 2 end
_G.GetLootSlotLink = function(slot) return slot == 1 and "|cff0070dd|Hitem:5191::::::::|h[Cruel Barb]|h|r" or nil end
_G.GetLootSourceInfo = function(slot) return "Creature-0-1-36-4-647-0000ABC", 1 end
local cleu = {}
_G.CombatLogGetCurrentEventInfo = function() return unpack(cleu) end
local played = {}
_G.PlaySound = function(id) played[#played + 1] = id return id ~= 17316 end
_G.C_Timer = { After = function(_, fn) fn() end }
_G.LOOT_ITEM = "%s receives loot: %s."

-------------------------------------------------------------------------------
-- Load the addon in TOC order
-------------------------------------------------------------------------------

local ns = {}
local loaded = 0
for line in io.lines("RunRecap.toc") do
	local file = line:match("^([%w_\\/]+%.lua)%s*$")
	if file then
		local path = file:gsub("\\", "/")
		local chunk, err = loadfile(path)
		check("load " .. path, chunk ~= nil, err)
		if chunk then
			local ok, runErr = pcall(chunk, "RunRecap", ns)
			check("run " .. path, ok, runErr)
			loaded = loaded + 1
		end
	end
end

-- Every .lua file in the addon folders must be listed in the TOC (catches forgotten entries).
do
	local listed = {}
	for line in io.lines("RunRecap.toc") do
		local file = line:match("^([%w_\\/]+%.lua)%s*$")
		if file then listed[(file:gsub("\\", "/"))] = true end
	end
	local missing = {}
	local p = io.popen('find . -name "*.lua" -not -path "./tests/*" -not -path "./.git/*" -not -path "./Libs/*" -not -name ".luacheckrc"')
	if p then
		for path in p:lines() do
			path = path:gsub("^%./", "")
			if not listed[path] then missing[#missing + 1] = path end
		end
		p:close()
	end
	check("every addon .lua file is in the TOC", #missing == 0, table.concat(missing, ", "))
end

local function fire(event, ...)
	for f in pairs(eventFrames) do
		if f.__events[event] and f.__scripts.OnEvent then f.__scripts.OnEvent(f, event, ...) end
	end
end

print("Events")
local ok, err = pcall(fire, "ADDON_LOADED", "SomeOtherAddon")
check("ADDON_LOADED of another addon is ignored", ok and _G.RunRecapDB == nil, err)
ok, err = pcall(fire, "ADDON_LOADED", "RunRecap")
check("ADDON_LOADED creates the saved variables", ok and type(_G.RunRecapDB) == "table" and ns.db == _G.RunRecapDB, err)

print("Version")
do
	local tocVersion
	for line in io.lines("RunRecap.toc") do tocVersion = tocVersion or line:match("^## Version:%s*(%S+)") end
	check("TOC version matches ns.VERSION", tocVersion == ns.VERSION, tostring(tocVersion) .. " vs " .. tostring(ns.VERSION))
end

print("Slash command")
check("/recap is registered", _G.SLASH_RUNRECAP1 == "/recap" and type(SlashCmdList.RUNRECAP) == "function")
for _, cmd in ipairs({ "", "help", "debug", "debug", "  HELP  " }) do
	chat = {}
	ok, err = pcall(SlashCmdList.RUNRECAP, cmd)
	check(("/recap %q runs and prints"):format(cmd), ok and #chat > 0, err)
end
check("/recap debug toggles twice back to off", ns.db.debug == false)

print("Probe")
do
	local P = ns.Probe
	check("GUID shortened to NPC ID", P.ShortGUID("Creature-0-1-36-4-647-0000ABC") == "Creature npc=647")
	chat = {}
	ok, err = pcall(SlashCmdList.RUNRECAP, "probe")
	check("/recap probe starts recording", ok and ns.db.probeActive == true and #ns.db.probe > 5, err)
	local function has(pattern)
		for _, line in ipairs(ns.db.probe) do if line:find(pattern) then return true end end
		return false
	end
	check("start snapshot: client, API list, global strings, instance", has("START | client 1.60.1") and has("GetLootSourceInfo=yes")
		and has('LOOT_ITEM = "%%s receives loot') and has("LOOT_ROLL_WON = MISSING") and has('"The Deadmines"'))
	ok, err = pcall(fire, "ENCOUNTER_END", 1144, "Edwin VanCleef", 1, 5, 1)
	check("ENCOUNTER_END recorded with instance info", ok and has('ENCOUNTER_END | 1144, "Edwin VanCleef", 1, 5, 1 | instance: "The Deadmines"'), err)
	ok, err = pcall(fire, "LOOT_OPENED")
	check("loot window: slot link and source NPC", ok and has("LOOT_SLOT | 1 .*Cruel Barb.*<%- Creature npc=647 x1")
		and has("LOOT_SLOT | 2 %(money/no link%)"), err)
	ok, err = pcall(fire, "CHAT_MSG_LOOT", "Kesh receives loot: [Cruel Barb].")
	check("CHAT_MSG_LOOT recorded", ok and has("CHAT_MSG_LOOT | \"Kesh receives loot"), err)
	cleu = { 1, "UNIT_DIED", false, nil, nil, 0, 0, "Player-1-ABC", "Mirela", 1297 }
	ok, err = pcall(fire, "COMBAT_LOG_EVENT_UNFILTERED")
	cleu = { 1, "SPELL_DAMAGE", false, nil, nil, 0, 0, "Player-1-ABC", "Mirela", 1297 }
	pcall(fire, "COMBAT_LOG_EVENT_UNFILTERED")
	check("combat log: deaths recorded, other events ignored", ok and has('CLEU | "UNIT_DIED", "Mirela", "Player"')
		and not has("SPELL_DAMAGE"), err)
	ns.Probe.Resume()
	check("resume after /reload keeps recording", has("RESUME"))
	played = {}
	ok, err = pcall(SlashCmdList.RUNRECAP, "sounds")
	check("/recap sounds plays every candidate", ok and #played == #P.SOUNDS, err)
	check("... and reports missing sounds", has("SOUND | 17316 missing") and has("SOUND | 888 plays"))
	played = {}
	ok, err = pcall(SlashCmdList.RUNRECAP, "sound 878")
	check("/recap sound 878 plays that ID", ok and played[1] == 878, err)
	ok, err = pcall(SlashCmdList.RUNRECAP, "probe")
	check("/recap probe again stops", ok and ns.db.probeActive == false and has("STOP"), err)
	local n = #ns.db.probe
	pcall(fire, "CHAT_MSG_LOOT", "after stop")
	check("nothing recorded after stop", #ns.db.probe == n)
	pcall(SlashCmdList.RUNRECAP, "probe clear")
	check("/recap probe clear empties the log", #ns.db.probe == 0)
end

print("Fonts")
do
	local F = ns.Fonts
	local h, t = F.Heading(16), F.Text(12)
	check("heading and text font objects are created", h and t and h ~= t)
	check("font objects are cached", F.Heading(16) == h)
	check("headings and text use the game font (native look)", F.PathFor("heading") == "Fonts\\FRIZQT__.TTF" and F.PathFor("text") == "Fonts\\FRIZQT__.TTF")
	check("banner: Cinzel title, game font below", F.PathFor("banner"):find("Cinzel%-Bold") and F.PathFor("game") == "Fonts\\FRIZQT__.TTF"
		and F.BannerTitle(32) ~= F.BannerText(15))
	local old = ns.clientLocale
	ns.clientLocale = "zhCN"
	check("Chinese client uses the game font, also for the banner", not F.PathFor("banner"):find("Cinzel"))
	ns.clientLocale = "ruRU"
	check("Russian client: game font for the banner title (Cinzel has no Cyrillic)",
		not F.PathFor("banner"):find("Cinzel"))
	ns.clientLocale = old
end


print("Run in the game (simulated events)")
do
	for k, v in pairs({
		LOOT_ITEM = "%s bekommt Beute: %s.", LOOT_ITEM_SELF = "Ihr erhaltet Beute: %s",
		LOOT_ROLL_WON = "|HlootHistory:%d|h[Beute]|h: Gewonnen von %s: %s",
		LOOT_ROLL_ROLLED_GREED = "|HlootHistory:%d|h[Beute]|h: Wurf für Gold: %d für %s von %s",
		LOOT_ROLL_PASSED = "|HlootHistory:%d|h[Beute]|h: Weitergegeben von %s: %s",
		LOOT_MONEY_SPLIT = "Euer Anteil an der Beute ist %s.", COPPER_AMOUNT = "%d Kupfer", SILVER_AMOUNT = "%d Silber",
		INSTANCE_RESET_SUCCESS = "%s wurde zurückgesetzt.",
	}) do _G[k] = v end
	local ARMBRUST = "|cnIQ3:|Hitem:272999::::::::13:1490::1:::::::|h[Barbarische Armbrust]|h|r"
	local PERLE = "|cnIQ2:|Hitem:5498::::::::13:1490:::::::::|h[Kleine irisierende Perle]|h|r"
	ns.db.currentRun, ns.db.runs = nil, {}
	ok, err = pcall(fire, "PLAYER_LOGIN")
	check("PLAYER_LOGIN builds the options (fallback window without Settings)", ok and ns.Options.Panel() ~= nil, err)

	_G.GetInstanceInfo = function() return "Ragefireabgrund", "party", 1, "Normal", 5, 0, false, 389 end
	ok, err = pcall(fire, "PLAYER_ENTERING_WORLD", true, false)
	local run = ns.db.currentRun
	check("entering Ragefire starts a run with the group", ok and run and run.mapID == 389 and run.players["Tarosh Dolchhieb"] == "ROGUE", err)

	clock = 5100
	pcall(fire, "ENCOUNTER_START", 2732, "Flintauge", 1, 5)
	clock = 5140
	ok, err = pcall(fire, "ENCOUNTER_END", 2732, "Flintauge", 1, 5, 1)
	check("ENCOUNTER_END records the kill", ok and #run.kills == 1 and run.kills[1].fight == 40, err)
	clock = 5141
	ok, err = pcall(fire, "START_LOOT_ROLL", 12, 180000, 4470529)
	check("START_LOOT_ROLL creates the boss drop", ok and #run.items == 1 and run.items[1].rolling and run.items[1].source == 1, err)
	local H = "|HlootHistory:4470529|h[Beute]|h: "
	pcall(fire, "CHAT_MSG_LOOT", H .. "Wurf für Gold: 88 für " .. ARMBRUST .. " von Tarosh Dolchhieb", "")
	pcall(fire, "CHAT_MSG_LOOT", H .. "Gewonnen von Tarosh Dolchhieb: " .. ARMBRUST, "")
	pcall(fire, "LOOT_ROLLS_COMPLETE", 4470529)
	ok, err = pcall(fire, "CHAT_MSG_LOOT", "Tarosh Dolchhieb bekommt Beute: " .. ARMBRUST .. ".", "Tarosh Dolchhieb", "", "", "", "", 0, 0, "", 0, 1, "Player-1-2")
	check("roll and loot lines: won by Tarosh, no duplicate", ok and #run.items == 1 and run.items[1].looter == "Tarosh Dolchhieb"
		and run.items[1].rolls["Tarosh Dolchhieb"].value == 88, err)
	pcall(fire, "CHAT_MSG_LOOT", "Tarosh Dolchhieb bekommt Beute: " .. PERLE .. ".", "Tarosh Dolchhieb")
	pcall(fire, "CHAT_MSG_MONEY", "Euer Anteil an der Beute ist 1 Silber, 13 Kupfer.")
	check("green direct loot and gold", #run.items == 2 and run.money == 113)
	_G.GetNumLootItems = function() return 1 end
	_G.GetLootSlotLink = function() return PERLE end
	_G.GetLootSourceInfo = function() return "Creature-0-6939-389-4711-11517-0000ABC", 1 end
	ok, err = pcall(fire, "LOOT_OPENED")
	check("own loot window is read", ok and run.loot and run.loot[5498] and run.loot[5498].npc == 11517, err)

	deadUnits.party1 = true
	pcall(fire, "UNIT_HEALTH", "party1")
	pcall(fire, "UNIT_FLAGS", "party1")
	check("party member death counted once", run.deaths["Tarosh Dolchhieb"] == 1)
	deadUnits.party1 = nil
	pcall(fire, "UNIT_HEALTH", "party1")

	clock = 5300
	pcall(fire, "ENCOUNTER_END", 2733, "Taragaman der Hungerleider", 1, 5, 1)
	pcall(fire, "ENCOUNTER_END", 2735, "Bazzalan", 1, 5, 1)
	combat = true
	played = {}
	clock = 5400
	ok, err = pcall(fire, "ENCOUNTER_END", 2734, "Jergosh der Herbeirufer", 1, 5, 1)
	local banner = _G.RunRecapBanner
	check("last boss: completed, sound 878, banner shown", ok and run.completed and played[1] == 878 and banner and banner:IsShown(), err)
	check("banner text: title, dungeon, status line", banner.Title.__text == ns.L.BANNER_TITLE and banner.Name.__text == "Ragefireabgrund"
		and banner.Status.__text:find("4/4") ~= nil)
	local onUpdate = banner.__scripts.OnUpdate
	local okU, errU = pcall(onUpdate, banner, 1)
	check("banner fades in, ignores the mouse in combat", banner.__alpha == 1 and rawget(banner, "__mouse") == nil)
	pcall(onUpdate, banner, 4)
	check("after ~4 s the banner is gone; recap waits for the end of combat", not banner:IsShown() and not ns.Recap.IsShown())
	combat = false
	ok, err = pcall(fire, "PLAYER_REGEN_ENABLED")
	check("end of combat opens the recap", ok and ns.Recap.IsShown(), err)
	local f = ns.Recap.Frame()
	check("recap uses Blizzard's window template", f.template == "ButtonFrameTemplate")
	check("recap header: dungeon and state", f.Dungeon.__text == "Ragefireabgrund" and f.Sub.__text:find(ns.L.COMPLETED, 1, true) ~= nil)

	-- find rendered rows by content
	local function findRow(pred)
		for _, child in pairs(eventFrames) do local _ = child end
		return nil
	end
	local _ = findRow
	ok, err = pcall(ns.Recap.Render)
	check("render runs", ok, err)

	-- resizable: saved size is restored, extra width goes to the boss & loot list
	check("resize grip, close button above it", f.ResizeGrip ~= nil and f.Close:GetFrameLevel() > f.ResizeGrip:GetFrameLevel())
	f.__scripts.OnDragStop(f)
	check("dragging saves position and size", ns.db.window.point == "CENTER" and ns.db.window.w == 680 and ns.db.window.h == 604)
	_G.UIParent.__w, _G.UIParent.__h = 1920, 1080
	ns.db.window = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0, w = 900, h = 760 }
	ns.Recap.Hide()
	ok, err = pcall(ns.Recap.Show, run)
	check("saved size restored, list gets the extra width", ok and f:GetWidth() == 900 and f:GetHeight() == 760
		and f.Left:GetWidth() == 408 + 220 and f.Content:GetWidth() == 372 + 220, err)
	ns.db.window = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0, w = 300, h = 5000 }
	ns.Recap.Hide()
	ok, err = pcall(ns.Recap.Show, run)
	check("saved size clamped: default minimum, screen maximum", ok and f:GetWidth() == 680 and f:GetHeight() == 1080
		and f.Left:GetWidth() == 408, err)
	ns.db.window = nil
	ns.Recap.Hide()
	ns.Recap.Show(run)

	-- grip drag: size follows the offset from the grab point, so past the minimum it waits
	local grip, cx, cy = f.ResizeGrip, 1000, 500
	_G.GetCursorPosition = function() return cx, cy end
	local function moveTo(x, y) cx, cy = x, y grip.__scripts.OnUpdate(grip) end
	grip.__scripts.OnMouseDown(grip, "LeftButton")
	moveTo(1300, 400)
	ok, err = pcall(f.__scripts.OnSizeChanged, f)
	check("grip drag grows the window, list follows", ok and f:GetWidth() == 980 and f:GetHeight() == 704
		and f.Content:GetWidth() == 372 + 300, err)
	moveTo(500, 800)
	check("past the minimum: stays at the default size", f:GetWidth() == 680 and f:GetHeight() == 604)
	moveTo(900, 600)
	check("coming back: no growth until the cursor passes the grab point", f:GetWidth() == 680 and f:GetHeight() == 604)
	moveTo(1050, 480)
	check("past the grab point: grows by the overshoot only", f:GetWidth() == 730 and f:GetHeight() == 624)
	moveTo(5000, -5000)
	check("grip drag stops at the screen edge", f:GetWidth() == 1920 - 100 and f:GetHeight() == 900)
	grip.__scripts.OnMouseUp(grip)
	check("release saves the size, drag ends", ns.db.window.w == 1820 and ns.db.window.h == 900 and grip.__scripts.OnUpdate == nil)
	ns.db.window = nil
	ns.Recap.Hide()
	ns.Recap.Show(run)
	_G.GetCursorPosition = nil
	_G.UIParent.__w, _G.UIParent.__h = nil, nil

	-- tooltips: boss row, item name, rolls (with Shift)
	local s = ns.Run.Summary(run, false)
	ok, err = pcall(ns.Recap.BossTooltip, f, run, s.bosses[1])
	check("boss tooltip: name and kill time", ok and tipHas("Flintauge") and tipHas("0:40"), err)
	check("boss and roll tooltips use our own (opaque) tooltip, not GameTooltip", ns.Recap.Tip() == _G.RunRecapTooltipMock
		and rawget(_G.RunRecapTooltipMock, "Solid") ~= nil)
	shiftDown = true
	pcall(ns.Recap.BossTooltip, f, run, s.bosses[1])
	check("boss tooltip with Shift: wipes, deaths, items", tipHas("Wipes an diesem Boss: 0") and tipHas(ns.L.TT_NO_DEATHS) and tipHas("Items: 1"))
	ok, err = pcall(ns.Recap.ItemTooltip, f, run, run.items[1])
	check("item tooltip: Blizzard link + looter + source", ok and tipHas("LINK |cnIQ3") and tipHas("Geplündert von Tarosh Dolchhieb")
		and tipHas("Quelle: Flintauge"), err)
	ok, err = pcall(ns.Recap.RollTooltip, f, run, run.items[1])
	check("roll tooltip with Shift: winner and all rolls", ok and tipHas("hat gewonnen - Gier 88") and tipHas("Gier 88"), err)
	shiftDown = false
	pcall(ns.Recap.RollTooltip, f, run, run.items[2])
	check("roll tooltip of direct loot", tipHas(ns.L.DIRECT_LOOT))
	pcall(ns.Recap.ItemTooltip, f, run, run.items[2])
	check("unsure item: 'probably' + explanation", tipHas("(vermutlich)") and tipHas("Lootfenster"))

	-- /recap toggles; options; preview
	chat = {}
	pcall(SlashCmdList.RUNRECAP, "")
	check("/recap closes the open recap", not ns.Recap.IsShown())
	pcall(SlashCmdList.RUNRECAP, "")
	check("/recap opens the last recap", ns.Recap.IsShown())
	ok, err = pcall(SlashCmdList.RUNRECAP, "options")
	check("/recap options opens the options window", ok and _G.RunRecapOptionsWindow and _G.RunRecapOptionsWindow:IsShown(), err)
	ns.db.showGreen = true
	ok, err = pcall(ns.Recap.Render)
	check("render with green items", ok, err)
	ns.db.showGreen = false

	-- leave alive, reset -> run kept in history (completed)
	_G.GetInstanceInfo = function() return "Orgrimmar", "none", 0, "", 0, 0, false, 1 end
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	check("leaving alive pauses the run", run.state == "paused")
	ok, err = pcall(fire, "CHAT_MSG_SYSTEM", "Ragefireabgrund wurde zurückgesetzt.")
	check("instance reset ends it; completed run kept", ok and ns.db.currentRun == nil and ns.db.runs[#ns.db.runs] == run, err)

	played = {}
	ok, err = pcall(SlashCmdList.RUNRECAP, "demo")
	check("/recap demo: sound + banner of the preview run", ok and played[1] == 878 and _G.RunRecapBanner:IsShown(), err)
	pcall(ns.Banner.Finish)
	check("click/finish opens the preview recap; nothing saved", ns.Recap.IsShown() and ns.Recap.Frame().run.demo and ns.db.currentRun == nil)
	ns.db.sound = 0
	played = {}
	ns.db.autoOpen = false
	chat = {}
	ns.Banner.Celebrate(ns.Demo.Run())
	check("sound off + auto open off: no sound, only a chat line", #played == 0 and #chat == 1)
	ns.db.sound, ns.db.autoOpen = 878, true
	-- highlights box and skins (preview recap is open)
	local f2 = ns.Recap.Frame()
	local T = f2.Highlights.Tiles
	check("highlights: the 4 most remarkable of the preview run (hardest, lucky, deaths, fastest)",
		T[1].key == "hardest" and T[2].key == "lucky" and T[3].key == "deaths" and T[4].key == "fastest"
		and T[1].Value.__text:find("Mr. Smite", 1, true) ~= nil and T[4]:IsShown() and not f2.Highlights.Empty:IsShown(),
		tostring(T[1].key) .. "," .. tostring(T[2].key) .. "," .. tostring(T[3].key) .. "," .. tostring(T[4].key))
	check("singular/plural: 1 Wipe, 3 Wipes, 0 Wipes", ns.WipesText(1) == "1 Wipe" and ns.WipesText(3) == "3 Wipes" and ns.WipesText(0) == "0 Wipes"
		and T[1].Label.__text:find("1 Wipe", 1, true) ~= nil and not T[1].Label.__text:find("1 Wipes", 1, true))
	check("highlights: compact rows", (rawget(T[1], "__h") or 0) >= 30 and (rawget(T[1], "__h") or 99) <= 36)
	local lines = table.concat(ns.Recap.FactLines(), "\n")
	check("facts: every player without a death in its own row", lines:find("Bram|r|0", 1, true) ~= nil and lines:find("Lyss|r|0", 1, true) ~= nil
		and lines:find("Thorgar|r|0", 1, true) ~= nil, lines)
	check("facts: gold, vendor value, repairs, balance", lines:find("Händlerwert|+ 2", 1, true) ~= nil
		and lines:find("Reparatur|– 1", 1, true) ~= nil and lines:find("Bilanz|5", 1, true) ~= nil, lines)
	check("facts: XP row after wipes with level-up (1.1.0)", lines:find("Wipes|1\nErfahrung|+18.430 |cff9e9e9e(Lvl 21–22)|r", 1, true) ~= nil, lines)
	check("facts box sized to its content", (rawget(f2.Facts, "__h") or 0) > 100 and (rawget(f2.Facts, "__h") or 999) <= 314)
	local panel = ns.Options.Panel()
	ok, err = pcall(panel.SkinDrop.__scripts.OnClick, panel.SkinDrop)
	check("skin dropdown opens the popup list", ok, err)
	ns.db.skin = "recap"
	ok, err = pcall(ns.Recap.ApplySkin)
	local f3 = ns.Recap.Frame()
	check("skin 'recap': dark window shown instead, same run", ok and f3 ~= f2 and f3.template == "dark" and f3:IsShown()
		and not f2:IsShown() and f3.run == f2.run, err)
	check("skin 'recap': Philosopher/Noto Sans", ns.Fonts.PathFor("heading"):find("Philosopher") and ns.Fonts.PathFor("text"):find("NotoSans")
		and ns.Fonts.PathFor("game") == "Fonts\\FRIZQT__.TTF")
	ns.db.skin = "blizzard"
	pcall(ns.Recap.ApplySkin)
	check("back to 'blizzard': the native window again", ns.Recap.Frame() == f2 and f2:IsShown())
	check("options: sound and skin names", ns.Options.SkinName("recap") == ns.L.SKIN_RECAP and ns.Options.SkinName("blizzard") == ns.L.SKIN_BLIZZARD)
	check("options: sound names", ns.Options.SoundName(878) == "Quest abgeschlossen" and ns.Options.SoundName(0) == "Aus")
	check("every event handler registered", #ns.EVENTS >= 20)
end


print("Introduction and what's new")
do
	local tour = _G.RunRecapTour
	check("first login: the introduction was shown once, news marked as seen", tour ~= nil and ns.db.tourSeen == true
		and ns.db.lastSeenVersion == ns.VERSION)
	local logBefore = #ns.debugLog
	for i = 1, #ns.TourPages() do
		ok, err = pcall(ns.Tour.Go, i)
		check("tour page " .. i .. " (" .. ns.TourPages()[i].ill .. ") builds", ok, err)
	end
	local pictureErrors = 0
	for i = logBefore + 1, #ns.debugLog do if tostring(ns.debugLog[i]):find("tour picture") then pictureErrors = pictureErrors + 1 end end
	check("no picture failed to draw", pictureErrors == 0, tostring(ns.debugLog[#ns.debugLog]))
	check("tour: 5 pages, none about the banner", #ns.TourPages() == 5 and (function()
		for _, p in ipairs(ns.TourPages()) do if p.ill == "banner" then return false end end
		return true
	end)())
	check("tour: German texts on a German client", ns.TourPages()[1].title == "Läuft von allein")
	pcall(ns.Tour.Go, 6)
	check("'Done' on the last page closes the tour", not tour:IsShown())

	-- login after an update: "What's new" once
	ns.db.lastSeenVersion = "0.0.9"
	ok, err = pcall(fire, "PLAYER_ENTERING_WORLD", false, true)
	local news = _G.RunRecapWhatsNew
	check("after an update the news window opens once", ok and news and news:IsShown() and ns.db.lastSeenVersion == ns.VERSION, err)
	check("news: page of the newest version (1.1.0)", ns.WhatsNew.Frame().version == "1.1.0"
		and news.Title.__text == "Run Recap 1.1.0")
	news:Hide()
	pcall(fire, "PLAYER_ENTERING_WORLD", false, true)
	check("not again at the next /reload", not news:IsShown())
	ns.db.lastSeenVersion = "0.0.9"
	ns.db.showWhatsNew = false
	pcall(fire, "PLAYER_ENTERING_WORLD", false, true)
	check("switched off: not shown, but marked as seen", not news:IsShown() and ns.db.lastSeenVersion == ns.VERSION)
	ns.db.showWhatsNew = true
	ok, err = pcall(ns.WhatsNew.OpenVersionMenu, news.Badge, "1.0.0")
	check("version badge opens the release list", ok, err)
	pcall(SlashCmdList.RUNRECAP, "news")
	check("/recap news opens it", news:IsShown())
	pcall(SlashCmdList.RUNRECAP, "tour")
	check("/recap tour restarts the introduction", tour:IsShown() and ns.Tour.Frame().page == 1)
	local panel = ns.Options.Panel()
	check("options: buttons for introduction and news, checkbox", panel.Tour and panel.News and panel.NewsCheck)
end

print("Repair costs through the events")
do
	local gear = { [1] = { id = 100, cost = 0 }, [7] = { id = 200, cost = 0 } }
	local tipCost = { [1] = 0, [7] = 0 } -- what the tooltip shows (can lag behind)
	_G.GetInventoryItemID = function(_, slot) return gear[slot] and gear[slot].id end
	_G.C_TooltipInfo = { GetInventoryItem = function(_, slot) return { repairCost = tipCost[slot] } end }
	local run = ns.Run.New(47, "Kral von Razorfen", ns.Now())
	fire("UPDATE_INVENTORY_DURABILITY")
	tipCost[1], tipCost[7] = 50, 30
	fire("UPDATE_INVENTORY_DURABILITY")
	check("damage counts", run.repair == 80, run.repair)
	tipCost[1] = 90 -- damage the tooltip shows only after the gear change
	gear[7] = { id = 201 }
	tipCost[7] = 5
	fire("PLAYER_EQUIPMENT_CHANGED", 7, false)
	check("gear change: other slots keep their base, new item starts at its own cost", run.repair == 120, run.repair)
	tipCost[7] = 15
	fire("UPDATE_INVENTORY_DURABILITY")
	check("new item: its damage counts from there", run.repair == 130, run.repair)
	tipCost[1], tipCost[7] = 0, 0
	fire("MERCHANT_CLOSED")
	tipCost[1] = 20
	fire("UPDATE_INVENTORY_DURABILITY")
	check("repaired at a vendor mid-run: new base, damage after it counts", run.repair == 150, run.repair)
	ns.Run.End("test")
	_G.C_TooltipInfo, _G.GetInventoryItemID = nil, nil
end

print("Secret values (sealed in instances)")
do
	local SECRET = setmetatable({}, { __tostring = function() error("touched a secret value") end })
	local touched = false
	local mt = { __eq = function() touched = true end, __concat = function() touched = true end, __index = function() touched = true end }
	setmetatable(SECRET, mt)
	_G.issecretvalue = function(v) return v == nil and false or rawequal(v, SECRET) end
	local run = ns.Run.New(47, "Kral von Razorfen", ns.Now())
	local combat = true
	_G.InCombatLockdown = function() return combat end
	_G.UnitGUID = function(unit) if unit == "player" then return "Player-1-1" end return SECRET end
	_G.UnitIsDead = function() return true end
	_G.UnitExists = function(unit) return unit == "nameplate1" end
	local ok, err = pcall(fire, "UNIT_HEALTH", "nameplate1")
	check("nameplate in combat: nothing touched", ok and not touched, err)
	ok, err = pcall(fire, "CHAT_MSG_SYSTEM", SECRET)
	check("sealed chat line: skipped", ok and not touched, err)
	ok, err = pcall(fire, "CHAT_MSG_LOOT", SECRET, SECRET)
	check("sealed loot line: skipped", ok and not touched, err)
	check("IsSecret / Plain", ns.IsSecret(SECRET) and ns.Plain(SECRET) == nil and ns.Plain("x") == "x" and not ns.IsSecret(nil))
	-- after the fight the GUID is readable: the dead boss (Elektrokutionator 6000) counts
	combat = false
	run.mapID = 90
	_G.UnitGUID = function(unit) if unit == "nameplate1" then return "Creature-0-1-90-1-6235-1" end return nil end
	_G.UnitName = function(unit) if unit == "nameplate1" then return "Elektrokutionator 6000" end return unitNames[unit] end
	ok, err = pcall(fire, "PLAYER_REGEN_ENABLED")
	check("after combat: dead boss on a nameplate is the kill", ok and run.killed.Electrocutioner ~= nil, err)
	ns.Run.End("test")
	_G.issecretvalue, _G.UnitIsDead, _G.UnitExists = nil, nil, nil
end

print("Screenshot copy (/recap shot)")
do
	local db = ns.db
	local saved = { id = 7, mapID = 47, name = "Kral von Razorfen", date = ns.Now(), startedAt = ns.Now() - 2671,
		pausedTotal = 0, state = "paused", completed = true, completedAt = 2671,
		kills = { { key = "Charlga", name = "Charlga Klingenflanke", at = 2671, fight = 37, final = true, wing = "main" } },
		killed = { Charlga = 1 }, wings = { main = true }, completedWings = { main = 2671 }, wipes = 0,
		bossWipes = {}, bossDeaths = {}, deaths = {}, deadNow = {}, players = { ["Jens Zigris"] = "HUNTER" },
		items = { { link = "|cnIQ3:|Hitem:6693::::::::32:1486::1::1:|h[Agammagans Umklammerung]|h|r", itemID = 6693,
			quality = 3, count = 1, looter = "Jens Zigris", source = 1, sure = true, rolls = {} } },
		money = 4781, vendor = 14158, repair = 427, alias = {}, loot = {} }
	local oldCurrent = db.currentRun
	db.currentRun = saved
	_G.GetLocale = function() return "enUS" end
	local oldInfo = _G.GetItemInfo
	_G.GetItemInfo = function(s)
		if s == "item:6693::::::::32:1486::1::1:" then
			return "Agamaggan's Clutch", "|cnIQ3:|Hitem:6693::::::::32:1486::1::1:|h[Agamaggan's Clutch]|h|r"
		end
	end
	local ok, err = pcall(SlashCmdList.RUNRECAP, "shot")
	pcall(ns.Banner.Finish)
	local frame = ns.Recap.Frame and ns.Recap.Frame()
	local shown = frame and frame.run
	check("shot: copy in English (dungeon, boss, item), players kept", ok and shown and shown ~= saved
		and shown.name == "Razorfen Kraul" and shown.kills[1].name == "Charlga Razorflank"
		and shown.items[1].link:find("Agamaggan's Clutch", 1, true) and shown.items[1].looter == "Jens Zigris", err)
	check("shot: the saved run is unchanged", saved.name == "Kral von Razorfen" and saved.kills[1].name == "Charlga Klingenflanke"
		and saved.items[1].link:find("Agammagans", 1, true) ~= nil)
	if ns.Recap.IsShown() then ns.Recap.Hide() end
	_G.GetLocale, _G.GetItemInfo = function() return "deDE" end, oldInfo
	db.currentRun = oldCurrent
end

print("Rare elite in the recap")
do
	local now = ns.Now()
	local run = { id = 9, mapID = 189, name = "Scharlachrotes Kloster", date = now, startedAt = now - 900, pausedTotal = 0,
		state = "paused", completed = true, completedAt = 812,
		kills = { { key = "Vishas", name = "Befrager Vishas", at = 278, fight = 28, wing = "graveyard" },
			{ key = "Ironspine", name = "Eisenrücken", at = 640, wing = "graveyard", rare = true, opt = true, fromNpc = true },
			{ key = "Thalnos", name = "Blutmagier Thalnos", at = 812, fight = 43, wing = "graveyard", final = true } },
		killed = { Vishas = 1, Ironspine = 2, Thalnos = 3 }, wings = { graveyard = true }, completedWings = { graveyard = 812 },
		wipes = 0, bossWipes = {}, bossDeaths = {}, deaths = {}, deadNow = {}, players = { Ibona = "PALADIN" },
		items = {}, money = 0, vendor = 0, repair = 0, alias = {}, loot = {} }
	local ok, err = pcall(ns.Recap.Show, run)
	local lines = ok and ns.Recap.BossLines() or {}
	check("rare row shows the rare tag, final boss the final tag", ok and lines[2] == "Eisenrücken|" .. ns.L.RARE
		and lines[3]:find(ns.L.FINAL_BOSS, 1, true) ~= nil and lines[1] == "Befrager Vishas|", err or table.concat(lines, " / "))
	local s = ns.Run.Summary(run, false)
	check("rare not counted in bosses x/y", s.done == 2 and s.total == 2, tostring(s.done) .. "/" .. tostring(s.total))
	ns.Recap.Hide()
end

print("Deaths list limited (1.0.1)")
do
	local now = ns.Now()
	local players, deaths = {}, {}
	for k = 1, 10 do players["Spieler " .. k] = false end
	deaths["Spieler 1"], deaths["Spieler 2"] = 3, 1
	local run = { id = 10, mapID = 189, name = "Scharlachrotes Kloster", date = now, startedAt = now - 900, pausedTotal = 0,
		state = "paused", completed = true, completedAt = 812, kills = {}, killed = {}, wings = {}, completedWings = {},
		wipes = 0, bossWipes = {}, bossDeaths = {}, deaths = deaths, deadNow = {}, players = players,
		items = {}, money = 0, vendor = 0, repair = 0, alias = {}, loot = {} }
	local ok, err = pcall(ns.Recap.Show, run)
	local lines = ok and ns.Recap.FactLines() or {}
	local named = 0
	for _, line in ipairs(lines) do if line:find("Spieler", 1, true) then named = named + 1 end end
	local all = table.concat(lines, "\n")
	check("10 players: 5 rows, most deaths first, then '+5 weitere'", ok and named == 5
		and all:find("Spieler 1|r|3", 1, true) and all:find("+5 weitere|", 1, true) ~= nil, err or all)
	local f = ns.Recap.Frame()
	local factsH, hlH = rawget(f.Facts, "__h") or 0, rawget(f.Highlights, "__h") or 0
	check("facts and highlights never overlap", factsH > 0 and hlH >= 166 and factsH + 6 + hlH <= 604 - 76 - 42 + 0.5,
		factsH .. " + " .. hlH)
	local more = f.Facts.More
	check("'+N more' row has a tooltip with all 10 players", more:IsShown() and #more.list == 10)
	tip.lines = {}
	ok, err = pcall(more.__scripts.OnEnter, more)
	check("tooltip lists every player", ok and tipHas("Spieler 10"), err)
	run.players = { ["Spieler 1"] = false, ["Spieler 2"] = false, ["Spieler 3"] = false, ["Spieler 4"] = false, ["Spieler 5"] = false }
	pcall(ns.Recap.Render)
	check("5 players: all shown, no '+N' row", not f.Facts.More:IsShown()
		and not table.concat(ns.Recap.FactLines(), "\n"):find("weitere", 1, true))
	ns.Recap.Hide()
end

print("Minimap button")
do
	local ldb = LibStub:NewLibrary("LibDataBroker-1.1", 1)
	function ldb:NewDataObject(name, obj) self.name, self.obj = name, obj return obj end
	local icon = LibStub:NewLibrary("LibDBIcon-1.0", 1)
	function icon:Register(name, obj, db) self.name, self.obj, self.db, self.shown = name, obj, db, not db.hide end
	function icon:Show() self.shown = true end
	function icon:Hide() self.shown = false end
	ns.db.minimap = nil
	local ok, err = pcall(ns.MinimapButton.Init)
	check("registered with LibDBIcon, settings in RunRecapDB.minimap", ok and icon.name == "RunRecap" and icon.db == ns.db.minimap
		and icon.shown and ldb.obj.icon == ns.ICON and ldb.obj.type == "launcher", err)
	local opened = 0
	local oldOpen = ns.Options.Open
	ns.Options.Open = function() opened = opened + 1 end
	ldb.obj.OnClick(nil, "RightButton")
	check("right-click: options", opened == 1)
	ns.Options.Open = oldOpen
	if ns.Recap.IsShown() then ns.Recap.Hide() end
	ldb.obj.OnClick(nil, "LeftButton")
	check("left-click: recap of the last run", ns.Recap.IsShown() and ns.Recap.Frame().run == ns.Run.Latest())
	ldb.obj.OnClick(nil, "LeftButton")
	check("left-click again: closed", not ns.Recap.IsShown())
	local lines = {}
	ldb.obj.OnTooltipShow({ AddLine = function(_, t) lines[#lines + 1] = t end })
	check("tooltip: title, last run, both clicks", lines[1] == ns.L.ADDON_TITLE and lines[2]:find("Ragefireabgrund", 1, true) ~= nil
		and lines[4] == ns.L.MINIMAP_LEFT and lines[5] == ns.L.MINIMAP_RIGHT, table.concat(lines, " / "))
	local panel = ns.Options.Panel()
	panel.Minimap:SetChecked(false)
	panel.Minimap:GetScript("OnClick")(panel.Minimap)
	check("options checkbox hides the button (saved)", not icon.shown and ns.db.minimap.hide == true)
	panel.Minimap:SetChecked(true)
	panel.Minimap:GetScript("OnClick")(panel.Minimap)
	check("and shows it again", icon.shown and ns.db.minimap.hide == false)
	local combat = true
	_G.InCombatLockdown = function() return combat end
	local chatBefore = #chat
	pcall(ns.Options.Open)
	check("options in combat: not opened now, note in chat", #chat == chatBefore + 1)
	combat = false
end

print("Runs per character (1.0.2)")
do
	local d = ns.db
	local savedRuns, savedCurrent, savedAll = d.runs, d.currentRun, d.allChars
	if ns.Recap.IsShown() then ns.Recap.Hide() end
	local function made(char, name)
		return { id = 900, mapID = 389, name = name, date = ns.Now(), startedAt = ns.Now() - 600, pausedTotal = 0,
			state = "finished", completed = true, completedAt = 600, kills = {}, killed = {}, wings = {}, completedWings = {},
			wipes = 0, bossWipes = {}, bossDeaths = {}, deaths = {}, deadNow = {}, players = {}, items = {},
			money = 0, vendor = 0, repair = 0, alias = {}, char = char }
	end
	local mainRun = made({ name = "Ibona Hexfang", realm = nil, class = "WARLOCK" }, "Ragefireabgrund")
	d.runs, d.currentRun, d.allChars = { mainRun }, nil, false
	unitNames.player = "Tarosh"
	local chatBefore = #chat
	SlashCmdList.RUNRECAP("")
	check("twink: /recap shows no foreign run, says so", not ns.Recap.IsShown() and #chat == chatBefore + 1
		and chat[#chat]:find(ns.L.NO_RECAP_CHAR, 1, true) ~= nil, chat[#chat])
	ns.MinimapButton.OnClick("LeftButton")
	check("twink: minimap button neither", not ns.Recap.IsShown())
	local lines = {}
	ns.MinimapButton.Tooltip({ AddLine = function(_, t) lines[#lines + 1] = t end })
	check("twink: tooltip says no run with this character", lines[2] == ns.L.MINIMAP_NONE_CHAR, lines[2])
	local panel = ns.Options.Panel()
	panel.AllChars:SetChecked(true)
	panel.AllChars:GetScript("OnClick")(panel.AllChars)
	check("option all characters (saved)", d.allChars == true)
	for _, skin in ipairs({ "blizzard", "recap" }) do
		d.skin = skin
		pcall(ns.Recap.ApplySkin)
		SlashCmdList.RUNRECAP("")
		local sub = ns.Recap.IsShown() and ns.Recap.Frame().Sub:GetText() or ""
		check("all characters, " .. skin .. ": main's run with his name in class colour", ns.Recap.Frame().run == mainRun
			and sub:find("Ibona Hexfang", 1, true) ~= nil and sub:find("|c", 1, true) ~= nil, sub)
		ns.Recap.Hide()
	end
	d.skin = "blizzard"
	pcall(ns.Recap.ApplySkin)
	panel.AllChars:SetChecked(false)
	panel.AllChars:GetScript("OnClick")(panel.AllChars)
	unitNames.player = "Ibona Hexfang"
	SlashCmdList.RUNRECAP("")
	local sub = ns.Recap.IsShown() and ns.Recap.Frame().Sub:GetText() or ""
	check("main: own run, no name in the header", ns.Recap.Frame().run == mainRun and not sub:find("Ibona", 1, true), sub)
	ns.Recap.Hide()
	unitNames.player = "Tarosh"
	local inside = { inInstance = true, instanceType = "party", mapID = 389, name = "Ragefireabgrund" }
	local twinkRun = ns.Run.OnZone(inside)
	twinkRun.completed = true
	ns.Run.End("test")
	SlashCmdList.RUNRECAP("")
	check("twink after its own run: that one", ns.Recap.IsShown() and ns.Recap.Frame().run == twinkRun and twinkRun.char.name == "Tarosh")
	ns.Recap.Hide()
	unitNames.player = "Ibona Hexfang"
	d.runs, d.currentRun, d.allChars = savedRuns, savedCurrent, savedAll
end

print("New group and reset through the events (1.0.2)")
do
	local d = ns.db
	local savedRuns, savedCurrent, savedNames = d.runs, d.currentRun, unitNames
	d.runs, d.currentRun = {}, nil
	local WC = function() return "Die Höhlen des Wehklagens", "party", 1, "Normal", 5, 0, false, 43 end
	local OUT = function() return "Brachland", "none", 0, "", 0, 0, false, 1 end
	unitNames = { player = "Ibona", party1 = "Anna", party2 = "Bert", party3 = "Carl", party4 = "Dora" }
	_G.GetInstanceInfo = WC
	ok, err = pcall(fire, "PLAYER_ENTERING_WORLD", false, false)
	local run = d.currentRun
	check("group enters: run with all five", ok and run and run.players.Anna and run.players.Dora, err)
	run.wipes = 3
	unitNames.party4 = "Emil"
	pcall(fire, "GROUP_ROSTER_UPDATE")
	check("one substitute inside: same run, substitute recorded", d.currentRun == run and run.players.Emil ~= nil)
	unitNames.party1, unitNames.party2, unitNames.party3 = "Finn", "Gina", "Hans"
	pcall(fire, "GROUP_ROSTER_UPDATE")
	local fresh = d.currentRun
	check("three newcomers in one update: new run with the new group", fresh ~= run and fresh.mapID == 43
		and fresh.players.Finn and fresh.players.Emil and not fresh.players.Anna and fresh.wipes == 0 and #d.runs == 0)

	-- leave alive, group falls apart outside, a new group (one old friend) enters
	_G.GetInstanceInfo = OUT
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	check("outside: paused", fresh.state == "paused")
	unitNames = { player = "Ibona", party1 = "Finn", party2 = "Ivo", party3 = "Jan", party4 = "Kai" }
	pcall(fire, "GROUP_ROSTER_UPDATE")
	check("outside: new members are not recorded", fresh.players.Ivo == nil)
	_G.GetInstanceInfo = WC
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	local third = d.currentRun
	check("friend + 3 strangers enter: new run", third ~= fresh and fresh.endReason == "new group" and third.players.Ivo
		and third.players.Finn)
	-- same group out and in again: same run
	_G.GetInstanceInfo = OUT
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	_G.GetInstanceInfo = WC
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	check("same group back in: same run", d.currentRun == third and third.state == "active")

	-- dying, ghost outside, the leader resets: the run is over
	deadUnits.player = true
	_G.GetInstanceInfo = OUT
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	check("ghost outside: run still active", third.state == "active")
	ok, err = pcall(fire, "CHAT_MSG_SYSTEM", "Die Höhlen des Wehklagens wurde zurückgesetzt.")
	check("reset while a ghost outside: run over", ok and d.currentRun == nil and third.endReason == "reset", err)
	deadUnits.player = nil
	_G.GetInstanceInfo = WC
	pcall(fire, "ZONE_CHANGED_NEW_AREA")
	local inRun = d.currentRun
	pcall(fire, "CHAT_MSG_SYSTEM", "Die Höhlen des Wehklagens wurde zurückgesetzt.")
	check("reset message inside: run goes on", d.currentRun == inRun and inRun ~= third)
	unitNames = savedNames
	d.runs, d.currentRun = savedRuns, savedCurrent
	_G.GetInstanceInfo = function() return "The Deadmines", "party", 1, "Normal", 5, 0, false, 36 end
end

print("Earlier runs dropdown (1.1.0)")
do
	local d = ns.db
	local savedRuns, savedCurrent, savedAll, savedNames = d.runs, d.currentRun, d.allChars, unitNames.player
	if ns.Recap.IsShown() then ns.Recap.Hide() end
	local function made(char, name, i)
		return { id = 950 + i, mapID = 389, name = name, date = 1764000000 + i * 3600, startedAt = 0, pausedTotal = 0,
			state = "finished", completed = true, completedAt = 600 + i, kills = {}, killed = {}, wings = {}, completedWings = {},
			wipes = 0, bossWipes = {}, bossDeaths = {}, deaths = {}, deadNow = {}, players = {}, items = {},
			money = 0, vendor = 0, repair = 0, alias = {}, char = char }
	end
	local me = { name = "Ibona Hexfang", class = "WARLOCK" }
	local twink = { name = "Tarosh", class = "SHAMAN" }
	unitNames.player = "Ibona Hexfang"
	d.runs, d.currentRun, d.allChars = {}, nil, false
	for i = 1, 18 do d.runs[i] = made(i % 3 == 0 and twink or me, "Dungeon " .. i, i) end
	d.runs[19] = made(nil, "Untagged", 0) -- before 1.0.2: shown for everyone
	local own = ns.Run.History()
	check("history: own + untagged, newest first", #own == 13 and own[1] == d.runs[19] and own[2] == d.runs[17], #own)
	for _, skin in ipairs({ "blizzard", "recap" }) do
		d.skin = skin
		pcall(ns.Recap.ApplySkin)
		SlashCmdList.RUNRECAP("")
		local f = ns.Recap.Frame()
		check(skin .. ": dropdown with the count", f.Runs ~= nil and f.Runs.Value:GetText() == "Frühere Runs (13)", f.Runs and f.Runs.Value:GetText())
		local items = ns.Recap.RunItems()
		check(skin .. ": entries with date and duration, shown run checked", #items == 13 and items[1].checked
			and not items[2].checked and items[2].text == "Dungeon 17" and items[2].right:find("10:17$") ~= nil,
			items[2] and items[2].right)
		local ok, err = pcall(f.Runs.__scripts.OnClick, f.Runs)
		check(skin .. ": opens the list", ok, err)
		pcall(items[3].fn)
		check(skin .. ": choosing loads the run in the same window", ns.Recap.IsShown() and ns.Recap.Frame() == f
			and f.run == d.runs[16] and f.Dungeon:GetText() == "Dungeon 16")
		check(skin .. ": now that one is checked", ns.Recap.RunItems()[3].checked)
		ns.Popup.Close()
		ns.Recap.Hide()
	end
	d.skin = "blizzard"
	pcall(ns.Recap.ApplySkin)
	d.allChars = true
	SlashCmdList.RUNRECAP("")
	local items = ns.Recap.RunItems()
	check("all characters: all runs, with the name in class colour", #items == 19
		and items[2].text:find("Tarosh", 1, true) ~= nil and items[2].text:find("|c", 1, true) ~= nil, items[2] and items[2].text)
	ns.Popup.Close()
	local f = ns.Recap.Frame()
	pcall(f.Runs.__scripts.OnClick, f.Runs)
	local lines = ns.Popup.Lines()
	check("long list: 15 rows", #lines == 15, #lines)
	ns.Popup.Scroll(-1)
	lines = ns.Popup.Lines()
	check("mouse wheel: one row further", #lines == 15 and lines[1] == items[2].text, lines[1])
	ns.Popup.Scroll(-10)
	lines = ns.Popup.Lines()
	check("mouse wheel: stops at the end", lines[15] == items[19].text, lines[15])
	ns.Popup.Close()
	ns.Recap.Hide()
	d.runs, d.allChars = {}, false
	ns.Recap.Show(ns.Demo.Run())
	check("no saved run (preview): dropdown greyed out", ns.Recap.Frame().Runs.Value:GetText() == "Frühere Runs (0)")
	ns.Recap.Hide()
	unitNames.player = savedNames
	d.runs, d.currentRun, d.allChars = savedRuns, savedCurrent, savedAll
end

print(failures == 0 and "\nall smoke checks passed" or ("\n" .. failures .. " smoke checks failed"))
os.exit(failures == 0 and 0 or 1)
