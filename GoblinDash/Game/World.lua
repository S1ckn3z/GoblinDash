-- Game logic without the WoW API: physics, obstacles, coins, hits.
-- Sizes in game units (field 320 x 140).
local _, ns = ...

local floor, min, max, ceil = math.floor, math.min, math.max, math.ceil

local World = {}
World.__index = World
ns.World = World

-- If points, speed or hitboxes change, raise this number: rankings then do not mix.
World.RULES = 2
World.GROUND = 120
World.HERO_X = 35
World.POINTS_PER_COIN = 10
-- Power-ups with their duration in seconds. The shield lasts until the next hit.
World.POWERS = { "magnet", "shield", "double", "boots" }
World.POWER_TIME = { magnet = 8, double = 10, boots = 5 }

local GY, HX = World.GROUND, World.HERO_X
local RUSH = 45 -- runners approach faster than the ground
local MAX_STEP = 1 / 60 -- finer steps at low frame rates, so everyone has the same chances
local MAX_FRAME = 0.1 -- longer freezes stop the game instead of pushing the goblin through enemies
local RESTART_DELAY = 0.6
local POWER_FIRST, POWER_EVERY, POWER_SPREAD = 10, 18, 4 -- seconds: the first after 10 to 14, then every 18 to 22
local POWER_SIZE = 14
local MAGNET_RANGE, MAGNET_SPEED = 120, 220
local FLY_HEIGHT, FLY_RISE = 40, 160 -- high enough for all obstacles and exactly at the height of the coin arcs
local LANDING = 0.8 -- seconds after landing during which no obstacle may be in the way
local ARC = { 0, 7, 7, 0 }
local BOX = {
	s = { 2, GY - 13, 9, 13 }, -- standing
	r = { 3, GY - 13, 9, 13 }, -- runner
	f = { 2, GY - 24, 12, 7 }, -- flyer
}

local function overlap(ax, ay, aw, ah, bx, by, bw, bh)
	return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by
end

-- onEvent(name, detail): "jump", "duck", "coin", "hit", "flyer" (flyer survived), "power" (collected, detail = kind),
-- "shield" (hit absorbed)
function World.New(random, onEvent)
	local w = setmetatable({ random = random or math.random, onEvent = onEvent or function() end }, World)
	w.time, w.scroll = 0, 0
	w:Reset()
	return w
end

function World:Reset()
	self.state = "ready" -- ready, run, over
	self.speed, self.y, self.vy = 105, 0, 0
	self.hold, self.duck = false, false
	self.coins, self.score, self.ran, self.sinceOver = 0, 0, 0, 0
	self.magnet, self.double, self.boots = 0, 0, 0 -- seconds left
	self.shield, self.falling = false, false -- falling: descent after the rocket boots
	self.powerAt, self.bag = POWER_FIRST + self.random() * POWER_SPREAD, {}
	self.next = 330
	self.obstacles = { { k = "s", v = 0, x = 172 }, { k = "s", v = 1, x = 264 } }
	self.items = {}
	for i = 1, 4 do
		self.items[i] = { x = 162 + (i - 1) * 13, y = GY - 46 - ARC[i] }
	end
end

function World:Score()
	return floor(self.score)
end

function World:CanRestart()
	return self.state == "over" and self.sinceOver > RESTART_DELAY
end

-- Every kind appears once before one repeats. Nobody is just unlucky.
function World:NextPower()
	local bag = self.bag
	if #bag == 0 then
		for i, kind in ipairs(World.POWERS) do
			bag[i] = kind
		end
	end
	local at = min(#bag, floor(self.random() * #bag) + 1)
	if bag[at] == "shield" and self.shield and #bag > 1 then
		at = at % #bag + 1
	end
	return table.remove(bag, at)
end

function World:Spawn()
	local r, x = self.random(), 335
	local flyer = false
	if r < 0.45 then
		self.obstacles[#self.obstacles + 1] = { k = "s", v = r < 0.225 and 0 or 1, x = x }
	elseif r < 0.72 then
		self.obstacles[#self.obstacles + 1] = { k = "r", x = HX + (x - HX) * (self.speed + RUSH) / self.speed }
	else
		self.obstacles[#self.obstacles + 1] = { k = "f", x = x }
		flyer = true
	end
	-- A power-up replaces the two middle coins: whoever takes the obstacle correctly gets it
	local power = self.ran >= self.powerAt
	if power then
		self.powerAt = self.ran + POWER_EVERY + self.random() * POWER_SPREAD
		self.items[#self.items + 1] = { p = self:NextPower(), x = x + 1, y = flyer and GY - 15 or GY - 56 }
	end
	for i = 1, 4, power and 3 or 1 do
		if flyer then
			self.items[#self.items + 1] = { x = x - 14 + (i - 1) * 12, y = GY - 10 }
		else
			self.items[#self.items + 1] = { x = x - 16 + (i - 1) * 13, y = GY - 46 - ARC[i] }
		end
	end
	self.next = self.speed * (1.05 + self.random() * 0.75)
end

-- Jump key pressed. Starts the game when it is ready.
function World:Press()
	if self:CanRestart() then
		self:Reset()
	end
	if self.state == "ready" then
		self.state = "run"
	end
	if self.state == "run" and self.y == 0 then
		self.vy, self.hold, self.duck = 235, true, false
		self.onEvent("jump")
	end
end

function World:Release()
	self.hold = false
end

function World:Duck(on)
	if on and not self.duck and self.state == "run" then
		self.onEvent("duck")
	end
	self.duck = on and self.state == "run" or false
end

function World:IsLow()
	return self.duck and self.y == 0 and self.state == "run"
end

function World:Collect(item)
	if not item.p then
		local n = self.double > 0 and 2 or 1
		self.coins = self.coins + n
		self.score = self.score + World.POINTS_PER_COIN * n
		self.onEvent("coin")
		return
	end
	if item.p == "shield" then
		self.shield = true
	else
		self[item.p] = World.POWER_TIME[item.p]
	end
	if item.p == "boots" then
		self.vy, self.hold, self.duck, self.falling = 0, false, false, false
	end
	self.onEvent("power", item.p)
end

function World:IsFlying()
	return self.boots > 0
end

-- Height of the goblin: rocket boots, jump or descent
function World:Move(dt)
	if self.boots > 0 then
		self.boots = self.boots - dt
		self.y = self.y < FLY_HEIGHT and min(FLY_HEIGHT, self.y + FLY_RISE * dt) or max(FLY_HEIGHT, self.y - FLY_RISE * dt)
		self.vy = 0
		if self.boots <= 0 then
			self.boots, self.falling = 0, true
		end
	elseif self.y > 0 or self.vy > 0 then
		local gravity = self.duck and 1500 or (self.hold and self.vy > 0) and 520 or 900
		-- Average of old and new speed: the jump is equally high at any frame rate
		local before = self.vy
		self.vy = before - gravity * dt
		self.y = self.y + (before + self.vy) / 2 * dt
		if self.y <= 0 then
			self.y, self.vy = 0, 0
		end
	end
	if self.falling and self.y == 0 then
		-- Landed: whatever would be there in a moment can no longer hit. Nobody should fall blindly into an obstacle.
		self.falling = false
		for _, o in ipairs(self.obstacles) do
			if o.x < HX + (self.speed + (o.k == "r" and RUSH or 0)) * LANDING then
				o.safe = true
			end
		end
	end
end

function World:Advance(dt)
	self.speed = min(230, self.speed + dt * 2.4)
	local dx = self.speed * dt
	self.scroll = self.scroll + dx
	self.score = self.score + dt * 10
	self.ran = self.ran + dt
	self.magnet, self.double = max(0, self.magnet - dt), max(0, self.double - dt)
	self:Move(dt)
	self.next = self.next - dx
	if self.next <= 0 then
		self:Spawn()
	end

	local obstacles, items = self.obstacles, self.items
	for i = #obstacles, 1, -1 do
		local o = obstacles[i]
		o.x = o.x - dx - (o.k == "r" and RUSH * dt or 0)
		if o.x <= -30 then
			table.remove(obstacles, i)
			if o.k == "f" then
				self.onEvent("flyer")
			end
		end
	end

	local height = self:IsLow() and 14 or 20
	local top, bodyHeight = GY - self.y - height + 1, height - 3
	for i = #items, 1, -1 do
		local c = items[i]
		local size = c.p and POWER_SIZE or 8
		c.x = c.x - dx
		if self.magnet > 0 and not c.p and c.x < HX + MAGNET_RANGE then
			local ax, ay = HX + 1 - c.x, top + bodyHeight / 2 - 4 - c.y
			local far = math.sqrt(ax * ax + ay * ay)
			local part = far > 0 and min(1, MAGNET_SPEED * dt / far) or 0
			c.x, c.y = c.x + ax * part, c.y + ay * part
		end
		if overlap(HX - 4, top - 3, 18, bodyHeight + 6, c.x, c.y, size, size) then
			table.remove(items, i)
			self:Collect(c)
		elseif c.x <= -20 then
			table.remove(items, i)
		end
	end
	if self.boots > 0 or self.falling then
		return
	end
	for i = #obstacles, 1, -1 do
		local o = obstacles[i]
		local b = BOX[o.k]
		if not o.safe and overlap(HX, top, 9, bodyHeight, o.x + b[1], b[2], b[3], b[4]) then
			if self.shield then
				-- The shield breaks and takes the obstacle with it
				self.shield = false
				table.remove(obstacles, i)
				self.onEvent("shield")
				return
			end
			self.state, self.sinceOver, self.hold, self.duck = "over", 0, false, false
			self.onEvent("hit")
			return
		end
	end
end

function World:Step(dt)
	if dt <= 0 then
		return
	end
	dt = min(dt, MAX_FRAME)
	self.time = self.time + dt -- always runs on: characters and the mill also move while waiting
	if self.state == "over" then
		self.sinceOver = self.sinceOver + dt
	end
	local n = ceil(dt / MAX_STEP - 1e-6)
	for _ = 1, n do
		if self.state ~= "run" then
			return
		end
		self:Advance(dt / n)
	end
end
