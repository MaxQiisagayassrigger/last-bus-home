--[[
	RouteGen
	Pure, seeded route construction. Produces the ordered list of segments the bus will pass,
	plus tonight's rules. The server mutates the list during the shift (junction branches, repeated
	roads, Route 0); the client just renders whatever list it is told about.

	Segment kinds
	  depot        the hall the shift starts in (index 0) and ends in (last index)
	  depot_wrong  the hall that is not your depot
	  street       ordinary night street
	  backstreet   unlit shortcut street
	  stop         a shelter with a waiting passenger (encounterId), or an echo of one
	  tunnel       lights-off territory
	  junction     a fork; the driver picks left/right while approaching
	  route0       a road that is not on the map
	  route0_stop  a shelter on Route 0
]]

local Encounters = require(script.Parent.Encounters)
local RulesCatalog = require(script.Parent.RulesCatalog)
local Util = require(script.Parent.Util)

local RouteGen = {}

export type Branch = { label: string, kind: string } -- kind: main | shortcut | detour | route0
export type Junction = {
	left: Branch,
	right: Branch,
	default: string, -- "left" | "right": taken if the driver never steers
	correct: string?, -- for closures: the side that is not Route 0
	hint: string?, -- dispatch line that reveals the closure
	resolved: boolean?,
	chosen: string?,
}
export type Segment = {
	id: number,
	kind: string,
	seed: number,
	name: string?,
	encounterId: string?,
	echo: boolean?,
	junction: Junction?,
}
export type RouteState = {
	night: number,
	seed: number,
	segments: { Segment },
	rules: { string },
	nextId: number,
	rng: Random,
	usedEncounters: { [string]: boolean },
	stopNames: { string },
	nameIndex: number,
}

local STREET_NAMES = {
	"Fifth Street",
	"Mercy General",
	"Harbour Street",
	"Old Market",
	"Cannery Row",
	"St. Anne's",
	"The Overpass",
	"Millbank",
	"Ferry Road",
	"Union Yard",
	"Lantern Hill",
	"Coldwater Avenue",
	"Tannery Lane",
	"Kings Cross (Lower)",
}

local function nextName(state: RouteState): string
	state.nameIndex += 1
	local name = state.stopNames[((state.nameIndex - 1) % #state.stopNames) + 1]
	return name
end

local function newSegment(state: RouteState, kind: string, extra: { [string]: any }?): Segment
	local seg: Segment = {
		id = state.nextId,
		kind = kind,
		seed = state.rng:NextInteger(1, 1_000_000_000),
	}
	state.nextId += 1
	if extra then
		for k, v in pairs(extra) do
			(seg :: any)[k] = v
		end
	end
	return seg
end

local function pickEncounter(state: RouteState, filter: (any) -> boolean): string?
	local pool = {}
	for _, e in ipairs(Encounters.List) do
		if not state.usedEncounters[e.id] and filter(e) then
			table.insert(pool, e.id)
		end
	end
	if #pool == 0 then
		-- allow re-use rather than fail
		for _, e in ipairs(Encounters.List) do
			if filter(e) then
				table.insert(pool, e.id)
			end
		end
	end
	if #pool == 0 then
		return nil
	end
	local id = Util.pick(pool, state.rng)
	state.usedEncounters[id] = true
	return id
end

local function makeStop(state: RouteState, encounterId: string, kind: string?): Segment
	return newSegment(state, kind or "stop", { encounterId = encounterId, name = nextName(state) })
end

-- Builds tonight's passenger order: 1-2 reds, 3 other non-humans, the rest human. Ten total.
local function chooseNightEncounters(state: RouteState): { string }
	local rng = state.rng
	local reds, others, humans = {}, {}, {}
	for _, e in ipairs(Encounters.List) do
		if e.wearsRed then
			table.insert(reds, e.id)
		elseif not e.human then
			table.insert(others, e.id)
		else
			table.insert(humans, e.id)
		end
	end
	reds = Util.shuffle(reds, rng)
	others = Util.shuffle(others, rng)
	humans = Util.shuffle(humans, rng)

	local picked = {}
	local redCount = rng:NextInteger(1, math.min(2, #reds))
	for i = 1, redCount do
		table.insert(picked, reds[i])
	end
	for i = 1, math.min(3, #others) do
		table.insert(picked, others[i])
	end
	local target = 10
	local i = 1
	while #picked < target and i <= #humans do
		table.insert(picked, humans[i])
		i += 1
	end
	picked = Util.shuffle(picked, rng)
	-- Never open the night with a red passenger; give the crew one ordinary stop first.
	if Encounters.ById[picked[1]].wearsRed then
		for idx = 2, #picked do
			if not Encounters.ById[picked[idx]].wearsRed then
				picked[1], picked[idx] = picked[idx], picked[1]
				break
			end
		end
	end
	for _, id in ipairs(picked) do
		state.usedEncounters[id] = true
	end
	return picked
end

local function makeJunction(state: RouteState, kindOfOther: string): Segment
	local rng = state.rng
	local leftName = nextName(state)
	local rightName = nextName(state)
	local mainIsLeft = rng:NextInteger(0, 1) == 0
	local main: Branch = { label = mainIsLeft and leftName or rightName, kind = "main" }
	local other: Branch = { label = mainIsLeft and rightName or leftName, kind = kindOfOther }
	local junction: Junction = {
		left = mainIsLeft and main or other,
		right = mainIsLeft and other or main,
		default = mainIsLeft and "left" or "right",
		resolved = false,
	}
	if kindOfOther == "route0" then
		-- A closure: straight on (the default) is the closed road. Dispatch will warn you... if you listen.
		local correct = mainIsLeft and "left" or "right"
		junction.correct = correct
		junction.default = mainIsLeft and "right" or "left"
		junction.hint = string.format(
			"Dispatch to 12: %s is closed past the overpass. Take the %s at the fork. Do not use the other road.",
			other.label,
			string.upper(correct)
		)
	end
	return newSegment(state, "junction", { junction = junction, name = "Fork" })
end

function RouteGen.new(night: number, seed: number): RouteState
	local rng = Random.new(seed)
	local state: RouteState = {
		night = night,
		seed = seed,
		segments = {},
		rules = {},
		nextId = 1,
		rng = rng,
		usedEncounters = {},
		stopNames = Util.shuffle(STREET_NAMES, rng),
		nameIndex = 0,
	}
	state.rules = RulesCatalog.pickForNight(night, rng)

	local segs = state.segments
	table.insert(segs, newSegment(state, "depot", { name = "Depot 7" }))

	local encounters = chooseNightEncounters(state)
	local stopsPlaced = 0
	for _, encounterId in ipairs(encounters) do
		-- one or two streets before each stop
		local streets = rng:NextInteger(1, 2)
		for _ = 1, streets do
			table.insert(segs, newSegment(state, "street"))
		end
		table.insert(segs, makeStop(state, encounterId))
		stopsPlaced += 1

		if stopsPlaced == 2 then
			table.insert(segs, newSegment(state, "street"))
			table.insert(segs, makeJunction(state, rng:NextInteger(0, 1) == 0 and "shortcut" or "detour"))
		elseif stopsPlaced == 3 then
			table.insert(segs, newSegment(state, "street"))
			table.insert(segs, newSegment(state, "tunnel", { name = "Coldwater Tunnel" }))
			table.insert(segs, newSegment(state, "tunnel", { name = "Coldwater Tunnel" }))
		elseif stopsPlaced == 6 then
			table.insert(segs, newSegment(state, "street"))
			table.insert(segs, makeJunction(state, "route0"))
		elseif stopsPlaced == 7 then
			table.insert(segs, newSegment(state, "street"))
			for _ = 1, 3 do
				table.insert(segs, newSegment(state, "tunnel", { name = "Harbour Tunnel" }))
			end
		end
	end
	table.insert(segs, newSegment(state, "street"))
	table.insert(segs, newSegment(state, "street"))
	table.insert(segs, newSegment(state, "depot", { name = "Depot 7" }))
	return state
end

-- Segments to splice in right after a junction, depending on what the driver chose.
function RouteGen.branchSegments(state: RouteState, branchKind: string): { Segment }
	local out = {}
	if branchKind == "detour" then
		table.insert(out, newSegment(state, "street"))
		local extra = pickEncounter(state, function(e)
			return e.human
		end)
		if extra then
			table.insert(out, makeStop(state, extra))
		end
		table.insert(out, newSegment(state, "street"))
	elseif branchKind == "shortcut" then
		table.insert(out, newSegment(state, "backstreet"))
		table.insert(out, newSegment(state, "backstreet"))
	elseif branchKind == "route0" then
		return RouteGen.route0Segments(state)
	end
	return out
end

function RouteGen.route0Segments(state: RouteState): { Segment }
	local out = {}
	table.insert(out, newSegment(state, "route0"))
	local who = pickEncounter(state, function(e)
		return not e.human
	end)
	table.insert(out, newSegment(state, "route0_stop", { encounterId = who, name = "ROUTE 0" }))
	table.insert(out, newSegment(state, "route0"))
	table.insert(out, newSegment(state, "route0"))
	return out
end

-- How many upcoming segments a shortcut removes (only ordinary streets and stops are skipped).
function RouteGen.shortcutSkippable(segments: { Segment }, fromIndex: number, maxCount: number): number
	local n = 0
	for i = fromIndex, #segments do
		local kind = segments[i].kind
		if (kind == "street" or kind == "stop") and n < maxCount then
			n += 1
		else
			break
		end
	end
	return n
end

-- Copies of the last `count` segments before `beforeIndex`, flagged as echoes.
function RouteGen.echoSegments(state: RouteState, beforeIndex: number, count: number): { Segment }
	local out = {}
	local segs = state.segments
	local from = math.max(1, beforeIndex - count)
	for i = from, beforeIndex - 1 do
		local src = segs[i]
		if src and src.kind ~= "depot" and src.kind ~= "junction" then
			local copy = Util.deepCopy(src)
			copy.id = state.nextId
			state.nextId += 1
			copy.echo = true
			table.insert(out, copy)
		end
	end
	return out
end

-- Distance at which segment index k (1-based in the array, 0-based in space) is centred on the bus.
function RouteGen.centreDistance(arrayIndex: number, segmentLength: number): number
	return (arrayIndex - 1) * segmentLength
end

return RouteGen
