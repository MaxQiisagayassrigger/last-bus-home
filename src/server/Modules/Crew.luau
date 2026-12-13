--[[
	Crew (server)
	Roles, NPC coworkers for empty roles, bus controls (door, lights, headlights), repairs,
	equipment effects and the driver's seat. Also keeps stragglers from being left on the kerb.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Equipment = require(Shared.Equipment)
local RigBuilder = require(Shared.RigBuilder)

local Crew = {}

local Game
local Net

local npcs: { [string]: Model } = {} -- role -> rig
local crewFolder: Folder
local repairing: { [Player]: boolean } = {}
local charmUsed = false
local outsideTimer: { [Player]: number } = {}
local keepInsideTick = 0
local rng = Random.new()

local NPC_LOOKS = {
	Conductor = {
		shirt = Color3.fromRGB(40, 70, 120),
		pants = Color3.fromRGB(30, 45, 80),
		skin = Color3.fromRGB(120, 85, 60),
		hair = Color3.fromRGB(20, 15, 12),
		hat = Color3.fromRGB(40, 70, 120),
		shoes = Color3.fromRGB(20, 20, 22),
	},
	Navigator = {
		shirt = Color3.fromRGB(40, 70, 120),
		pants = Color3.fromRGB(30, 45, 80),
		skin = Color3.fromRGB(230, 200, 175),
		hair = Color3.fromRGB(120, 70, 40),
		glasses = true,
		luggage = { kind = "clipboard", color = Color3.fromRGB(230, 220, 190) },
	},
	Mechanic = {
		shirt = Color3.fromRGB(90, 90, 95),
		pants = Color3.fromRGB(50, 50, 55),
		skin = Color3.fromRGB(180, 130, 100),
		hardhat = Color3.fromRGB(230, 200, 40),
		shoes = Color3.fromRGB(60, 45, 30),
	},
}

-- Roles ------------------------------------------------------------------------------------

function Crew.humanWithRole(role: string): Player?
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("Role") == role then
			return player
		end
	end
	return nil
end

local function firstFreeRole(): string
	for _, role in ipairs(Config.ROLES) do
		if not Crew.humanWithRole(role) then
			return role
		end
	end
	return "Crew"
end

function Crew.canDecide(player: Player): boolean
	local role = player:GetAttribute("Role")
	if role == "Conductor" then
		return true
	end
	return Crew.humanWithRole("Conductor") == nil
end

local function refreshNpcs()
	for role, rig in pairs(npcs) do
		if Crew.humanWithRole(role) then
			rig:Destroy()
			npcs[role] = nil
		end
	end
	for role, spot in pairs(Game.Bus.crewSpots) do
		if not npcs[role] and not Crew.humanWithRole(role) then
			local name = Config.NPC_NAMES[role]
			local rig = RigBuilder.build(NPC_LOOKS[role], spot, {
				name = string.format("%s · %s", name, role),
				nameColor = Color3.fromRGB(120, 220, 255),
				parent = crewFolder,
			})
			rig.Name = name
			npcs[role] = rig
		end
	end
	local names = {}
	for role in pairs(npcs) do
		table.insert(names, role)
	end
	table.sort(names)
	Net.set("NpcRoles", table.concat(names, ","))
end

local function setRole(player: Player, role: string)
	player:SetAttribute("Role", role)
	refreshNpcs()
end

local function npcSay(role: string, text: string)
	local rig = npcs[role]
	if not rig then
		return
	end
	Net.log(text, "npc", rig.Name)
end

-- Equipment ---------------------------------------------------------------------------------

local function attachFlashlight(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then
		return
	end
	local existing = head:FindFirstChild("Flashlight")
	if player:GetAttribute("Equipment") == "flashlight" then
		if not existing then
			local light = Instance.new("SpotLight")
			light.Name = "Flashlight"
			light.Face = Enum.NormalId.Front
			light.Angle = 60
			light.Range = 28
			light.Brightness = 3
			light.Enabled = false
			light.Parent = head
		end
	elseif existing then
		existing:Destroy()
	end
end

function Crew.consumeCharm(): boolean
	if charmUsed then
		return false
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("Equipment") == "charm" then
			charmUsed = true
			return true
		end
	end
	return false
end

-- Repairs -----------------------------------------------------------------------------------

local function repairTarget(kind: string): (BasePart?, boolean)
	if kind == "fuse" then
		return Game.Bus.parts.FuseBox, not Game.Events.fuseOK
	elseif kind == "engine" then
		return Game.Bus.parts.EngineHatch, not Game.Drive.engineOK
	end
	return nil, false
end

function Crew.startRepair(player: Player, kind: string)
	if repairing[player] then
		return
	end
	local part, broken = repairTarget(kind)
	if not part or not broken then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp or (hrp.Position - part.Position).Magnitude > Config.REPAIR_RANGE then
		Net.logTo(player, "Get closer to it.", "warn")
		return
	end
	local duration = player:GetAttribute("Equipment") == "toolkit" and Config.REPAIR_SECONDS_TOOLKIT
		or Config.REPAIR_SECONDS
	repairing[player] = true
	task.spawn(function()
		local t = 0
		local ok = true
		while t < duration do
			t += task.wait(0.1)
			local hrpNow = player.Character
				and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local _, stillBroken = repairTarget(kind)
			if
				not hrpNow
				or (hrpNow.Position - part.Position).Magnitude > Config.REPAIR_RANGE + 1
				or not stillBroken
			then
				ok = false
				break
			end
			Net.fire("RepairProgress", player, kind, math.clamp(t / duration, 0, 1))
		end
		repairing[player] = nil
		Net.fire("RepairProgress", player, kind, ok and 1 or 0)
		if ok then
			if kind == "fuse" then
				Game.Events.repairFuse()
			else
				Game.Events.repairEngine()
			end
			Game.Progression.record("repaired", kind)
			Net.log(
				string.format(
					"%s fixed the %s.",
					player.DisplayName,
					kind == "fuse" and "fuse box" or "engine"
				),
				"good"
			)
		end
	end)
end

function Crew.npcRepair(kind: string)
	if not npcs.Mechanic then
		return
	end
	npcSay(
		"Mechanic",
		kind == "fuse" and "Fuse box. On it. Hold something steady."
			or "Engine's dead. Give me a few seconds, don't touch anything."
	)
	task.delay(Config.NPC_REPAIR_DELAY, function()
		if Game.Shift.phase ~= "Drive" or not npcs.Mechanic then
			return
		end
		local _, stillBroken = repairTarget(kind)
		if stillBroken then
			if kind == "fuse" then
				Game.Events.repairFuse()
			else
				Game.Events.repairEngine()
			end
			npcSay("Mechanic", "Done. That one wasn't wear and tear.")
		end
	end)
end

-- NPC conductor / navigator ------------------------------------------------------------------

function Crew.npcConductorComment(encounter)
	if not npcs.Conductor then
		return
	end
	local accurate = rng:NextNumber() < 0.75
	local line
	if not accurate then
		line = ({
			"Hard to say. Your call.",
			"Looks alright... I think. Check the ticket yourself.",
			"I can't get a read. Ask them something.",
		})[rng:NextInteger(1, 3)]
	elseif encounter.admit then
		line = ({
			"Ticket looks fine to me. Let them on.",
			"Just a tired person, driver. Open up.",
			"They're alright. Cold out there.",
		})[rng:NextInteger(1, 3)]
	else
		line = ({
			"I don't like this one. Something's off.",
			"Look at the ticket before you open that door.",
			"Don't. I mean it. Don't.",
		})[rng:NextInteger(1, 3)]
	end
	if encounter.wearsRed then
		line = "That's red. Why are we stopped? Why are we STOPPED?"
	end
	npcSay("Conductor", line)
end

function Crew.onBoarded(encounter)
	if npcs.Conductor and not encounter.human and rng:NextNumber() < 0.5 then
		task.delay(6, function()
			npcSay("Conductor", "Did anyone look at them in the mirror? Someone look in the mirror.")
		end)
	end
end

function Crew.onInspected(player: Player, encounter, action: string)
	if action == "reflection" and not encounter.reflection and npcs.Conductor then
		task.delay(1, function()
			npcSay("Conductor", string.format("%s... say that again. The seat's what?", player.DisplayName))
		end)
	end
end

function Crew.onJunction(junction)
	if not npcs.Navigator then
		return
	end
	task.delay(1.5, function()
		if junction.resolved then
			return
		end
		if junction.correct then
			if Game.Events.hintWasSent() then
				npcSay(
					"Navigator",
					string.format(
						"Dispatch said the other road is closed. Take the %s. %s.",
						string.upper(junction.correct),
						string.upper(junction.correct)
					)
				)
			else
				npcSay(
					"Navigator",
					"I don't have anything on this fork. Dispatch hasn't said a word. Pick one."
				)
			end
		else
			local main = junction.left.kind == "main" and "LEFT" or "RIGHT"
			local other = junction.left.kind == "main" and junction.right or junction.left
			local otherSide = junction.left.kind == "main" and "RIGHT" or "LEFT"
			if other.kind == "shortcut" then
				npcSay(
					"Navigator",
					string.format(
						"%s stays on route. %s is a shortcut through %s. Dark, skips stops. Count heads first.",
						main,
						otherSide,
						other.label
					)
				)
			else
				npcSay(
					"Navigator",
					string.format(
						"%s stays on route. %s is a detour via %s. Slower, one extra stop, quieter.",
						main,
						otherSide,
						other.label
					)
				)
			end
		end
	end)
end

-- Bus controls --------------------------------------------------------------------------------

local function toggleDoor()
	local bus = Game.Bus
	bus.setDoor(not bus.doorOpen)
	Net.set("DoorOpen", bus.doorOpen)
	Net.fireAll("FX", bus.doorOpen and "door_open" or "door_close")
end

local function toggleLights()
	local bus = Game.Bus
	bus.setLights(not bus.lightsOn)
	Net.set("LightsOn", bus.lightsOn)
end

local function toggleHeadlights()
	local bus = Game.Bus
	bus.setHeadlights(not bus.headlightsOn)
	Net.set("HeadlightsOn", bus.headlightsOn)
end

-- Driver's seat -------------------------------------------------------------------------------

local function onOccupantChanged()
	local seat = Game.Bus.driverSeat
	local humanoid = seat.Occupant
	if not humanoid then
		return
	end
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if not player then
		return
	end
	if player:GetAttribute("Role") == "Driver" then
		return
	end
	local driver = Crew.humanWithRole("Driver")
	if driver and driver ~= player then
		task.delay(0.15, function()
			humanoid.Sit = false
			humanoid.Jump = true
		end)
		Net.logTo(player, string.format("%s is driving tonight.", driver.DisplayName), "warn")
	else
		setRole(player, "Driver")
		Net.log(string.format("%s takes the wheel.", player.DisplayName), "info")
	end
end

-- Lifecycle -------------------------------------------------------------------------------------

function Crew.init(game_)
	Game = game_
	Net = Game.Net

	crewFolder = Instance.new("Folder")
	crewFolder.Name = "Crew"
	crewFolder.Parent = Game.Bus.model

	local function onPlayer(player: Player)
		player:SetAttribute("Role", firstFreeRole())
		player:SetAttribute("Equipment", Equipment.DEFAULT)
		player.CharacterAdded:Connect(function()
			task.wait(0.2)
			attachFlashlight(player)
		end)
		if player.Character then
			attachFlashlight(player)
		end
		refreshNpcs()
		Net.log(
			string.format("%s clocks in as %s.", player.DisplayName, tostring(player:GetAttribute("Role"))),
			"info"
		)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		repairing[player] = nil
		outsideTimer[player] = nil
		task.defer(function()
			refreshNpcs()
			Game.Depot.broadcast()
		end)
	end)

	Net.on("SetRole", function(player, role)
		if Game.Shift.phase ~= "Prepare" then
			Net.logTo(player, "Change jobs at the depot, not mid-route.", "warn")
			return
		end
		if type(role) ~= "string" or (not table.find(Config.ROLES, role) and role ~= "Crew") then
			return
		end
		local holder = Crew.humanWithRole(role)
		if holder and holder ~= player and role ~= "Crew" then
			Net.logTo(player, string.format("%s already has that job.", holder.DisplayName), "warn")
			return
		end
		setRole(player, role)
		Net.log(string.format("%s is tonight's %s.", player.DisplayName, role), "info")
	end)

	Net.on("ChooseEquipment", function(player, id)
		if Game.Shift.phase ~= "Prepare" then
			return
		end
		if type(id) == "string" and Equipment.ById[id] then
			player:SetAttribute("Equipment", id)
			attachFlashlight(player)
			Net.logTo(player, string.format("You take the %s.", Equipment.ById[id].name), "good")
		end
	end)

	Net.on("ToggleDoor", toggleDoor)
	Net.on("ToggleLights", toggleLights)
	Net.on("ToggleHeadlights", toggleHeadlights)
	Game.Bus.prompts.Door.Triggered:Connect(toggleDoor)
	Game.Bus.prompts.Lights.Triggered:Connect(toggleLights)
	Game.Bus.prompts.Headlights.Triggered:Connect(toggleHeadlights)

	Net.on("Repair", function(player, kind)
		if kind == "fuse" or kind == "engine" then
			Crew.startRepair(player, kind)
		end
	end)
	Game.Bus.prompts.Fuse.Triggered:Connect(function(player)
		Crew.startRepair(player, "fuse")
	end)
	Game.Bus.prompts.Engine.Triggered:Connect(function(player)
		Crew.startRepair(player, "engine")
	end)

	Net.on("ToggleFlashlight", function(player)
		local head = player.Character and player.Character:FindFirstChild("Head")
		local light = head and head:FindFirstChild("Flashlight")
		if light then
			(light :: SpotLight).Enabled = not (light :: SpotLight).Enabled
		end
	end)

	Game.Bus.driverSeat:GetPropertyChangedSignal("Occupant"):Connect(onOccupantChanged)
end

function Crew.onPrepare()
	charmUsed = false
	Game.Bus.prompts.StartShift.Enabled = true
	refreshNpcs()
end

function Crew.onDrive()
	if npcs.Conductor then
		npcSay("Conductor", "Door's mine. Tickets are mine. You just drive.")
	end
	if npcs.Navigator then
		npcSay("Navigator", "Two forks tonight. I'll call them when I see them.")
	end
end

function Crew.update(dt: number)
	if Game.Shift.phase ~= "Drive" or Game.Drive.speed < 1 then
		return
	end
	keepInsideTick += dt
	if keepInsideTick < 0.5 then
		return
	end
	keepInsideTick = 0
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and char then
			if Game.Bus.isInside(hrp.Position) then
				outsideTimer[player] = 0
			else
				outsideTimer[player] = (outsideTimer[player] or 0) + 0.5
				if outsideTimer[player] >= 1.0 then
					outsideTimer[player] = 0
					char:PivotTo(CFrame.new(0, Config.BUS_FLOOR_Y + 3, -2))
					Net.logTo(player, "You run after the bus and just about make it.", "warn")
				end
			end
		end
	end
end

return Crew
