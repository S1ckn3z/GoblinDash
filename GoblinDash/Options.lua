-- Settings in the game's options window
local _, ns = ...
local L = ns.L

local SIZES = { 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5 }
local category

-- Regular game button, matching the other settings
local function button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", function()
		ns.Safe(onClick)
	end)
	return b
end

local function buildPanel()
	local panel = CreateFrame("Frame")
	panel:Hide()
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("Goblin Dash")

	local boxes, y = {}, -52
	local function check(key, label, note, apply)
		local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		box:SetPoint("TOPLEFT", 14, y)
		box.key = key
		local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		text:SetPoint("LEFT", box, "RIGHT", 4, 0)
		text:SetText(label)
		y = y - 28
		if note then
			local small = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
			small:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 36, 4)
			small:SetText(note)
			y = y - 16
		end
		box:SetScript("OnClick", function(self)
			ns.db.settings[key] = self:GetChecked() and true or false
			if apply then
				ns.Safe(apply)
			end
		end)
		boxes[#boxes + 1] = box
	end
	check("autoOpen", L.OPT_AUTO)
	check("sound", L.OPT_SOUND)
	check("minimap", L.OPT_MINIMAP, nil, ns.ApplyMinimap)
	check("share", L.OPT_SHARE, L.OPT_SHARE_NOTE, function()
		ns.Sync.ApplySettings()
	end)
	check("realm", L.OPT_REALM, L.OPT_REALM_NOTE, function()
		ns.Sync.ApplySettings()
	end)

	y = y - 10
	local size = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	size:SetPoint("TOPLEFT", 20, y - 4)
	local function showSize()
		size:SetText(L.OPT_SIZE:format(ns.db.settings.size * 100))
	end
	local function step(direction)
		local at = 2
		for i, s in ipairs(SIZES) do
			if s == ns.db.settings.size then
				at = i
			end
		end
		ns.db.settings.size = SIZES[math.max(1, math.min(#SIZES, at + direction))]
		ns.Window.ApplySize()
		showSize()
	end
	local smaller = button(panel, "–", 28, function()
		step(-1)
	end)
	smaller:SetPoint("TOPLEFT", 200, y)
	local bigger = button(panel, "+", 28, function()
		step(1)
	end)
	bigger:SetPoint("LEFT", smaller, "RIGHT", 4, 0)
	local reset = button(panel, L.OPT_CENTER, 160, ns.Window.ResetPosition)
	reset:SetPoint("LEFT", bigger, "RIGHT", 12, 0)
	local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	note:SetPoint("TOPLEFT", 20, y - 30)
	note:SetText(L.OPT_SIZE_NOTE)

	panel:SetScript("OnShow", function()
		for _, box in ipairs(boxes) do
			box:SetChecked(ns.db.settings[box.key])
		end
		showSize()
	end)
	return panel
end

function ns.OpenOptions()
	if InCombatLockdown() then
		ns.Print(L.AFTER_COMBAT_OPTIONS)
		return
	end
	ns.Window.Close()
	Settings.OpenToCategory(category:GetID())
end

ns.OnStart(function()
	category = Settings.RegisterCanvasLayoutCategory(buildPanel(), "Goblin Dash")
	Settings.RegisterAddOnCategory(category)
end)
