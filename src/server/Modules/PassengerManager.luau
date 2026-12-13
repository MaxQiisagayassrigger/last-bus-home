--[[
	PassengerManager (server)
	Who is waiting, who is aboard, what the conductor can learn about them, and what happens when
	the crew lets the wrong one on. Waiting passengers are rendered by the client; the server only
	spawns a real rig once someone boards.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Encounters = require(Shared.Encounters)
local RigBuilder = require(Shared.RigBuilder)

local PassengerManager = {}

local Game
local Net

type Waiting = {
	uid: string,
	index: number,
	segmentId: number,
	encounter: any,
	phase: string, -- approaching | atDoor | boarding
	timer: number,
	doorOpenFor: number,
	askIndex: number,
}

type Aboard = {
	uid: string,
	encounter: any,
	seat: number,
	model: Model,
	boardedAt: number,
	phantom: boolean,
	askIndex: number,
	effectTimer: number,
}

local waiting: Waiting? = nil
local aboard: { [string]: Aboard } = {}
local occupied: { [number]: boolean } = {}
local resolved: { [number]: string } = {}
local redTriggered: { [number]: boolean } = {}
local uidCounter = 0
local passengersFolder: Folder

local function nextUid(): string
	uidCounter += 1
	return "P" .. tostring(uidCounter)
end

local function driverName(): string
	local driver = Game.Crew.humanWithRole("Driver") or Game.Drive.driverPlayer()
	return driver and driver.DisplayName or "the driver"
end

local function fmt(text: string): string
	return Encounters.format(text, { DRIVER = driverName() })
end

function PassengerManager.init(game_)
	Game = game_
	Net = Game.Net
	passengersFolder = Instance.new("Folder")
	passengersFolder.Name = "Passengers"
	passengersFolder.Parent = Game.Bus.model

	Net.on("BoardingDecision", function(player, decision)
		PassengerManager.decide(player, decision)
	end)
	Net.on("InspectAction", function(player, uid, action)
		PassengerManager.inspect(player, uid, action)
	end)
end

function PassengerManager.reset()
	waiting = nil
	for _, entry in pairs(aboard) do
		entry.model:Destroy()
	end
	aboard = {}
	occupied = {}
	resolved = {}
	redTriggered = {}
	Net.set("PassengerCount", 0)
	Net.set("Fares", 0)
	Net.fireAll("PassengerWaiting", nil)
	PassengerManager.broadcastAboard()
end

-- Queries --------------------------------------------------------------------------------

function PassengerManager.count(): number
	local n = 0
	for _, entry in pairs(aboard) do
		if not entry.phantom then
			n += 1
		end
	end
	return n
end

function PassengerManager.ticketlessCount(): number
	local n = 0
	for _, entry in pairs(aboard) do
		if not entry.phantom and not entry.encounter.ticketValid then
			n += 1
		end
	end
	return n
end

function PassengerManager.nonHumanAboard(): number
	local n = 0
	for _, entry in pairs(aboard) do
		if not entry.encounter.human then
			n += 1
		end
	end
	return n
end

function PassengerManager.hasPhantom(): boolean
	for _, entry in pairs(aboard) do
		if entry.phantom then
			return true
		end
	end
	return false
end

function PassengerManager.resolvedMap(): { [number]: string }
	return resolved
end

-- Array index of a stop segment whose shelter is level with the door, or nil.
function PassengerManager.nearestStopWindow(distance: number): number?
	local Shift = Game.Shift
	local i = Shift.indexAt(distance + Config.DOOR_Z)
	for _, idx in ipairs({ i, i - 1, i + 1 }) do
		local seg = Shift.segment(idx)
		if seg and (seg.kind == "stop" or seg.kind == "route0_stop") then
			if math.abs(distance - Shift.alignDistance(idx)) <= Config.STOP_WINDOW then
				return idx
			end
		end
	end
	return nil
end

function PassengerManager.broadcastAboard()
	local list = {}
	for _, entry in pairs(aboard) do
		if not entry.phantom then
			table.insert(list, {
				uid = entry.uid,
				seat = entry.seat,
				look = entry.encounter.look,
				wearsRed = entry.encounter.wearsRed,
			})
		end
	end
	table.sort(list, function(a, b)
		return a.uid < b.uid
	end)
	Net.fireAll("AboardUpdated", list)
	Net.set("PassengerCount", PassengerManager.count())
end

local function waitingPayload(w: Waiting?)
	if not w then
		return nil
	end
	local seg = Game.Shift.segment(w.index)
	return {
		uid = w.uid,
		segmentId = w.segmentId,
		index = w.index,
		phase = w.phase,
		info = Encounters.publicInfo(w.encounter),
		stopName = seg and seg.name or "?",
	}
end

local function resolveWaiting(status: string, reason: string?)
	if not waiting then
		return
	end
	local w = waiting
	waiting = nil
	resolved[w.segmentId] = status
	Net.fireAll("StopResolved", w.segmentId, status)
	Net.fireAll("PassengerWaiting", nil)
	if reason then
		Net.log(reason, "info")
	end
	if status == "missed" then
		Game.Progression.record(w.encounter.admit and "missedHuman" or "avoided", w.encounter.id)
	end
end

-- Boarding --------------------------------------------------------------------------------

local function attachInspectPrompt(model: Model, uid: string)
	local torso = RigBuilder.promptPart(model)
	if not torso then
		return
	end
	local p = Instance.new("ProximityPrompt")
	p.ActionText = "Inspect"
	p.ObjectText = "Passenger"
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.MaxActivationDistance = 8
	p.RequiresLineOfSight = false
	p.Parent = torso
	p.Triggered:Connect(function(player)
		local entry = aboard[uid]
		if entry then
			Net.fire("InspectOpen", player, uid, Encounters.publicInfo(entry.encounter), true)
		end
	end)
end

local function seatRig(encounter, seatIndex: number, uid: string): Model
	local cf = Game.Bus.seatCFrames[seatIndex]
	local model = RigBuilder.build(encounter.rig, cf, { seated = true, parent = passengersFolder })
	model.Name = uid
	model:SetAttribute("Uid", uid)
	attachInspectPrompt(model, uid)
	return model
end

local function board(w: Waiting, how: string)
	w.phase = "boarding"
	Net.fireAll("PassengerWaiting", waitingPayload(w))
	local e = w.encounter
	local seatIndex = Game.Bus.freeSeat(occupied)
	if not seatIndex then
		resolveWaiting("denied", "The bus is full. They stay on the kerb.")
		return
	end
	occupied[seatIndex] = true
	if not Game.Bus.doorOpen then
		Game.Bus.setDoor(true)
		Net.set("DoorOpen", true)
	end

	local entry: Aboard = {
		uid = w.uid,
		encounter = e,
		seat = seatIndex,
		model = nil :: any,
		boardedAt = os.clock(),
		phantom = false,
		askIndex = w.askIndex,
		effectTimer = 0,
	}

	task.spawn(function()
		-- walk from the kerb to the door, then to the seat
		local standing =
			RigBuilder.build(e.rig, Game.Bus.doorOutside(), { parent = passengersFolder, walking = true })
		standing.Name = w.uid .. "_boarding"
		RigBuilder.glide(standing, Game.Bus.doorInside(), 1.1)
		local seatCF = Game.Bus.seatCFrames[seatIndex]
		RigBuilder.glide(
			standing,
			CFrame.new(seatCF.Position.X, Config.BUS_FLOOR_Y, seatCF.Position.Z + 1.2)
				* CFrame.Angles(0, math.pi, 0),
			1.4
		)
		standing:Destroy()
		if Game.Shift.phase ~= "Drive" then
			occupied[seatIndex] = nil
			return
		end
		entry.model = seatRig(e, seatIndex, w.uid)
		aboard[w.uid] = entry
		PassengerManager.broadcastAboard()
	end)

	resolveWaiting("boarded")

	if e.human then
		if e.admit then
			Net.set("Fares", (Net.get("Fares") or 0) + e.fare)
			Game.Progression.record("admittedHuman", e.id, e.fare)
		end
		Net.log(
			string.format(
				"%s boards. +%d fare.",
				how == "auto" and "Nobody decided, so they" or "They",
				e.fare
			),
			how == "auto" and "warn" or "good"
		)
	else
		Game.Progression.record("admittedNonHuman", e.id)
		Game.Events.addDread(10, "boarded:" .. e.id)
		Net.log(how == "auto" and "Nobody decided. They board anyway." or "They board.", "warn")
		if e.onBoard == "route0" then
			task.delay(12, function()
				if aboard[w.uid] and Game.Shift.phase == "Drive" then
					Game.Events.enterRoute0("passenger")
				end
			end)
		end
	end
	Game.Crew.onBoarded(e)
end

function PassengerManager.decide(player: Player, decision: string)
	if Game.Shift.phase ~= "Drive" or not waiting or waiting.phase ~= "atDoor" then
		return
	end
	if not Game.Crew.canDecide(player) then
		Net.logTo(player, "Boarding decisions belong to the conductor.", "warn")
		return
	end
	local w = waiting
	local e = w.encounter
	if decision == "admit" then
		if e.admit then
			Game.Progression.record("correctDecision", e.id)
		else
			Game.Progression.record("wrongAdmit", e.id)
		end
		board(w, "decision")
	elseif decision == "deny" then
		if e.admit then
			Game.Progression.record("wrongDeny", e.id)
			resolveWaiting(
				"denied",
				string.format("%s refuses them. They watch you close the door.", player.DisplayName)
			)
		else
			Game.Progression.record("correctDecision", e.id)
			if e.souvenir then
				Game.Progression.awardSouvenir(e.souvenir.id)
			end
			Game.Events.addDread(-5, "correct_deny")
			resolveWaiting(
				"denied",
				string.format("%s refuses them. Good call. They don't move.", player.DisplayName)
			)
		end
	end
end

-- Inspection ------------------------------------------------------------------------------

local function playerPosition(player: Player): Vector3?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	return hrp and (hrp :: BasePart).Position or nil
end

function PassengerManager.inspect(player: Player, uid: string, action: string)
	if Game.Shift.phase ~= "Drive" then
		return
	end
	local pos = playerPosition(player)
	if not pos then
		return
	end

	local encounter
	local askIndexHolder
	local isAboard = false
	local entry = aboard[uid]
	if entry then
		if (entry.model:GetPivot().Position - pos).Magnitude > Config.INSPECT_RANGE then
			Net.fire("InspectResult", player, uid, action, "Get closer.")
			return
		end
		encounter = entry.encounter
		askIndexHolder = entry
		isAboard = true
	elseif waiting and waiting.uid == uid and waiting.phase == "atDoor" then
		if (Game.Bus.doorInside().Position - pos).Magnitude > Config.INSPECT_RANGE then
			Net.fire("InspectResult", player, uid, action, "You need to be at the door.")
			return
		end
		encounter = waiting.encounter
		askIndexHolder = waiting
	else
		return
	end

	local text
	if action == "ticket" then
		text = fmt(encounter.ticket)
		Game.Progression.record("inspected", encounter.id)
	elseif action == "luggage" then
		text = fmt(encounter.luggage)
	elseif action == "reflection" then
		if not isAboard then
			text = "The mirror is inside. Let them sit down first, if you dare."
		elseif encounter.reflection then
			text = "You look up at the mirror. They're there, looking back."
		else
			text = "You look up at the mirror. The seat is empty."
		end
	elseif action == "ask" then
		local lines = encounter.lines
		askIndexHolder.askIndex = (askIndexHolder.askIndex % #lines) + 1
		text = '"' .. fmt(lines[askIndexHolder.askIndex]) .. '"'
	elseif action == "evict" then
		if isAboard then
			PassengerManager.evict(player, uid)
		end
		return
	else
		return
	end
	Net.fire("InspectResult", player, uid, action, text)
	Game.Crew.onInspected(player, encounter, action)
end

-- Eviction --------------------------------------------------------------------------------

function PassengerManager.evict(player: Player?, uid: string, silent: boolean?)
	local entry = aboard[uid]
	if not entry then
		return
	end
	if player and not Game.Crew.canDecide(player) then
		Net.logTo(player, "Evictions are the conductor's call.", "warn")
		return
	end
	aboard[uid] = nil
	occupied[entry.seat] = nil
	local e = entry.encounter
	local model = entry.model
	local who = player and player.DisplayName or "The crew"

	if not Game.Bus.doorOpen then
		Game.Bus.setDoor(true)
		Net.set("DoorOpen", true)
	end
	task.spawn(function()
		local seatCF = Game.Bus.seatCFrames[entry.seat]
		local standing = RigBuilder.build(
			e.rig,
			CFrame.new(seatCF.Position.X, Config.BUS_FLOOR_Y, seatCF.Position.Z + 1.2)
				* CFrame.Angles(0, math.pi, 0),
			{ parent = passengersFolder, walking = true }
		)
		model:Destroy()
		RigBuilder.glide(standing, Game.Bus.doorInside(), 1.2)
		RigBuilder.glide(standing, Game.Bus.doorOutside(), 0.8)
		standing:Destroy()
	end)

	if not silent then
		if entry.phantom then
			Net.log(
				string.format("%s pushes the extra passenger out. The seat is dry. It was never warm.", who),
				"good"
			)
			Game.Events.onPhantomEvicted()
			if e.souvenir then
				Game.Progression.awardSouvenir(e.souvenir.id)
			end
			Game.Progression.record("evictedNonHuman", e.id)
		elseif e.human then
			Net.log(
				string.format(
					"%s throws a paying passenger off the bus. They shout the whole way down the steps.",
					who
				),
				"rule"
			)
			Game.Events.addDread(5, "evicted_human")
			Game.Progression.record("evictedHuman", e.id)
		else
			Net.log(
				string.format("%s evicts them. They don't argue. They just stop being there.", who),
				"good"
			)
			Game.Events.addDread(-10, "evicted_nonhuman")
			if e.souvenir then
				Game.Progression.awardSouvenir(e.souvenir.id)
			end
			Game.Progression.record("evictedNonHuman", e.id)
		end
		Net.fireAll("FX", "evict")
	end
	PassengerManager.broadcastAboard()
end

-- Supernatural helpers ---------------------------------------------------------------------

function PassengerManager.addPhantom(): boolean
	local seatIndex = nil
	-- prefer the back row
	for i = #Game.Bus.seatCFrames, 1, -1 do
		if not occupied[i] then
			local z = Game.Bus.seatCFrames[i].Position.Z
			if seatIndex == nil or z < Game.Bus.seatCFrames[seatIndex].Position.Z then
				seatIndex = i
			end
		end
	end
	if not seatIndex then
		return false
	end
	occupied[seatIndex] = true
	local uid = nextUid()
	local e = Encounters.Phantom
	local entry: Aboard = {
		uid = uid,
		encounter = e,
		seat = seatIndex,
		model = seatRig(e, seatIndex, uid),
		boardedAt = os.clock(),
		phantom = true,
		askIndex = 0,
		effectTimer = 0,
	}
	aboard[uid] = entry
	return true
end

-- Removes one human passenger without explanation. Returns true if someone vanished.
function PassengerManager.vanishOne(reason: string): boolean
	local candidates = {}
	for uid, entry in pairs(aboard) do
		if entry.encounter.human then
			table.insert(candidates, uid)
		end
	end
	if #candidates == 0 then
		return false
	end
	local uid = candidates[math.random(1, #candidates)]
	local entry = aboard[uid]
	aboard[uid] = nil
	occupied[entry.seat] = nil
	Game.Bus.flicker(1.2)
	entry.model:Destroy()
	Net.log(reason, "rule")
	Net.fireAll("FX", "vanish")
	Game.Progression.record("vanished", entry.encounter.id)
	PassengerManager.broadcastAboard()
	return true
end

-- Per frame -------------------------------------------------------------------------------

local npcCommentSent = false

function PassengerManager.update(dt: number)
	if Game.Shift.phase ~= "Drive" then
		return
	end
	local drive = Game.Drive
	local Shift = Game.Shift
	local d = drive.distance
	local idx = PassengerManager.nearestStopWindow(d)
	local seg = idx and Shift.segment(idx)

	-- Rule: never stop for red.
	if
		seg
		and seg.encounterId
		and not seg.echo
		and drive.isStopped()
		and drive.stoppedFor() > 1.0
		and not redTriggered[seg.id]
	then
		local e = Encounters.ById[seg.encounterId]
		if e and e.wearsRed then
			redTriggered[seg.id] = true
			Game.Rules.notify("stopped_for_red", { encounterId = e.id })
		end
	end

	if not waiting then
		if seg and seg.encounterId and not seg.echo and not resolved[seg.id] and drive.isStopped() then
			local e = Encounters.ById[seg.encounterId]
			if e then
				waiting = {
					uid = nextUid(),
					index = idx :: number,
					segmentId = seg.id,
					encounter = e,
					phase = "approaching",
					timer = 0,
					doorOpenFor = 0,
					askIndex = 0,
				}
				npcCommentSent = false
				Net.fireAll("PassengerWaiting", waitingPayload(waiting))
			end
		end
		return
	end

	local w = waiting
	if w.phase == "boarding" then
		return
	end

	if drive.speed > 2 then
		local e = w.encounter
		local line = e.wearsRed and "You leave them on the kerb. They keep smiling."
			or (
				e.human and "You pull away. They watch you go."
				or "You pull away. They do not watch you go; they're already looking at the next stop."
			)
		resolveWaiting("missed", line)
		return
	end

	w.timer += dt
	if w.phase == "approaching" then
		if w.timer >= Config.APPROACH_SECONDS then
			w.phase = "atDoor"
			w.timer = 0
			Net.fireAll("PassengerWaiting", waitingPayload(w))
		end
	elseif w.phase == "atDoor" then
		if not npcCommentSent and w.timer > 2.5 then
			npcCommentSent = true
			Game.Crew.npcConductorComment(w.encounter)
		end
		if Game.Bus.doorOpen then
			w.doorOpenFor += dt
			if w.doorOpenFor >= Config.BOARD_TIMEOUT then
				if w.encounter.admit then
					Game.Progression.record("autoBoard", w.encounter.id)
				else
					Game.Progression.record("wrongAdmit", w.encounter.id)
				end
				board(w, "auto")
				return
			end
		elseif w.timer >= Config.DECISION_TIMEOUT then
			resolveWaiting("missed", "They give up on the closed door and step back.")
			return
		end
	end

	-- Riders who aren't human make the bus worse the longer they ride.
	for _, entry in pairs(aboard) do
		local e = entry.encounter
		if not e.human and entry.model then
			Game.Events.addDread(Config.NONHUMAN_DREAD_PER_SECOND * dt, nil)
			entry.effectTimer += dt
			if entry.phantom then
				if entry.effectTimer >= Config.PHANTOM_PATIENCE then
					entry.effectTimer = 0
					if PassengerManager.vanishOne("Someone got off. The bus didn't stop.") then
						Game.Events.addDread(20, "phantom_took_one")
					end
				end
			elseif e.onBoard == "vanish" and entry.effectTimer >= 40 then
				entry.effectTimer = 0
				if PassengerManager.vanishOne("A seat is empty that wasn't. Nobody heard the door.") then
					Game.Events.addDread(15, "vanish:" .. e.id)
				end
			end
		end
	end
end

-- Truth for the summary screen.
function PassengerManager.aboardSummary(): { { id: string, human: boolean, tell: string } }
	local list = {}
	for _, entry in pairs(aboard) do
		table.insert(
			list,
			{ id = entry.encounter.id, human = entry.encounter.human, tell = entry.encounter.tell }
		)
	end
	return list
end

function PassengerManager.playersNearDoor(): { Player }
	local out = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local pos = playerPosition(player)
		if pos and (Game.Bus.doorInside().Position - pos).Magnitude <= Config.INSPECT_RANGE then
			table.insert(out, player)
		end
	end
	return out
end

return PassengerManager
