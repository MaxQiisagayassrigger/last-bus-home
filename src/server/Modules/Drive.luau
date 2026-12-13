--[[
	Drive (server)
	Authoritative speed and distance along the route, plus junction choices. The driver's input
	arrives either through the VehicleSeat's replicated Throttle/Steer or the DriveInput remote
	(touch buttons); whichever is fresher wins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RouteGen = require(Shared.RouteGen)

local Drive = {}

local Game
local Net
local Shift

Drive.speed = 0
Drive.distance = 0
Drive.throttle = 0
Drive.steer = 0
Drive.engineOK = true
Drive.locked = false

local remoteInput = { throttle = 0, steer = 0, at = -math.huge }
local stoppedSince: number? = nil
local steerHeld = 0
local openJunction: number? = nil -- array index of the junction currently offering a choice
local pendingChoice: string? = nil

local L = Config.SEGMENT_LENGTH

function Drive.init(game_)
	Game = game_
	Net = Game.Net
	Shift = Game.Shift

	Net.on("DriveInput", function(player, throttle, steer)
		if not Drive.isDriver(player) then
			return
		end
		if type(throttle) ~= "number" or type(steer) ~= "number" then
			return
		end
		remoteInput.throttle = math.clamp(throttle, -1, 1)
		remoteInput.steer = math.clamp(steer, -1, 1)
		remoteInput.at = os.clock()
	end)

	Net.on("JunctionChoice", function(player, side)
		if not Drive.isDriver(player) then
			return
		end
		if side == "left" or side == "right" then
			pendingChoice = side
		end
	end)
end

function Drive.driverPlayer(): Player?
	local occupant = Game.Bus.driverSeat.Occupant
	if occupant and occupant.Parent then
		return Players:GetPlayerFromCharacter(occupant.Parent)
	end
	return nil
end

function Drive.isDriver(player: Player): boolean
	return Drive.driverPlayer() == player
end

function Drive.reset()
	Drive.speed = 0
	Drive.distance = 0
	Drive.throttle = 0
	Drive.steer = 0
	Drive.engineOK = true
	Drive.locked = false
	stoppedSince = os.clock()
	openJunction = nil
	pendingChoice = nil
	Net.set("Distance", 0)
	Net.set("Speed", 0)
	Net.set("CurrentIndex", 1)
	Net.set("InTunnel", false)
	Net.set("EngineOK", true)
	Net.set("JunctionOpen", false)
	Net.fireAll("JunctionPrompt", nil)
end

function Drive.halt()
	Drive.speed = 0
	Drive.locked = true
	Net.set("Speed", 0)
end

function Drive.setEngine(ok: boolean)
	Drive.engineOK = ok
	Net.set("EngineOK", ok)
	Game.Bus.prompts.Engine.Enabled = not ok
end

function Drive.isStopped(): boolean
	return Drive.speed < 0.3
end

function Drive.stoppedFor(): number
	if stoppedSince then
		return os.clock() - stoppedSince
	end
	return 0
end

local function readInput(): (number, number)
	local seat = Game.Bus.driverSeat
	if os.clock() - remoteInput.at < 0.6 then
		return remoteInput.throttle, remoteInput.steer
	end
	if seat.Occupant then
		return seat.ThrottleFloat, seat.SteerFloat
	end
	return 0, 0
end

-- Junctions ------------------------------------------------------------------------------

local function nextUnresolvedJunction(fromIndex: number): number?
	local segs = Shift.segments()
	for i = fromIndex, #segs do
		local seg = segs[i]
		if seg.kind == "junction" and seg.junction and not seg.junction.resolved then
			return i
		end
	end
	return nil
end

local function resolveJunction(index: number, side: string, missed: boolean)
	local seg = Shift.segment(index)
	if not seg or not seg.junction or seg.junction.resolved then
		return
	end
	local junction = seg.junction
	junction.resolved = true
	junction.chosen = side
	openJunction = nil
	pendingChoice = nil
	Net.set("JunctionOpen", false)
	Net.fireAll("JunctionPrompt", nil)
	Net.fireAll("FX", side == "left" and "turn_left" or "turn_right")

	local branch = side == "left" and junction.left or junction.right
	local prefix = missed and "No one steered. " or ""
	if branch.kind == "main" then
		Net.log(
			prefix .. string.format("Turning %s onto %s. Route 12 continues.", side, branch.label),
			"info"
		)
	elseif branch.kind == "shortcut" then
		local removed = Shift.removeAfter(index, 4)
		Shift.insertAfter(index, RouteGen.branchSegments(Shift.route, "shortcut"))
		Net.log(
			prefix
				.. string.format(
					"Shortcut through %s. %d stops skipped. It's very dark back here.",
					branch.label,
					removed
				),
			"warn"
		)
		Game.Events.addDread(8, "shortcut")
		Game.Rules.notify("shortcut", { passengers = Game.Passengers.count() })
	elseif branch.kind == "detour" then
		Shift.insertAfter(index, RouteGen.branchSegments(Shift.route, "detour"))
		Net.log(
			prefix
				.. string.format(
					"Detour via %s. Longer, but there's a stop out there with someone decent waiting.",
					branch.label
				),
			"info"
		)
	elseif branch.kind == "route0" then
		Shift.insertAfter(index, RouteGen.branchSegments(Shift.route, "route0"))
		Net.log(prefix .. string.format("%s. The street sign ahead just says 0.", branch.label), "rule")
		Game.Events.enterRoute0("junction")
	end
end

local function updateJunction(dt: number)
	local current = Shift.indexAt(Drive.distance)
	local j = nextUnresolvedJunction(current)
	if not j then
		if openJunction then
			openJunction = nil
			Net.set("JunctionOpen", false)
			Net.fireAll("JunctionPrompt", nil)
		end
		return
	end
	local centre = Shift.centreDistance(j)
	local opensAt = centre - L / 2 - Config.JUNCTION_CHOICE_LEAD
	local closesAt = centre + Config.JUNCTION_CHOICE_TAIL
	local seg = Shift.segment(j)
	if not seg or not seg.junction then
		return
	end

	if Drive.distance >= opensAt and Drive.distance <= closesAt then
		if openJunction ~= j then
			openJunction = j
			Net.set("JunctionOpen", true)
			Net.fireAll("JunctionPrompt", {
				index = j,
				left = seg.junction.left,
				right = seg.junction.right,
				closesAt = closesAt,
			})
			Net.log(
				string.format(
					"Fork ahead: LEFT %s / RIGHT %s. Driver steers, navigator calls it.",
					seg.junction.left.label,
					seg.junction.right.label
				),
				"info"
			)
			Game.Crew.onJunction(seg.junction)
		end
		if pendingChoice then
			resolveJunction(j, pendingChoice, false)
			return
		end
		if math.abs(Drive.steer) > 0.5 then
			steerHeld += dt
			if steerHeld > 0.25 then
				resolveJunction(j, Drive.steer < 0 and "left" or "right", false)
				steerHeld = 0
			end
		else
			steerHeld = 0
		end
	elseif Drive.distance > closesAt then
		resolveJunction(j, seg.junction.default, true)
	end
end

-- Main step ------------------------------------------------------------------------------

function Drive.update(dt: number)
	if Shift.phase ~= "Drive" or Drive.locked then
		Drive.speed = 0
		Net.set("Speed", 0)
		return
	end

	local throttle, steer = readInput()
	Drive.throttle = throttle
	Drive.steer = steer

	if not Drive.engineOK then
		throttle = math.min(throttle, 0)
		Drive.speed -= Config.STALL_DECEL * dt
	end

	if throttle > 0 then
		Drive.speed += Config.ACCEL * throttle * dt
	elseif throttle < 0 then
		Drive.speed -= Config.BRAKE * -throttle * dt
	else
		Drive.speed -= Config.COAST * dt
	end
	Drive.speed = math.clamp(Drive.speed, 0, Config.MAX_SPEED)

	Drive.distance += Drive.speed * dt
	local final = Shift.finalDistance()
	if Drive.distance >= final - 0.5 then
		Drive.distance = final
		Drive.speed = 0
		Net.set("Distance", Drive.distance)
		Net.set("Speed", 0)
		Shift.onArrived()
		return
	end

	if Drive.speed < 0.3 then
		if not stoppedSince then
			stoppedSince = os.clock()
		end
	else
		stoppedSince = nil
	end

	updateJunction(dt)

	Net.set("Distance", Drive.distance)
	Net.set("Speed", Drive.speed)
	Net.set("CurrentIndex", Shift.indexAt(Drive.distance))
	Net.set("InTunnel", Shift.isTunnelAt(Drive.distance))
end

return Drive
