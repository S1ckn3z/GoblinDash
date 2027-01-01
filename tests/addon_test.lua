-- The whole addon in the simulated environment: flight, combat, landing, reload, rankings, settings
local Mock = assert(loadfile("tests/mock.lua"))()
local function eq(a, b, what)
	if a ~= b then error((what or "value") .. ": " .. tostring(a) .. " instead of " .. tostring(b), 2) end
end
local function has(text, part) if not text:find(part, 1, true) then error("text missing: " .. part .. "\nin:\n" .. text, 2) end end
local function lacks(text, part) if text:find(part, 1, true) then error("unexpected text: " .. part, 2) end end
local function clean(c) if #c.errors > 0 then error("error in the addon: " .. c.errors[1], 2) end end
local function dbg(c) return c.ns.Window.Debug() end
local function slots()
	return {
		{ id = 23, name = "Orgrimmar, Durotar" },
		{ id = 25, name = "Crossroads, Brachland", hops = { 2 } },
		{ id = 77, name = "Camp Taurajo, Brachland", hops = { 2, 3 } },
		{ id = 2, name = "Stormwind, Elwynn", hops = { 4 } },
	}
end
local function fly(c, slot)
	c.slots, c.at = slots(), 1
	c:Fire("TAXIMAP_OPENED", 1)
	c.env.TakeTaxiNode(slot)
	c:Run(1)
	c.taxi = true
	c:Run(0.5)
end
-- Runs into the first obstacle
local function die(c)
	local n = 0
	while dbg(c).world.state == "run" do c:Run(0.1) n = n + 1 assert(n < 600) end
end

local tests = {}
local function test(name, fn) tests[#tests + 1] = { name, fn } end

test("Free play: open, click, hit, record, restart", function()
	local c = Mock.New(Mock.NewBus(), { name = { "Zinni", "Sprocket" } })
	c.env.SlashCmdList.GOBLINDASH("")
	local d = dbg(c)
	eq(d.win:IsShown(), true, "window open")
	eq(d.theme, "savanna", "world in Durotar")
	has(c:Texts(), "Zum Starten klicken") has(c:Texts(), "Freies Spiel")
	eq(c:Key("SPACE"), true, "in free play Space belongs to WoW before the start")
	eq(d.world.state, "ready")
	d.field.scripts.OnMouseDown(d.field, "LeftButton")
	eq(d.world.state, "run")
	eq(c:Key("SPACE"), false, "Space is captured during a run")
	eq(c:Key("W"), true, "W still reaches WoW")
	eq(c:Key("SPACE", true), false)
	eq(c:Key("W", true), true, "releasing W reaches WoW")
	die(c)
	has(c:Texts(), "Neuer Rekord!") has(c:Texts(), "Klick: noch einmal")
	eq(#c.ns.db.top, 1) eq(c.ns.db.top[1].char, "Zinni Sprocket")
	eq(c:Key("SPACE"), false, "no jump right after the hit")
	c:Run(1)
	eq(c:Key("SPACE"), true)
	d.field.scripts.OnMouseDown(d.field, "LeftButton")
	eq(dbg(c).world.state, "run")
	c:Key("ESCAPE")
	eq(d.win:IsShown(), false) eq(dbg(c).paused, "user", "closing pauses")
	c.env.SlashCmdList.GOBLINDASH("")
	has(c:Texts(), "Pause")
	c:Click("Beenden und werten")
	eq(dbg(c).world.state, "over") eq(c.ns.db.runs, 2)
	clean(c)
end)

test("Ducking with key and mouse", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	c.ns.Window.Open()
	local d = dbg(c)
	d.field.scripts.OnMouseDown(d.field, "LeftButton")
	d.world.obstacles = {}
	c:Run(1.2)
	c:Key("S") eq(d.world:IsLow(), true)
	c:Key("S", true) eq(d.world:IsLow(), false)
	d.field.scripts.OnMouseDown(d.field, "RightButton") eq(d.world:IsLow(), true)
	c:Key("S", true) eq(d.world:IsLow(), true, "right click still holds")
	d.field.scripts.OnMouseUp(d.field, "RightButton") eq(d.world:IsLow(), false)
	clean(c)
end)

test("Flight: route, time, start with Space, landing, keep playing, best score of the route", function()
	local c = Mock.New(Mock.NewBus(), { name = { "Zinni", "Sprocket" } })
	fly(c, 3)
	local d = dbg(c)
	eq(d.win:IsShown(), true, "opens at take-off")
	local f = c.ns.Flight.current
	eq(f.timeKey, "23>25>77") eq(f.key, "23>77") eq(f.name, "Orgrimmar › Camp Taurajo")
	assert(f.total > 60, "Flugzeit " .. tostring(f.total))
	has(c:Texts(), "Orgrimmar › Camp Taurajo") has(c:Texts(), "Leertaste zum Starten") has(c:Texts(), "Flugzeit")
	eq(c:Key("SPACE"), false) eq(d.world.state, "run")
	d.world.obstacles = {} d.world.next = 1e9
	c:Run(20)
	c.taxi = false
	c:Run(0.5)
	eq(dbg(c).paused, "landing") has(c:Texts(), "Du bist gelandet")
	eq(c:Key("SPACE"), true, "keys are free after the landing")
	local landed = d.world:Score()
	c:Run(2) eq(d.world:Score(), landed, "pause stops the game")
	c:Click("Weiterspielen")
	c:Run(1) eq(d.world:Score(), landed, "countdown stops the game")
	c:Run(2.2) d.world.next = 1e9
	c:Run(5)
	assert(d.world:Score() > landed)
	d.world.obstacles = { { k = "s", v = 0, x = 60 } }
	die(c)
	eq(c.ns.db.routes["23>77"].score, landed, "best score of the route counts until landing")
	assert(c.ns.db.top[1].score > landed) eq(c.ns.db.top[1].route, "Orgrimmar › Camp Taurajo")
	assert(math.abs(c.ns.db.times["23>25>77"] - 20) <= 2, "gemessene Zeit " .. tostring(c.ns.db.times["23>25>77"]))
	fly(c, 3)
	eq(c.ns.Flight.current.measured, true) assert(c.ns.Flight.current.total <= 22)
	clean(c)
end)

test("Flight without playing: window closes at landing, auto open can be turned off", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" }, faction = "Alliance" })
	fly(c, 4)
	eq(dbg(c).win:IsShown(), true) eq(dbg(c).theme, "green")
	c:Run(3) c.taxi = false c:Run(0.5)
	eq(dbg(c).win:IsShown(), false)
	c.ns.db.settings.autoOpen = false
	fly(c, 2)
	eq(dbg(c).win:IsShown(), false)
	c.env.SlashCmdList.GOBLINDASH("")
	has(c:Texts(), "Crossroads")
	clean(c)
end)

test("An early landing does not spoil the flight time", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	fly(c, 3)
	local total = c.ns.Flight.current.total
	c.env.TaxiRequestEarlyLanding()
	local _, shown = c.ns.Flight.Progress()
	assert(shown < total, "next stop")
	c:Run(10) c.taxi = false c:Run(0.5)
	eq(next(c.ns.db.times), nil)
	clean(c)
end)

test("Reload during a flight", function()
	local bus = Mock.NewBus()
	local c = Mock.New(bus, { name = { "A" } })
	fly(c, 2)
	c:Key("SPACE")
	dbg(c).world.obstacles = {} dbg(c).world.next = 1e9
	c:Run(10)
	c:Fire("PLAYER_LOGOUT")
	eq(#c.ns.db.top, 1, "running game scored")
	bus.clients = {}
	local env = c.env
	-- new client, still in the air
	local probe = Mock.New
	local old = env.GoblinDashDB
	local db = old
	local n = probe(bus, { name = { "A" }, db = db, server = c.server + 4 })
	eq(n.ns.Flight.current, nil)
	bus.clients = {}
	db.flights["Player-1-1"] = { name = "X › Y", timeKey = "1>2", key = "1>2", began = c.server - 10, total = 60 }
	local m = Mock.New(bus, { name = { "A" }, db = db, server = c.server + 4 })
	m.taxi = true
	m.ns.db.flights["Player-1-1"] = { name = "X › Y", timeKey = "1>2", key = "1>2", began = math.floor(m.server) - 14, total = 60 }
	m.ns.Flight.Restore()
	m:Run(1)
	eq(m.ns.Flight.current.name, "X › Y")
	local e = m.ns.Flight.Progress()
	assert(e > 13 and e < 17, "vergangen " .. e)
	m.taxi = false m:Run(0.5)
	eq(m.ns.db.times["1>2"], nil, "not measured after a reload")
	clean(c) clean(n) clean(m)
end)

test("Combat: window gone, no locked calls, countdown afterwards", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	c.ns.Window.Open()
	local d = dbg(c)
	d.field.scripts.OnMouseDown(d.field, "LeftButton")
	d.world.obstacles = {} d.world.next = 1e9
	c:Run(2)
	c:Fire("PLAYER_REGEN_DISABLED") c.combat = true
	eq(d.win:IsShown(), false) eq(c:Key("SPACE"), true)
	local score = d.world:Score()
	c:Run(3)
	c.combat = false c:Fire("PLAYER_REGEN_ENABLED")
	eq(d.win:IsShown(), true) c:Run(2.5) eq(d.world:Score(), score)
	c:Run(1.5) assert(d.world:Score() > score, "keeps running")
	-- opening in combat: only afterwards
	c:Key("ESCAPE")
	c:Fire("PLAYER_REGEN_DISABLED") c.combat = true
	c.env.SlashCmdList.GOBLINDASH("")
	eq(d.win:IsShown(), false) has(table.concat(c.printed, "\n"), "nach dem Kampf")
	c.combat = false c:Fire("PLAYER_REGEN_ENABLED") eq(d.win:IsShown(), true)
	eq(dbg(c).paused, "user", "own pause stays")
	clean(c)
end)

test("Reload in combat: keyboard is set up afterwards", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	c.combat = true
	c.ns.Window.Open()
	eq(dbg(c).win, nil)
	c.combat = false c:Fire("PLAYER_REGEN_ENABLED")
	assert(dbg(c).keys) clean(c)
end)

test("Exchange: guild, realm, friends, names with spaces", function()
	local bus = Mock.NewBus()
	local a = Mock.New(bus, { name = { "Zinni", "Sprocket" }, guild = "Zug", friends = true })
	local b = Mock.New(bus, { name = { "Berta", "Blitz" }, guild = "Zug" })
	local e = Mock.New(bus, { name = { "Emil", "Eis" }, friends = true })
	local function all(s) for _ = 1, s do a:Run(1, 10) b:Run(1, 10) e:Run(1, 10) end end
	local function score(c, n) c.ns.Scores.Submit({ score = n, coins = 3 }) end
	score(b, 900)
	all(40)
	eq(#a.channels, 3, "channel after General and Trade") eq(a.channels[3], "GoblinDashNet")
	score(a, 500) score(e, 700)
	all(20)
	local function names(c, scope, week)
		local o = {}
		for i, x in ipairs(c.ns.Sync.List(scope, week)) do o[i] = x.name .. "=" .. x.score end
		return table.concat(o, ", ")
	end
	eq(names(a, "guild"), "Berta Blitz=900, Zinni Sprocket=500")
	eq(names(a, "friends"), "Emil Eis=700, Zinni Sprocket=500")
	eq(names(a, "realm"), "Berta Blitz=900, Emil Eis=700, Zinni Sprocket=500")
	eq(names(e, "realm", true), "Berta Blitz=900, Emil Eis=700, Zinni Sprocket=500")
	eq(names(b, "guild"), "Berta Blitz=900, Zinni Sprocket=500")
	assert(a.ns.Channel.echoes > 0, "own message comes back")
	-- only name (from the game) and score are shared
	for _, m in ipairs(a.sent) do assert(m:match("^%u+:S|2|%d+|%d+$") or m:match("^%u+:H|2$") or m:match("^GUILD:L|2|"), m) end
	-- Display
	a.ns.Window.Open() a.ns.Window.ShowRanking("realm")
	has(a:Texts(), "Berta Blitz") has(a:Texts(), "Zinni Sprocket (du)")
	a:Click("Diese Woche") has(a:Texts(), "900")
	-- next week: weekly list empty, all time stays
	a.server = a.server + 8 * 86400
	eq(names(a, "realm", true), "") eq(names(a, "guild"), "Berta Blitz=900, Zinni Sprocket=500")
	a.ns.Window.ShowRanking("realm") has(a:Texts(), "Noch keine Einträge")
	-- a new client asks and gets answers
	b.server, e.server = a.server, a.server
	local n = Mock.New(bus, { name = { "Nora" }, guild = "Zug", server = a.server })
	local function wait(s) for _ = 1, s do a:Run(1, 10) b:Run(1, 10) e:Run(1, 10) n:Run(1, 10) end end
	wait(160)
	eq(names(n, "guild"), "Berta Blitz=900, Zinni Sprocket=500")
	wait(560)
	eq(names(n, "realm"), "Berta Blitz=900, Emil Eis=700, Zinni Sprocket=500")
	for _, x in ipairs({ a, b, e, n }) do clean(x) end
end)

test("Exchange: wrong and foreign messages, turning off, throttling, lockdown", function()
	local bus = Mock.NewBus()
	local a = Mock.New(bus, { name = { "A" }, guild = "Zug" })
	a:Run(30, 10)
	local function recv(text, kind, from) a:Fire("CHAT_MSG_ADDON", "GoblinDash1", text, kind or "GUILD", from or "Bösewicht") end
	for _, t in ipairs({ "S|2|999999999|1", "S|2|10|20", "S|1|10|5", "S|2|-5|0", "S|2|0|0", "S|2|5", "Quatsch", "", Mock.SECRET }) do
		recv(t)
	end
	eq(#a.ns.Sync.List("guild"), 0) eq(a.ns.Sync.stats.rejected, 8)
	a:Fire("CHAT_MSG_ADDON", Mock.SECRET, "S|2|10|5", "GUILD", "X") a:Fire("CHAT_MSG_ADDON", "Fremd", "S|2|10|5", "GUILD", "X")
	recv("S|2|10|5", "WHISPER") eq(#a.ns.Sync.List("guild"), 0)
	recv("S|2|10|5", "GUILD", "Karl Kurz-Everlook") eq(a.ns.Sync.List("guild")[1].name, "Karl Kurz")
	for i = 1, 300 do recv("S|2|" .. (1000 + i) .. "|5", "CHANNEL", "Name " .. i) end
	eq(#a.ns.Sync.List("realm"), 200, "list is limited") eq(a.ns.Sync.List("realm")[1].score, 1300)
	-- Throttled: try again later
	a.sendResult = 3
	a.ns.Scores.Submit({ score = 50, coins = 0 })
	a:Run(5, 10) a.sendResult = 0 local before = #a.sent a:Run(40, 10)
	assert(#a.sent > before, "Wiederholung nach Drosselung")
	a.lockdown = true a.ns.Scores.Submit({ score = 60, coins = 0 }) before = #a.sent a:Run(20, 10)
	eq(#a.sent, before, "locked: send nothing") a.lockdown = false a:Run(20, 10) assert(#a.sent > before)
	-- Turned off: leave the channel, send nothing
	a.ns.db.settings.share = false a.ns.Sync.ApplySettings()
	eq(a.env.GetChannelName("GoblinDashNet"), 0)
	before = #a.sent a.ns.Scores.Submit({ score = 70, coins = 0 }) recv("H|2") a:Run(60, 10) eq(#a.sent, before)
	a.ns.Window.Open() a.ns.Window.ShowRanking("guild") has(a:Texts(), "ausgeschaltet")
	-- full channel list
	local f = Mock.New(Mock.NewBus(), { name = { "F" } })
	for i = 1, 16 do f.channels[i] = "K" .. i end
	f:Run(40, 10) eq(f.env.GetChannelName("GoblinDashNet"), 0) has(f.ns.Sync.Status()[2], "kein freier")
	-- A slot becomes free: join automatically
	f.channels[16] = nil f:Run(5, 10) assert(f.env.GetChannelName("GoblinDashNet") > 0, "join later")
	clean(a) clean(f)
end)

test("Realm channel: silent, refused, password, left by hand, battleground, many channels", function()
	local function id(c, n) return c.env.GetChannelName(n) end
	local bus = Mock.NewBus()
	bus.silent = { GoblinDashNet = true }
	local a, b = Mock.New(bus, { name = { "A" } }), Mock.New(bus, { name = { "B" } })
	local function both(s) for _ = 1, s do a:Run(1, 10) b:Run(1, 10) end end
	a.ns.Scores.Submit({ score = 100, coins = 0 }) b.ns.Scores.Submit({ score = 200, coins = 0 })
	both(70)
	eq(id(a, "GoblinDashNet"), 0, "silent channel left") assert(id(a, "GoblinDashNet2") > 0) assert(id(b, "GoblinDashNet2") > 0)
	eq(#a.ns.Sync.List("realm"), 2, "scores arrive in the second channel") eq(#b.ns.Sync.List("realm"), 2)
	has(a.ns.Sync.Status()[2], "GoblinDashNet2 (funktioniert)")
	-- refused: next name, the first no longer uses a slot
	local c = Mock.New(Mock.NewBus(), { name = { "C" } })
	c.refuse = { GoblinDashNet = true } c:Run(40, 10)
	eq(id(c, "GoblinDashNet"), 0, "leftover removed") assert(id(c, "GoblinDashNet2") > 0)
	c:Fire("CHANNEL_PASSWORD_REQUEST", "Fremd") eq(c.hidden, nil)
	c:Fire("CHANNEL_PASSWORD_REQUEST", "GoblinDashNet2") c:Run(10, 10)
	eq(c.hidden, "CHAT_CHANNEL_PASSWORD") assert(id(c, "GoblinDashNet3") > 0)
	-- all names blocked: rest instead of endless attempts, start over after the pause
	local d = Mock.New(Mock.NewBus(), { name = { "D" } })
	d.refuse = { GoblinDashNet = true, GoblinDashNet2 = true, GoblinDashNet3 = true, GoblinDashNet4 = true }
	d:Run(120, 10) has(d.ns.Sync.Status()[2], "nicht möglich") eq(#d.channels, 2, "no leftovers")
	d.refuse = nil d:Run(600, 5) assert(id(d, "GoblinDashNet") > 0, "nach der Pause wieder")
	-- left by hand: do not go straight back into the same one
	local n = d.env.GetChannelName("GoblinDashNet")
	d.channels[n] = nil d:Run(5, 10) eq(id(d, "GoblinDashNet"), 0)
	-- a short loading screen does not count as leaving
	d.channels[n] = "GoblinDashNet" d:Run(20, 10) assert(id(d, "GoblinDashNet") > 0)
	-- no channel commands in battlegrounds
	local e = Mock.New(Mock.NewBus(), { name = { "E" } })
	e.instance = "pvp" e:Run(60, 10) eq(id(e, "GoblinDashNet"), 0) e.instance = nil e:Run(5, 10) assert(id(e, "GoblinDashNet") > 0)
	-- next to another addon with many channels
	local f = Mock.New(Mock.NewBus(), { name = { "F" } })
	for i = 1, 12 do f.channels[i] = "K" .. i end
	f:Run(20, 10) eq(f.channels[13], "GoblinDashNet")
	for _, x in ipairs({ a, b, c, d, e, f }) do clean(x) end
end)

local function best(c, n, week) local x = c.ns.Scores.Char(c.fullName) x.best, x.week = n, week or n end
local function list(c, scope, week)
	local o = {}
	for i, x in ipairs(c.ns.Sync.List(scope, week)) do o[i] = x.name .. "=" .. x.score end
	return table.concat(o, ", ")
end
local function run(seconds, ...) for _ = 1, seconds do for _, c in ipairs({ ... }) do c:Run(1, 5) end end end
local function count(c, pattern) local n = 0 for _, m in ipairs(c.sent) do if m:find(pattern) then n = n + 1 end end return n end
local function logout(bus, c) for i, x in ipairs(bus.clients) do if x == c then table.remove(bus.clients, i) end end end
local function recv(c, text, kind, from) c:Fire("CHAT_MSG_ADDON", "GoblinDash1", text, kind or "GUILD", from) end

test("Guild: scores of offline members are passed on", function()
	local bus = Mock.NewBus()
	bus.roster = { Zug = { "Anna Alt", "Berta Blitz", "Cora", "Dora" } }
	local a, b = Mock.New(bus, { name = { "Anna", "Alt" }, guild = "Zug" }), Mock.New(bus, { name = { "Berta", "Blitz" }, guild = "Zug" })
	local d = Mock.New(bus, { name = { "Dora" }, guild = "Zug" })
	best(a, 500, 300) best(b, 200)
	run(150, a, b, d) -- long enough that everyone may answer again
	logout(bus, a)
	b.sent, d.sent = {}, {}
	local c = Mock.New(bus, { name = { "Cora" }, guild = "Zug", server = b.server })
	run(180, b, c, d)
	eq(list(c, "guild"), "Anna Alt=500, Berta Blitz=200") eq(list(c, "guild", true), "Anna Alt=300, Berta Blitz=200")
	eq(count(b, "^GUILD:L.*Anna") + count(d, "^GUILD:L.*Anna"), 1, "what one passes on, the other leaves out")
	run(600, b, c, d) -- on the realm everyone pauses ten minutes between answers
	eq(list(c, "realm"), "Berta Blitz=200", "realm only direct reports")
	-- passed on again by somebody who only knows it from others, with the time of the original report
	eq(c.ns.db.ranks["guild:Zug:Everlook"]["Anna Alt"].seen, b.ns.db.ranks["guild:Zug:Everlook"]["Anna Alt"].seen)
	-- a list cannot replace a newer report, one's own score or the time of the future
	local now = math.floor(b.server)
	recv(b, "L|2|Anna Alt:9999:1:5;Berta Blitz:9999:1:" .. now .. ";Dora:9999:1:" .. now + 5000, nil, "Dora")
	eq(list(b, "guild"), "Anna Alt=500, Berta Blitz=200")
	-- a newer one does, but the player's own report always wins
	recv(b, "L|2|Anna Alt:800:1:" .. now, nil, "Dora") eq(list(b, "guild"), "Anna Alt=800, Berta Blitz=200")
	recv(b, "S|2|600|10", nil, "Anna Alt") eq(list(b, "guild"), "Anna Alt=600, Berta Blitz=200")
	-- strangers, nonsense, other ways
	for _, t in ipairs({ "L|2|Fremd:900:1:" .. now, "L|2|", "L|2|;;", "L|2|Dora:x:1:1", "L|1|Dora:5:1:" .. now, "L|2|Dora:5:9:" .. now }) do recv(b, t, nil, "Dora") end
	recv(b, "L|2|Dora:900:1:" .. now, "CHANNEL", "Dora")
	eq(list(b, "guild"), "Anna Alt=600, Berta Blitz=200")
	-- reported before the weekly reset: no weekly score
	recv(b, "L|2|Dora:900:900:" .. now - 8 * 86400, nil, "Cora")
	eq(list(b, "guild"), "Dora=900, Anna Alt=600, Berta Blitz=200") eq(list(b, "guild", true), "Berta Blitz=200, Anna Alt=10")
	for _, x in ipairs({ a, b, c, d }) do clean(x) end
end)

test("Guild: a long list goes out in parts, only the best 20", function()
	local bus = Mock.NewBus()
	local b = Mock.New(bus, { name = { "B" }, guild = "Zug" })
	run(20, b)
	for i = 1, 60 do recv(b, "S|2|" .. 100 + i .. "|" .. 61 - i, nil, "Langer Name" .. i) end
	local c = Mock.New(bus, { name = { "C" }, guild = "Zug", server = b.server })
	run(120, b, c)
	eq(#c.ns.Sync.List("guild"), 40, "20 of all time and 20 of the week")
	eq(c.ns.Sync.List("guild")[20].name, "Langer Name41") eq(c.ns.Sync.List("guild", true)[20].name, "Langer Name20")
	for _, m in ipairs(b.sent) do assert(#m <= 250 + 6, #m) end
	clean(b) clean(c)
end)

test("Guild: former members disappear, but only with a complete list; joining later", function()
	local bus = Mock.NewBus()
	local a = Mock.New(bus, { name = { "Anna", "Alt" }, guild = "Zug" })
	best(a, 5) run(20, a)
	recv(a, "S|2|70|5", nil, "Weg") recv(a, "S|2|60|5", nil, "Berta Blitz") recv(a, "S|2|50|5", nil, "Neu")
	a.server = a.server + 7200
	recv(a, "S|2|50|5", nil, "Neu")
	local function roster(names) bus.roster = { Zug = names } a:Fire("GUILD_ROSTER_UPDATE", true) a:Run(3, 5) end
	roster({}) eq(#a.ns.Sync.List("guild"), 4, "not loaded")
	roster({ "Berta Blitz", "Karl" }) eq(#a.ns.Sync.List("guild"), 4, "without ourselves")
	roster({ "Anna Alt", "Berta Blitz", Mock.SECRET }) eq(#a.ns.Sync.List("guild"), 4, "secret")
	roster({ "Anna-Alt", "Berta Blitz-Everlook" })
	eq(list(a, "guild"), "Berta Blitz=60, Neu=50, Anna Alt=5", "just heard: stays, even if the list is behind")
	-- joined after logging in: ask right away
	local opt = { name = { "Cora" }, server = a.server }
	local c = Mock.New(bus, opt)
	run(30, a, c) opt.guild = "Zug" c:Fire("PLAYER_GUILD_UPDATE", "player")
	run(150, a, c)
	has(list(c, "guild"), "Anna Alt=5") has(list(c, "guild"), "Berta Blitz=60")
	clean(a) clean(c)
end)

test("Realm: reload in a silent channel, own queue, flood, few answers on a busy realm", function()
	local bus = Mock.NewBus() bus.silent = { GoblinDashNet = true }
	for _, points in ipairs({ 100, 0 }) do
		local a = Mock.New(bus, { name = { "A" } }) best(a, points)
		a:Run(60, 5) has(a.ns.Sync.Status()[2], "GoblinDashNet2 (funktioniert)")
		logout(bus, a)
		local b = Mock.New(bus, { name = { "A" }, db = a.ns.db, server = a.server }) b.channels = a.channels
		b:Run(60, 5) has(b.ns.Sync.Status()[2], "GoblinDashNet2 (funktioniert)") clean(b)
		logout(bus, b)
	end
	-- only the realm channel is throttled: guild goes on, the realm message follows later
	local g = Mock.New(Mock.NewBus(), { name = { "G" }, guild = "Zug" }) best(g, 5) g:Run(60, 5)
	local send, blocked = g.env.C_ChatInfo.SendAddonMessage, true
	g.env.C_ChatInfo.SendAddonMessage = function(p, t, kind, to) if blocked and kind == "CHANNEL" then return 8 end return send(p, t, kind, to) end
	g.sent = {}
	for i = 1, 3 do best(g, 5 + i) g.ns.Sync.ShareOwn() g:Run(10, 5) end
	eq(count(g, "^GUILD:S"), 3) eq(count(g, "^CHANNEL"), 0)
	blocked = false g:Run(10, 5) eq(count(g, "^CHANNEL:S|2|8|"), 1)
	-- flood: ignored for ten minutes, others are not
	for i = 1, 100 do recv(g, "S|2|" .. 100 + i .. "|5", "CHANNEL", "Flut") end
	recv(g, "S|2|50|5", "CHANNEL", "Ruhig") eq(list(g, "realm"), "Flut=120, Ruhig=50, G=8")
	g:Run(700, 2) recv(g, "S|2|300|5", "CHANNEL", "Flut") has(list(g, "realm"), "Flut=300")
	-- busy realm: the best always answer, the others rarely
	local function answers(points)
		local n = 0
		for _ = 1, 30 do
			local c = Mock.New(Mock.NewBus(), { name = { "C" } }) best(c, points) c:Run(30, 2)
			for i = 1, 200 do recv(c, "S|2|" .. 100 + i .. "|" .. i, "CHANNEL", "N" .. i) end
			c.now = c.now + 700 c.sent = {}
			recv(c, "H|2", "CHANNEL", "Neu") c:Run(62, 2)
			n = n + math.min(1, count(c, "^CHANNEL:S")) clean(c)
		end
		return n
	end
	eq(answers(1000), 30) local few = answers(50) assert(few < 12, few)
	clean(g)
end)

test("Power-ups in the window: message, sound, display, coin account", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	c.ns.db.seenFlyers = 2 c.ns.Window.Open() c.ns.Window.Debug().field.scripts.OnMouseDown(c.ns.Window.Debug().field, "LeftButton")
	local w = dbg(c).world
	local function clear() w.obstacles, w.items, w.next = {}, {}, 1e9 end
	local function sprites(name)
		local n = 0
		for _, r in ipairs(c.regions) do if r.file and r.file:find("\\" .. name .. ".tga", 1, true) and Mock.visible(r) then n = n + 1 end end
		return n
	end
	clear() c:Run(0.8) eq(sprites("power"), 0)
	for _, x in ipairs({ { "magnet", "Magnet" }, { "shield", "Schild" }, { "double", "Doppelte Münzen" }, { "boots", "Raketenstiefel" } }) do
		w:Collect({ p = x[1] }) c:Run(0.05) has(c:Texts(), x[2]) eq(c.sounds[#c.sounds], "power")
	end
	eq(sprites("power"), 4) eq(sprites("bubble"), 1) eq(sprites("flame"), 1)
	c:Run(2) lacks(c:Texts(), "Raketenstiefel")
	w:Collect({ x = 0 }) eq(w.coins, 2, "doppelt")
	c:Run(6) eq(sprites("flame"), 0) c:Run(4) eq(sprites("power"), 1, "only the shield is left")
	w.obstacles = { { k = "s", v = 0, x = 40 } } c:Run(0.1) eq(w.state, "run") has(c:Texts(), "Schild zerbrochen") eq(sprites("bubble"), 0)
	eq(c.sounds[#c.sounds], "shield")
	w.obstacles = { { k = "s", v = 0, x = 40 } } c:Run(0.1) eq(w.state, "over") eq(c.ns.db.coins, 2) eq(sprites("power"), 0)
	clean(c)
end)

test("Characters: buy, choose, too expensive, hint after the run, saved choice", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	local W, F = c.ns.Window, c.ns.Figures
	W.Open()
	local function card(name)
		for _, r in ipairs(c.regions) do if r.scripts.OnClick and r.name and type(r.name) == "table" and r.name.text == name then return r end end
	end
	local function click(name) card(name).scripts.OnClick(card(name), "LeftButton") end
	local function hero(file)
		for _, r in ipairs(c.regions) do if r.file and r.file:find("\\" .. file .. ".tga", 1, true) and Mock.visible(r) then return true end end
		return false
	end
	c:Click("Figuren") eq(dbg(c).panel, "figures") has(c:Texts(), "Deine Münzen: 0") has(c:Texts(), "10.000 Münzen")
	click("Frost") has(c:Texts(), "fehlen noch 500") eq(F.Owns("frost"), false)
	c.ns.db.coins = 1600
	click("Frost") has(c:Texts(), "noch einmal auf Frost") eq(c.ns.db.coins, 1600, "first click does not buy")
	click("Glut") click("Frost") eq(c.ns.db.coins, 1600, "clicking another character cancels the question")
	click("Frost") eq(c.ns.db.coins, 1100) eq(F.Current().id, "frost") has(c:Texts(), "Ausgewählt")
	click("Frost") eq(c.ns.db.coins, 1100, "do not pay twice")
	click("Goblin") eq(F.Current().id, "goblin") click("Frost")
	-- an open question does not survive closing
	click("Glut") c:Key("ESCAPE") eq(dbg(c).panel, nil) c:Click("Figuren") click("Glut") eq(F.Owns("ember"), false)
	c:Click("Rangliste") eq(dbg(c).panel, "guild") c:Click("Figuren") eq(dbg(c).panel, "figures") c:Click("Figuren") eq(dbg(c).panel, nil)
	c:Run(0.1) eq(hero("frost_run"), true, "character in the game") eq(hero("run"), false)
	-- second page: new characters, opens with the chosen character
	c:Click("Figuren") eq(Mock.visible(card("Huhn")), false) c:Click("Weitere Figuren >")
	eq(Mock.visible(card("Huhn")), true) eq(Mock.visible(card("Frost")), false)
	c.ns.db.figures.owned.murl = true click("Murloc") eq(F.Current().id, "murl")
	c:Click("Figuren") c:Run(0.1) eq(hero("murl_run"), true) c:Click("Figuren") eq(Mock.visible(card("Murloc")), true)
	c:Click("< Goblins") click("Frost") c:Click("Figuren") c.ns.db.figures.owned.murl = nil
	-- Hint when the run makes a character affordable
	c.ns.db.coins = 1990 dbg(c).field.scripts.OnMouseDown(dbg(c).field, "LeftButton") c:Run(0.1)
	dbg(c).world.coins = 15 die(c) has(c:Texts(), "neue Figur freischalten") has(c:Texts(), "Schatten") eq(c.ns.db.coins, 2005 + dbg(c).world.coins - 15)
	clean(c)
	-- saved, even with new rules; nonsense falls back to the goblin
	local db = c.ns.db db.rules = 1
	local d = Mock.New(Mock.NewBus(), { name = { "B" }, db = db }) eq(d.ns.Figures.Current().id, "frost") eq(#d.ns.db.top, 0)
	for _, bad in ipairs({ 5, { current = "gold" }, { current = "x", owned = { x = true } }, { owned = 3 } }) do
		local e = Mock.New(Mock.NewBus(), { name = { "C" }, db = { figures = bad } }) eq(e.ns.Figures.Current().id, "goblin")
		e.env.SlashCmdList.GOBLINDASH("figuren") eq(dbg(e).panel, "figures") clean(e)
	end
end)

test("Public version: no test log, old lines deleted", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" }, version = "1.0.0", db = { log = { "old" }, coins = 7 } })
	c.ns.Window.Open() c:Run(30, 10) c.env.SlashCmdList.GOBLINDASH("log") c.env.SlashCmdList.GOBLINDASH("status")
	eq(c.env.GoblinDashDB.log, nil) eq(c.ns.db.coins, 7) eq(c.ns.earlyLog, nil) clean(c)
	local d = Mock.New(Mock.NewBus(), { name = { "A" }, version = "1.0.0-test" }) assert(#d.ns.db.log > 0) clean(d)
end)

test("Settings, minimap, commands, English", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" }, locale = "enUS" })
	c.env.GoblinDash_OnCompartmentClick("GoblinDash", "LeftButton")
	has(c:Texts(), "Click to start") lacks(c:Texts(), "Zum Starten")
	c.env.GoblinDashMinimapButton.scripts.OnClick(c.env.GoblinDashMinimapButton, "RightButton")
	eq(dbg(c).win:IsShown(), false)
	c:Click("+") eq(c.ns.db.settings.size, 1.25) c:Click("–") c:Click("–") c:Click("–") eq(c.ns.db.settings.size, 0.75)
	c:Click("Center window")
	for _, r in ipairs(c.regions) do
		if r.type == "CheckButton" then r:SetChecked(not r:GetChecked()) r.scripts.OnClick(r) end
	end
	for _, k in ipairs({ "autoOpen", "sound", "minimap", "share", "realm" }) do eq(c.ns.db.settings[k], false, k) end
	eq(c.env.GoblinDashMinimapButton:IsShown(), false)
	for _, k in ipairs({ "help", "log", "status", "options", "rank", "rangliste", "quatsch" }) do c.env.SlashCmdList.GOBLINDASH(k) end
	eq(c.ns.Number(1234567), "1,234,567") eq(c.ns.Number(999), "999") eq(c.ns.Clock(125), "2:05")
	clean(c)
	-- every German line has an English one and vice versa
	local d = Mock.New(Mock.NewBus(), { name = { "A" }, locale = "deDE" })
	for k, v in pairs(c.ns.L) do
		assert(d.ns.L[k], k)
		if type(v) == "string" then
			local x, y = select(2, v:gsub("%%[sd]", "")), select(2, d.ns.L[k]:gsub("%%[sd]", ""))
			if k ~= "DATE" then eq(y, x, "Platzhalter in " .. k) end
		end
	end
	for k in pairs(d.ns.L) do assert(c.ns.L[k], k) end
end)

test("Buttons: text fits, even if the font is loaded later", function()
	for _, locale in ipairs({ "deDE", "enUS" }) do
		local c = Mock.New(Mock.NewBus(), { name = { "A" }, guild = "Zug", locale = locale })
		local W, seen = c.ns.Window, 0
		local function check(exact)
			for _, r in ipairs(c.regions) do
				if r.type == "Button" and r.label and Mock.visible(r) then
					local _, n = r.label.text:gsub("[^\128-\191]", "")
					local need = n * r.label.size * 0.47
					assert(r.w >= need + 10, "Knopf zu schmal: " .. r.label.text)
					if exact then eq(r.w, math.max(28, math.ceil(need) + 22), r.label.text) end
					seen = seen + 1
				end
			end
		end
		W.Open() check() c:Run(0.1) check(true)
		c:Click(c.ns.L.RANKING) check() c:Run(0.1) check(true)
		c:Click(c.ns.L.BACK) W.Debug().win.scripts.OnUpdate(W.Debug().win, 0)
		W.Debug().field.scripts.OnMouseDown(W.Debug().field, "LeftButton") c:Run(0.2)
		W.ShowRanking("me") W.ShowRanking(nil) check() c:Run(2) check(true)
		eq(seen, 36, "buttons checked")
		for _, r in ipairs(c.regions) do
			if r.type == "Button" and r.label and Mock.visible(r) then eq(r.scripts.OnUpdate, nil, "keeps measuring") end
		end
		clean(c)
	end
end)

test("Data: broken file, new rules, top 3, log limit, mapping of worlds", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" }, version = "1.0.0-test", db = { settings = { sound = "ja" }, top = 5, coins = "x" } })
	eq(c.ns.db.settings.sound, true) eq(#c.ns.db.top, 0) eq(c.ns.db.coins, 0)
	for _, s in ipairs({ 10, 40, 20, 30, 40 }) do c.ns.Scores.Submit({ score = s, coins = 1 }) end
	eq(#c.ns.db.top, 3) eq(c.ns.db.top[1].score, 40) eq(c.ns.db.top[3].score, 30) eq(c.ns.db.coins, 5)
	for i = 1, 2000 do c.ns.Log("X", i) end
	eq(#c.ns.db.log, 600)
	local db = c.ns.db
	db.rules = 0 db.times["1>2"] = 9
	local n = Mock.New(Mock.NewBus(), { name = { "A" }, db = db })
	eq(#n.ns.db.top, 0) eq(n.ns.db.coins, 5) eq(n.ns.db.times["1>2"], 9)
	for node, zone in pairs(n.ns.NodeZone) do
		local shown, planned = n.ns.WorldOfZone(zone, "Horde")
		assert(planned and n.ns.Worlds[shown], node)
		eq(shown, planned, "every zone has its own world")
	end
	-- every world: all images in the atlas, ground and middle without gaps, frame orders match the number of frames
	local count = 0
	for id, w in pairs(n.ns.Worlds) do
		count = count + 1
		local A = n.ns.Atlas
		for _, s in ipairs({ w.far, w.mid, w.ground, w.landmark.sprite, w.stand[1].sprite, w.stand[2].sprite }) do assert(A[s], id .. ": " .. tostring(s)) end
		eq(A[w.far].h, 250, id) eq(A[w.mid].w, 640, id) eq(A[w.ground].w, 640, id)
		assert((w.groundTop or 226) + A[w.ground].h >= 280, id .. ": ground too short")
		assert(w.midTop + A[w.mid].h >= (w.groundTop and 235 or 226), id .. ": gap above the ground")
		for _, m in ipairs({ w.runner, w.flyer }) do for _, f in ipairs(m.seq) do assert(f <= A[m.sprite].frames, id .. ": " .. m.sprite) end end
	end
	eq(count, 8)
	-- a city district without its own world inherits the zone above
	local s = Mock.New(Mock.NewBus(), { name = { "A" }, zone = 9001 })
	s.ns.Window.Open() eq(dbg(s).theme, "green")
	clean(c) clean(n) clean(s)
end)

test("Long run: many frames without a growing number of textures", function()
	local c = Mock.New(Mock.NewBus(), { name = { "A" } })
	c.ns.Window.Open()
	local d = dbg(c)
	d.field.scripts.OnMouseDown(d.field, "LeftButton")
	-- invulnerable: remove obstacles right in front of the goblin
	c:Run(150, 30, function()
		for i = #d.world.obstacles, 1, -1 do if d.world.obstacles[i].x < 60 then table.remove(d.world.obstacles, i) end end
	end)
	eq(d.world.state, "run") assert(#c.regions < 260, #c.regions)
	clean(c)
end)

local bad = 0
for _, t in ipairs(tests) do
	local ok, err = xpcall(t[2], function(e) return debug.traceback(e, 2) end)
	print((ok and "ok      " or "FAILED  ") .. t[1])
	if not ok then bad = bad + 1 print(err) end
end
print(#tests - bad .. "/" .. #tests .. " passed")
os.exit(bad == 0 and 0 or 1)
