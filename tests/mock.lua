-- Simulated WoW environment: enough to load the whole addon, use it and draw its window.
-- Every call of New() is a client of its own; several share guild, channel and friends through `bus`.
local Mock = {}
local DIR = "GoblinDash/"

local function readToc()
	local files = {}
	for line in io.lines(DIR .. "GoblinDash.toc") do
		line = line:gsub("\r", "")
		if line:match("%.lua$") then
			files[#files + 1] = (line:gsub("\\", "/"))
		end
	end
	return files
end

local Region = {}
Region.__index = function(t, k)
	local v = Region[k]
	if v == nil and type(k) == "string" and k:match("^[A-Z]") then
		error("method unknown to the mock: " .. k, 2)
	end
	return v
end

local function nop() end
for _, n in ipairs({ "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetFrameStrata", "SetToplevel", "SetClampedToScreen",
	"EnableMouse", "SetMovable", "RegisterForDrag", "RegisterForClicks", "StartMoving", "StopMovingOrSizing", "SetWordWrap",
	"SetShadowOffset", "SetShadowColor", "SetOwner", "AddLine" }) do
	Region[n] = nop
end

function Region:SetPoint(point, rel, relPoint, x, y)
	if type(rel) == "number" then
		rel, relPoint, x, y = nil, nil, rel, relPoint
	elseif type(relPoint) == "number" then
		relPoint, x, y = nil, relPoint, x
	end
	self.points[point] = { rel or self.parent, relPoint or point, x or 0, y or 0 }
	self.firstPoint = self.firstPoint or point
end
function Region:ClearAllPoints() self.points, self.firstPoint = {}, nil end
function Region:SetAllPoints() self:SetPoint("TOPLEFT") self:SetPoint("BOTTOMRIGHT") end
function Region:GetPoint()
	local p = self.points[self.firstPoint]
	return self.firstPoint, p[1], p[2], p[3], p[4]
end
function Region:SetSize(w, h) self.w, self.h = w, h end
function Region:SetWidth(w) self.w = w end
function Region:SetHeight(h) self.h = h end
function Region:GetWidth() return self.w or 0 end
function Region:SetScale(s) assert(s > 0) self.scale = s end
function Region:SetIgnoreParentScale(v) self.ignoreScale = v end
function Region:GetEffectiveScale() return 1 end
function Region:GetCenter() return 0, 0 end
function Region:SetFrameLevel(l) self.level = l end
function Region:GetFrameLevel() return self.level end
function Region:SetClipsChildren(v) self.clips = v end
function Region:GetID() return 77 end
local function visible(r)
	while r do
		if not r.shown then return false end
		r = r.parent
	end
	return true
end
Mock.visible = visible
function Region:IsShown() return self.shown end
function Region:IsVisible() return visible(self) end
function Region:Show()
	local was = self.shown
	self.shown = true
	if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Region:Hide()
	local was = self.shown
	self.shown = false
	if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:SetScript(n, fn) self.scripts[n] = fn end
function Region:RegisterEvent(e) self.events[e] = true end
function Region:EnableKeyboard(v)
	assert(not self.client.combat, "EnableKeyboard is locked in combat")
	self.keyboard = v
end
function Region:SetPropagateKeyboardInput(v)
	assert(not self.client.combat, "SetPropagateKeyboardInput is locked in combat")
	self.propagate = v
end
function Region:SetTexture(f, _, _, filter) self.file, self.filter, self.color = f, filter, nil return true end
function Region:SetColorTexture(r, g, b, a) self.color, self.file = { r, g, b, a or 1 }, nil end
function Region:SetTexCoord(l, r, t, b) self.coord = { l, r, t, b } end
function Region:SetAlpha(a) assert(a >= 0 and a <= 1) self.alpha = a end
function Region:SetDrawLayer(l, s) self.layer, self.sub = l, s end
function Region:SetFont(f, s) assert(f and s > 0) self.font, self.size = f, s return true end
function Region:SetText(t) assert(self.font or self.template, "text without a font") self.text = t or "" end
function Region:GetText() return self.text end
function Region:SetTextColor(r, g, b) self.textColor = { r, g, b } end
function Region:SetJustifyH(j) self.justify = j end
-- As in the game: custom fonts are only loaded after the text has been visible once
function Region:GetStringWidth()
	if self.font and not self.drawn then return 0 end
	local plain = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local _, n = plain:gsub("[^\128-\191]", "")
	return n * (self.size or 12) * 0.47
end
function Region:SetChecked(v) self.checked = v end
function Region:GetChecked() return self.checked end

local function region(client, kind, parent, layer, sub)
	local r = setmetatable({ client = client, kind = kind, parent = parent, points = {}, scripts = {}, events = {},
		shown = true, layer = layer, sub = sub or 0, level = parent and parent.level and parent.level + 1 or 0 }, Region)
	client.regions[#client.regions + 1] = r
	r.order = #client.regions
	return r
end
function Region:CreateTexture(_, layer, _, sub) return region(self.client, "texture", self, layer or "ARTWORK", sub) end
function Region:CreateFontString(_, layer, template)
	local f = region(self.client, "text", self, layer or "ARTWORK")
	f.template = template
	return f
end

function Mock.NewBus()
	return { clients = {} }
end

-- opt: name = {"Zinni","Sprocket"}, guild, realm, faction, locale, db, height
function Mock.New(bus, opt)
	local c = { regions = {}, now = 1000, server = opt.server or 1798700000, timers = {}, printed = {}, sounds = {}, hooks = {},
		channels = { "General", "Trade" }, combat = false, taxi = false, zone = opt.zone or 1411, windowChannels = {}, sent = {},
		errors = {}, slots = {}, opt = opt, sendResult = 0 }
	bus.clients[#bus.clients + 1] = c
	c.id = #bus.clients
	local fullName = opt.name[1] .. (opt.name[2] and " " .. opt.name[2] or "")
	c.fullName = fullName
	local G = setmetatable({}, { __index = function(_, k)
		local v = _G[k]
		return v
	end })
	c.env = G
	G._G = G
	G.date = os.date
	G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	-- WoW passes extra arguments through xpcall, Lua 5.1 does not
	G.xpcall = function(fn, handler, ...)
		local args, n = { ... }, select("#", ...)
		return xpcall(function() return fn(unpack(args, 1, n)) end, handler)
	end
	G.geterrorhandler = function() return function(e) c.errors[#c.errors + 1] = tostring(e) return e end end
	G.print = function(t) c.printed[#c.printed + 1] = t end
	G.issecretvalue = function(v) return v == Mock.SECRET end
	G.UIParent = region(c, "frame")
	G.UIParent:SetSize(1920, 1080)
	G.Minimap = region(c, "frame", G.UIParent)
	G.Minimap:SetSize(140, 140)
	G.Minimap:SetPoint("TOPRIGHT")
	G.GameTooltip = region(c, "frame", G.UIParent)
	G.CreateFrame = function(kind, name, parent, template)
		local f = region(c, "frame", parent)
		f.type, f.template = kind, template
		if name then G[name] = f end
		return f
	end
	G.SlashCmdList = {}
	G.NUM_CHAT_WINDOWS = 10
	G.WOW_PROJECT_ID = 18
	G.Enum = { FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 }, SendAddonMessageResult = { Success = 0 } }
	G.GetLocale = function() return opt.locale or "deDE" end
	G.GetBuildInfo = function() return "1.60.1", "70938", "Dec 1", 16001 end
	G.GetTime = function() return c.now end
	G.GetServerTime = function() return math.floor(c.server) end
	G.C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return Mock.WEEK - math.floor(c.server) % Mock.WEEK end }
	G.C_Timer = {
		After = function(s, fn) c.timers[#c.timers + 1] = { at = c.now + s, fn = fn } end,
		NewTicker = function(s, fn) c.timers[#c.timers + 1] = { at = c.now + s, fn = fn, every = s } end,
	}
	G.UnitName = function() return opt.name[1], opt.name[2] end
	G.UnitGUID = function() return "Player-1-" .. c.id end
	G.UnitFactionGroup = function() return opt.faction or "Horde", "x" end
	G.UnitOnTaxi = function() return c.taxi end
	G.GetRealmName = function() return opt.realm or "Everlook" end
	G.InCombatLockdown = function() return c.combat end
	G.IsControlKeyDown = function() return false end
	G.IsAltKeyDown = function() return false end
	G.GetCursorPosition = function() return 10, 10 end
	G.GetPhysicalScreenSize = function() return (opt.height or 1080) * 16 / 9, opt.height or 1080 end
	G.PlaySoundFile = function(f)
		local h = assert(io.open((f:gsub("Interface\\AddOns\\", ""):gsub("\\", "/")), "rb"), "sound missing: " .. f)
		h:close()
		c.sounds[#c.sounds + 1] = f:match("([^\\]+)%.ogg$")
	end
	G.hooksecurefunc = function(name, fn)
		local old = assert(G[name], "function missing: " .. name)
		G[name] = function(...) old(...) fn(...) end
	end
	G.C_Map = {
		GetBestMapForUnit = function() return c.zone end,
		GetMapInfo = function(id) return { parentMapID = id == 9001 and 1429 or 0 } end,
	}
	-- Flight map: c.slots[i] = { id, name, hops = { map slots } }
	G.GetTaxiMapID = function() return 1 end
	G.NumTaxiNodes = function() return #c.slots end
	G.TaxiNodeName = function(i) return c.slots[i].name end
	G.TaxiNodeGetType = function(i) return i == c.at and "CURRENT" or "REACHABLE" end
	G.GetNumRoutes = function(i) return #(c.slots[i].hops or {}) end
	G.TaxiGetNodeSlot = function(i, r, source)
		local hops = c.slots[i].hops
		if source then return r == 1 and c.at or hops[r - 1] end
		return hops[r]
	end
	G.C_TaxiMap = { GetAllTaxiNodes = function()
		local out = {}
		for i, s in ipairs(c.slots) do
			out[i] = { slotIndex = i, nodeID = s.id, name = s.name, state = i == c.at and 0 or 1 }
		end
		return out
	end }
	G.TakeTaxiNode = nop
	G.TaxiRequestEarlyLanding = nop
	-- Messages
	local function dispatch(kind, sameGroup, prefix, text)
		for _, o in ipairs(bus.clients) do
			if sameGroup(o) and o.registered == prefix then
				local function arrive() o:Fire("CHAT_MSG_ADDON", prefix, text, kind, c.fullName, "", 0, 0, "", 0) end
				-- Our own message comes back from the server, never while we are still sending
				if o == c then c.timers[#c.timers + 1] = { at = c.now + 0.1, fn = arrive } else arrive() end
			end
		end
	end
	local function hasChannel(o, name)
		for i = 1, 20 do
			if o.channels[i] == name then return i end
		end
	end
	G.IsInGuild = function() return opt.guild ~= nil end
	G.GetGuildInfo = function() return opt.guild end
	-- Guild list: bus.roster[guild] = { names }, otherwise empty (not loaded)
	local function roster() return opt.guild and (bus.roster or {})[opt.guild] or {} end
	G.GetNumGuildMembers = function() return #roster(), 0, 0 end
	G.GetGuildRosterInfo = function(i) return roster()[i] end
	G.C_GuildInfo = { GuildRoster = function()
		c.timers[#c.timers + 1] = { at = c.now + 1, fn = function() c:Fire("GUILD_ROSTER_UPDATE", false) end }
	end }
	G.C_ChatInfo = {
		RegisterAddonMessagePrefix = function(p) assert(#p <= 16) c.registered = p return 0 end,
		InChatMessagingLockdown = function() return c.lockdown or false end,
		SendAddonMessage = function(prefix, text, kind, target)
			assert(#text <= 255)
			if c.sendResult ~= 0 then return c.sendResult end
			c.sent[#c.sent + 1] = kind .. ":" .. text
			if kind == "GUILD" then
				dispatch(kind, function(o) return o.opt.guild == opt.guild end, prefix, text)
			elseif kind == "CHANNEL" then
				local name = assert(c.channels[target], "wrong channel number")
				if (bus.silent or {})[name] then return 0 end
				dispatch(kind, function(o) return hasChannel(o, name) and o.opt.realm == opt.realm end, prefix, text)
			end
			return 0
		end,
	}
	G.GetChannelList = function()
		local out = {}
		for i = 1, 20 do
			if c.channels[i] then
				out[#out + 1] = i
				out[#out + 1] = c.channels[i]
				out[#out + 1] = false
			end
		end
		return unpack(out)
	end
	G.GetChannelName = function(name) return hasChannel(c, name) or 0 end
	G.JoinTemporaryChannel = function(name)
		assert(not c.lockdown)
		for i = 1, 20 do
			if not c.channels[i] then
				c.channels[i] = name
				if (c.refuse or {})[name] then
					-- Refused: the name stays in the list, leaving at once has no effect
					c.stuck = { [name] = c.now + 1 }
					c:Fire("CHAT_MSG_CHANNEL_NOTICE", "NOT_ALLOWED_IN_CHANNEL", "", "", i .. ". " .. name, "", "", 0, i, name)
				end
				return
			end
		end
	end
	G.LeaveChannelByName = function(name)
		if c.stuck and c.now < (c.stuck[name] or 0) then return end
		local i = hasChannel(c, name)
		if i then c.channels[i] = nil end
	end
	G.IsInInstance = function() return c.instance ~= nil, c.instance or "none" end
	G.StaticPopup_Hide = function(which) c.hidden = which end
	G.RemoveChatWindowChannel = nop
	-- Friends: all clients with opt.friends
	local function friends()
		local out = {}
		for _, o in ipairs(bus.clients) do
			if o ~= c and opt.friends and o.opt.friends then out[#out + 1] = o end
		end
		return out
	end
	local function account(o)
		return { gameAccountID = 100 + o.id, isOnline = true, wowProjectID = 18, characterName = o.fullName }
	end
	G.BNGetNumFriends = function() return #friends(), #friends() end
	G.C_BattleNet = {
		GetFriendNumGameAccounts = function() return 1 end,
		GetFriendGameAccountInfo = function(i) return account(friends()[i]) end,
		GetGameAccountInfoByID = function(id) return account(bus.clients[id - 100]) end,
		SendGameData = function(id, prefix, text)
			c.sent[#c.sent + 1] = "BN:" .. text
			bus.clients[id - 100]:Fire("BN_CHAT_MSG_ADDON", prefix, text, "WHISPER", 100 + c.id)
			return 0
		end,
	}
	G.Settings = {
		RegisterCanvasLayoutCategory = function(f) c.optionPanel = f return { GetID = function() return 5 end } end,
		RegisterAddOnCategory = nop,
		OpenToCategory = function(id) assert(id == 5) c.optionPanel.parent = nil c.optionPanel:Hide() c.optionPanel:Show() end,
	}

	function c:Fire(event, ...)
		for i = 1, #self.regions do
			local r = self.regions[i]
			if r.events[event] then r.scripts.OnEvent(r, event, ...) end
		end
	end
	-- Advance time: frames of 1/fps, timers and OnUpdate
	function c:Run(seconds, fps, each)
		local dt = 1 / (fps or 60)
		local stop = self.now + seconds
		while self.now < stop - 1e-9 do
			self.now, self.server = self.now + dt, self.server + dt
			for i = #self.timers, 1, -1 do
				local t = self.timers[i]
				if self.now >= t.at then
					if t.every then t.at = self.now + t.every else table.remove(self.timers, i) end
					t.fn()
				end
			end
			for i = 1, #self.regions do
				local r = self.regions[i]
				if r.scripts.OnUpdate and visible(r) then r.scripts.OnUpdate(r, dt) end
			end
			for i = 1, #self.regions do
				local r = self.regions[i]
				if r.kind == "text" and not r.drawn and visible(r) then r.drawn = true end
			end
			if each then each(dt) end
		end
	end
	-- Returns whether WoW gets the key as well
	function c:Key(key, up)
		local d = self.ns.Window.Debug()
		if not d.keys or not visible(d.keys) then return true end
		d.keys.scripts[up and "OnKeyUp" or "OnKeyDown"](d.keys, key)
		return d.keys.propagate
	end
	function c:Click(label)
		for _, r in ipairs(self.regions) do
			if r.scripts.OnClick and (r.label and r.label.text or r.text) == label and visible(r) then
				r.scripts.OnClick(r, "LeftButton")
				return
			end
		end
		error("button not visible: " .. label, 2)
	end
	-- All visible texts
	function c:Texts()
		local out = {}
		for _, r in ipairs(self.regions) do
			if r.kind == "text" and r.text and r.text ~= "" and visible(r) then out[#out + 1] = r.text end
		end
		return table.concat(out, "\n")
	end

	c.ns = {}
	G.GoblinDashDB = opt.db
	for _, f in ipairs(readToc()) do
		local chunk = assert(loadfile(DIR .. f))
		if opt.version and f:find("Core.lua", 1, true) then
			local h = assert(io.open(DIR .. f, "rb"))
			local text, n = h:read("*a"):gsub('ns%.VERSION = "[^"]+"', 'ns.VERSION = "' .. opt.version .. '"')
			h:close()
			assert(n == 1)
			chunk = assert(loadstring(text, f))
		end
		setfenv(chunk, G)
		chunk("GoblinDash", c.ns)
	end
	c:Fire("ADDON_LOADED", "GoblinDash")
	c:Fire("PLAYER_LOGIN")
	return c
end

Mock.SECRET = {}
Mock.WEEK = 7 * 86400
return Mock
