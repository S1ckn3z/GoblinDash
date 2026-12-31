-- Game window: layout, input, pause, countdown
local _, ns = ...
local L = ns.L

local Window = {}
ns.Window = Window

local WIDTH, HEIGHT = 676, 436
local COUNTDOWN = 3
local FONT = "Interface\\AddOns\\GoblinDash\\Fonts\\FiraSansCondensed-Medium.ttf"
local GOLD, TEXT, DIM = { 1, 0.82, 0 }, { 0.96, 0.94, 0.89 }, { 0.81, 0.78, 0.71 }
Window.GOLD, Window.TEXT, Window.DIM = GOLD, TEXT, DIM

local win, field, overlay, banner, hint, keys, render, world
local run = {} -- route of the current game
local theme = "green"
local paused -- nil, "user", "landing", "combat"
local count -- countdown in seconds
local panel -- open ranking ("me", "guild", "friends", "realm") or "figures"
local result -- result of the last run
local reopen -- show again after combat
local autoOpened, mouseDuck
local note, noteUntil -- short message above the field (collected power-up)
local perf = { frames = 0, time = 0, worst = 0 }

---------------------------------------------------------------- Building blocks

function Window.Text(parent, size, color, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT, size, "")
	fs:SetTextColor(unpack(color or TEXT))
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function fill(parent, layer, r, g, b, a, inset, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub or 0)
	t:SetColorTexture(r, g, b, a or 1)
	t:SetPoint("TOPLEFT", inset, -inset)
	t:SetPoint("BOTTOMRIGHT", -inset, inset)
	return t
end
Window.Fill = fill

-- Button width follows the text. A custom font is often not loaded yet while building, and WoW then measures 0:
-- estimate first, measure as soon as the button is visible.
local function fit(b)
	local width = b.label:GetStringWidth() or 0
	local measured = width > 0
	if not measured then
		width = select(2, (b.label:GetText() or ""):gsub("[^\128-\191]", "")) * 8.5
	end
	width = math.max(28, math.ceil(width) + 22)
	if width ~= b.fitWidth then
		b.fitWidth = width
		b:SetSize(width, 24)
	end
	return measured
end

local function fitUpdate(self, dt)
	self.fitTime = self.fitTime - dt
	if fit(self) and self.fitTime <= 0 then
		self:SetScript("OnUpdate", nil)
	end
end

local function startFit(self)
	self.fitTime = 1
	fit(self)
	self:SetScript("OnUpdate", fitUpdate)
end

function Window.Button(parent, text, onClick)
	local b = CreateFrame("Button", nil, parent)
	fill(b, "BACKGROUND", 0.72, 0.54, 0.18, 1, 0, 0)
	b.back = fill(b, "BACKGROUND", 0.16, 0.11, 0.04, 1, 1, 1)
	b.label = Window.Text(b, 16, GOLD, "CENTER")
	b.label:SetPoint("CENTER")
	function b:SetLabel(value)
		self.label:SetText(value)
		startFit(self)
	end
	function b:SetActive(on)
		self.active = on
		if on then
			self.back:SetColorTexture(0.42, 0.27, 0.07, 1)
		else
			self.back:SetColorTexture(0.16, 0.11, 0.04, 1)
		end
	end
	b:SetScript("OnShow", startFit)
	b:SetScript("OnEnter", function(self)
		self.back:SetColorTexture(0.35, 0.23, 0.06, 1)
	end)
	b:SetScript("OnLeave", function(self)
		self:SetActive(self.active)
	end)
	b:SetScript("OnClick", function(...)
		ns.Safe(onClick, ...)
	end)
	b:SetLabel(text)
	return b
end

---------------------------------------------------------------- State

local function unfinished()
	return world.state == "run"
end

local function playing()
	return world.state == "run" and not paused and not count and not panel
end

local function chooseTheme()
	local flight = ns.Flight.current
	local uiMapID
	if flight then
		uiMapID = flight.target and ns.NodeZone[flight.target]
	else
		uiMapID = C_Map.GetBestMapForUnit("player")
		-- Caves and city districts belong to the zone above
		local guard = 0
		while uiMapID and guard < 6 do
			local _, planned = ns.WorldOfZone(uiMapID)
			if planned then
				break
			end
			local info = C_Map.GetMapInfo(uiMapID)
			uiMapID = info and info.parentMapID ~= 0 and info.parentMapID or nil
			guard = guard + 1
		end
	end
	local planned
	theme, planned = ns.WorldOfZone(uiMapID, (UnitFactionGroup("player")))
	return theme, planned, uiMapID
end

local function newRun()
	local flight = ns.Flight.current
	world:Reset()
	paused, count, result, note = nil, nil, nil, nil
	run = { flight = flight, key = flight and flight.key, name = flight and flight.name }
	perf.frames, perf.time, perf.worst = 0, 0, 0
	local shown, planned, map = chooseTheme()
	ns.Log("WORLD", shown, "planned", planned or "-", "map", map or "?", flight and "flight" or "free")
end

local function refresh()
	if not win then
		return
	end
	local over = world.state == "over"
	banner:SetShown(world.state == "ready" and not panel)
	banner.text:SetText(ns.Flight.current and L.START_SPACE or L.START_CLICK)
	overlay:SetShown(panel ~= nil or over or paused ~= nil)
	overlay.counter:SetShown(count ~= nil)
	ns.Ranking.Hide()
	ns.FigurePanel.Hide()
	overlay.news:SetText("")
	overlay.resume:Hide()
	overlay.finish:Hide()
	overlay.title:SetText("")
	overlay.sub:SetText("")
	overlay.foot:SetText("")
	if panel == "figures" then
		ns.FigurePanel.Show()
	elseif panel then
		ns.Ranking.ShowPanel(panel)
	elseif over then
		overlay.title:SetText(result and result.rank == 1 and L.NEW_RECORD or L.HIGH_SCORE)
		overlay.sub:SetText(L.YOUR_RUN:format(ns.Number(world:Score()), world.coins)
			.. (result and result.routeBest and ("  |cffffd100" .. L.ROUTE_BEST .. "|r") or ""))
		ns.Ranking.ShowTop(result and result.rank)
		overlay.news:SetText(result and result.figure and L.FIGURE_NEWS:format(L.FIGURES[result.figure]) or "")
		overlay.foot:SetText(ns.Flight.current and L.AGAIN_SPACE or L.AGAIN_CLICK)
	elseif paused then
		overlay.title:SetText(paused == "landing" and L.LANDED or L.PAUSED)
		overlay.sub:SetText(L.YOUR_RUN:format(ns.Number(world:Score()), world.coins))
		overlay.resume:Show()
		overlay.finish:Show()
	end
	win.rank:SetActive(panel ~= nil and panel ~= "figures")
	win.figures:SetActive(panel == "figures")
	win.record:SetText(L.RECORD:format(ns.Number(ns.Scores.Record())))
end

-- End and score the run (hit, "Finish and score", logout)
local function endRun()
	world.state, world.sinceOver, world.hold, world.duck = "over", 0, false, false
	paused, count = nil, nil
	local before = ns.db.coins
	result = ns.Scores.Submit({
		score = world:Score(),
		coins = world.coins,
		routeKey = run.key,
		routeName = run.name,
		routeScore = run.landScore,
	})
	result.figure = ns.Figures.NewlyAffordable(before)
	if perf.time > 0 then
		ns.Log("FPS", string.format("%.0f", perf.frames / perf.time), "longest frame ms",
			string.format("%.0f", perf.worst * 1000), "Laufzeit", string.format("%.1f", world.ran))
	end
	refresh()
end

local function onWorldEvent(name, detail)
	if name == "flyer" then
		ns.db.seenFlyers = ns.db.seenFlyers + 1
		return
	end
	ns.PlaySound(name)
	if name == "power" then
		note, noteUntil = L.POWERS[detail], world.time + 1.4
	elseif name == "shield" then
		note, noteUntil = L.SHIELD_BROKEN, world.time + 1.4
	elseif name == "hit" then
		endRun()
		if result and (result.rank or result.routeBest) then
			ns.After(0.35, function()
				ns.PlaySound("record")
			end)
		end
	end
end

---------------------------------------------------------------- Input

local function press()
	if panel or paused or count then
		return
	end
	if world:CanRestart() then
		newRun()
	end
	local before = world.state
	world:Press()
	if before ~= world.state then
		refresh()
	end
end

local function release()
	world:Release()
	world:Duck(false)
	mouseDuck = false
end

-- Returns true if the key belongs to the game and WoW must not get it
local function keyDown(key)
	if key == "ESCAPE" then
		if panel then
			Window.ShowRanking(nil)
		else
			Window.Close()
		end
		return true
	end
	if (key ~= "SPACE" and key ~= "S") or IsControlKeyDown() or IsAltKeyDown() or panel or paused then
		return false
	end
	if playing() then
		if key == "SPACE" then
			press()
		else
			world:Duck(true)
		end
		return true
	end
	-- Right after a hit and during the countdown people often still press the keys: do not let the character jump in the world
	if count or (world.state == "over" and not world:CanRestart()) then
		return true
	end
	if key == "SPACE" and ns.Flight.current then
		press()
		return true
	end
	return false
end

local function keyUp(key)
	if key == "SPACE" then
		world:Release()
	elseif key == "S" and not mouseDuck then
		world:Duck(false)
	end
end

-- Keyboard functions are locked in combat. So the frame is only set up outside of combat
-- and from then on only shown or hidden with the window; during combat the window is always closed.
local function createKeys()
	if keys or not win or InCombatLockdown() then
		return
	end
	keys = CreateFrame("Frame", nil, win)
	keys:EnableKeyboard(true)
	keys:SetPropagateKeyboardInput(true)
	keys:SetScript("OnKeyDown", function(self, key)
		local ok, mine = ns.Safe(keyDown, key)
		if not InCombatLockdown() then
			self:SetPropagateKeyboardInput(not (ok and mine))
		end
	end)
	keys:SetScript("OnKeyUp", function(self, key)
		ns.Safe(keyUp, key)
		if not InCombatLockdown() then
			self:SetPropagateKeyboardInput(key ~= "SPACE" and key ~= "S")
		end
	end)
	ns.Log("KEYBOARD", "set up")
end

---------------------------------------------------------------- Display per frame

local function updateHeader()
	local flight = ns.Flight.current
	local elapsed, total = ns.Flight.Progress()
	if flight and elapsed then
		win.route:SetText(flight.name)
		if total then
			win.time:SetText(L.FLIGHT_TIME:format(ns.Clock(total), ns.Clock(total - elapsed)))
			win.bar:SetWidth(math.max(1, 640 * math.min(1, elapsed / total)))
		else
			win.time:SetText(L.FLIGHT_ELAPSED:format(ns.Clock(elapsed)))
			win.bar:SetWidth(1)
		end
	else
		win.route:SetText(L.FREE_PLAY)
		win.time:SetText("")
		win.bar:SetWidth(1)
	end
	win.barFrame:SetShown(flight ~= nil)
end

local shownScore, shownCoins, headerIn = nil, nil, 0
local function onUpdate(_, dt)
	if count then
		local before = math.ceil(count)
		count = count - dt
		if count <= 0 then
			count = nil
			refresh()
		else
			local now = math.ceil(count)
			overlay.count:SetText(tostring(now))
			if now < before then
				ns.PlaySound("count")
			end
		end
	elseif playing() then
		perf.frames, perf.time = perf.frames + 1, perf.time + dt
		perf.worst = math.max(perf.worst, dt)
		world:Step(dt)
	elseif world.state ~= "run" then
		world:Step(dt)
	end
	render:Draw(world, theme)

	local score = world:Score()
	if score ~= shownScore or world.coins ~= shownCoins then
		shownScore, shownCoins = score, world.coins
		win.score:SetText(L.SCORE:format(ns.Number(score), world.coins))
	end
	local warn = false
	if ns.db.seenFlyers < 2 and playing() and not world:IsFlying() then
		for _, o in ipairs(world.obstacles) do
			warn = warn or (o.k == "f" and o.x > 60)
		end
	end
	-- The hint to duck comes first
	local text = warn and L.HINT_DUCK or playing() and note and world.time < noteUntil and note or nil
	if text and text ~= hint.shownText then
		hint.shownText = text
		hint.text:SetText(text)
	end
	hint:SetShown(text ~= nil)
	headerIn = headerIn - dt
	if headerIn <= 0 then
		headerIn = 0.2
		updateHeader()
	end
end

---------------------------------------------------------------- Layout

function Window.ApplySize()
	if not win then
		return
	end
	-- One pixel of the artwork is exactly one screen pixel (4K: two), times the chosen size
	local _, height = GetPhysicalScreenSize()
	height = height and height > 0 and height or 1080
	win:SetScale(math.max(1, math.floor(height / 1080)) * 768 / height * ns.db.settings.size)
end

local function applyPosition()
	local p = ns.db.settings.position
	win:ClearAllPoints()
	if type(p) == "table" and p[1] then
		win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		win:SetPoint("CENTER")
	end
end

function Window.ResetPosition()
	ns.db.settings.position = nil
	if win then
		applyPosition()
	end
end

local function buildField()
	local frame = CreateFrame("Frame", nil, win)
	frame:SetSize(644, 284)
	frame:SetPoint("TOP", 0, -82)
	fill(frame, "BACKGROUND", 0.85, 0.7, 0.3, 1, 0)
	field = CreateFrame("Frame", nil, frame)
	field:SetSize(640, 280)
	field:SetPoint("CENTER")
	field:SetClipsChildren(true)
	field:EnableMouse(true)
	field:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then
			ns.Safe(press)
		elseif button == "RightButton" and playing() then
			mouseDuck = true
			world:Duck(true)
		end
	end)
	field:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then
			world:Release()
		elseif button == "RightButton" then
			mouseDuck = false
			world:Duck(false)
		end
	end)
	render = ns.Render.New(field)
end

local function buildOverlays()
	local level = field:GetFrameLevel()
	banner = CreateFrame("Frame", nil, field)
	banner:SetFrameLevel(level + 5)
	banner:SetPoint("TOPLEFT")
	banner:SetPoint("TOPRIGHT")
	banner:SetHeight(48)
	fill(banner, "BACKGROUND", 0.03, 0.02, 0.01, 0.75, 0)
	banner.text = Window.Text(banner, 26, GOLD, "CENTER")
	banner.text:SetPoint("CENTER")

	hint = CreateFrame("Frame", nil, field)
	hint:SetFrameLevel(level + 5)
	hint:SetSize(260, 34)
	hint:SetPoint("TOP", 0, -10)
	fill(hint, "BACKGROUND", 0.03, 0.02, 0.01, 0.8, 0)
	hint.text = Window.Text(hint, 20, GOLD, "CENTER")
	hint.text:SetPoint("CENTER")
	hint:Hide()

	overlay = CreateFrame("Frame", nil, field)
	overlay:SetFrameLevel(level + 8)
	overlay:SetAllPoints()
	fill(overlay, "BACKGROUND", 0.03, 0.02, 0.01, 0.86, 0)
	overlay.title = Window.Text(overlay, 26, GOLD, "CENTER")
	overlay.title:SetPoint("TOP", 0, -22)
	overlay.sub = Window.Text(overlay, 18, TEXT, "CENTER")
	overlay.sub:SetPoint("TOP", 0, -60)
	overlay.news = Window.Text(overlay, 18, TEXT, "CENTER")
	overlay.news:SetPoint("TOP", 0, -186)
	overlay.foot = Window.Text(overlay, 18, GOLD, "CENTER")
	overlay.foot:SetPoint("BOTTOM", 0, 20)
	overlay.resume = Window.Button(overlay, L.RESUME, function()
		Window.Resume()
	end)
	overlay.resume:SetPoint("RIGHT", overlay, "CENTER", -8, -10)
	overlay.finish = Window.Button(overlay, L.FINISH, endRun)
	overlay.finish:SetPoint("LEFT", overlay, "CENTER", 8, -10)
	ns.Ranking.Build(overlay)
	ns.FigurePanel.Build(overlay)

	-- The countdown sits on a small dark area, the field stays visible
	overlay.counter = CreateFrame("Frame", nil, field)
	overlay.counter:SetFrameLevel(level + 9)
	overlay.counter:SetSize(110, 100)
	overlay.counter:SetPoint("CENTER")
	fill(overlay.counter, "BACKGROUND", 0.03, 0.02, 0.01, 0.8, 0)
	overlay.count = Window.Text(overlay.counter, 72, GOLD, "CENTER")
	overlay.count:SetPoint("CENTER")
end

local function build()
	win = CreateFrame("Frame", "GoblinDashWindow", UIParent)
	win:Hide()
	win:SetSize(WIDTH, HEIGHT)
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetIgnoreParentScale(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint()
		ns.db.settings.position = { point, relative, x, y }
	end)
	fill(win, "BACKGROUND", 0.72, 0.54, 0.18, 1, 0, -8)
	fill(win, "BACKGROUND", 0.23, 0.16, 0.05, 1, 2, -7)
	fill(win, "BACKGROUND", 0.05, 0.05, 0.08, 1, 4, -6)

	local title = Window.Text(win, 24, GOLD)
	title:SetPoint("TOPLEFT", 18, -12)
	title:SetText("Goblin |cffffffffDash|r")
	win.close = Window.Button(win, "X", function()
		Window.Close()
	end)
	win.close:SetPoint("TOPRIGHT", -16, -12)
	win.rank = Window.Button(win, L.RANKING, function()
		Window.ShowRanking((not panel or panel == "figures") and "guild" or nil)
	end)
	win.rank:SetPoint("RIGHT", win.close, "LEFT", -8, 0)
	win.figures = Window.Button(win, L.FIGURES_TITLE, function()
		Window.ShowRanking(panel ~= "figures" and "figures" or nil)
	end)
	win.figures:SetPoint("RIGHT", win.rank, "LEFT", -8, 0)

	win.route = Window.Text(win, 16, TEXT)
	win.route:SetPoint("TOPLEFT", 18, -44)
	win.route:SetWidth(360)
	win.time = Window.Text(win, 16, TEXT, "RIGHT")
	win.time:SetPoint("TOPRIGHT", -18, -44)
	win.barFrame = CreateFrame("Frame", nil, win)
	win.barFrame:SetSize(642, 8)
	win.barFrame:SetPoint("TOP", 0, -67)
	fill(win.barFrame, "BACKGROUND", 0.42, 0.33, 0.15, 1, 0, 0)
	fill(win.barFrame, "BACKGROUND", 0.17, 0.15, 0.13, 1, 1, 1)
	win.bar = win.barFrame:CreateTexture(nil, "ARTWORK")
	win.bar:SetColorTexture(0.88, 0.66, 0.18, 1)
	win.bar:SetPoint("TOPLEFT", 1, -1)
	win.bar:SetSize(1, 6)

	buildField()
	buildOverlays()

	local help = Window.Text(win, 16, TEXT, "CENTER")
	help:SetPoint("TOP", 0, -376)
	help:SetText(L.KEYS)
	win.score = Window.Text(win, 18, TEXT)
	win.score:SetPoint("BOTTOMLEFT", 18, 14)
	win.record = Window.Text(win, 16, DIM, "RIGHT")
	win.record:SetPoint("BOTTOMRIGHT", -18, 14)

	win:SetScript("OnUpdate", function(self, dt)
		if not ns.Safe(onUpdate, self, dt) then
			self:SetScript("OnUpdate", nil) -- after an error, do not report again in every frame
		end
	end)
	win:SetScript("OnHide", function()
		release()
		if playing() or count then
			paused, count = "user", nil
		end
	end)
	createKeys()
	Window.ApplySize()
	applyPosition()
end

---------------------------------------------------------------- Opening, pause, combat, flight

function Window.IsShown()
	return win ~= nil and win:IsShown()
end

function Window.Open(auto)
	if InCombatLockdown() then
		reopen = true
		if not auto then
			ns.Print(L.AFTER_COMBAT)
		end
		return
	end
	if not win then
		build()
	end
	createKeys()
	if not Window.IsShown() then
		autoOpened = auto == true
		if not unfinished() then
			newRun()
		end
		win:Show()
	end
	updateHeader()
	refresh()
end

function Window.Close()
	reopen = nil
	panel = nil
	if win then
		win:Hide()
	end
end

function Window.Toggle()
	if Window.IsShown() then
		Window.Close()
	elseif InCombatLockdown() and reopen then
		reopen = nil
	else
		Window.Open()
	end
end

function Window.Resume()
	paused, count = nil, COUNTDOWN
	overlay.count:SetText(tostring(COUNTDOWN))
	refresh()
	ns.PlaySound("count")
end

-- scope: "me", "guild", "friends", "realm", "figures", or nil to close
function Window.ShowRanking(scope)
	if not Window.IsShown() then
		return
	end
	if scope and not panel and (playing() or count) then
		release()
		paused, count = "user", nil
	end
	panel = scope
	refresh()
end

function Window.RefreshRanking()
	if panel and panel ~= "figures" and Window.IsShown() then
		ns.Ranking.ShowPanel(panel)
	end
end

function Window.OnTakeoff(_, resumed)
	if win and unfinished() then
		updateHeader()
		return
	end
	if Window.IsShown() then
		newRun()
		updateHeader()
		refresh()
	elseif ns.db.settings.autoOpen then
		Window.Open(true)
	end
	ns.Log("WINDOW", "at take-off", Window.IsShown() and "offen" or "zu", resumed and "nach Neuladen" or "")
end

function Window.OnLanding(flight)
	if not win then
		return
	end
	if unfinished() and run.flight == flight then
		release()
		run.landScore = world:Score()
		paused, count = "landing", nil
		-- Close the ranking so the question "keep playing?" is visible
		panel = nil
	elseif world.state == "ready" and not unfinished() then
		if autoOpened and Window.IsShown() and not panel then
			Window.Close()
			return
		end
		newRun()
	end
	updateHeader()
	refresh()
end

ns.On("PLAYER_REGEN_DISABLED", function()
	if not Window.IsShown() then
		return
	end
	release()
	if playing() or count then
		paused, count = "combat", nil
	end
	reopen = true
	win:Hide()
	ns.Log("COMBAT", "window hidden", "game", world.state)
end)

ns.On("PLAYER_REGEN_ENABLED", function()
	createKeys()
	if not reopen then
		return
	end
	reopen = nil
	Window.Open()
	if paused == "combat" then
		Window.Resume()
	end
	ns.Log("COMBAT", "over, window is back")
end)

ns.On("ZONE_CHANGED_NEW_AREA", function()
	if win and world.state == "ready" and not ns.Flight.current then
		chooseTheme()
	end
end)

ns.On("PLAYER_LOGOUT", function()
	if win and unfinished() then
		ns.Log("LOGOUT", "running game scored")
		endRun()
	end
end)

ns.On("DISPLAY_SIZE_CHANGED", Window.ApplySize)
ns.On("UI_SCALE_CHANGED", Window.ApplySize)

world = ns.World.New(nil, onWorldEvent)

-- Only for tests outside of the game
function Window.Debug()
	return { world = world, paused = paused, count = count, panel = panel, run = run, result = result, theme = theme,
		win = win, keys = keys, field = field, overlay = overlay, reopen = reopen }
end
