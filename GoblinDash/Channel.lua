-- Hidden realm channel for the ranking: join, verify, fall back, leave.
-- A full channel looks normal in the game but delivers nothing. The only proof is our own message coming back.
-- If it is missing twice, the next name is tried. Everyone tries the names in the same order.
local _, ns = ...
local L = ns.L

local Channel = { echoes = 0 }
ns.Channel = Channel

local BASE, NAMES = "GoblinDashNet", 4
local GAME_MAX, KEEP_FREE = 20, 4 -- channel slots in the game; this many stay free for the player and other addons
local JOIN_TIME, ECHO_TIME = 8, 8 -- seconds until we must have joined, and until our own message must be back
local LOST_TIME = 10 -- how long the channel may be missing (loading screen) before it counts as left
local PAUSE = 600 -- seconds before a silent or refused name is tried again
local SETTLE = 30 -- longest wait for the game's own channels
local LEAVE_TRIES = 5

local home -- { name, joinAt, inAt, lostAt, sentAt, proven, misses }
local pausedUntil = {} -- name -> time
local leaving = {} -- name -> { tries, at }: left, but possibly still in the list
local started, lastProblem
local moved = false

local function nameOf(n)
	return n == 1 and BASE or BASE .. n
end

local function isOurs(name)
	if ns.IsSecret(name) or type(name) ~= "string" then
		return false
	end
	for n = 1, NAMES do
		if name:lower() == nameOf(n):lower() then
			return true
		end
	end
	return false
end

local function number(name)
	local id = GetChannelName(name)
	return not ns.IsSecret(id) and type(id) == "number" and id > 0 and id or nil
end

local function wanted()
	return ns.db.settings.share and ns.db.settings.realm
end

-- Channel commands do nothing in battlegrounds and while chat is locked
local function blocked()
	local _, kind = IsInInstance()
	return kind == "pvp" or kind == "arena"
		or C_ChatInfo.InChatMessagingLockdown ~= nil and C_ChatInfo.InChatMessagingLockdown() == true
end

-- Used slots, our own names among them, and whether the numbers have no gaps (then General, Trade etc. are already there)
local function channels()
	local list = { GetChannelList() }
	local count, highest, ours = 0, 0, {}
	for i = 1, #list, 3 do
		if type(list[i]) == "number" then
			count, highest = count + 1, math.max(highest, list[i])
			if isOurs(list[i + 1]) then
				ours[#ours + 1] = list[i + 1]
			end
		end
	end
	return count, ours, count > 0 and count == highest
end

local function problem(text)
	Channel.problem = text
	if text and text ~= lastProblem then
		ns.Log("CHANNEL", text)
	end
	lastProblem = text
end

local function leave(name)
	LeaveChannelByName(name)
	leaving[name:lower()] = { tries = 0, at = GetTime() + 2 }
end

local function giveUp(reason)
	ns.Log("CHANNEL", home.name, reason)
	pausedUntil[home.name] = GetTime() + PAUSE
	leave(home.name)
	home, moved = nil, true
end

-- Refused channels stay in the list and use a slot, because the first attempt to leave comes too early
local function sweep(ours, now)
	for _, name in ipairs(ours) do
		if not home or home.name:lower() ~= name:lower() then
			local key = name:lower()
			local l = leaving[key] or { tries = 0, at = now }
			leaving[key] = l
			if l.tries < LEAVE_TRIES and now >= l.at then
				l.tries = l.tries + 1
				l.at = now + 3 * 2 ^ l.tries
				LeaveChannelByName(name)
			end
		end
	end
end

local function hide(name)
	for i = 1, NUM_CHAT_WINDOWS or 10 do
		RemoveChatWindowChannel(i, name)
	end
end

local function nextName(now)
	for n = 1, NAMES do
		if (pausedUntil[nameOf(n)] or 0) <= now then
			return nameOf(n)
		end
	end
end

local function join(count, settled, now)
	if not settled and now - started < SETTLE then
		return
	end
	local name = nextName(now)
	if not name then
		problem(L.CHANNEL_FAILED)
		return
	end
	-- After /reload we are often still in it
	local inside = number(name) and not leaving[name:lower()]
	if not inside and count >= GAME_MAX - KEEP_FREE then
		problem(L.CHANNEL_FULL)
		return
	end
	leaving[name:lower()] = nil
	home = { name = name, joinAt = now, misses = 0 }
	if not inside then
		JoinTemporaryChannel(name)
	end
end

local function check(now)
	local id = number(home.name)
	if not home.inAt then
		if id then
			home.inAt = now
			problem(nil)
			hide(home.name)
			ns.Log("CHANNEL", home.name, "joined, number", id)
			ns.Sync.OnChannel(moved)
			moved = false
		elseif now - home.joinAt > JOIN_TIME then
			giveUp("kein Beitritt")
		end
		return
	end
	if not id then
		home.lostAt = home.lostAt or now
		if now - home.lostAt > LOST_TIME then
			-- Left by hand or kicked: do not go straight back in
			ns.Log("CHANNEL", home.name, "lost")
			pausedUntil[home.name] = now + PAUSE
			home = nil
		end
		return
	end
	home.lostAt = nil
	if home.sentAt and now - home.sentAt > ECHO_TIME then
		home.sentAt = nil
		home.misses = home.misses + 1
		if home.misses >= 2 then
			giveUp("stumm")
		else
			-- A single message can get lost: send once more
			ns.Sync.OnChannel(true)
		end
	end
end

local function tick()
	if blocked() then
		return
	end
	local now = GetTime()
	local count, ours, settled = channels()
	sweep(ours, now)
	if not wanted() then
		return
	end
	if home then
		check(now)
	else
		join(count, settled, now)
	end
end

---------------------------------------------------------------- For Sync

function Channel.Number()
	return home and home.inAt and number(home.name) or nil
end

function Channel.Sent()
	if home and not home.sentAt then
		home.sentAt = GetTime()
	end
end

function Channel.Echo()
	Channel.echoes = Channel.echoes + 1
	if home then
		home.sentAt, home.misses, home.proven = nil, 0, true
	end
end

function Channel.Apply()
	if wanted() then
		wipe(pausedUntil)
	elseif home then
		ns.Log("CHANNEL", home.name, "left")
		leave(home.name)
		home = nil
	end
	problem(nil)
end

function Channel.Status()
	if home and home.inAt then
		return ("%s (%s)"):format(home.name, home.proven and L.CHANNEL_OK or L.CHANNEL_OPEN)
	end
	return Channel.problem or L.NO
end

---------------------------------------------------------------- Messages from the game

local REFUSED = { WRONG_PASSWORD = true, BANNED = true, NOT_ALLOWED_IN_CHANNEL = true }

local function refused(name)
	if home and isOurs(name) and home.name:lower() == name:lower() then
		giveUp("abgewiesen")
	end
end

ns.On("CHAT_MSG_CHANNEL_NOTICE", function(what, _, _, _, _, _, _, _, name)
	if not ns.IsSecret(what) and REFUSED[what] then
		refused(name)
	end
end)

-- Someone set a password on the channel: show no dialog, take the next name
ns.On("CHANNEL_PASSWORD_REQUEST", function(name)
	if isOurs(name) then
		refused(name)
		ns.After(0, function()
			StaticPopup_Hide("CHAT_CHANNEL_PASSWORD")
		end)
	end
end)

ns.OnStart(function()
	ns.After(10, function()
		started = GetTime()
		C_Timer.NewTicker(1, function()
			ns.Safe(tick)
		end)
	end)
end)
