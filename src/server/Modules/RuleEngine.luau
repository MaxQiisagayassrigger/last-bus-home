--[[
	RuleEngine (server)
	Watches tonight's three rules. Continuous rules accumulate time in the forbidden state before
	firing; event rules fire when another module calls RuleEngine.notify. Breaking a rule never
	ends the run: it adds dread and hands a consequence to EventManager.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RulesCatalog = require(Shared.RulesCatalog)

local RuleEngine = {}

local Game
local Net

local active: { [string]: boolean } = {}
local timers: { [string]: number } = {}
local cooldownUntil: { [string]: number } = {}
local fuseRepairedAt = -math.huge
local lastStopCheckedIndex = 0

RuleEngine.brokenCount = 0
RuleEngine.brokenLog = {} :: { { id: string, reason: string, at: number } }

function RuleEngine.init(game_)
	Game = game_
	Net = Game.Net
end

function RuleEngine.setActive(ids: { string })
	active = {}
	timers = {}
	cooldownUntil = {}
	RuleEngine.brokenCount = 0
	RuleEngine.brokenLog = {}
	lastStopCheckedIndex = 0
	for _, id in ipairs(ids) do
		active[id] = true
		timers[id] = 0
	end
end

function RuleEngine.isActive(id: string): boolean
	return active[id] == true
end

function RuleEngine.onFuseRepaired()
	fuseRepairedAt = os.clock()
end

function RuleEngine.violate(id: string, reason: string, context: { [string]: any }?)
	if not active[id] then
		return
	end
	local now = os.clock()
	if (cooldownUntil[id] or 0) > now then
		return
	end
	cooldownUntil[id] = now + 20
	timers[id] = 0

	local rule = RulesCatalog.ById[id]
	local penalty = rule.dread
	if Game.Crew.consumeCharm() then
		penalty = math.floor(penalty / 2)
		Net.log("The lucky charm takes some of it. This once.", "good")
	end
	RuleEngine.brokenCount += 1
	table.insert(RuleEngine.brokenLog, { id = id, reason = reason, at = Game.Shift.elapsed })

	Net.log(string.format("RULE BROKEN — %s  (%s)", rule.text, reason), "rule")
	Net.fireAll("FX", "rule_break")
	Game.Events.addDread(penalty, "rule:" .. id)
	Game.Events.consequence(rule.consequence, context or {})
	Game.Progression.record("ruleBroken", id)
end

-- Event-driven rules ---------------------------------------------------------------------

function RuleEngine.notify(kind: string, data: { [string]: any })
	if kind == "stopped_for_red" then
		RuleEngine.violate("no_red", "You stopped for someone in red", data)
	elseif kind == "radio_answered_name" then
		RuleEngine.violate("radio_name", "Someone answered when the radio said their name", data)
	elseif kind == "shortcut" then
		if (data.passengers or 0) > 3 then
			RuleEngine.violate(
				"shortcut_load",
				string.format("Shortcut taken with %d aboard", data.passengers),
				data
			)
		end
	elseif kind == "reached_stop" then
		if (data.ticketless or 0) > 0 then
			RuleEngine.violate(
				"ticketless",
				string.format("%d passenger(s) without a valid ticket reached the next stop", data.ticketless),
				data
			)
		end
	end
end

-- Continuous rules -----------------------------------------------------------------------

local function accumulate(id: string, condition: boolean, threshold: number, reason: string, dt: number)
	if not active[id] then
		return
	end
	if condition then
		timers[id] = (timers[id] or 0) + dt
		if timers[id] >= threshold then
			RuleEngine.violate(id, reason)
		end
	else
		timers[id] = 0
	end
end

function RuleEngine.update(dt: number)
	if Game.Shift.phase ~= "Drive" then
		return
	end
	local bus = Game.Bus
	local drive = Game.Drive
	local inTunnel = Game.Shift.isTunnelAt(drive.distance)
	local fuseOK = Game.Events.fuseOK

	accumulate(
		"tunnel_lights",
		inTunnel and bus.lightsOn and fuseOK,
		1.5,
		"Interior lights were on inside a tunnel",
		dt
	)
	accumulate("door_moving", bus.doorOpen and drive.speed > 4, 1.0, "Drove with the door open", dt)

	-- A blown fuse is the city's fault, not yours; the rule only counts the switch (after a short grace).
	local graceOver = (os.clock() - fuseRepairedAt) > 5
	local switchedOffOutside = (not inTunnel) and fuseOK and not bus.lightsOn and graceOver
	accumulate("never_dark", switchedOffOutside, 10, "The bus went dark outside a tunnel", dt)

	-- Where the bus is: level with a shelter, or out at the depot ends.
	local atShelter = Game.Passengers.nearestStopWindow(drive.distance) ~= nil
	local nearDepot = drive.distance < 20 or drive.distance > Game.Shift.finalDistance() - 60

	-- Unscheduled stop: sitting still somewhere that isn't a shelter.
	if active.marked_stops then
		local stoppedFor = drive.stoppedFor()
		local limit = drive.engineOK and 6 or 12
		if drive.isStopped() and stoppedFor > limit and not atShelter and not nearDepot then
			RuleEngine.violate("marked_stops", "Stopped somewhere that isn't a marked stop")
		end
	end

	-- An open door away from a shelter is an invitation.
	accumulate(
		"door_between_stops",
		bus.doorOpen and not atShelter and not nearDepot,
		2.5,
		"The door stood open somewhere that isn't a stop",
		dt
	)

	-- Ticketless riders are judged each time a new stop comes level with the door.
	if active.ticketless then
		local idx = Game.Passengers.nearestStopWindow(drive.distance)
		if idx and idx ~= lastStopCheckedIndex then
			lastStopCheckedIndex = idx
			RuleEngine.notify("reached_stop", { ticketless = Game.Passengers.ticketlessCount() })
		end
	end
end

return RuleEngine
