--[[
	EventManager (server)
	Dread, the six supernatural events, and the consequences rules hand out. Nothing here ends
	the run directly; dread thresholds bend the route (roads repeat, Route 0 appears) and at 100 the
	city simply takes you to a depot that isn't yours.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Events = require(Shared.Events)
local RouteGen = require(Shared.RouteGen)
local Encounters = require(Shared.Encounters)

local EventManager = {}

local Game
local Net

EventManager.dread = 0
EventManager.fuseOK = true

local rng = Random.new()
local nextEventAt = 0
local radio: { kind: string, text: string, expiresAt: number, target: string? }? = nil
local repeatUsed = false
local route0Used = false
local takenUsed = false
local route0 = { pending = false, inside = false, brokenAtEntry = 0 }
local wrongTurn = { pending = false, lastId = 0 }
local hintSent = false
local tunnelEventDone: { [number]: boolean } = {}
local lastKind = "depot"
local survived: { [string]: boolean } = {}

local DISPATCH_LINES = {
	"Dispatch to 12: confirm your position. ...12? Confirm.",
	"Dispatch to 12: reminder, no unscheduled stops tonight. Company policy.",
	"Dispatch to 12: we lost you on the board for a second. Everything fine up there?",
	"Dispatch to 12: weather says fog after two. Headlights on.",
}

function EventManager.init(game_)
	Game = game_
	Net = Game.Net

	Game.Bus.prompts.Radio.Triggered:Connect(function(player)
		EventManager.answerRadio(player)
	end)
	Net.on("AnswerRadio", function(player)
		local pos = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if pos and (Game.Bus.parts.Radio.Position - (pos :: BasePart).Position).Magnitude <= 12 then
			EventManager.answerRadio(player)
		end
	end)
end

function EventManager.reset()
	EventManager.dread = 0
	EventManager.fuseOK = true
	radio = nil
	repeatUsed = false
	route0Used = false
	takenUsed = false
	route0 = { pending = false, inside = false, brokenAtEntry = 0 }
	wrongTurn = { pending = false, lastId = 0 }
	hintSent = false
	tunnelEventDone = {}
	lastKind = "depot"
	survived = {}
	nextEventAt = Config.EVENT_FIRST_DELAY
	Game.Bus.setPower(true)
	Game.Bus.prompts.Radio.Enabled = false
	Game.Bus.prompts.Fuse.Enabled = false
	Game.Bus.prompts.Engine.Enabled = false
	Net.set("Dread", 0)
	Net.set("FuseOK", true)
	Net.set("RadioActive", false)
	Net.set("RadioText", "")
	Net.set("Route0", false)
end

function EventManager.onDrive()
	nextEventAt = Config.EVENT_FIRST_DELAY + rng:NextNumber(-10, 15)
end

function EventManager.onFinish()
	EventManager.endRadio(false)
end

function EventManager.hintWasSent(): boolean
	return hintSent
end

-- Dread ------------------------------------------------------------------------------------

function EventManager.addDread(amount: number, reason: string?)
	if Game.Shift.phase ~= "Drive" then
		return
	end
	EventManager.dread = math.clamp(EventManager.dread + amount, 0, Config.DREAD_TAKEN)
	Net.set("Dread", math.floor(EventManager.dread + 0.5))
	if reason and amount >= 5 then
		Game.Progression.record("dread", reason, amount)
	end
	local d = EventManager.dread
	if d >= Config.DREAD_REPEAT_ROAD and not repeatUsed then
		repeatUsed = true
		EventManager.repeatRoad()
	end
	if d >= Config.DREAD_ROUTE0 and not route0Used then
		EventManager.enterRoute0("dread")
	end
	if d >= Config.DREAD_TAKEN and not takenUsed then
		takenUsed = true
		EventManager.taken()
	end
end

local function survive(eventId: string)
	if survived[eventId] then
		return
	end
	survived[eventId] = true
	Game.Progression.record("survived", eventId)
	local ev = Events.ById[eventId]
	if ev and ev.souvenir and rng:NextNumber() < 0.6 then
		Game.Progression.awardSouvenir(ev.souvenir.id)
	end
end

-- Radio ------------------------------------------------------------------------------------

local function humanName(): string?
	local driver = Game.Crew.humanWithRole("Driver")
	if driver then
		return driver.DisplayName
	end
	local list = Players:GetPlayers()
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)].DisplayName
end

function EventManager.startRadio(kind: string, text: string, target: string?)
	radio = { kind = kind, text = text, expiresAt = os.clock() + 12, target = target }
	Net.set("RadioActive", true)
	Net.set("RadioText", text)
	Game.Bus.prompts.Radio.Enabled = true
	Net.fireAll("FX", kind == "name" and "radio_name" or "radio")
	Net.log(text, "dispatch", kind == "name" and "???" or "Dispatch")
end

function EventManager.endRadio(answered: boolean)
	if not radio then
		return
	end
	local r = radio
	radio = nil
	Net.set("RadioActive", false)
	Net.set("RadioText", "")
	Game.Bus.prompts.Radio.Enabled = false
	if not answered then
		if r.kind == "name" then
			Net.log("The radio goes quiet. Nobody touched it. Good.", "good")
			survive("radio_call")
		else
			Net.log("Dispatch gives up waiting for an answer.", "info")
		end
	end
end

function EventManager.answerRadio(player: Player)
	if not radio or Game.Shift.phase ~= "Drive" then
		return
	end
	local r = radio
	EventManager.endRadio(true)
	if r.kind == "name" then
		Net.log(string.format('%s picks up. The voice says: "Good."', player.DisplayName), "rule")
		if Game.Rules.isActive("radio_name") then
			Game.Rules.notify("radio_answered_name", { player = player.Name })
		else
			EventManager.addDread(15, "answered_name")
			EventManager.consequence("caller_joins", {})
		end
		Game.Progression.record("answeredName", player.Name)
	else
		Net.log(
			string.format(
				'%s: "12 to dispatch, copy."  Dispatch: "Copy, 12. Drive safe."',
				player.DisplayName
			),
			"good"
		)
		Game.Progression.addRep(Config.REP_ANSWER_DISPATCH, "answered dispatch")
	end
end

-- Events -----------------------------------------------------------------------------------

function EventManager.trigger(id: string)
	if Game.Shift.phase ~= "Drive" then
		return
	end
	if id == "radio_call" then
		local name = humanName()
		local sayName = name ~= nil and rng:NextNumber() < 0.5
		if sayName then
			EventManager.startRadio(
				"name",
				string.format("...%s. %s, pick up. ...%s.", name, name, name),
				name
			)
		else
			EventManager.startRadio("dispatch", DISPATCH_LINES[rng:NextInteger(1, #DISPATCH_LINES)])
		end
	elseif id == "blackout" then
		if not EventManager.fuseOK then
			return
		end
		EventManager.fuseOK = false
		Net.set("FuseOK", false)
		Game.Bus.flicker(1.6)
		task.delay(1.7, function()
			if not EventManager.fuseOK then
				Game.Bus.setPower(false)
			end
		end)
		Game.Bus.prompts.Fuse.Enabled = true
		Net.fireAll("FX", "blackout")
		Net.log("The fuse goes. Every light inside dies. Someone fix the box, left wall, rear.", "warn")
		Game.Crew.npcRepair("fuse")
	elseif id == "engine_stall" then
		if not Game.Drive.engineOK then
			return
		end
		Game.Drive.setEngine(false)
		Net.fireAll("FX", "stall")
		Net.log(
			"The engine coughs and dies. You are coasting. Restart it from the hatch at the back.",
			"warn"
		)
		Game.Crew.npcRepair("engine")
	elseif id == "phantom" then
		if Game.Passengers.hasPhantom() then
			return
		end
		if Game.Passengers.addPhantom() then
			Net.fireAll("FX", "whisper")
			Net.log("The passenger count on the dashboard blinks, then settles. It's probably fine.", "info")
		end
	elseif id == "route0" then
		EventManager.enterRoute0("event")
	elseif id == "wrong_turn" then
		if wrongTurn.pending then
			return
		end
		local Shift = Game.Shift
		local cur = Shift.indexAt(Game.Drive.distance)
		local extra = RouteGen.branchSegments(Shift.route, "shortcut")
		Shift.insertAfter(cur, extra)
		wrongTurn.pending = true
		wrongTurn.lastId = extra[#extra].id
		Net.fireAll("FX", "wrong_turn")
		Net.log("The wheel turns itself. This street has no name on any map.", "rule")
	end
end

function EventManager.repairFuse()
	if EventManager.fuseOK then
		return
	end
	EventManager.fuseOK = true
	Net.set("FuseOK", true)
	Game.Bus.setPower(true)
	Game.Bus.prompts.Fuse.Enabled = false
	Game.Rules.onFuseRepaired()
	Net.log("Fuse replaced. The lights come back all at once.", "good")
	survive("blackout")
end

function EventManager.repairEngine()
	if Game.Drive.engineOK then
		return
	end
	Game.Drive.setEngine(true)
	Net.log("The engine turns over. Go.", "good")
	survive("engine_stall")
end

function EventManager.onPhantomEvicted()
	survive("phantom")
end

-- Route bending -----------------------------------------------------------------------------

function EventManager.repeatRoad()
	local Shift = Game.Shift
	local cur = Shift.indexAt(Game.Drive.distance)
	local echoes = RouteGen.echoSegments(Shift.route, cur + 1, 2)
	if #echoes > 0 then
		Shift.insertAfter(cur, echoes)
		Net.fireAll("FX", "repeat")
		Net.log("The shelter ahead looks familiar. So does the one after it.", "rule")
	end
end

function EventManager.enterRoute0(source: string)
	if route0Used then
		return
	end
	route0Used = true
	local Shift = Game.Shift
	if source ~= "junction" then
		local cur = Shift.indexAt(Game.Drive.distance)
		Shift.insertAfter(cur + 1, RouteGen.route0Segments(Shift.route))
	end
	route0.pending = true
	route0.brokenAtEntry = Game.Rules.brokenCount
	Net.log(
		source == "passenger" and "The child's ticket was for Route 0. The road agrees with it."
			or "The street lamps ahead are red. That road is not on the map.",
		"rule"
	)
end

local function exitRoute0()
	route0.inside = false
	route0.pending = false
	Net.set("Route0", false)
	Net.fireAll("FX", "route0_exit")
	EventManager.addDread(-10, nil)
	Net.log("Street lamps go yellow again. Route 12. You were never off it, officially.", "good")
	if Game.Rules.brokenCount == route0.brokenAtEntry then
		survive("route0")
	end
end

function EventManager.taken()
	local Shift = Game.Shift
	local cur = Shift.indexAt(Game.Drive.distance)
	Shift.summonWrongDepot(cur)
	Net.fireAll("FX", "taken")
	Net.log("The road ahead ends in a depot. It isn't yours. The bus wants to go there anyway.", "rule")
end

-- Consequences (from RuleEngine) -------------------------------------------------------------

function EventManager.consequence(id: string, _context: { [string]: any })
	local Shift = Game.Shift
	local cur = Shift.indexAt(Game.Drive.distance)
	if id == "flicker_whisper" then
		Game.Bus.flicker(3)
		Net.fireAll("FX", "whisper")
		Net.log("Something taps the glass beside the door. Twice.", "rule")
	elseif id == "tunnel_extends" then
		if Shift.isTunnelAt(Game.Drive.distance) then
			local extra = {}
			for _ = 1, 2 do
				table.insert(extra, {
					id = Shift.route.nextId,
					kind = "tunnel",
					seed = Shift.route.rng:NextInteger(1, 1_000_000_000),
					name = "Tunnel",
				})
				Shift.route.nextId += 1
			end
			Shift.insertAfter(cur, extra)
			Net.log("The tunnel is longer than it was a moment ago.", "rule")
		else
			Game.Bus.flicker(2)
		end
	elseif id == "caller_joins" then
		if Game.Passengers.addPhantom() then
			Net.log("The radio clicks off. A seat at the back creaks.", "rule")
		end
	elseif id == "passenger_falls" then
		if not Game.Passengers.vanishOne("The door was open. A seat is empty now.") then
			EventManager.addDread(5, "door_open_empty")
		end
	elseif id == "phantom" then
		EventManager.trigger("phantom")
	elseif id == "stranger" then
		local who = nil
		for _, e in ipairs(Encounters.List) do
			if not e.human and not Shift.route.usedEncounters[e.id] then
				who = e.id
				break
			end
		end
		who = who or "red_raincoat"
		Shift.route.usedEncounters[who] = true
		Shift.insertAfter(cur, {
			{
				id = Shift.route.nextId,
				kind = "stop",
				seed = Shift.route.rng:NextInteger(1, 1_000_000_000),
				name = "(no name)",
				encounterId = who,
			},
		})
		Shift.route.nextId += 1
		Net.log("There's a shelter ahead that wasn't on the map. Someone is waiting at it.", "rule")
	elseif id == "route0" then
		EventManager.enterRoute0("rule")
	elseif id == "ticketless_turns" then
		if
			not Game.Passengers.vanishOne(
				"The one without a ticket is still here. The passenger beside them isn't."
			)
		then
			EventManager.addDread(5, "ticketless_empty")
		end
	end
end

-- Per frame -----------------------------------------------------------------------------------

local function pickRandomEvent(): string?
	local pool = {}
	local function add(id: string, weight: number)
		for _ = 1, weight do
			table.insert(pool, id)
		end
	end
	add("radio_call", 3)
	if EventManager.fuseOK then
		add("blackout", 2)
	end
	if Game.Drive.engineOK and Game.Drive.speed > 5 then
		add("engine_stall", 2)
	end
	if not Game.Passengers.hasPhantom() then
		add("phantom", 2)
	end
	if not route0Used and EventManager.dread > 30 then
		add("route0", 1)
	end
	if not wrongTurn.pending then
		add("wrong_turn", 2)
	end
	if #pool == 0 then
		return nil
	end
	return pool[rng:NextInteger(1, #pool)]
end

function EventManager.update(dt: number)
	if Game.Shift.phase ~= "Drive" then
		return
	end
	local Shift = Game.Shift
	local elapsed = Shift.elapsed

	-- dread decays slowly while nothing is wrong
	if EventManager.dread > 0 and Game.Passengers.nonHumanAboard() == 0 then
		EventManager.dread = math.max(0, EventManager.dread - Config.DREAD_DECAY_PER_SECOND * dt)
		Net.set("Dread", math.floor(EventManager.dread + 0.5))
	end

	-- radio expiry
	if radio and os.clock() > radio.expiresAt then
		EventManager.endRadio(false)
	end

	-- scheduled dispatch hint for the closure fork
	if not hintSent and not radio then
		local cur = Shift.indexAt(Game.Drive.distance)
		for i = cur, math.min(#Shift.segments(), cur + 3) do
			local seg = Shift.segment(i)
			if
				seg
				and seg.kind == "junction"
				and seg.junction
				and seg.junction.hint
				and not seg.junction.resolved
			then
				hintSent = true
				EventManager.startRadio("dispatch", seg.junction.hint)
				break
			end
		end
	end

	-- entering a tunnel with something non-human aboard guarantees trouble
	local kind = Shift.kindAt(Game.Drive.distance)
	if kind == "tunnel" and lastKind ~= "tunnel" then
		local idx = Shift.indexAt(Game.Drive.distance)
		if not tunnelEventDone[idx] and Game.Passengers.nonHumanAboard() > 0 then
			tunnelEventDone[idx] = true
			local id = pickRandomEvent()
			if id then
				task.delay(2, function()
					EventManager.trigger(id)
				end)
			end
		end
	end
	lastKind = kind

	-- wrong turn: once the detour is behind us, the road quietly rejoins the route
	if wrongTurn.pending then
		local idx = nil
		for i, seg in ipairs(Shift.segments()) do
			if seg.id == wrongTurn.lastId then
				idx = i
				break
			end
		end
		if not idx or Shift.indexAt(Game.Drive.distance) > idx then
			wrongTurn.pending = false
			EventManager.addDread(8, "wrong_turn")
			Net.log("The street bends back onto Route 12. You don't remember turning around.", "info")
			survive("wrong_turn")
		end
	end

	-- Route 0 entry / exit tracking
	if route0.pending then
		local onRoute0 = kind == "route0" or kind == "route0_stop"
		if onRoute0 and not route0.inside then
			route0.inside = true
			Net.set("Route0", true)
			Net.fireAll("FX", "route0_enter")
		elseif route0.inside and not onRoute0 then
			exitRoute0()
		end
	end

	-- random events
	if elapsed >= nextEventAt then
		local interval = rng:NextNumber(Config.EVENT_INTERVAL_MIN, Config.EVENT_INTERVAL_MAX)
		interval *= math.clamp(1 - EventManager.dread / 200, 0.5, 1)
		nextEventAt = elapsed + interval
		local id = pickRandomEvent()
		if id then
			EventManager.trigger(id)
		end
	end
end

return EventManager
