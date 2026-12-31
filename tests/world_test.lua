-- Game rules: an autopilot must be able to survive every course. Usage: lua5.1 tests/world_test.lua [first seed] [runs]
local ns = {}
assert(loadfile("GoblinDash/Game/World.lua"))("GoblinDash", ns)
local World = ns.World
local from, runs = tonumber(arg[1]) or 1, tonumber(arg[2]) or 50
local HX, SECONDS = World.HERO_X, 120

local pilot = assert(loadfile("tests/pilot.lua"))(World)
local ok, scores, fail = 0, {}, {}
local got, broken = {}, 0
for seed = from, from + runs - 1 do
	math.randomseed(seed)
	local w = World.New(math.random)
	-- A used shield means the run would have been over without it. Here that counts as a failure.
	w.onEvent = function(name, kind)
		if name == "power" then got[kind] = (got[kind] or 0) + 1 end
		if name == "shield" then broken = broken + 1 fail[#fail + 1] = seed .. "@shield" .. string.format("%.0f", w.ran) end
	end
	w:Press()
	local fps = ({ 144, 60, 30 })[seed % 3 + 1]
	local n = 0
	while w.state == "run" and w.ran < SECONDS do
		n = n + 1
		if n % math.max(1, math.floor(fps / 30)) == 0 then pilot(w) end
		w:Step(1 / fps)
	end
	if w.state == "run" then ok = ok + 1 else fail[#fail + 1] = seed .. "@" .. string.format("%.0f", w.ran) end
	scores[#scores + 1] = w:Score()
end
table.sort(scores)
print(("Autopilot %d-%d: %d/%d survived, scores %d to %d %s"):format(from, from + runs - 1, ok, runs, scores[1], scores[#scores],
	table.concat(fail, " ")))
local sum = 0
for _, k in ipairs(World.POWERS) do sum = sum + (got[k] or 0) assert(got[k], "never collected: " .. k) end
print(("Power-ups per run: %.1f (%d magnet, %d shield, %d double, %d boots)"):format(sum / runs, got.magnet, got.shield, got.double, got.boots))

-- Independent of the frame rate: same height and length of the jump
local function jump(fps)
	local w = World.New(function() return 0.1 end)
	w.obstacles = {}
	w:Press()
	local top, t = 0, 0
	repeat
		w.next = 1e9
		w:Step(1 / fps)
		top, t = math.max(top, w.y), t + 1 / fps
	until w.y == 0
	return top, t
end
local h1, t1 = jump(144)
for _, fps in ipairs({ 60, 30, 15 }) do
	local h, t = jump(fps)
	assert(math.abs(h - h1) < 1 and math.abs(t - t1) < 0.08, ("jump at %d fps: %.1f/%.2f instead of %.1f/%.2f"):format(fps, h, t, h1, t1))
end
-- Each power-up on its own
local function with(kind, obstacles, items)
	local log = {}
	local p = World.New(function() return 0.1 end, function(n) log[n] = (log[n] or 0) + 1 end)
	p:Press() p.y, p.vy = 0, 0
	p.obstacles, p.items = obstacles or {}, items or {}
	table.insert(p.items, { p = kind, x = HX, y = World.GROUND - 15 })
	return p, log
end
local function run(p, s, fps) for _ = 1, math.floor(s * (fps or 60) + 0.5) do p.next = 1e9 p:Step(1 / (fps or 60)) end end
for _, fps in ipairs({ 144, 60, 30 }) do
	local p, log = with("shield", { { k = "s", v = 0, x = 80 }, { k = "s", v = 0, x = 220 } })
	run(p, 1, fps) assert(p.state == "run" and log.shield == 1 and not p.shield, "shield absorbs one hit")
	run(p, 2, fps) assert(p.state == "over", "second hit counts")
	p, log = with("double", nil, { { x = 60, y = 105 }, { x = 1300, y = 105 } })
	run(p, 0.5, fps) assert(p.coins == 2 and log.coin == 1, "double coin") run(p, 10.5, fps) assert(p.coins == 3, "single again afterwards")
	p = with("magnet", nil, { { x = 90, y = 40 }, { x = 120, y = 110 } })
	run(p, 1.2, fps) assert(p.coins == 2, "magnet pulls distant coins") run(p, 8, fps) assert(p.magnet == 0)
	-- Boots: over everything, landing inside an obstacle is harmless, the one after that counts again
	local wall = {}
	for i = 1, 60 do wall[i] = { k = ({ "s", "f", "r" })[i % 3 + 1], v = 0, x = 60 + i * 12 } end
	p = with("boots", wall)
	run(p, 4.9, fps) assert(p.state == "run" and p:IsFlying() and p.y == 40, "flight") p:Press() assert(p.vy == 0, "no jump while flying")
	run(p, 0.8, fps) assert(p.state == "run" and p.y == 0 and not p.falling, "landed")
	p.obstacles = { { k = "s", v = 0, x = 120 } } run(p, 1.5, fps) assert(p.state == "over", "vulnerable again afterwards")
end
do
	local p = World.New(math.random)
	for _ = 1, 25 do
		local seen = {}
		for _ = 1, 4 do seen[p:NextPower()] = true end
		for _, k in ipairs(World.POWERS) do assert(seen[k], "every kind once per round") end
	end
end
-- Hit, lock before the restart, restart
local w = World.New(math.random)
w:Press()
while w.state == "run" do w:Step(1 / 60) end
w:Press()
assert(w.state == "over", "restart must not work at once")
for _ = 1, 45 do w:Step(1 / 60) end
w:Press()
assert(w.state == "run" and w:Score() == 0 and w.y == 0, "restart does not work")
assert(ok == runs and broken == 0, "not every run can be survived")
print("Game logic is fine")
