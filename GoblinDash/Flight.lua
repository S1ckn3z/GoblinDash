-- Take-off, route, flight time, landing
local _, ns = ...
local L = ns.L

local Flight = {}
ns.Flight = Flight
Flight.current = nil -- flight in progress

local pending -- booked flight that has not started yet
local cache -- data of the flight map opened last

local function shortName(name)
	if ns.IsSecret(name) or type(name) ~= "string" then
		return nil
	end
	return (name:match("^(.-),") or name)
end

---------------------------------------------------------------- Reading the route

local function readNodes()
	local nodes, current = {}, nil
	local mapID = GetTaxiMapID and GetTaxiMapID()
	local list = mapID and C_TaxiMap.GetAllTaxiNodes(mapID) or {}
	for _, n in ipairs(list) do
		nodes[n.slotIndex] = { id = n.nodeID, name = shortName(n.name) }
		if n.state == Enum.FlightPathState.Current then
			current = n.slotIndex
		end
	end
	for slot = 1, NumTaxiNodes() or 0 do
		nodes[slot] = nodes[slot] or { name = shortName(TaxiNodeName(slot)) }
		if not current and TaxiNodeGetType(slot) == "CURRENT" then
			current = slot
		end
	end
	return nodes, current
end

local function readHops(slot)
	local hops = {}
	for i = 1, GetNumRoutes(slot) or 0 do
		hops[i] = TaxiGetNodeSlot(slot, i, false)
	end
	return hops
end

function Flight.ReadMap()
	local nodes, current = readNodes()
	if not current then
		ns.Log("FLIGHT MAP", "no current point found, points", NumTaxiNodes())
		return
	end
	cache = { nodes = nodes, current = current, hops = {} }
	local count = 0
	for slot in pairs(nodes) do
		cache.hops[slot] = readHops(slot)
		count = count + 1
	end
	ns.Log("FLIGHT MAP", "points", count, "start", nodes[current].id or "?")
end

-- Times per leg. Returns the total and the summed arrival times, nil if there are gaps.
function Flight.Estimate(ids)
	local total, marks = 0, {}
	for i = 2, #ids do
		local s = ns.FlightTimes[ids[i - 1]] and ns.FlightTimes[ids[i - 1]][ids[i]]
		if not s then
			return nil
		end
		total = total + s
		marks[#marks + 1] = total
	end
	return total, marks
end

function Flight.Build(slot)
	if not cache or not cache.nodes[slot] then
		return nil
	end
	local start, target = cache.nodes[cache.current], cache.nodes[slot]
	local ids = { start.id }
	for _, hop in ipairs(cache.hops[slot] or {}) do
		ids[#ids + 1] = cache.nodes[hop] and cache.nodes[hop].id
	end
	if ids[#ids] ~= target.id then
		ids[#ids + 1] = target.id
	end
	local flight = {
		name = (start.name or "?") .. " › " .. (target.name or "?"),
		key = start.id and target.id and (start.id .. ">" .. target.id) or nil,
		timeKey = table.concat(ids, ">"),
		target = target.id,
	}
	flight.total, flight.marks = Flight.Estimate(ids)
	flight.calculated = flight.total
	local measured = ns.db.times[flight.timeKey]
	if measured then
		-- Scale all legs by the same ratio
		if flight.total and flight.marks then
			for i, m in ipairs(flight.marks) do
				flight.marks[i] = m * measured / flight.total
			end
		end
		flight.total, flight.measured = measured, true
	end
	return flight
end

---------------------------------------------------------------- Flow

local function persist()
	local guid = UnitGUID("player")
	if guid and not ns.IsSecret(guid) then
		ns.db.flights[guid] = Flight.current
	end
end

function Flight.Begin(flight, resumed)
	Flight.current = flight
	if not resumed then
		flight.began = GetServerTime()
		flight.start = GetTime()
	end
	persist()
	ns.Log("ABFLUG", flight.timeKey ~= "" and flight.timeKey or "?", "Zeit", flight.total or "unbekannt",
		flight.measured and "gemessen" or "berechnet", resumed and "nach Neuladen" or "")
	ns.Window.OnTakeoff(flight, resumed)
end

function Flight.End()
	local flight = Flight.current
	Flight.current = nil
	persist()
	local elapsed = Flight.Elapsed(flight)
	ns.Log("LANDING", flight.timeKey, "duration", string.format("%.1f", elapsed), "erwartet", flight.total or "?",
		"berechnet", flight.calculated or "?", flight.early and "vorzeitig" or "", flight.reloaded and "neu geladen" or "")
	-- Only complete, undisturbed flights replace the calculated time
	if flight.key and not flight.early and not flight.reloaded and elapsed > 5 then
		ns.db.times[flight.timeKey] = math.floor(elapsed + 0.5)
	end
	ns.Window.OnLanding(flight)
end

function Flight.Elapsed(flight)
	return GetTime() - flight.start
end

-- elapsed time, total time (nil = unknown). With an early landing the next stop counts.
function Flight.Progress()
	local flight = Flight.current
	if not flight then
		return nil
	end
	local elapsed, total = Flight.Elapsed(flight), flight.total
	if flight.early then
		total = flight.earlyTotal
	end
	return elapsed, total
end

function Flight.LandEarly()
	local flight = Flight.current
	if not flight then
		return
	end
	flight.early = true
	local elapsed = Flight.Elapsed(flight)
	for _, m in ipairs(flight.marks or {}) do
		if m > elapsed then
			flight.earlyTotal = m
			break
		end
	end
	persist()
	ns.Log("EARLY", "after", string.format("%.1f", elapsed), "next stop", flight.earlyTotal or "?")
end

function Flight.Poll()
	local flying = UnitOnTaxi("player")
	if ns.IsSecret(flying) then
		return
	end
	if flying and not Flight.current then
		local flight = pending
		pending = nil
		Flight.Begin(flight or { name = L.FLIGHT_UNKNOWN, timeKey = "" })
	elseif not flying and Flight.current then
		Flight.End()
	elseif pending and GetTime() - pending.booked > 8 then
		ns.Log("BOOKING", "expired without take-off", pending.timeKey)
		pending = nil
	end
end

-- Resume a flight after /reload
function Flight.Restore()
	local guid = UnitGUID("player")
	if not guid or ns.IsSecret(guid) then
		return
	end
	local saved = ns.db.flights[guid]
	if not saved then
		return
	end
	local age = GetServerTime() - (saved.began or 0)
	if UnitOnTaxi("player") and age >= 0 and age < (saved.total or 900) + 120 then
		saved.start, saved.reloaded = GetTime() - age, true
		Flight.Begin(saved, true)
	else
		ns.db.flights[guid] = nil
	end
end

ns.On("TAXIMAP_OPENED", Flight.ReadMap)

ns.OnStart(function()
	hooksecurefunc("TakeTaxiNode", function(slot)
		ns.Safe(function()
			pending = Flight.Build(slot)
			if pending then
				pending.booked = GetTime()
			end
			ns.Log("BOOKING", pending and pending.timeKey or "route not readable", "map slot", slot)
		end)
	end)
	if TaxiRequestEarlyLanding then
		hooksecurefunc("TaxiRequestEarlyLanding", function()
			ns.Safe(Flight.LandEarly)
		end)
	end
	Flight.Restore()
	C_Timer.NewTicker(0.2, function()
		ns.Safe(Flight.Poll)
	end)
end)
