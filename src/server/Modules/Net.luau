--[[
	Net (server)
	Creates every RemoteEvent under ReplicatedStorage.Remotes and wraps the replicated State folder
	whose attributes the client HUD reads. Also the single place that sends log lines to players.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Net = {}

Net.REMOTES = {
	-- client -> server
	"DriveInput",
	"StartShift",
	"SetRole",
	"ChooseEquipment",
	"ToggleDoor",
	"ToggleLights",
	"ToggleHeadlights",
	"JunctionChoice",
	"BoardingDecision",
	"InspectAction",
	"AnswerRadio",
	"Repair",
	"PlaceDecoration",
	"SetPaint",
	"ToggleFlashlight",
	"ContinueSummary",
	"RequestSnapshot",
	-- server -> client
	"Announce",
	"RouteUpdated",
	"PassengerWaiting",
	"InspectOpen",
	"InspectResult",
	"AboardUpdated",
	"RunSummary",
	"DepotState",
	"RulesUpdated",
	"JunctionPrompt",
	"FX",
	"RepairProgress",
	"StopResolved",
	"Snapshot",
}

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local stateFolder = ReplicatedStorage:WaitForChild("State")

local remotes: { [string]: RemoteEvent } = {}

function Net.init()
	for _, name in ipairs(Net.REMOTES) do
		local existing = remotesFolder:FindFirstChild(name)
		local remote = existing and existing :: RemoteEvent or Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = remotesFolder
		remotes[name] = remote
	end
end

function Net.remote(name: string): RemoteEvent
	local r = remotes[name]
	assert(r, "Unknown remote " .. name)
	return r
end

function Net.on(name: string, handler: (Player, ...any) -> ())
	Net.remote(name).OnServerEvent:Connect(function(player, ...)
		local ok, err = pcall(handler, player, ...)
		if not ok then
			warn(string.format("[Net] handler %s failed: %s", name, tostring(err)))
		end
	end)
end

function Net.fire(name: string, player: Player, ...)
	Net.remote(name):FireClient(player, ...)
end

function Net.fireAll(name: string, ...)
	Net.remote(name):FireAllClients(...)
end

-- Replicated state -------------------------------------------------------------------

function Net.set(key: string, value: any)
	if stateFolder:GetAttribute(key) ~= value then
		stateFolder:SetAttribute(key, value)
	end
end

function Net.get(key: string): any
	return stateFolder:GetAttribute(key)
end

function Net.state(): Folder
	return stateFolder
end

-- Log lines ---------------------------------------------------------------------------
-- kind: "info" | "rule" | "dispatch" | "npc" | "warn" | "good"

function Net.log(text: string, kind: string?, speaker: string?)
	Net.fireAll("Announce", text, kind or "info", speaker)
end

function Net.logTo(player: Player, text: string, kind: string?, speaker: string?)
	Net.fire("Announce", player, text, kind or "info", speaker)
end

function Net.players(): { Player }
	return Players:GetPlayers()
end

return Net
