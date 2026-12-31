-- Autopilot: looks ahead and picks an action that survives. Used by world_test.lua and by the preview in draw.lua.
local World = ...
local HX = World.HERO_X

local function clone(w)
	local c = setmetatable({}, World)
	for k, v in pairs(w) do c[k] = v end
	c.onEvent = function() end
	c.random = function() return 0.1 end
	c.obstacles, c.items, c.shield = {}, {}, false -- plan without the shield, otherwise it runs into things on purpose
	for i, o in ipairs(w.obstacles) do c.obstacles[i] = { k = o.k, v = o.v, x = o.x, safe = o.safe } end
	return c
end
-- Does the goblin survive the next moments with this action? After that, every obstacle is decided anew.
local function survives(w, action, seconds)
	local c = clone(w)
	if action == "jump" or action == "hop" then c:Press() end
	if action == "hop" then c:Release() end
	c:Duck(action == "duck")
	-- as fine as the fastest frame rate tested, otherwise the autopilot stands up milliseconds too early
	for _ = 1, math.floor(seconds * 144) do
		c.next = 1e9
		c:Step(1 / 144)
		if c.state == "over" then return false, c end
		if action == "jump" and c.vy <= 0 then c:Release() end
	end
	return true, c
end
local function pilot(w)
	if w.y > 0 then return end
	local near = math.huge
	for _, o in ipairs(w.obstacles) do
		if o.x > HX - 20 and not o.safe then near = math.min(near, o.x - HX) end
	end
	if near > w.speed * 0.6 then w:Duck(false) return end
	-- Choose an action that keeps the next step open as well
	for _, a in ipairs({ "none", "duck", "hop", "jump" }) do
		local ok, c = survives(w, a, 0.55)
		if ok then
			for _, b in ipairs({ "none", "duck", "hop", "jump" }) do
				if survives(c, b, 0.5) then
					if a == "hop" or a == "jump" then w:Press() w.pilotHold = a == "jump" if a == "hop" then w:Release() end
					else w:Duck(a == "duck") end
					return
				end
			end
		end
	end
end
return pilot
