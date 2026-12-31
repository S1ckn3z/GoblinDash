-- Tables: own top 3 after a run, and the rankings Me, Guild, Friends, Realm
local _, ns = ...
local L = ns.L

local Ranking = {}
ns.Ranking = Ranking

local ROWS, ROW_HEIGHT = 8, 21
local SCOPES = { "me", "guild", "friends", "realm" }
local rows, tabs, spans = {}, {}, {}
local box, note, back
local week = false

-- Buttons are anchored to each other, so they move along when a width changes
local function chain(b, previous, point, y)
	if previous then
		b:SetPoint("LEFT", previous, "RIGHT", 6, 0)
	else
		b:SetPoint(point, 14, y)
	end
	return b
end

local function buildRow(parent, i)
	local W = ns.Window
	local r = {
		place = W.Text(parent, 17, W.DIM, "RIGHT"),
		score = W.Text(parent, 17, W.GOLD, "RIGHT"),
		name = W.Text(parent, 17, W.TEXT),
		when = W.Text(parent, 15, W.DIM, "RIGHT"),
	}
	local y = -(i - 1) * ROW_HEIGHT
	r.place:SetPoint("TOPLEFT", 0, y)
	r.place:SetWidth(34)
	r.score:SetPoint("TOPLEFT", 40, y)
	r.score:SetWidth(76)
	r.name:SetPoint("TOPLEFT", 134, y)
	r.name:SetWidth(290)
	r.when:SetPoint("TOPRIGHT", 0, y - 1)
	r.when:SetWidth(150)
	return r
end

local function setRow(i, place, score, name, when, highlight)
	local r, W = rows[i], ns.Window
	r.place:SetText(place or "")
	r.score:SetText(score and ns.Number(score) or "")
	r.name:SetText(name or "")
	r.when:SetText(when or "")
	r.name:SetTextColor(unpack(highlight and W.GOLD or W.TEXT))
end

local function clear()
	for i = 1, ROWS do
		setRow(i)
	end
	note:SetText("")
end

local function entryRow(i, place, e, highlight)
	setRow(i, place, e.score, e.route or L.FREE_PLAY, e.t and date(L.DATE, e.t), highlight)
end

function Ranking.Build(overlay)
	local W = ns.Window
	box = CreateFrame("Frame", nil, overlay)
	box:SetSize(590, ROWS * ROW_HEIGHT)
	for i = 1, ROWS do
		rows[i] = buildRow(box, i)
	end
	note = W.Text(overlay, 16, W.DIM, "CENTER")
	note:SetPoint("CENTER", 0, 0)
	local previous
	for _, scope in ipairs(SCOPES) do
		local b = W.Button(overlay, L["TAB_" .. scope:upper()], function()
			W.ShowRanking(scope)
		end)
		previous = chain(b, previous, "TOPLEFT", -10)
		tabs[scope] = b
	end
	previous = nil
	for i, isWeek in ipairs({ false, true }) do
		local b = W.Button(overlay, isWeek and L.WEEK or L.ALL_TIME, function()
			week = isWeek
			W.RefreshRanking()
		end)
		previous = chain(b, previous, "BOTTOMLEFT", 10)
		spans[i] = b
	end
	back = W.Button(overlay, L.BACK, function()
		W.ShowRanking(nil)
	end)
	back:SetPoint("BOTTOMRIGHT", -14, 10)
	Ranking.Hide()
end

local function showControls(on)
	for _, b in pairs(tabs) do
		b:SetShown(on)
	end
	for _, b in ipairs(spans) do
		b:SetShown(on)
	end
	back:SetShown(on)
end

function Ranking.Hide()
	box:Hide()
	note:SetText("")
	showControls(false)
end

-- After a run: top 3 with the new entry highlighted
function Ranking.ShowTop(rank)
	clear()
	box:ClearAllPoints()
	box:SetPoint("TOP", 0, -104)
	box:Show()
	for i, e in ipairs(ns.db.top) do
		entryRow(i, i .. ".", e, i == rank)
	end
end

local function showOwn()
	local top = week and ns.Scores.WeekTop() or ns.db.top
	for i, e in ipairs(top) do
		entryRow(i, i .. ".", e)
	end
	if #top == 0 then
		note:SetText(L.EMPTY_OWN)
	elseif not week then
		local routes = ns.Scores.RouteList(ROWS - 4)
		if #routes > 0 then
			setRow(4, nil, nil, L.BEST_PER_ROUTE, nil, true)
			for i, e in ipairs(routes) do
				entryRow(4 + i, nil, e)
			end
		end
	end
end

local function showShared(scope)
	if not ns.db.settings.share or (scope == "realm" and not ns.db.settings.realm) then
		note:SetText(L.SHARING_OFF)
		return
	end
	local list = ns.Sync.List(scope, week)
	if not list then
		note:SetText(L.NO_GUILD)
		return
	end
	if #list == 0 then
		note:SetText(L.EMPTY_SHARED)
		return
	end
	local mine
	for i, e in ipairs(list) do
		if e.me then
			mine = i
		end
	end
	for i = 1, math.min(ROWS, #list) do
		local at = i
		-- Own place further down: show it in the last row
		if i == ROWS and mine and mine > ROWS then
			at = mine
		end
		local e = list[at]
		setRow(i, at .. ".", e.score, e.name .. (e.me and L.YOU or ""), nil, e.me)
	end
end

function Ranking.ShowPanel(scope)
	clear()
	box:ClearAllPoints()
	box:SetPoint("TOP", 0, -50)
	box:Show()
	showControls(true)
	for name, b in pairs(tabs) do
		b:SetActive(name == scope)
	end
	spans[1]:SetActive(not week)
	spans[2]:SetActive(week)
	if scope == "me" then
		showOwn()
	else
		showShared(scope)
	end
end
