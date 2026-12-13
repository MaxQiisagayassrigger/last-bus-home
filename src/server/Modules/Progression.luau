--[[
	Progression (server)
	Per-player saves (reputation, souvenirs, depot layout, paint), the running tally for the
	current shift, and the end-of-run summary that turns a night into fares, reputation and
	souvenirs. DataStore calls are wrapped so Studio without API access still plays.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RulesCatalog = require(Shared.RulesCatalog)
local Encounters = require(Shared.Encounters)
local Events = require(Shared.Events)
local Decorations = require(Shared.Decorations)
local Liveries = require(Shared.Liveries)
local Util = require(Shared.Util)

local Progression = {}

local Game
local Net

export type Profile = {
	rep: number,
	shifts: number,
	fares: number,
	souvenirs: { [string]: boolean },
	layout: { [string]: string },
	paint: string,
}

local profiles: { [Player]: Profile } = {}
local joinCounter = 0
local store = nil
local storeWarned = false

type RunTally = {
	correct: number,
	wrongAdmit: number,
	wrongDeny: number,
	autoBoard: number,
	evictedHuman: number,
	evictedNonHuman: number,
	vanished: number,
	missedHuman: number,
	avoided: number,
	repaired: number,
	answeredName: number,
	rulesBroken: { string },
	survived: { string },
	souvenirs: { string },
	outcomes: { [string]: string },
	repEvents: number,
}

local function newRun(): RunTally
	return {
		correct = 0,
		wrongAdmit = 0,
		wrongDeny = 0,
		autoBoard = 0,
		evictedHuman = 0,
		evictedNonHuman = 0,
		vanished = 0,
		missedHuman = 0,
		avoided = 0,
		repaired = 0,
		answeredName = 0,
		rulesBroken = {},
		survived = {},
		souvenirs = {},
		outcomes = {},
		repEvents = 0,
	}
end

local run: RunTally = newRun()

local function defaultProfile(): Profile
	return {
		rep = 0,
		shifts = 0,
		fares = 0,
		souvenirs = {},
		layout = { ["1"] = "plant", ["2"] = "coffee" },
		paint = Liveries.DEFAULT,
	}
end

local function tryStore()
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		store = result
	elseif not storeWarned then
		storeWarned = true
		warn("[Progression] DataStore unavailable; progress will not persist. " .. tostring(result))
	end
	return store
end

local function key(player: Player): string
	return "p_" .. tostring(player.UserId)
end

local function pushAttributes(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	player:SetAttribute("Reputation", p.rep)
	player:SetAttribute("Shifts", p.shifts)
	player:SetAttribute("SouvenirCount", Util.count(p.souvenirs))
	player:SetAttribute("Paint", p.paint)
end

local function load(player: Player)
	local profile = defaultProfile()
	local ds = tryStore()
	if ds then
		local ok, data = pcall(function()
			return ds:GetAsync(key(player))
		end)
		if ok and type(data) == "table" then
			for k, v in pairs(data) do
				(profile :: any)[k] = v
			end
		elseif not ok and not storeWarned then
			storeWarned = true
			warn("[Progression] GetAsync failed (enable Studio API access to persist): " .. tostring(data))
		end
	end
	profiles[player] = profile
	pushAttributes(player)
end

local function save(player: Player)
	local profile = profiles[player]
	local ds = tryStore()
	if not profile or not ds then
		return
	end
	local snapshot = Util.deepCopy(profile)
	task.spawn(function()
		local ok, err = pcall(function()
			ds:SetAsync(key(player), snapshot)
		end)
		if not ok and not storeWarned then
			storeWarned = true
			warn("[Progression] SetAsync failed: " .. tostring(err))
		end
	end)
end

function Progression.init(game_)
	Game = game_
	Net = Game.Net
	Progression.resetRun()

	local function onPlayer(player: Player)
		joinCounter += 1
		player:SetAttribute("JoinOrder", joinCounter)
		load(player)
		Game.Depot.broadcast()
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player)
		profiles[player] = nil
	end)
	game:BindToClose(function()
		for player in pairs(profiles) do
			local profile = profiles[player]
			local ds = tryStore()
			if profile and ds then
				pcall(function()
					ds:SetAsync(key(player), profile)
				end)
			end
		end
	end)
end

function Progression.profile(player: Player): Profile?
	return profiles[player]
end

-- The longest-present player. Their depot is the one everybody sees.
function Progression.lead(): Player?
	local best, bestOrder = nil, math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local order = player:GetAttribute("JoinOrder") or math.huge
		if order < bestOrder then
			best, bestOrder = player, order
		end
	end
	return best
end

function Progression.leadShifts(): number
	local lead = Progression.lead()
	local profile = lead and profiles[lead]
	return profile and profile.shifts or 0
end

function Progression.save(player: Player)
	pushAttributes(player)
	save(player)
end

-- Run tally --------------------------------------------------------------------------------

function Progression.resetRun()
	run = newRun()
end

function Progression.record(kind: string, a: any, _b: any)
	if kind == "correctDecision" then
		run.correct += 1
	elseif kind == "wrongAdmit" then
		run.wrongAdmit += 1
		run.outcomes[a] = "admitted"
	elseif kind == "wrongDeny" then
		run.wrongDeny += 1
		run.outcomes[a] = "denied"
	elseif kind == "autoBoard" then
		run.autoBoard += 1
	elseif kind == "admittedHuman" or kind == "admittedNonHuman" then
		run.outcomes[a] = "admitted"
	elseif kind == "evictedHuman" then
		run.evictedHuman += 1
		run.outcomes[a] = "evicted"
	elseif kind == "evictedNonHuman" then
		run.evictedNonHuman += 1
		run.outcomes[a] = "evicted"
	elseif kind == "vanished" then
		run.vanished += 1
		run.outcomes[a] = "vanished"
	elseif kind == "missedHuman" then
		run.missedHuman += 1
		run.outcomes[a] = "left at the stop"
	elseif kind == "avoided" then
		run.avoided += 1
		run.outcomes[a] = "left at the stop"
	elseif kind == "repaired" then
		run.repaired += 1
	elseif kind == "answeredName" then
		run.answeredName += 1
	elseif kind == "ruleBroken" then
		table.insert(run.rulesBroken, a)
	elseif kind == "survived" then
		table.insert(run.survived, a)
	elseif kind == "inspected" then
		if run.outcomes[a] == nil then
			run.outcomes[a] = "inspected"
		end
	end
end

function Progression.addRep(amount: number, _reason: string?)
	run.repEvents += amount
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = profiles[player]
		if profile then
			profile.rep = math.max(0, profile.rep + amount)
			pushAttributes(player)
		end
	end
	Game.Depot.broadcast()
end

function Progression.awardSouvenir(id: string)
	local info = Events.Souvenirs[id]
	if not info then
		return
	end
	local newForSomeone = false
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = profiles[player]
		if profile and not profile.souvenirs[id] then
			profile.souvenirs[id] = true
			newForSomeone = true
			pushAttributes(player)
		end
	end
	if newForSomeone then
		table.insert(run.souvenirs, id)
		Net.log(string.format("Souvenir: %s", info.name), "good")
		Net.fireAll("FX", "souvenir")
	end
end

-- Summary ----------------------------------------------------------------------------------

function Progression.summarize(reason: string)
	local fares = Net.get("Fares") or 0
	local keepFraction = reason == "depot" and 1 or (reason == "sunrise" and 0.75 or 0.5)
	local faresKept = math.floor(fares * keepFraction)
	local dread = Game.Events.dread

	local repDelta = 0
	if reason == "depot" then
		repDelta += Config.REP_COMPLETE
	elseif reason == "sunrise" then
		repDelta += 4
	else
		repDelta += Config.REP_WRONG_DEPOT
	end
	repDelta += run.correct * Config.REP_CORRECT_DECISION
	repDelta += run.wrongDeny * Config.REP_WRONG_DENY
	repDelta += run.evictedHuman * Config.REP_HUMAN_EVICTED
	repDelta += run.evictedNonHuman * 3
	repDelta -= #run.rulesBroken * 2
	repDelta -= math.floor(dread / 10)

	if reason == "wrong_depot" then
		Progression.awardSouvenir("wrong_depot")
	elseif reason == "depot" and Progression.leadShifts() == 0 then
		Progression.awardSouvenir("first_sunrise")
	end

	-- Anyone still aboard gets an outcome line too.
	for _, entry in ipairs(Game.Passengers.aboardSummary()) do
		if run.outcomes[entry.id] == nil then
			run.outcomes[entry.id] = "rode to the end"
		end
	end

	local previousRep = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = profiles[player]
		if profile then
			previousRep[player] = profile.rep
			profile.rep = math.max(0, profile.rep + repDelta)
			profile.shifts += 1
			profile.fares += faresKept
			Progression.save(player)
		end
	end

	local unlocks = {}
	local lead = Progression.lead()
	local leadProfile = lead and profiles[lead]
	if lead and leadProfile then
		local before = previousRep[lead] or 0
		for _, d in ipairs(Decorations.List) do
			if d.unlockRep > before and d.unlockRep <= leadProfile.rep then
				table.insert(unlocks, "Depot: " .. d.name)
			end
		end
		for _, l in ipairs(Liveries.List) do
			if l.unlockRep > before and l.unlockRep <= leadProfile.rep then
				table.insert(unlocks, "Livery: " .. l.name)
			end
		end
	end

	local truth = {}
	for id, outcome in pairs(run.outcomes) do
		local e = Encounters.ById[id]
		if e then
			table.insert(truth, {
				id = id,
				look = e.look,
				human = e.human,
				tell = e.tell,
				outcome = outcome,
				wearsRed = e.wearsRed,
			})
		end
	end
	table.sort(truth, function(a, b)
		return a.id < b.id
	end)

	local rulesBrokenText = {}
	for _, id in ipairs(run.rulesBroken) do
		table.insert(rulesBrokenText, RulesCatalog.ById[id].text)
	end
	local souvenirNames = {}
	for _, id in ipairs(run.souvenirs) do
		table.insert(souvenirNames, Events.Souvenirs[id].name)
	end

	local title, subtitle
	if reason == "depot" then
		title = "Sunrise. You made it home."
		subtitle = "Depot 7. Your depot. Probably."
	elseif reason == "sunrise" then
		title = "Sunrise found you on the road."
		subtitle = "The city is ordinary again. You were slow, and you are alive."
	else
		title = "This isn't your depot."
		subtitle = "The sign is wrong. The crew inside is wearing your faces."
	end

	local payload = {
		reason = reason,
		title = title,
		subtitle = subtitle,
		night = Game.Shift.night,
		fares = faresKept,
		faresBeforeCut = fares,
		repDelta = repDelta,
		dread = math.floor(dread),
		rulesBroken = rulesBrokenText,
		souvenirs = souvenirNames,
		unlocks = unlocks,
		truth = truth,
		stats = {
			correct = run.correct,
			wrongAdmit = run.wrongAdmit,
			wrongDeny = run.wrongDeny,
			autoBoard = run.autoBoard,
			evictedHuman = run.evictedHuman,
			evictedNonHuman = run.evictedNonHuman,
			vanished = run.vanished,
			missedHuman = run.missedHuman,
			repaired = run.repaired,
			survived = #run.survived,
		},
	}
	Net.fireAll("RunSummary", payload)
	Game.Depot.broadcast()
end

return Progression
