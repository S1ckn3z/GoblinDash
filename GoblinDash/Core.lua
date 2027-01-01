-- Start, saved data, events, commands, test log
local ADDON, ns = ...
local L = ns.L

ns.VERSION = "1.1.0-test"
ns.TEST = ns.VERSION:find("test", 1, true) ~= nil -- only test versions write the test log
local LOG_LIMIT = 600

local defaults = {
	autoOpen = true,
	sound = true,
	share = true,
	realm = true,
	minimap = true,
	minimapAngle = 215,
	size = 1,
}

---------------------------------------------------------------- Helpers

function ns.IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- Names in WoW Forever have two parts ("Zinni", "Sprocket"). The sender of a message is called "Zinni Sprocket".
function ns.JoinName(first, second)
	if ns.IsSecret(first) or ns.IsSecret(second) or type(first) ~= "string" or first == "" then
		return nil
	end
	if type(second) == "string" and second ~= "" then
		return first .. " " .. second
	end
	return first
end

function ns.PlayerName()
	if not ns.playerName then
		ns.playerName = ns.JoinName(UnitName("player"))
	end
	return ns.playerName or "?"
end

-- Shorten "Name-Realm" of our own realm to "Name", so the same player does not show up twice
function ns.CleanSender(sender)
	if ns.IsSecret(sender) or type(sender) ~= "string" then
		return nil
	end
	local name, realm = sender:match("^(.-)%-(.+)$")
	if name and realm:gsub("[%s%-']", "") == (GetRealmName() or ""):gsub("[%s%-']", "") then
		return name
	end
	return sender
end

function ns.Number(n)
	local s = tostring(math.floor(n))
	local k
	repeat
		s, k = s:gsub("^(%-?%d+)(%d%d%d)", "%1" .. L.THOUSANDS .. "%2")
	until k == 0
	return s
end

function ns.Clock(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function ns.Print(text)
	print("|cffffd100Goblin Dash:|r " .. text)
end

function ns.PlaySound(name)
	if ns.db.settings.sound then
		PlaySoundFile("Interface\\AddOns\\GoblinDash\\Sounds\\" .. name .. ".ogg", "SFX")
	end
end

---------------------------------------------------------------- Test log
-- For testing only: technical events without names of other players. Stored in GoblinDashDB.log.

function ns.Log(kind, ...)
	if not ns.TEST then
		return
	end
	local parts = { date("%d.%m. %H:%M:%S"), kind }
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		parts[#parts + 1] = ns.IsSecret(v) and "<geheim>" or tostring(v)
	end
	local line = table.concat(parts, " ")
	local log = ns.db and ns.db.log
	if not log then
		ns.earlyLog = ns.earlyLog or {}
		log = ns.earlyLog
	end
	log[#log + 1] = line
	while #log > LOG_LIMIT do
		table.remove(log, 1)
	end
end

local reported = {}
-- Errors go to the log and then, as usual, to the game's error display
local function onError(err)
	local text = ns.IsSecret(err) and "<geheim>" or tostring(err)
	if not reported[text] then
		reported[text] = true
		ns.Log("ERROR", text)
	end
	return geterrorhandler()(err)
end

function ns.Safe(fn, ...)
	return xpcall(fn, onError, ...)
end

function ns.After(seconds, fn)
	C_Timer.After(seconds, function()
		ns.Safe(fn)
	end)
end

---------------------------------------------------------------- Events

local handlers = {}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		ns.Safe(fn, ...)
	end
end)

function ns.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end

---------------------------------------------------------------- Data

function ns.InitDB(saved)
	local db = type(saved) == "table" and saved or {}
	db.version = 1
	db.settings = type(db.settings) == "table" and db.settings or {}
	for k, v in pairs(defaults) do
		if type(db.settings[k]) ~= type(v) then
			db.settings[k] = v
		end
	end
	for _, k in ipairs({ "top", "week", "routes", "times", "chars", "ranks", "flights", "hello" }) do
		if type(db[k]) ~= "table" then
			db[k] = {}
		end
	end
	db.log = ns.TEST and (type(db.log) == "table" and db.log or {}) or nil
	db.coins = tonumber(db.coins) or 0
	db.runs = tonumber(db.runs) or 0
	db.seenFlyers = tonumber(db.seenFlyers) or 0
	-- Different rules: old scores cannot be compared. Coins and measured flight times stay.
	if db.rules ~= ns.World.RULES then
		if db.rules then
			db.top, db.week, db.routes, db.chars, db.ranks = {}, {}, {}, {}, {}
		end
		db.rules = ns.World.RULES
	end
	ns.Figures.Init(db)
	return db
end

ns.starters = {}
function ns.OnStart(fn)
	table.insert(ns.starters, fn)
end

ns.On("ADDON_LOADED", function(name)
	if name ~= ADDON then
		return
	end
	GoblinDashDB = ns.InitDB(GoblinDashDB)
	ns.db = GoblinDashDB
	for _, line in ipairs(ns.earlyLog or {}) do
		table.insert(ns.db.log, line)
	end
	ns.earlyLog = nil
end)

ns.On("PLAYER_LOGIN", function()
	local version, build, _, interface = GetBuildInfo()
	local _, second = UnitName("player")
	ns.Log("START", ns.VERSION, "game", version, build, interface, GetLocale(), "Regeln", ns.World.RULES,
		"Name zweiteilig", second ~= nil and second ~= "", "Projekt", WOW_PROJECT_ID,
		"Realmname vorhanden", (GetRealmName() or "") ~= "")
	for _, fn in ipairs(ns.starters) do
		ns.Safe(fn)
	end
end)

---------------------------------------------------------------- Commands

local commands = {}
ns.commands = commands

function commands.help()
	for _, line in ipairs(L.HELP) do
		ns.Print(line)
	end
end

function commands.log()
	if not ns.TEST then
		commands.help()
		return
	end
	ns.Print(L.LOG_INFO:format(#ns.db.log))
	for i = math.max(1, #ns.db.log - 9), #ns.db.log do
		print("  " .. ns.db.log[i])
	end
end

function commands.status()
	for _, line in ipairs(ns.Sync.Status()) do
		ns.Print(line)
	end
end

function commands.options()
	ns.OpenOptions()
end

function commands.rank()
	ns.Window.Open()
	ns.Window.ShowRanking("guild")
end

function commands.figures()
	ns.Window.Open()
	ns.Window.ShowRanking("figures")
end

function ns.Slash(text)
	local cmd = (text or ""):lower():match("^%s*(%S*)")
	cmd = ({ optionen = "options", rangliste = "rank", figuren = "figures", hilfe = "help", protokoll = "log" })[cmd] or cmd
	if cmd == "" then
		ns.Window.Toggle()
	elseif commands[cmd] then
		commands[cmd]()
	else
		commands.help()
	end
end

SLASH_GOBLINDASH1, SLASH_GOBLINDASH2 = "/gdash", "/goblindash"
SlashCmdList.GOBLINDASH = function(text)
	ns.Safe(ns.Slash, text)
end
