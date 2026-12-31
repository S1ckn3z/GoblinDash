-- Own records: top 3 overall and per week, best per route, best per character
local _, ns = ...

local Scores = {}
ns.Scores = Scores

function Scores.Now()
	return GetServerTime()
end

-- Time of the next weekly reset, rounded to the hour
function Scores.WeekEnd()
	local left = C_DateAndTime.GetSecondsUntilWeeklyReset()
	if not left or left <= 0 then
		left = 7 * 86400
	end
	return math.floor((Scores.Now() + left) / 3600 + 0.5) * 3600
end

local function insertTop(list, entry)
	local at = #list + 1
	for i, e in ipairs(list) do
		if entry.score > e.score then
			at = i
			break
		end
	end
	if at > 3 then
		return nil
	end
	table.insert(list, at, entry)
	list[4] = nil
	return at
end

-- List of the current week; an expired one is cleared
function Scores.WeekTop()
	local week = ns.db.week
	if not week.ends or week.ends <= Scores.Now() then
		week.ends, week.top = Scores.WeekEnd(), {}
	end
	week.top = week.top or {}
	return week.top
end

function Scores.Char(name)
	local c = ns.db.chars[name]
	if not c then
		c = { best = 0, week = 0, ends = 0 }
		ns.db.chars[name] = c
	end
	if c.ends <= Scores.Now() then
		c.week, c.ends = 0, Scores.WeekEnd()
	end
	return c
end

-- run: score, coins, routeKey, routeName, routeScore (score at landing, otherwise nil)
-- Returns { rank, routeBest, best, week }.
function Scores.Submit(run)
	local db = ns.db
	db.runs = db.runs + 1
	db.coins = db.coins + run.coins
	local result = {}
	if run.score <= 0 then
		return result
	end
	local name = ns.PlayerName()
	local function entry()
		return { score = run.score, coins = run.coins, route = run.routeName, key = run.routeKey,
			t = Scores.Now(), char = name }
	end
	result.rank = insertTop(db.top, entry())
	insertTop(Scores.WeekTop(), entry())

	if run.routeKey then
		local score = run.routeScore or run.score
		local old = db.routes[run.routeKey]
		if score > 0 and (not old or score > old.score) then
			db.routes[run.routeKey] = { score = score, route = run.routeName, t = Scores.Now(), char = name }
			result.routeBest = true
		end
	end

	local c = Scores.Char(name)
	if run.score > c.best then
		c.best, result.best = run.score, true
	end
	if run.score > c.week then
		c.week, result.week = run.score, true
	end
	ns.Log("RUN", "score", run.score, "coins", run.coins, "rank", result.rank or "-", "Route", run.routeKey or "free")
	if result.best or result.week then
		ns.Sync.ShareOwn()
	end
	return result
end

function Scores.Record()
	return ns.db.top[1] and ns.db.top[1].score or 0
end

function Scores.RouteList(limit)
	local list = {}
	for _, e in pairs(ns.db.routes) do
		list[#list + 1] = e
	end
	table.sort(list, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return (a.t or 0) > (b.t or 0)
	end)
	for i = #list, limit + 1, -1 do
		list[i] = nil
	end
	return list
end
