-- Exchange of best scores with guild, friends and realm.
-- "S|rules|best|best of the week": everyone reports themselves. The name comes from the game, not from the message.
-- "H|rules": asks for answers after logging in.
-- "L|rules|name:best:week:time;...": guild only, passes on the scores of members who are not there to answer.
--   time = when that player last reported. The newest report wins, so a player's own report always replaces passed-on ones.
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
local LIST_TOP = 20 -- passed on: the best so many of all time and of the week
local MAX_TEXT = 250
local REALM_TOP = 10 -- on the realm these always answer, and about as many of the others
local DAY = 86400
-- Flood guard: messages per sender and minute, then the sender is ignored for a while
local FLOOD, FLOOD_LIST, FLOOD_TIME, IGNORE = 20, 40, 60, 600

Sync.stats = { sent = 0, failed = 0, received = 0, rejected = 0, lastResult = "-" }
local codes = Enum.SendAddonMessageResult
local LATER = {
	[codes.AddonMessageThrottle or 3] = true,
	[codes.ChannelThrottle or 8] = true,
	[codes.AddOnMessageLockdown or 11] = true,
}
-- One queue per way, so that a throttled realm channel does not hold up guild and friends
local LANES = { "guild", "realm", "friends" }
local LANE_MAX = 200
local queues, waitUntil = { guild = {}, realm = {}, friends = {} }, {}
local lastAnswer, answerDue = {}, {}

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

---------------------------------------------------------------- Guild members

local members -- set of name keys; nil as long as the list is missing or incomplete

local function nameKey(name)
	return (name:gsub("%-", " "):lower())
end

-- Only a complete list in which we find ourselves counts. Otherwise a list that is still loading, or names in an
-- unexpected form, would remove everyone.
local function readRoster()
	members = nil
	local total = IsInGuild() and GetNumGuildMembers() or 0
	if ns.IsSecret(total) or total < 1 then
		return
	end
	local set = {}
	for i = 1, total do
		local name = GetGuildRosterInfo(i)
		if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
			return
		end
		set[nameKey(name)] = true
		set[nameKey((name:gsub("%-[^%-]*$", "")))] = true -- without the realm
	end
	if set[nameKey(ns.PlayerName())] then
		members = set
	end
	ns.Log("ROSTER", "members", total, "found ourselves", members ~= nil)
end

local function dropFormerMembers()
	local bucket = members and Sync.Bucket("guild")
	if not bucket then
		return
	end
	local now, gone = ns.Scores.Now(), 0
	for name, e in pairs(bucket) do
		-- Heard from them just now: they are in the guild, the list is only behind
		local fresh = not e.told and now - (e.seen or 0) < 3600
		if not fresh and not members[nameKey(name)] then
			bucket[name] = nil
			gone = gone + 1
		end
	end
	if gone > 0 then
		ns.Log("ROSTER", "removed", gone)
		ns.Window.RefreshRanking()
	end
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

-- target: "guild", "realm" or a friend's account number. A waiting message of the same kind is replaced, lists are not.
-- build: writes the text only when it is sent, nil = nothing left to say
local function enqueue(target, text, build)
	local queue = queues[type(target) == "number" and "friends" or target]
	for _, q in ipairs(queue) do
		if q.target == target and q.text:sub(1, 1) == text:sub(1, 1) and text:sub(1, 1) ~= "L" then
			q.text = text
			return
		end
	end
	if #queue < LANE_MAX then
		queue[#queue + 1] = { target = target, text = text, tries = 0, build = build }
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

local function holdAll(seconds)
	for _, lane in ipairs(LANES) do
		waitUntil[lane] = GetTime() + seconds
	end
end

local function send(lane)
	local queue = queues[lane]
	local q = table.remove(queue, 1)
	if q.build then
		q.text, q.build = q.build(), nil
		if not q.text then
			return
		end
	end
	local result = deliver(q)
	local ok = result == true or result == nil or result == Enum.SendAddonMessageResult.Success
	Sync.stats.lastResult = tostring(result)
	if ok then
		if lane == "realm" then
			Channel.Sent()
		end
		Sync.stats.sent = Sync.stats.sent + 1
		ns.Log("SENT", lane, q.text:sub(1, 1), "Ergebnis", result)
		return
	end
	Sync.stats.failed = Sync.stats.failed + 1
	ns.Log("SEND FAILED", lane, q.text:sub(1, 1), "Ergebnis", result, "Versuch", q.tries + 1)
	-- Throttled or locked: the message is fine, only the timing is not. It stays first and does not expire.
	if LATER[result] then
		table.insert(queue, 1, q)
		if result == (codes.ChannelThrottle or 8) then
			waitUntil[lane] = GetTime() + 5
		else
			holdAll(5)
		end
		return
	end
	-- Other errors: three attempts at most
	if type(result) == "number" and q.tries < 2 then
		q.tries = q.tries + 1
		queue[#queue + 1] = q
		waitUntil[lane] = GetTime() + 10
	end
end

-- One message per call, the ways take turns. The game's limit applies to all of them together.
local turn = 0
function Sync.Pump()
	for _ = 1, #LANES do
		turn = turn % #LANES + 1
		local lane = LANES[turn]
		if #queues[lane] > 0 and GetTime() >= (waitUntil[lane] or 0) then
			if not settings().share then
				for _, l in ipairs(LANES) do
					wipe(queues[l])
				end
			elseif locked() then
				holdAll(15)
			else
				send(lane)
			end
			return
		end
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
	local ask, text = ("H|%d"):format(ns.World.RULES), ownMessage()
	if not again and now - (ns.db.hello[key] or 0) < HELLO_GAP then
		-- Do not ask again so soon. But only a message of our own proves that the realm channel works.
		if scope == "realm" then
			enqueue("realm", text or ask)
		end
		return
	end
	ns.db.hello[key] = now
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

-- On a busy realm not everyone answers: always the best, so that the top is right, and about as many of the others
local function chosen()
	local now, count = ns.Scores.Now(), 1
	for _, e in pairs(Sync.Bucket("realm")) do
		if now - (e.seen or 0) < DAY then
			count = count + 1
		end
	end
	if count <= 2 * REALM_TOP then
		return true
	end
	for _, week in ipairs({ false, true }) do
		for i, e in ipairs(Sync.List("realm", week)) do
			if i > REALM_TOP then
				break
			elseif e.me then
				return true
			end
		end
	end
	return math.random() < REALM_TOP / (count - REALM_TOP)
end

-- Answers are delayed at random so that not everyone sends at once
local function answer(scope)
	if not ownMessage() or answerDue[scope] or (scope == "realm" and not chosen()) then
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

---------------------------------------------------------------- Passing on guild scores

local heard = {} -- name -> newest report that went through the guild since the last question: { best, week, seen }
local listDue

local function noteHeard(name, best, week, seen)
	local old = heard[name]
	if not old or seen >= old.seen then
		heard[name] = { best = best, week = week, seen = seen }
	end
end

-- Two clients note the same report a second apart. So a later time alone is no news, the scores have to differ.
local function isNews(name, best, week, seen)
	local h = heard[name]
	return not h or (seen > h.seen and (best ~= h.best or week ~= h.week))
end

-- The best of all time and of the week that nobody has reported since the last question
local function toPassOn()
	local out, taken = {}, {}
	local bucket, now = Sync.Bucket("guild"), ns.Scores.Now()
	if not bucket then
		return out
	end
	for _, week in ipairs({ false, true }) do
		local n = 0
		for _, item in ipairs(Sync.List("guild", week)) do
			local e = bucket[item.name]
			if not item.me and e then
				n = n + 1
				if n > LIST_TOP then
					break
				end
				local seen, thisWeek = e.seen or 0, (e.ends or 0) > now and e.week or 0
				if not taken[item.name] and isNews(item.name, e.best, thisWeek, seen) and not item.name:find("[:;|%c]")
					and (not members or members[nameKey(item.name)] or not e.told) then
					taken[item.name] = true
					out[#out + 1] = { name = item.name, best = e.best, week = thisWeek, seen = seen,
						text = ("%s:%d:%d:%d"):format(item.name, e.best, thisWeek, seen) }
				end
			end
		end
	end
	return out
end

local function listText()
	local text, count = ("L|%d|"):format(ns.World.RULES), 0
	for _, e in ipairs(toPassOn()) do
		local longer = text .. (count > 0 and ";" or "") .. e.text
		if #longer > MAX_TEXT then
			break
		end
		text, count = longer, count + 1
		noteHeard(e.name, e.best, e.week, e.seen)
	end
	ns.Log("LIST", "passed on", count)
	return count > 0 and text or nil
end

-- One message at a time: whatever somebody else passes on in the meantime is left out of the next one
local function passOn()
	listDue = nil
	if not settings().share or not IsInGuild() or #toPassOn() == 0 then
		return
	end
	if #queues.guild == 0 then
		enqueue("guild", "L", listText)
	end
	listDue = true
	ns.After(3, passOn)
end

-- Somebody asked. First the members who are online answer themselves, then the rest is passed on.
local function offerList()
	wipe(heard)
	if not listDue then
		listDue = true
		ns.After(math.random(100, 400) / 10, passOn)
	end
end

local function storeTold(name, best, week, seen)
	local bucket, now = Sync.Bucket("guild"), ns.Scores.Now()
	best, week, seen = tonumber(best), tonumber(week), tonumber(seen)
	if not bucket or #name < 2 or #name > 60 or best < 1 or best > MAX_SCORE or week > best or seen < 1 or seen > now + 60
		or (members and not members[nameKey(name)]) then
		return false
	end
	noteHeard(name, best, week, seen)
	local old = bucket[name]
	if name == ns.PlayerName() or (old and (old.seen or 0) >= seen) then
		return true
	end
	local ends = ns.Scores.WeekEnd()
	if seen < ends - 7 * DAY then
		week = 0 -- reported before the weekly reset
	end
	bucket[name] = { best = best, week = week, ends = ends, seen = seen, told = true }
	return true
end

local function receiveList(body)
	local good, wrong = 0, 0
	for part in body:gmatch("[^;]+") do
		local name, best, week, seen = part:match("^([^:|%c]+):(%d+):(%d+):(%d+)$")
		if name and storeTold(name, best, week, seen) then
			good = good + 1
		else
			wrong = wrong + 1
		end
	end
	ns.Log("LIST", "received", good, "rejected", wrong)
	if good == 0 or wrong > 0 then
		Sync.stats.rejected = Sync.stats.rejected + 1
	end
	if good > 0 then
		prune(Sync.Bucket("guild"))
		ns.Window.RefreshRanking()
	end
end

---------------------------------------------------------------- Receiving

local counts, countAt, ignored = {}, 0, {}
local function flooding(sender, text)
	local now = GetTime()
	if now - countAt >= FLOOD_TIME then
		counts, countAt = {}, now
		for who, till in pairs(ignored) do
			if till <= now then
				ignored[who] = nil
			end
		end
	end
	local list = text:sub(1, 2) == "L|"
	local slot = (list and "L" or "S") .. sender
	counts[slot] = (counts[slot] or 0) + 1
	if counts[slot] > (list and FLOOD_LIST or FLOOD) then
		if not ignored[sender] then
			ns.Log("IGNORED", "too many messages")
		end
		ignored[sender] = now + IGNORE
	end
	return (ignored[sender] or 0) > now
end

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
	if flooding(scope .. ":" .. name, text) then
		return
	end
	Sync.stats.received = Sync.stats.received + 1
	ns.Log("RECEIVED", scope, text:sub(1, 1), "Name mit Leerzeichen", name:find(" ", 1, true) ~= nil,
		"mit Realm", name:find("-", 1, true) ~= nil)
	if isAsk(text) then
		answer(scope)
		if scope == "guild" then
			offerList()
		end
		return
	end
	local list = scope == "guild" and text:match("^L|" .. ns.World.RULES .. "|(.+)$")
	if list then
		receiveList(list)
		return
	end
	local best, week = Sync.Parse(text)
	if best then
		Sync.Store(scope, name, best, week)
		if scope == "guild" then
			noteHeard(name, best, week, ns.Scores.Now())
		end
	else
		Sync.stats.rejected = Sync.stats.rejected + 1
	end
end)

ns.On("BN_CHAT_MSG_ADDON", function(prefix, text, _, senderID)
	if ns.IsSecret(prefix) or ns.IsSecret(text) or prefix ~= PREFIX or not settings().share then
		return
	end
	if flooding("friend:" .. tostring(senderID), text) then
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

---------------------------------------------------------------- Guild: logging in, joining, leaving

local started, guildless, greeted, rosterDue

local function greetGuild()
	if not started then
		return
	end
	if not IsInGuild() then
		guildless, greeted, members = true, nil, nil
		return
	end
	local guild = GetGuildInfo("player")
	if not guild or ns.IsSecret(guild) or guild == greeted then
		return
	end
	greeted = guild
	C_GuildInfo.GuildRoster()
	hello("guild", guildless) -- just joined: ask in any case
	guildless = false
end

ns.On("PLAYER_GUILD_UPDATE", function()
	ns.After(2, greetGuild)
end)

-- Comes often in large guilds: read the list once for several events
ns.On("GUILD_ROSTER_UPDATE", function()
	if rosterDue then
		return
	end
	rosterDue = true
	ns.After(2, function()
		rosterDue = nil
		greetGuild()
		readRoster()
		dropFormerMembers()
	end)
end)

ns.OnStart(function()
	local result = C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	ns.Log("PREFIX", "result", result)
	C_Timer.NewTicker(SEND_EVERY, function()
		ns.Safe(Sync.Pump)
	end)
	ns.After(12, function()
		started = true
		greetGuild()
		hello("friends")
	end)
end)
