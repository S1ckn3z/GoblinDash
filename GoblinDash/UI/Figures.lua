-- Choosing and unlocking characters inside the playing field
local _, ns = ...
local L = ns.L

local Panel = {}
ns.FigurePanel = Panel

local CARD_W, CARD_H, GAP = 98, 166, 6
local PER_PAGE = 6 -- page 1: goblins, page 2: the other characters
local ART = "Interface\\AddOns\\GoblinDash\\Art\\"
local cards = {}
local frame, account, note, turn
local page = 1
local asked -- character whose purchase still has to be confirmed

local function click(id)
	local F = ns.Figures
	local buying = asked == id
	asked = nil
	if F.Owns(id) then
		F.Select(id)
		ns.PlaySound("coin")
	elseif F.Missing(id) > 0 then
		ns.PlaySound("duck")
		Panel.Refresh()
		note:SetText(L.FIGURE_MISSING:format(ns.Number(F.Missing(id))))
		return
	elseif buying then
		F.Buy(id)
		ns.PlaySound("record")
	else
		asked = id
	end
	Panel.Refresh()
end

local function pageOf(i)
	return math.floor((i - 1) / PER_PAGE) + 1
end

local function buildCard(i, figure)
	local W = ns.Window
	local b = CreateFrame("Button", nil, frame)
	b:SetSize(CARD_W, CARD_H)
	-- Centre the cards of a page that is not full
	local onPage = math.min(PER_PAGE, #ns.Figures.LIST - (pageOf(i) - 1) * PER_PAGE)
	b:SetPoint("LEFT", ((i - 1) % PER_PAGE + (PER_PAGE - onPage) / 2) * (CARD_W + GAP), 0)
	b.edge = W.Fill(b, "BACKGROUND", 0.72, 0.54, 0.18, 1, 0, 0)
	b.back = W.Fill(b, "BACKGROUND", 0.16, 0.11, 0.04, 1, 2, 1)
	local a = ns.Atlas[figure.prefix .. "run"]
	b.image = b:CreateTexture(nil, "ARTWORK")
	b.image:SetTexture(ART .. a.file .. ".tga", "CLAMP", "CLAMP", "NEAREST")
	b.image:SetTexCoord(a.w / a.tw, 2 * a.w / a.tw, 0, a.h / a.th) -- second frame: standing
	b.image:SetSize(a.w * 2, a.h * 2)
	b.image:SetPoint("TOP", 0, -10)
	b.name = W.Text(b, 17, W.TEXT, "CENTER")
	b.name:SetPoint("BOTTOM", 0, 32)
	b.name:SetText(L.FIGURES[figure.id])
	b.state = W.Text(b, 14, W.GOLD, "CENTER")
	b.state:SetPoint("BOTTOM", 0, 10)
	b:SetScript("OnClick", function()
		ns.Safe(click, figure.id)
	end)
	b:SetScript("OnEnter", function(self)
		self.back:SetColorTexture(0.35, 0.23, 0.06, 1)
	end)
	b:SetScript("OnLeave", function()
		Panel.Refresh()
	end)
	return b
end

function Panel.Build(overlay)
	local W, n = ns.Window, PER_PAGE
	frame = CreateFrame("Frame", nil, overlay)
	frame:SetSize(n * CARD_W + (n - 1) * GAP, CARD_H)
	frame:SetPoint("CENTER", 0, -2)
	for i, figure in ipairs(ns.Figures.LIST) do
		cards[figure.id] = buildCard(i, figure)
	end
	account = W.Text(frame, 20, W.GOLD, "CENTER")
	account:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 2, 14)
	turn = W.Button(frame, L.MORE_FIGURES, function()
		page, asked = 3 - page, nil
		Panel.Refresh()
	end)
	turn:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 10)
	note = W.Text(frame, 16, W.TEXT, "CENTER")
	note:SetPoint("TOP", frame, "BOTTOM", 0, -12)
	frame:Hide()
end

function Panel.Refresh()
	local F, W = ns.Figures, ns.Window
	account:SetText(L.ACCOUNT:format(ns.Number(ns.db.coins)))
	note:SetText(asked and L.FIGURE_CONFIRM:format(L.FIGURES[asked]) or L.FIGURE_HELP)
	turn:SetLabel(page == 1 and L.MORE_FIGURES or L.GOBLIN_FIGURES)
	for i, figure in ipairs(F.LIST) do
		cards[figure.id]:SetShown(pageOf(i) == page)
		local b, id = cards[figure.id], figure.id
		local current, owned, payable = F.Current() == figure, F.Owns(id), F.Missing(id) == 0
		b.image:SetAlpha((owned or payable) and 1 or 0.45)
		if current then
			b.back:SetColorTexture(0.42, 0.27, 0.07, 1)
		else
			b.back:SetColorTexture(0.16, 0.11, 0.04, 1)
		end
		b.state:SetText(current and L.FIGURE_CURRENT or owned and L.FIGURE_OWNED or asked == id and L.FIGURE_BUY
			or L.PRICE:format(ns.Number(figure.price)))
		b.state:SetTextColor(unpack((current or not owned and payable) and W.GOLD or W.DIM))
	end
end

function Panel.Show()
	asked = nil
	for i, figure in ipairs(ns.Figures.LIST) do
		if figure == ns.Figures.Current() then
			page = pageOf(i)
		end
	end
	Panel.Refresh()
	frame:Show()
end

function Panel.Hide()
	asked = nil
	frame:Hide()
end
