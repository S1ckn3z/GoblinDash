-- Worlds: the look of each world and the fixed mapping zone -> world.
local _, ns = ...

-- midTop, groundTop: upper edge of the layer (the solid ground line is on row 235; 226 if not given)
-- Sprites: name in the atlas, frame order, frames per second, centre (cx) and lower edge (by) in pixels, hop = bouncing
ns.Worlds = {
	green = {
		far = "far", mid = "mid", midTop = 111, ground = "ground", start = 260,
		landmark = { sprite = "mill", fps = 7, bottom = 152 },
		stand = { { sprite = "scare" }, { sprite = "kobold", hop = true } },
		runner = { sprite = "murloc", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "gryph", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	savanna = {
		far = "s_far", mid = "s_mid", midTop = 112, ground = "s_ground", start = 0,
		landmark = { sprite = "tower", fps = 0, bottom = 154 },
		stand = { { sprite = "thorn" }, { sprite = "totem" } },
		runner = { sprite = "boar", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "wyvern", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	forest = {
		far = "n_far", mid = "n_mid", midTop = 90, ground = "n_ground", groundTop = 220, start = 0,
		landmark = { sprite = "n_mark", fps = 0, bottom = 152 },
		stand = { { sprite = "n_s1" }, { sprite = "n_s2" } },
		runner = { sprite = "n_run", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "n_fly", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	snow = {
		far = "w_far", mid = "w_mid", midTop = 86, ground = "w_ground", groundTop = 235, start = 0,
		landmark = { sprite = "w_mark", fps = 0, bottom = 152 },
		stand = { { sprite = "w_s1" }, { sprite = "w_s2" } },
		runner = { sprite = "w_run", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "w_fly", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	plague = {
		far = "p_far", mid = "p_mid", midTop = 40, ground = "p_ground", groundTop = 215, start = 0,
		landmark = { sprite = "p_mark", fps = 0, bottom = 136 },
		stand = { { sprite = "p_s1" }, { sprite = "p_s2" } },
		runner = { sprite = "p_run", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "p_fly", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	desert = {
		far = "d_far", mid = "d_mid", midTop = 59, ground = "d_ground", groundTop = 214, start = 0,
		landmark = { sprite = "d_mark", fps = 0, bottom = 152 },
		stand = { { sprite = "d_s1" }, { sprite = "d_s2" } },
		runner = { sprite = "d_run", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "d_fly", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	jungle = {
		far = "j_far", mid = "j_mid", midTop = 45, ground = "j_ground", groundTop = 199, start = 0,
		landmark = { sprite = "j_mark", fps = 0, bottom = 112 },
		stand = { { sprite = "j_s1" }, { sprite = "j_s2" } },
		runner = { sprite = "j_run", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "j_fly", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
	fire = {
		far = "f_far", mid = "f_mid", midTop = 55, ground = "f_ground", groundTop = 233, start = 0,
		landmark = { sprite = "f_mark", fps = 0, bottom = 140 },
		stand = { { sprite = "f_s1" }, { sprite = "f_s2" } },
		runner = { sprite = "f_run", seq = { 1, 2, 3, 2 }, fps = 12 },
		flyer = { sprite = "f_fly", seq = { 1, 2, 3, 4, 3, 2 }, fps = 11 },
	},
}

-- Intended world per zone map. Worlds without artwork fall back to the world of the player's faction.
local zones = {
	savanna = { 1411, 1412, 1413, 1441, 1442, 1454, 1456 },
	green = { 1417, 1424, 1425, 1429, 1432, 1433, 1436, 1437, 1453, 2521, 2548, 2665 },
	forest = { 1438, 1439, 1440, 1444, 1447, 1448, 1450, 1457, 2482, 2652 },
	snow = { 1416, 1426, 1452, 1455 },
	plague = { 1420, 1421, 1422, 1423, 1430, 1431, 1458 },
	desert = { 1418, 1443, 1446, 1451 },
	jungle = { 1434, 1435, 1445, 1449, 2524 },
	fire = { 1419, 1427, 1428 },
}
local worldOfZone = {}
for world, list in pairs(zones) do
	for _, uiMapID in ipairs(list) do
		worldOfZone[uiMapID] = world
	end
end

-- Returns the world shown and the world intended.
function ns.WorldOfZone(uiMapID, faction)
	local planned = uiMapID and worldOfZone[uiMapID]
	if planned and ns.Worlds[planned] then
		return planned, planned
	end
	return faction == "Alliance" and "green" or "savanna", planned
end
