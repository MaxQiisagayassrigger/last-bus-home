--[[
	Last Bus Home — server entry point.
	Builds the bus, wires the modules together through one shared `Game` table (no circular
	requires), then runs the per-frame update loop.
]]

local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RigBuilder = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RigBuilder"))
local Modules = script.Parent:WaitForChild("Modules")

local Net = require(Modules.Net)
local BusBuilder = require(Modules.BusBuilder)
local Shift = require(Modules.Shift)
local Drive = require(Modules.Drive)
local RuleEngine = require(Modules.RuleEngine)
local PassengerManager = require(Modules.PassengerManager)
local EventManager = require(Modules.EventManager)
local Crew = require(Modules.Crew)
local Progression = require(Modules.Progression)
local Depot = require(Modules.Depot)

Net.init()
RigBuilder.ensureTemplate() -- the shared R15 figure every NPC is cloned from

local Game = {
	Net = Net,
	Bus = BusBuilder.build(),
	Shift = Shift,
	Drive = Drive,
	Rules = RuleEngine,
	Passengers = PassengerManager,
	Events = EventManager,
	Crew = Crew,
	Progression = Progression,
	Depot = Depot,
}

-- Night atmosphere (the project file sets the static values; these make sure Studio defaults
-- don't override them when the place is opened fresh).
Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.FogStart = 40
Lighting.FogEnd = 260
Lighting.FogColor = Color3.fromRGB(10, 12, 20)
Lighting.Ambient = Color3.fromRGB(24, 24, 34)
Lighting.OutdoorAmbient = Color3.fromRGB(30, 30, 46)

-- Init order matters only in that everything must exist before anything is called.
Progression.init(Game)
Depot.init(Game)
Crew.init(Game)
Drive.init(Game)
RuleEngine.init(Game)
PassengerManager.init(Game)
EventManager.init(Game)
Shift.init(Game)

Shift.startPrepare()

RunService.Heartbeat:Connect(function(dt)
	local ok, err = pcall(function()
		Shift.update(dt)
		Drive.update(dt)
		PassengerManager.update(dt)
		RuleEngine.update(dt)
		EventManager.update(dt)
		Crew.update(dt)
	end)
	if not ok then
		warn("[LastBusHome] update error: " .. tostring(err))
	end
end)

print("[LastBusHome] server ready")
