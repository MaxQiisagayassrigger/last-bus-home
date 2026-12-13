--[[
	Last Bus Home — client entry point.
	Renders the moving city, the HUD and the panels, and forwards the driver's input.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Modules = script.Parent:WaitForChild("Modules")
local ClientNet = require(Modules.ClientNet)
local UI = require(Modules.UI)
local WorldRenderer = require(Modules.WorldRenderer)
local HUD = require(Modules.HUD)
local Panels = require(Modules.Panels)
local Input = require(Modules.Input)
local FX = require(Modules.FX)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = UI.screen("LastBusHome", playerGui)
HUD.init(gui)
Panels.init(gui)
FX.init(gui)
Input.init(HUD.touchButtons)

WorldRenderer.setPromptHandler(function(kind, data)
	Panels.openModal(kind, data)
end)

-- NPC speech bubbles over the coworker rigs.
local function bubble(speaker: string?, text: string)
	if not speaker then
		return
	end
	local bus = workspace:FindFirstChild("Bus")
	local crew = bus and bus:FindFirstChild("Crew")
	local rig = crew and crew:FindFirstChild(speaker)
	local head = rig and rig:FindFirstChild("Head")
	if head then
		pcall(function()
			TextChatService:DisplayBubble(head, text)
		end)
	end
end

ClientNet.on("Announce", function(text, kind, speaker)
	HUD.log(text, kind, speaker)
	bubble(speaker, text)
end)
ClientNet.on("RouteUpdated", function(list)
	WorldRenderer.setRoute(list)
end)
ClientNet.on("RulesUpdated", function(ids)
	HUD.setRules(ids)
	WorldRenderer.setRules(ids)
end)
ClientNet.on("PassengerWaiting", function(payload)
	Panels.showWaiting(payload)
	WorldRenderer.passengerWaiting(payload)
end)
ClientNet.on("StopResolved", function(segmentId, status)
	WorldRenderer.stopResolved(segmentId, status)
end)
ClientNet.on("InspectOpen", function(uid, info, aboard)
	Panels.openInspect(uid, info, aboard)
end)
ClientNet.on("InspectResult", function(uid, action, text)
	Panels.inspectResult(uid, action, text)
end)
ClientNet.on("AboardUpdated", function(list)
	HUD.setAboard(list)
end)
ClientNet.on("RunSummary", function(data)
	Panels.closeAll()
	Panels.showSummary(data)
end)
ClientNet.on("DepotState", function(state)
	Panels.setDepotState(state)
	WorldRenderer.setDepot(state)
end)
ClientNet.on("JunctionPrompt", function(data)
	Panels.showJunction(data)
end)
ClientNet.on("FX", function(kind)
	FX.play(kind)
end)
ClientNet.on("RepairProgress", function(kind, alpha)
	HUD.setRepair(kind, alpha)
end)

ClientNet.onState("Phase", function(phase)
	phase = phase or "Prepare"
	HUD.setPhase(phase)
	WorldRenderer.setPhase(phase)
	if phase == "Prepare" then
		Panels.hideSummary()
		Panels.closeAll()
		WorldRenderer.resetResolved()
	end
end)
ClientNet.onState("Countdown", function(n)
	HUD.setCountdown(n or 0)
end)
ClientNet.onState("Night", function(n)
	WorldRenderer.setNight(n or 1)
end)
ClientNet.onState("RadioActive", function(active)
	HUD.setRadio(active == true, ClientNet.get("RadioText") or "")
end)
ClientNet.onState("RadioText", function(text)
	HUD.setRadio(ClientNet.get("RadioActive") == true, text or "")
end)

RunService.RenderStepped:Connect(function(dt)
	WorldRenderer.step(dt)
	HUD.update(dt)
	Panels.updateWaitingHint()
end)

ClientNet.fire("RequestSnapshot")
HUD.log("Welcome aboard. Read the rules on the wall. Sit down when the driver says so.", "info")
