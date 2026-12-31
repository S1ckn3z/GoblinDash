-- Draws ns.World on a field of 640 x 280 pixels. One game unit is two pixels.
local _, ns = ...

local floor, abs, sin, max = math.floor, math.abs, math.sin, math.max
local ART = "Interface\\AddOns\\GoblinDash\\Art\\"
local TILE = 640
local RUN = { 1, 2, 3, 2 }
local COIN_WIDTH = { 17, 13, 5, 13 }
local POWER_FRAME = { magnet = 1, shield = 2, double = 3, boots = 4 }
local HUD_X, HUD_Y, HUD_STEP, HUD_BAR = 8, 8, 34, 26

local Render = {}
Render.__index = Render
ns.Render = Render
Render.WIDTH, Render.HEIGHT = TILE, 280

local function round(v)
	return floor(v + 0.5)
end

-- parent needs SetClipsChildren(true); drawing happens on a child, otherwise nothing is clipped.
function Render.New(parent)
	local r = setmetatable({ pool = {}, used = 0 }, Render)
	r.canvas = CreateFrame("Frame", nil, parent)
	r.canvas:SetSize(TILE, Render.HEIGHT)
	r.canvas:SetPoint("TOPLEFT")
	r.layers = {}
	for i, name in ipairs({ "far", "mid", "ground" }) do
		local sub = ({ -8, -6, -5 })[i]
		r.layers[name] = { r:Texture("BACKGROUND", sub), r:Texture("BACKGROUND", sub), r:Texture("BACKGROUND", sub) }
	end
	r.landmark = r:Texture("BACKGROUND", -7)
	r.shadow = r:Texture("ARTWORK", 2)
	r.shadow:SetColorTexture(0.08, 0.1, 0.04, 0.35)
	r.shadow:SetSize(32, 4)
	r.shadow:SetPoint("TOPLEFT", r.canvas, "TOPLEFT", 64, -240)
	r.hero = r:Texture("ARTWORK", 3)
	r.flame = r:Texture("ARTWORK", 2)
	r.bubble = r:Texture("ARTWORK", 4)
	r.hud = {}
	for i = 1, #ns.World.POWERS do
		local h = { icon = r:Texture("OVERLAY", 1), back = r:Texture("OVERLAY", 1), bar = r:Texture("OVERLAY", 2) }
		h.back:SetColorTexture(0.1, 0.06, 0.08, 0.9)
		h.back:SetSize(HUD_BAR + 2, 6)
		h.bar:SetColorTexture(1, 0.82, 0.24, 1)
		r.hud[i] = h
	end
	return r
end

function Render:Texture(layer, sub)
	local t = self.canvas:CreateTexture(nil, layer, nil, sub)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	return t
end

-- Show frame i of a strip. Only set file and texture coordinates when they change.
local function setImage(t, name, frame, mirrored)
	local a = ns.Atlas[name]
	if t.gdName ~= name then
		t:SetTexture(ART .. a.file .. ".tga", "CLAMP", "CLAMP", "NEAREST")
		t:SetSize(a.w, a.h)
		t.gdName, t.gdFrame, t.gdWidth = name, nil, nil
	end
	if t.gdFrame ~= frame or t.gdMirror ~= mirrored then
		local l, rr = (frame - 1) * a.w / a.tw, frame * a.w / a.tw
		if mirrored then
			l, rr = rr, l
		end
		t:SetTexCoord(l, rr, 0, a.h / a.th)
		t.gdFrame, t.gdMirror = frame, mirrored
	end
	return a
end

local function place(t, canvas, x, y)
	t:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -y)
	t:Show()
end

-- Bottom centre at (cx, bottom)
function Render:Sprite(t, name, frame, cx, bottom)
	local a = setImage(t, name, frame)
	place(t, self.canvas, round(cx - a.w / 2), round(bottom - a.h))
end

-- Endless layer: every other tile is mirrored, so there is no visible seam
function Render:Layer(key, image, offset, top)
	local o = round(offset % (2 * TILE))
	for k, t in ipairs(self.layers[key]) do
		local x = (k - 1) * TILE - o
		if x >= TILE or x <= -TILE then
			t:Hide()
		else
			setImage(t, image, 1, k % 2 == 0)
			place(t, self.canvas, x, top)
		end
	end
end

function Render:Next(sub, alpha)
	self.used = self.used + 1
	local t = self.pool[self.used]
	if not t then
		t = self:Texture("ARTWORK", 0)
		self.pool[self.used] = t
	end
	if t.gdSub ~= sub then
		t:SetDrawLayer("ARTWORK", sub)
		t.gdSub = sub
	end
	alpha = alpha or 1
	if t.gdAlpha ~= alpha then
		t:SetAlpha(alpha)
		t.gdAlpha = alpha
	end
	return t
end

local function animate(def, time)
	local seq = def.seq
	return seq and seq[floor(time * def.fps) % #seq + 1] or 1
end

-- Active power-ups at the top left, the time left as a bar below
function Render:Hud(world)
	local n = 0
	for _, kind in ipairs(ns.World.POWERS) do
		local total = ns.World.POWER_TIME[kind]
		local left = total and world[kind] or 0
		if world.state == "run" and (left > 0 or kind == "shield" and world.shield) then
			n = n + 1
			local h, x = self.hud[n], HUD_X + (n - 1) * HUD_STEP
			setImage(h.icon, "power", POWER_FRAME[kind])
			place(h.icon, self.canvas, x, HUD_Y)
			if total then
				place(h.back, self.canvas, x, HUD_Y + 30)
				h.bar:SetSize(max(1, round(HUD_BAR * left / total)), 4)
				place(h.bar, self.canvas, x + 1, HUD_Y + 31)
			else
				h.back:Hide()
				h.bar:Hide()
			end
		end
	end
	for i = n + 1, #self.hud do
		self.hud[i].icon:Hide()
		self.hud[i].back:Hide()
		self.hud[i].bar:Hide()
	end
end

function Render:Draw(world, themeName)
	local theme = ns.Worlds[themeName]
	local time, scroll = world.time, world.scroll

	self:Layer("far", theme.far, theme.start + scroll * 0.16, 0)
	self:Layer("mid", theme.mid, scroll * 0.6, theme.midTop)
	self:Layer("ground", theme.ground, scroll * 2, theme.groundTop or 226)
	local mark = theme.landmark
	local mx = (1000 - scroll * 0.6) % (2 * TILE) - 60
	if mx < 720 then
		local frames = ns.Atlas[mark.sprite].frames
		self:Sprite(self.landmark, mark.sprite, floor(time * mark.fps) % frames + 1, mx, mark.bottom)
	else
		self.landmark:Hide()
	end

	self.used = 0
	local coinWidth = COIN_WIDTH[floor(time * 8) % 4 + 1]
	for _, c in ipairs(world.items) do
		local t = self:Next(0)
		if c.p then
			setImage(t, "power", POWER_FRAME[c.p])
			place(t, self.canvas, round(c.x * 2), round(c.y * 2 + sin(time * 5) * 3))
		else
			setImage(t, "coin", 1)
			if t.gdWidth ~= coinWidth then
				t:SetWidth(coinWidth)
				t.gdWidth = coinWidth
			end
			place(t, self.canvas, round(c.x * 2 + 8 - coinWidth / 2), round(c.y * 2))
		end
	end
	for _, o in ipairs(world.obstacles) do
		local t = self:Next(1, o.safe and 0.35 or 1) -- pale: cannot hit after the landing
		if o.k == "s" then
			local def = theme.stand[o.v + 1]
			local hop = def.hop and round(abs(sin(time * 6)) * 4) or 0
			self:Sprite(t, def.sprite, 1, o.x * 2 + 13, 243 - hop)
		elseif o.k == "r" then
			self:Sprite(t, theme.runner.sprite, animate(theme.runner, time), o.x * 2 + 15, 242)
		else
			self:Sprite(t, theme.flyer.sprite, animate(theme.flyer, time), o.x * 2 + 18, 212)
		end
	end
	for i = self.used + 1, max(self.used, #self.pool) do
		self.pool[i]:Hide()
	end

	local prefix = ns.Figures.Current().prefix
	local bottom = 242 - world.y * 2
	local flying = world.state == "run" and world:IsFlying()
	if flying then
		bottom = bottom + sin(time * 9) * 2
		self:Sprite(self.flame, "flame", floor(time * 14) % 3 + 1, 78, bottom + 15)
	else
		self.flame:Hide()
	end
	if world.state == "run" and world.shield then
		self:Sprite(self.bubble, "bubble", 1, 80, bottom + (world:IsLow() and 14 or 8))
	else
		self.bubble:Hide()
	end
	self:Hud(world)
	if world.state == "over" then
		self:Sprite(self.hero, prefix .. "hit", 1, 80, bottom)
	elseif world:IsLow() then
		self:Sprite(self.hero, prefix .. "duck", 1, 80, bottom)
	elseif world.y > 0 then
		self:Sprite(self.hero, prefix .. "jump", 1, 80, bottom)
	elseif world.state == "run" then
		self:Sprite(self.hero, prefix .. "run", RUN[floor(time * 11) % 4 + 1], 80, bottom)
	else
		self:Sprite(self.hero, prefix .. "run", 2, 80, bottom)
	end
end
