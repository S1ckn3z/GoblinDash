-- Writes the window content as a tab separated list: kind, x, y, w, h, rest. tools/draw.py turns it into an image.
local Mock = assert(loadfile("tests/mock.lua"))()
local FX = { TOPLEFT = { 0, 0 }, TOP = { .5, 0 }, TOPRIGHT = { 1, 0 }, LEFT = { 0, .5 }, CENTER = { .5, .5 }, RIGHT = { 1, .5 },
	BOTTOMLEFT = { 0, 1 }, BOTTOM = { .5, 1 }, BOTTOMRIGHT = { 1, 1 } }
local win
local function rect(r)
	if r == win then return 0, 0, r.w, r.h end
	local xs, ys, w, h = {}, {}, r.w, r.h
	if r.kind == "text" then w, h = w or r:GetStringWidth(), h or r.size * 1.2 end
	for p, a in pairs(r.points) do
		local x, y, pw, ph = rect(a[1])
		local f, t = FX[p], FX[a[2]]
		xs[f[1]], ys[f[2]] = x + pw * t[1] + a[3], y + ph * t[2] - a[4]
	end
	if xs[0] and xs[1] then w = xs[1] - xs[0] end
	if ys[0] and ys[1] then h = ys[1] - ys[0] end
	w, h = w or 0, h or 0
	local x = xs[0] or xs[1] and xs[1] - w or xs[.5] and xs[.5] - w / 2
	local y = ys[0] or ys[1] and ys[1] - h or ys[.5] and ys[.5] - h / 2
	return x, y, w, h
end
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local function dump(c, file)
	local d = c.ns.Window.Debug()
	win = d.win
	local list = {}
	for _, r in ipairs(c.regions) do
		if r.kind ~= "frame" and Mock.visible(r) then
			local p, inside, clip = r.parent, false, false
			while p do inside = inside or p == win clip = clip or p == d.field p = p.parent end
			if inside then list[#list + 1] = { r = r, clip = clip, key = r.parent.level * 1e6 + LAYER[r.layer] * 1e4 + (r.sub + 8) * 100 } end
		end
	end
	table.sort(list, function(a, b) if a.key ~= b.key then return a.key < b.key end return a.r.order < b.r.order end)
	local out = assert(io.open(file, "w"))
	for _, e in ipairs(list) do
		local r = e.r
		local x, y, w, h = rect(r)
		if r.kind == "text" then
			local tc = r.textColor
			out:write(table.concat({ "text", x, y, w, h, e.clip and 1 or 0, r.size, r.justify or "CENTER", tc[1], tc[2], tc[3], r.text or "" }, "\t"), "\n")
		elseif r.color then
			out:write(table.concat({ "fill", x, y, w, h, e.clip and 1 or 0, unpack(r.color) }, "\t"), "\n")
		elseif r.file then
			local q = r.coord
			assert(r.filter == "NEAREST")
			out:write(table.concat({ "img", x, y, w, h, e.clip and 1 or 0, r.file:match("([^\\]+)$"), q[1], q[2], q[3], q[4], r.alpha or 1 }, "\t"), "\n")
		end
	end
	out:close()
end
local dir = arg[1]
math.randomseed(5)
local function scene(file, opt, setup)
	local c = Mock.New(Mock.NewBus(), opt)
	setup(c, c.ns.Window)
	c:Run(0.05)
	assert(#c.errors == 0, c.errors[1])
	dump(c, dir .. "/" .. file .. ".txt")
end
local function flight(c, slot)
	c.slots = { { id = 23, name = "Orgrimmar, Durotar" }, { id = 25, name = "Crossroads, Brachland", hops = { 2 } },
		{ id = 77, name = "Camp Taurajo, Brachland", hops = { 2, 3 } }, { id = 2, name = "Stormwind, Elwynn" }, { id = 4, name = "Späherkuppe, Westfall", hops = { 5 } } }
	c.at = slot == 5 and 4 or 1
	c:Fire("TAXIMAP_OPENED", 1) c.env.TakeTaxiNode(slot) c.taxi = true c:Run(1)
end
local function play(c, seconds)
	c:Key("SPACE") c:Run(0.05) c:Key("SPACE", true)
	local d = c.ns.Window.Debug()
	local w = d.world
	if w.state ~= "run" then d.field.scripts.OnMouseDown(d.field, "LeftButton") c:Run(0.05) end -- free play starts with a click
	c:Run(seconds, 60, function()
		for i = #w.obstacles, 1, -1 do if w.obstacles[i].x < 70 then table.remove(w.obstacles, i) end end
	end)
	return w
end
local me = { "Zinni", "Sprocket" }
-- Film for the README: every world and a few characters, played by the autopilot. Usage: tests/draw.lua <folder> film
if arg[2] == "film" then
	local shots = { { 1429, "goblin" }, { 1438, "ember" }, { 1426, "chick" }, { 1423, "human" }, { 1446, "gnome" }, { 1434, "murl" }, { 1428, "orc" }, { 1411, "gold" } }
	for n, shot in ipairs(shots) do
		local c = Mock.New(Mock.NewBus(), { name = me, zone = shot[1], locale = "enUS" })
		c.ns.db.seenFlyers = 2 c.ns.db.figures.owned[shot[2]] = true c.ns.Figures.Select(shot[2])
		c.ns.Window.Open()
		local d = c.ns.Window.Debug()
		d.field.scripts.OnMouseDown(d.field, "LeftButton") d.field.scripts.OnMouseUp(d.field, "LeftButton")
		local pilot = assert(loadfile("tests/pilot.lua"))(c.ns.World)
		local function steer() pilot(d.world) end
		c:Run(11 + n, 30, steer)
		for i = 1, 20 do
			assert(d.world.state == "run") dump(c, ("%s/film-%d-%02d.txt"):format(dir, n, i)) c:Run(1 / 12, 36, steer)
		end
	end
	return
end
scene("1-start", { name = me }, function(c) flight(c, 3) end)
scene("2-savanne", { name = me }, function(c)
	flight(c, 3)
	local w = play(c, 21)
	w.obstacles = { { k = "s", v = 0, x = 90 }, { k = "r", x = 150 }, { k = "s", v = 1, x = 205 }, { k = "f", x = 265 } }
	c:Key("SPACE") c:Run(0.25)
end)
scene("3-gruen", { name = me, faction = "Alliance" }, function(c)
	flight(c, 5)
	local w = play(c, 9)
	w.obstacles = { { k = "f", x = 72 }, { k = "s", v = 0, x = 140 }, { k = "r", x = 200 }, { k = "s", v = 1, x = 250 } }
	c:Key("S") c:Run(0.1)
end)
scene("11-powerups", { name = me }, function(c)
	flight(c, 3)
	local w = play(c, 14)
	w.obstacles = { { k = "s", v = 1, x = 170 }, { k = "f", x = 255 } }
	w.items = { { p = "magnet", x = 110, y = 64 }, { p = "double", x = 171, y = 64 }, { p = "boots", x = 256, y = 105 }, { p = "shield", x = 220, y = 64 } }
	w.shield, w.double = true, 7
	w:Collect({ p = "magnet" })
end)
scene("12-stiefel", { name = me, faction = "Alliance" }, function(c)
	flight(c, 5)
	local w = play(c, 14)
	w.obstacles = { { k = "r", x = 60 }, { k = "s", v = 0, x = 130 }, { k = "f", x = 200, safe = true } }
	w.items = { { x = 90, y = 67 }, { x = 103, y = 60 }, { x = 116, y = 60 }, { x = 129, y = 67 } }
	w:Collect({ p = "boots" }) c:Run(0.4)
end)
scene("13-figuren", { name = me }, function(c, W)
	c.ns.db.coins = 2229 c.ns.Figures.Buy("frost") W.Open() W.ShowRanking("figures")
end)
scene("14-figuren-en", { name = me, locale = "enUS" }, function(c, W) W.Open() W.ShowRanking("figures") end)
scene("15-gold", { name = me }, function(c)
	c.ns.db.coins = 10000 c.ns.Figures.Buy("gold") flight(c, 3)
	local w = play(c, 5) w.obstacles = { { k = "s", v = 0, x = 90 } } w.shield = false
end)
for id, zone in pairs({ forest = 1438, snow = 1426, plague = 1423, desert = 1446, jungle = 1434, fire = 1428 }) do
	scene("w-" .. id, { name = me, zone = zone }, function(c, W)
		W.Open()
		local w = play(c, id == "snow" and 9 or 17)
		w.obstacles = { { k = "s", v = 0, x = 95 }, { k = "r", x = 150 }, { k = "s", v = 1, x = 205 }, { k = "f", x = 265 } } w.shield = false
	end)
end
scene("16-figuren2", { name = me }, function(c, W)
	c.ns.db.coins = 3200 W.Open() W.ShowRanking("figures") c:Click("Weitere Figuren >")
end)
-- Images for the addon page and the README, names are made up
local function flightEn(c, slot)
	c.slots = { { id = 23, name = "Orgrimmar, Durotar" }, { id = 25, name = "Crossroads, The Barrens", hops = { 2 } },
		{ id = 77, name = "Camp Taurajo, The Barrens", hops = { 2, 3 } }, { id = 2, name = "Stormwind, Elwynn" }, { id = 4, name = "Sentinel Hill, Westfall", hops = { 5 } } }
	c.at = slot == 5 and 4 or 1
	c:Fire("TAXIMAP_OPENED", 1) c.env.TakeTaxiNode(slot) c.taxi = true c:Run(1)
end
scene("cf-1-flight", { name = me, locale = "enUS" }, function(c)
	c.ns.db.seenFlyers = 2 flightEn(c, 3)
	local w = play(c, 21)
	w.obstacles = { { k = "s", v = 0, x = 90 }, { k = "r", x = 170 }, { k = "f", x = 255 } }
	c:Key("SPACE") c:Run(0.25)
end)
scene("cf-2-boots", { name = me, faction = "Alliance", locale = "enUS" }, function(c)
	c.ns.db.seenFlyers = 2 flightEn(c, 5)
	local w = play(c, 14)
	w.obstacles = { { k = "r", x = 60 }, { k = "s", v = 0, x = 130 }, { k = "s", v = 1, x = 220 } }
	w.items = { { x = 90, y = 67 }, { x = 103, y = 60 }, { x = 116, y = 60 }, { x = 129, y = 67 }, { p = "magnet", x = 221, y = 64 } }
	w:Collect({ p = "boots" }) c:Run(0.4)
end)
scene("cf-3-characters", { name = me, locale = "enUS" }, function(c, W)
	c.ns.db.coins = 2229 c.ns.Figures.Buy("frost") W.Open() W.ShowRanking("figures")
end)
scene("cf-4-ranking", { name = { "Zinni", "Sprocket" }, guild = "Zug", locale = "enUS" }, function(c, W)
	c.ns.Scores.Submit({ score = 2980, coins = 61 })
	for i, n in ipairs({ "Boomkeg", "Lila Moon", "Grubnik", "Tauren Bert", "Fizzle Gear", "Otto" }) do
		c.ns.Sync.Store("guild", n, 4650 - i * 480, 900 - i * 50)
	end
	W.Open() W.ShowRanking("guild")
end)
local function fill(c)
	local S = c.ns.Scores
	S.Submit({ score = 1240, coins = 40, routeKey = "23>25", routeName = "Orgrimmar › Crossroads" })
	S.Submit({ score = 1905, coins = 50 })
	S.Submit({ score = 2180, coins = 61, routeKey = "23>39", routeName = "Orgrimmar › Gadgetzan" })
end
scene("4-ende", { name = me }, function(c)
	fill(c) flight(c, 3)
	local w = play(c, 12)
	w.score = 1950 w.obstacles = { { k = "s", v = 1, x = 60 } } c:Run(1)
end)
scene("5-gilde", { name = me, guild = "Zug" }, function(c, W)
	fill(c)
	for i, n in ipairs({ "Zugzug", "Mondkeks", "Knallfrosch", "Fizzle", "Taurenbert", "Grom", "Lila Luna", "Sehrlanger Charaktername", "Otto" }) do
		c.ns.Sync.Store("guild", n, 5400 - i * 310, 900 - i * 50)
	end
	W.Open() W.ShowRanking("guild")
end)
scene("6-ich", { name = me }, function(c, W) fill(c) W.Open() W.ShowRanking("me") end)
scene("7-landung", { name = me }, function(c) flight(c, 3) play(c, 8) c.taxi = false c:Run(0.4) end)
scene("8-countdown", { name = me, locale = "enUS" }, function(c, W) flight(c, 3) play(c, 8) W.ShowRanking("me") W.ShowRanking(nil) W.Resume() c:Run(0.5) end)
scene("9-pause-en", { name = me, locale = "enUS" }, function(c, W) W.Open() local f = W.Debug().field f.scripts.OnMouseDown(f, "LeftButton") c:Run(1) W.ShowRanking("me") W.ShowRanking(nil) end)
scene("10-gilde-en", { name = me, locale = "enUS" }, function(c, W) W.Open() W.ShowRanking("guild") end)
for file, zone in pairs({ ["cf-5-snow"] = 1426, ["cf-6-fire"] = 1428, ["cf-7-jungle"] = 1434, ["cf-8-forest"] = 1438 }) do
	scene(file, { name = me, zone = zone, locale = "enUS" }, function(c, W)
		c.ns.db.figures.owned.orc, c.ns.db.figures.owned.murl, c.ns.db.figures.owned.chick = true, true, true
		c.ns.Figures.Select(zone == 1428 and "orc" or zone == 1434 and "murl" or zone == 1426 and "chick" or "goblin")
		W.Open()
		local w = play(c, 14)
		w.obstacles = { { k = "s", v = 1, x = 95 }, { k = "r", x = 170 }, { k = "s", v = 0, x = 220 }, { k = "f", x = 275 } } w.shield = false
	end)
end
