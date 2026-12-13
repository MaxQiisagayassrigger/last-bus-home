--[[
	Depot (server)
	The one room you get to decorate. The depot everybody sees belongs to the lead (longest-present)
	player; anyone may place their unlocked decorations in it during Prepare. Also bus paint.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Decorations = require(Shared.Decorations)
local Liveries = require(Shared.Liveries)

local Depot = {}

local Game
local Net

function Depot.init(game_)
	Game = game_
	Net = Game.Net

	Net.on("PlaceDecoration", function(player, slotId, decorId)
		if Game.Shift.phase ~= "Prepare" then
			Net.logTo(player, "Decorate between shifts.", "warn")
			return
		end
		local lead = Game.Progression.lead()
		local profile = lead and Game.Progression.profile(lead)
		if not profile then
			return
		end
		local slot = tonumber(slotId)
		if not slot or slot < 1 or slot > #Decorations.Slots then
			return
		end
		if decorId == nil or decorId == "" then
			profile.layout[tostring(slot)] = nil
		else
			if type(decorId) ~= "string" or not Decorations.ById[decorId] then
				return
			end
			if not Decorations.isUnlocked(decorId, profile.rep) then
				Net.logTo(player, "That isn't unlocked yet. Reputation unlocks depot pieces.", "warn")
				return
			end
			profile.layout[tostring(slot)] = decorId
		end
		Game.Progression.save(lead)
		Depot.broadcast()
	end)

	Net.on("SetPaint", function(player, liveryId)
		if Game.Shift.phase ~= "Prepare" then
			return
		end
		local livery = type(liveryId) == "string" and Liveries.ById[liveryId]
		if not livery then
			return
		end
		local lead = Game.Progression.lead()
		local profile = lead and Game.Progression.profile(lead)
		if not profile then
			return
		end
		if profile.rep < livery.unlockRep then
			Net.logTo(player, "That livery needs more reputation.", "warn")
			return
		end
		profile.paint = livery.id
		Game.Bus.setPaint(livery.id)
		Game.Progression.save(lead)
		Depot.broadcast()
		Net.log(string.format("%s repaints the bus: %s.", player.DisplayName, livery.name), "info")
	end)

	Net.on("RequestSnapshot", function(player)
		Depot.sendTo(player)
		Net.fire("RouteUpdated", player, Game.Shift.segments())
		if Game.Shift.route then
			Net.fire("RulesUpdated", player, Game.Shift.route.rules)
		end
		Game.Passengers.broadcastAboard()
	end)
end

function Depot.state()
	local lead = Game.Progression.lead()
	local profile = lead and Game.Progression.profile(lead)
	if not profile then
		return {
			layout = {},
			souvenirs = {},
			rep = 0,
			ownerName = "?",
			paint = Liveries.DEFAULT,
			unlockedDecor = {},
			unlockedLiveries = {},
		}
	end
	local unlockedDecor = {}
	for _, d in ipairs(Decorations.List) do
		if Decorations.isUnlocked(d.id, profile.rep) then
			table.insert(unlockedDecor, d.id)
		end
	end
	local unlockedLiveries = {}
	for _, l in ipairs(Liveries.List) do
		if profile.rep >= l.unlockRep then
			table.insert(unlockedLiveries, l.id)
		end
	end
	return {
		layout = profile.layout,
		souvenirs = profile.souvenirs,
		rep = profile.rep,
		ownerName = lead and lead.DisplayName or "?",
		paint = profile.paint,
		unlockedDecor = unlockedDecor,
		unlockedLiveries = unlockedLiveries,
	}
end

function Depot.broadcast()
	local state = Depot.state()
	Game.Bus.setPaint(state.paint)
	Net.set("LeadName", state.ownerName)
	Net.fireAll("DepotState", state)
end

function Depot.sendTo(player: Player)
	Net.fire("DepotState", player, Depot.state())
end

return Depot
