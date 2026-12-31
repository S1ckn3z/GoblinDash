-- Exchange of best scores with guild, friends and realm.
-- Everyone only reports themselves: "S|rules|best|best of the week". The name comes from the game, not from the message.
-- "H|rules" asks for answers after logging in.
local _, ns = ...
local L = ns.L
local Channel = ns.Channel

local Sync = {}
ns.Sync = Sync

local PREFIX = "GoblinDash1"
local MAX_SCORE = 200000 -- more than an hour without a mistake; anything above is discarded
local KEEP = 200 -- entries per ranking
local HELLO_GAP = 600 -- do not ask everyone again right after /reload
local SEND_EVERY = 1.3 -- seconds between two messages (game limit: 10 at once, then 1 per second)
-- Minimum gap between our own answers per target. The realm channel can be large, so rarely there.
local ANSWER_GAP = { guild = 120, realm = 600 }

Sync.stats = { sent = 0, failed = 0, received = 0, rejected = 0, lastResult = "-" }
local codes = Enum.SendAddonMessageResult
local LATER = {
	[codes.AddonMessageThrottle or 3] = true,
	[codes.ChannelThrottle or 8] = true,
	[codes.AddOnMessageLockdown or 11] = true,
}
local queue, lastAnswer, answerDue = {}, {}, {}

local function settings()
	return ns.db.settings
end

---------------------------------------------------------------- Storing rankings

-- Friends count for all characters, guild and realm per guild or realm
function Sync.Bucket(scope)
	local key = scope
	if scope == "guild" then
		local guild = GetGuildInfo("player")
		if not guild or ns.IsSecret(guild) then
			return nil
		end
		key = "guild:" .. guild .. ":" .. (GetRealmName() or "")
	elseif scope == "realm" then
		key = "realm:" .. (GetRealmName() or "")
	end
	local ranks = ns.db.ranks
	ranks[key] = ranks[key] or {}
	return ranks[key]
end

local function prune(bucket)
	local names = {}
	for name in pairs(bucket) do
		names[#names + 1] = name
	end
	if #names <= KEEP then
		return
	end
	table.sort(names, function(a, b)
		return bucket[a].best > bucket[b].best
	end)
	for i = KEEP + 1, #names do
		bucket[names[i]] = nil
	end
end

-- Returns best and weekly score, or nil if the message is not plausible
function Sync.Parse(text)
	if ns.IsSecret(text) or type(text) ~= "string" then
		return nil
	end
	local rules, best, week = text:match("^S|(%d+)|(%d+)|(%d+)$")
	rules, best, week = tonumber(rules), tonumber(best), tonumber(week)
	if rules ~= ns.World.RULES or best < 1 or best > MAX_SCORE or week > best then
		return nil
	end
	return best, week
end

function Sync.Store(scope, name, best, week)
	local bucket = Sync.Bucket(scope)
	if not bucket then
		return
	end
	local now = ns.Scores.Now()
	bucket[name] = { best = best, week = week, ends = ns.Scores.WeekEnd(), seen = now }
	prune(bucket)
	ns.Window.RefreshRanking()
end

-- Sorted list { name, score, me } for display, our own score always from our own data
function Sync.List(scope, week)
	local bucket = Sync.Bucket(scope)
	local me, now, list = ns.PlayerName(), ns.Scores.Now(), {}
	if not bucket then
		return nil
	end
	for name, e in pairs(bucket) do
		local score = e.best
		if week then
			score = (e.ends or 0) > now and e.week or 0
		end
		if name ~= me and score > 0 then
			list[#list + 1] = { name = name, score = score }
		end
	end
	local own = ns.Scores.Char(me)
	local score = week and own.week or own.best
	if score > 0 then
		list[#list + 1] = { name = me, score = score, me = true }
	end
	table.sort(list, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.name < b.name
	end)
	return list
end

---------------------------------------------------------------- Sending

local function locked()
	return C_ChatInfo.InChatMessagingLockdown ~= nil and C_ChatInfo.InChatMessagingLockdown() == true
end

local function friendAccounts()
	local out = {}
	local total = BNGetNumFriends()
	for i = 1, total or 0 do
		for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) or 0 do
			local g = C_BattleNet.GetFriendGameAccountInfo(i, j)
			if g and g.isOnline and g.wowProjectID == WOW_PROJECT_ID and g.gameAccountID then
				out[#out + 1] = g.gameAccountID
			end
		end
	end
	return out
end

local function ownMessage()
	local c = ns.Scores.Char(ns.PlayerName())
	if c.best < 1 then
		return nil
	end
	return ("S|%d|%d|%d"):format(ns.World.RULES, c.best, c.week)
end

-- target: "guild", "realm" or a friend's account number. Equal waiting messages are replaced.
local function enqueue(target, text)
	for _, q in ipairs(queue) do
		if q.target == target and q.text:sub(1, 1) == text:sub(1, 1) then
			q.text = text
			return
		end
	end
	if #queue < 60 then
		queue[#queue + 1] = { target = target, text = text, tries = 0 }
	end
end

local function deliver(q)
	if q.target == "guild" then
		if not IsInGuild() then
			return "keine Gilde"
		end
		return C_ChatInfo.SendAddonMessage(PREFIX, q.text, "GUILD")
	elseif q.target == "realm" then
		local id = Channel.Number()
		if not id then
			return "kein Kanal"
		end
		return C_ChatInfo.SendAddonMessage(PREFIX, q.text, "CHANNEL", id)
	end
	return C_BattleNet.SendGameData(q.target, PREFIX, q.text)
end

local waitUntil = 0
function Sync.Pump()
	if #queue == 0 or GetTime() < waitUntil then
		return
	end
	if not settings().share then
		wipe(queue)
		return
	end
	if locked() then
		waitUntil = GetTime() + 15
		return
	end
	local q = table.remove(queue, 1)
	local result = deliver(q)
	local ok = result == true or result == nil or result == Enum.SendAddonMessageResult.Success
	Sync.stats.lastResult = tostring(result)
	if ok and q.target == "realm" then
		Channel.Sent()
	end
	local where = type(q.target) == "number" and "freund" or q.target
	if ok then
		Sync.stats.sent = Sync.stats.sent + 1
		ns.Log("SENT", where, q.text:sub(1, 1), "Ergebnis", result)
		return
	end
	Sync.stats.failed = Sync.stats.failed + 1
	ns.Log("SEND FAILED", where, q.text:sub(1, 1), "Ergebnis", result, "Versuch", q.tries + 1)
	-- Throttled or locked: the message is fine, only the timing is not. It stays first and does not expire.
	if LATER[result] then
		table.insert(queue, 1, q)
		waitUntil = GetTime() + 5
		return
	end
	-- Other errors: three attempts at most
	if type(result) == "number" and q.tries < 2 then
		q.tries = q.tries + 1
		queue[#queue + 1] = q
		waitUntil = GetTime() + 10
	end
end

local function realmReady()
	return settings().realm and Channel.Number() ~= nil
end

function Sync.ShareOwn()
	local text = settings().share and ownMessage()
	if not text then
		return
	end
	if IsInGuild() then
		enqueue("guild", text)
		lastAnswer.guild = GetTime()
	end
	if realmReady() then
		enqueue("realm", text)
		lastAnswer.realm = GetTime()
	end
	for _, id in ipairs(friendAccounts()) do
		enqueue(id, text)
	end
end

-- Show our own score and ask others for theirs
local function hello(scope, again)
	if not settings().share then
		return
	end
	local key, now = scope .. ":" .. ns.PlayerName(), ns.Scores.Now()
	if not again and now - (ns.db.hello[key] or 0) < HELLO_GAP then
		return
	end
	ns.db.hello[key] = now
	local ask, text = ("H|%d"):format(ns.World.RULES), ownMessage()
	local targets = { scope }
	if scope == "friends" then
		targets = friendAccounts()
	end
	for _, target in ipairs(targets) do
		enqueue(target, ask)
		if text then
			enqueue(target, text)
		end
	end
	if ANSWER_GAP[scope] and text then
		lastAnswer[scope] = GetTime()
	end
	ns.Log("HELLO", scope, "targets", #targets)
end

-- Answers are delayed at random so that not everyone sends at once
local function answer(scope)
	if not ownMessage() or answerDue[scope] then
		return
	end
	-- Just sent: postpone the answer to the end of the minimum gap, do not drop it
	local last = lastAnswer[scope]
	local wait = last and math.max(0, ANSWER_GAP[scope] - (GetTime() - last)) or 0
	answerDue[scope] = true
	ns.After(wait + (scope == "realm" and math.random(5, 60) or math.random(1, 8)), function()
		answerDue[scope] = nil
		local text = ownMessage()
		if text and settings().share and (scope ~= "realm" or realmReady()) then
			enqueue(scope, text)
			lastAnswer[scope] = GetTime()
		end
	end)
end

---------------------------------------------------------------- Receiving

local function isAsk(text)
	return not ns.IsSecret(text) and text == ("H|%d"):format(ns.World.RULES)
end

local scopeOf = { GUILD = "guild", CHANNEL = "realm" }

ns.On("CHAT_MSG_ADDON", function(prefix, text, chatType, sender)
	if ns.IsSecret(prefix) or ns.IsSecret(text) or ns.IsSecret(chatType) or prefix ~= PREFIX then
		return
	end
	local scope, name = scopeOf[chatType], ns.CleanSender(sender)
	if not scope or not name or not settings().share then
		return
	end
	if name == ns.PlayerName() then
		-- Our own message came back: the way works, even if nobody else is there right now
		if scope == "realm" then
			Channel.Echo()
		end
		ns.Log("ECHO", scope)
		return
	end
	if scope == "realm" and not settings().realm then
		return
	end
	Sync.stats.received = Sync.stats.received + 1
	ns.Log("RECEIVED", scope, text:sub(1, 1), "Name mit Leerzeichen", name:find(" ", 1, true) ~= nil,
		"mit Realm", name:find("-", 1, true) ~= nil)
	if isAsk(text) then
		answer(scope)
		return
	end
	local best, week = Sync.Parse(text)
	if best then
		Sync.Store(scope, name, best, week)
	else
		Sync.stats.rejected = Sync.stats.rejected + 1
	end
end)

ns.On("BN_CHAT_MSG_ADDON", function(prefix, text, _, senderID)
	if ns.IsSecret(prefix) or ns.IsSecret(text) or prefix ~= PREFIX or not settings().share then
		return
	end
	local info = C_BattleNet.GetGameAccountInfoByID(senderID)
	local name = info and info.characterName
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		ns.Log("RECEIVED", "friend", "without name")
		return
	end
	Sync.stats.received = Sync.stats.received + 1
	ns.Log("RECEIVED", "friend", text:sub(1, 1), "Name mit Leerzeichen", name:find(" ", 1, true) ~= nil)
	if isAsk(text) then
		local own = ownMessage()
		if own then
			enqueue(senderID, own)
		end
		return
	end
	local best, week = Sync.Parse(text)
	if best then
		Sync.Store("friends", name, best, week)
	else
		Sync.stats.rejected = Sync.stats.rejected + 1
	end
end)

---------------------------------------------------------------- Realm channel

-- The channel is up. again: send once more in any case, after a switch or without an echo
function Sync.OnChannel(again)
	hello("realm", again)
end

function Sync.ApplySettings()
	ns.Channel.Apply()
end

function Sync.Status()
	local s = Sync.stats
	return {
		L.STATUS_SENT:format(s.sent, s.failed, s.received, s.rejected, s.lastResult),
		L.STATUS_CHANNEL:format(Channel.Status(), Channel.echoes),
		L.STATUS_FRIENDS:format(#friendAccounts()),
	}
end

ns.OnStart(function()
	local result = C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	ns.Log("PREFIX", "result", result)
	C_Timer.NewTicker(SEND_EVERY, function()
		ns.Safe(Sync.Pump)
	end)
	ns.After(12, function()
		if IsInGuild() then
			hello("guild")
		end
		hello("friends")
	end)
end)
