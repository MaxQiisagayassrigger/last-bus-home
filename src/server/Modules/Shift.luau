--[[
	Shift (server)
	The phase machine: Prepare -> (countdown) -> Drive -> Summary -> Prepare...
	Owns tonight's route (and edits it when the city misbehaves) and the shift clock.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RouteGen = require(Shared.RouteGen)
local RulesCatalog = require(Shared.RulesCatalog)
local Util = require(Shared.Util)

local Shift = {}

local Game
local Net

local L = Config.SEGMENT_LENGTH

Shift.phase = "Boot"
Shift.night = 0
Shift.route = nil :: RouteGen.RouteState?
Shift.clockSeconds = 0
Shift.elapsed = 0
Shift.startedAt = 0
Shift.finishReason = nil :: string?
local lightingTimer = 0
local summaryTimer = 0
local continueVotes: { [Player]: boolean } = {}
local starting = false

function Shift.init(game_)
	Game = game_
	Net = Game.Net

	Net.on("StartShift", function(player)
		Shift.requestStart(player)
	end)
	Net.on("ContinueSummary", function(player)
		if Shift.phase ~= "Summary" then
			return
		end
		continueVotes[player] = true
		local all = true
		for _, p in ipairs(Net.players()) do
			if not continueVotes[p] then
				all = false
			end
		end
		if all then
			Shift.startPrepare()
		end
	end)
	Game.Bus.prompts.StartShift.Triggered:Connect(function(player)
		Shift.requestStart(player)
	end)
end

-- Route access --------------------------------------------------------------------------

function Shift.segments(): { RouteGen.Segment }
	return Shift.route and Shift.route.segments or {}
end

function Shift.segment(index: number): RouteGen.Segment?
	return Shift.segments()[index]
end

-- 1-based index of the segment whose centre is nearest the bus centre.
function Shift.indexAt(distance: number): number
	local segs = Shift.segments()
	local i = math.floor(distance / L + 0.5) + 1
	return math.clamp(i, 1, math.max(1, #segs))
end

function Shift.centreDistance(index: number): number
	return (index - 1) * L
end

-- Distance at which the shelter of segment `index` is level with the front door.
function Shift.alignDistance(index: number): number
	return Shift.centreDistance(index) - Config.DOOR_Z
end

function Shift.finalDistance(): number
	return Shift.centreDistance(#Shift.segments())
end

function Shift.isTunnelAt(distance: number): boolean
	local seg = Shift.segment(Shift.indexAt(distance))
	return seg ~= nil and seg.kind == "tunnel"
end

function Shift.kindAt(distance: number): string
	local seg = Shift.segment(Shift.indexAt(distance))
	return seg and seg.kind or "street"
end

function Shift.broadcastRoute()
	Net.fireAll("RouteUpdated", Shift.segments())
	Net.set("RouteLength", #Shift.segments())
end

function Shift.insertAfter(index: number, newSegments: { RouteGen.Segment })
	local segs = Shift.segments()
	for i, seg in ipairs(newSegments) do
		table.insert(segs, index + i, seg)
	end
	Shift.broadcastRoute()
end

-- Removes up to `count` ordinary segments after `index`. Returns how many were removed.
function Shift.removeAfter(index: number, count: number): number
	local segs = Shift.segments()
	local n = RouteGen.shortcutSkippable(segs, index + 1, count)
	for _ = 1, n do
		table.remove(segs, index + 1)
	end
	if n > 0 then
		Shift.broadcastRoute()
	end
	return n
end

-- Replaces the final depot with the one that is not yours and pulls it closer.
function Shift.summonWrongDepot(currentIndex: number)
	local segs = Shift.segments()
	local keep = currentIndex + 1
	while #segs > keep do
		table.remove(segs)
	end
	local seg = {
		id = Shift.route.nextId,
		kind = "depot_wrong",
		seed = Shift.route.rng:NextInteger(1, 1_000_000_000),
		name = "DEP0T 7",
	}
	Shift.route.nextId += 1
	table.insert(segs, seg)
	Shift.broadcastRoute()
end

-- Phases ---------------------------------------------------------------------------------

function Shift.startPrepare()
	continueVotes = {}
	starting = false
	Shift.night = math.max(1, (Game.Progression.leadShifts() or 0) + 1)
	local seed = (os.time() % 1_000_000) * 7 + Shift.night * 131 + math.random(1, 9999)
	Shift.route = RouteGen.new(Shift.night, seed)
	Shift.clockSeconds = 0
	Shift.elapsed = 0
	Shift.finishReason = nil

	Game.Drive.reset()
	Game.Passengers.reset()
	Game.Events.reset()
	Game.Rules.setActive(Shift.route.rules)
	Game.Progression.resetRun()
	Game.Crew.onPrepare()

	local ruleTexts = {}
	for _, id in ipairs(Shift.route.rules) do
		table.insert(ruleTexts, RulesCatalog.ById[id].text)
	end
	Game.Bus.setRules(ruleTexts)
	Game.Bus.setDoor(true)
	Game.Bus.setLights(true)
	Game.Bus.setHeadlights(false)

	Net.set("Night", Shift.night)
	Net.set("Seed", seed)
	Net.set("Clock", 0)
	Net.set("Countdown", 0)
	Net.set("Phase", "Prepare")
	Net.set("RulesJSON", table.concat(Shift.route.rules, ","))
	Net.set("DoorOpen", true)
	Net.set("LightsOn", true)
	Net.set("HeadlightsOn", false)
	Shift.phase = "Prepare"
	Shift.broadcastRoute()
	Net.fireAll("RulesUpdated", Shift.route.rules)
	Game.Depot.broadcast()
	Lighting.ClockTime = 0

	Net.log(
		string.format(
			"Night %d. Read the rules. Pick a job at the roster. The driver starts the shift from the dashboard.",
			Shift.night
		),
		"info"
	)
end

function Shift.requestStart(player: Player)
	if Shift.phase ~= "Prepare" or starting then
		return
	end
	local role = player:GetAttribute("Role")
	if role ~= "Driver" and Game.Crew.humanWithRole("Driver") ~= nil then
		Net.logTo(player, "Only the driver starts the shift.", "warn")
		return
	end
	starting = true
	task.spawn(function()
		for i = Config.START_COUNTDOWN, 1, -1 do
			if Shift.phase ~= "Prepare" then
				return
			end
			Net.set("Countdown", i)
			task.wait(1)
		end
		Net.set("Countdown", 0)
		Shift.startDrive()
	end)
end

function Shift.startDrive()
	Shift.phase = "Drive"
	Shift.startedAt = os.clock()
	Shift.elapsed = 0
	Game.Bus.prompts.StartShift.Enabled = false
	Game.Bus.setDoor(false)
	Net.set("DoorOpen", false)
	Game.Bus.setHeadlights(true)
	Net.set("HeadlightsOn", true)
	Net.set("Phase", "Drive")
	Game.Crew.onDrive()
	Game.Events.onDrive()
	Net.fireAll("FX", "shift_start")
	Net.log("Shift started. Depot door is up. Sunrise is at 6:00.", "good")
end

function Shift.finish(reason: string)
	if Shift.phase ~= "Drive" then
		return
	end
	Shift.phase = "Summary"
	Shift.finishReason = reason
	summaryTimer = 0
	continueVotes = {}
	Net.set("Phase", "Summary")
	Game.Drive.halt()
	Game.Bus.setDoor(true)
	Net.set("DoorOpen", true)
	Game.Events.onFinish()
	Game.Progression.summarize(reason)
end

function Shift.update(dt: number)
	if Shift.phase == "Drive" then
		Shift.elapsed += dt
		Shift.clockSeconds = math.min(6 * 3600, Shift.elapsed * (6 * 3600 / Config.SHIFT_SECONDS))
		Net.set("Clock", math.floor(Shift.clockSeconds))
		lightingTimer += dt
		if lightingTimer > 0.5 then
			lightingTimer = 0
			Lighting.ClockTime = Shift.clockSeconds / 3600
			Game.Bus.setDashboard(
				string.format(
					"%s\n%d st/s%s",
					Util.formatClock(Shift.clockSeconds),
					math.floor(Game.Drive.speed + 0.5),
					Game.Bus.doorOpen and "   DOOR" or ""
				)
			)
		end
		if Shift.clockSeconds >= 6 * 3600 then
			Net.log("Sunrise. The road is just a road again. You never reached the depot.", "info")
			Shift.finish("sunrise")
		end
	elseif Shift.phase == "Summary" then
		summaryTimer += dt
		if summaryTimer >= Config.SUMMARY_SECONDS then
			Shift.startPrepare()
		end
	end
end

-- Called by Drive when the bus reaches the end of the route.
function Shift.onArrived()
	local last = Shift.segment(#Shift.segments())
	if last and last.kind == "depot_wrong" then
		Net.log("You pull into the depot. The sign is wrong. Someone is waiting in your uniform.", "rule")
		Shift.finish("wrong_depot")
	else
		Net.log("Depot 7. Engine off. Sunrise.", "good")
		Shift.finish("depot")
	end
end

return Shift
