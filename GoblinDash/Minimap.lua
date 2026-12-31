-- Minimap button and entry in the addon menu
local _, ns = ...
local L = ns.L

local button

local function position()
	local angle = math.rad(ns.db.settings.minimapAngle)
	local radius = Minimap:GetWidth() / 2 + 8
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function follow()
	local x, y = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	local cx, cy = Minimap:GetCenter()
	ns.db.settings.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
	position()
end

local function click(mouse)
	if mouse == "RightButton" then
		ns.OpenOptions()
	else
		ns.Window.Toggle()
	end
end

local function build()
	button = CreateFrame("Button", "GoblinDashMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	local icon = button:CreateTexture(nil, "BACKGROUND")
	icon:SetTexture("Interface\\AddOns\\GoblinDash\\Art\\icon.tga")
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	icon:SetSize(19, 19)
	icon:SetPoint("TOPLEFT", 6, -5)
	local ring = button:CreateTexture(nil, "OVERLAY")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	ring:SetSize(53, 53)
	ring:SetPoint("TOPLEFT")
	button:SetScript("OnClick", function(_, mouse)
		ns.Safe(click, mouse)
	end)
	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", follow)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Goblin Dash")
		GameTooltip:AddLine(L.MINIMAP_TIP, 1, 1, 1)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

function ns.ApplyMinimap()
	if ns.db.settings.minimap then
		if not button then
			build()
		end
		position()
		button:Show()
	elseif button then
		button:Hide()
	end
end

function GoblinDash_OnCompartmentClick(_, mouse)
	ns.Safe(click, mouse)
end

ns.OnStart(ns.ApplyMinimap)
