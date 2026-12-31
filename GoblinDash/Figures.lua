-- Coin account and characters. One account for all of the player's characters; figures only change the look.
local _, ns = ...

local Figures = {}
ns.Figures = Figures

-- prefix: images are called prefix .. "run", "jump", "duck", "hit". The first figure is always free.
Figures.LIST = {
	{ id = "goblin", prefix = "", price = 0 },
	{ id = "frost", prefix = "frost_", price = 500 },
	{ id = "ember", prefix = "ember_", price = 1000 },
	{ id = "shadow", prefix = "shadow_", price = 2000 },
	{ id = "ghost", prefix = "ghost_", price = 3500 },
	{ id = "gold", prefix = "gold_", price = 10000 },
	{ id = "chick", prefix = "chick_", price = 3000 },
	{ id = "gnome", prefix = "gnome_", price = 5000 },
	{ id = "human", prefix = "human_", price = 6000 },
	{ id = "orc", prefix = "orc_", price = 6000 },
	{ id = "murl", prefix = "murl_", price = 15000 },
}
local byId = {}
for _, f in ipairs(Figures.LIST) do
	byId[f.id] = f
end

-- Check the saved choice: unknown or locked figures fall back to the goblin
function Figures.Init(db)
	local f = type(db.figures) == "table" and db.figures or {}
	f.owned = type(f.owned) == "table" and f.owned or {}
	f.owned.goblin = true
	if not byId[f.current] or not f.owned[f.current] then
		f.current = "goblin"
	end
	db.figures = f
end

function Figures.Owns(id)
	return ns.db.figures.owned[id] == true
end

function Figures.Current()
	return byId[ns.db.figures.current]
end

function Figures.Select(id)
	if not byId[id] or not Figures.Owns(id) then
		return false
	end
	ns.db.figures.current = id
	return true
end

-- Coins still missing; 0 means affordable
function Figures.Missing(id)
	return math.max(0, byId[id].price - ns.db.coins)
end

function Figures.Buy(id)
	local f = byId[id]
	if not f or Figures.Owns(id) or Figures.Missing(id) > 0 then
		return false
	end
	ns.db.coins = ns.db.coins - f.price
	ns.db.figures.owned[id] = true
	ns.db.figures.current = id
	ns.Log("FIGURE", id, "price", f.price, "left", ns.db.coins)
	return true
end

-- Most expensive figure that the new coins have just made affordable
function Figures.NewlyAffordable(before)
	local found
	for _, f in ipairs(Figures.LIST) do
		if not Figures.Owns(f.id) and f.price > before and f.price <= ns.db.coins
			and (not found or f.price > byId[found].price) then
			found = f.id
		end
	end
	return found
end
