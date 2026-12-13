--[[
	WorldRenderer (client)
	Streams route segments past the anchored bus. The server owns Distance/Speed; we integrate
	locally for smoothness and drift toward the server value. Scenery is moved with
	Workspace:BulkMoveTo (one call per segment per frame); humanoid rigs are pivoted separately so
	their animations keep playing. Also animates waiting passengers, the depot roll-door,
	flickering lamps, fog per district and the little sway on turns.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local WorldBuilder = require(Shared.WorldBuilder)
local RulesCatalog = require(Shared.RulesCatalog)

local ClientNet = require(script.Parent.ClientNet)

local WorldRenderer = {}

local L = Config.SEGMENT_LENGTH

local worldFolder = Instance.new("Folder")
worldFolder.Name = "ClientWorld"
worldFolder.Parent = workspace

type RigRef = { model: Model, offset: CFrame }
type Entry = {
	model: Model,
	signature: string,
	kind: string,
	parts: { BasePart },
	offsets: { CFrame },
	cframes: { CFrame },
	rigs: { RigRef },
	door: { part: BasePart, offset: CFrame }?,
	ribs: { { part: BasePart, offset: CFrame } },
	flicker: { BasePart },
}

local segments: { any } = {}
local entries: { [number]: Entry } = {} -- segment id -> entry
local renderDistance = 0
local yaw = 0
local yawVelocity = 0
local doorLift = 0
local context = {
	rules = {},
	night = 1,
	depot = { layout = {}, souvenirs = {}, ownerName = "" },
	resolved = {},
}
local waitingLocal: { [number]: { from: CFrame, to: CFrame, t: number, duration: number, destroyAfter: boolean? } } =
	{}
local flickerTimer = 0
local phase = "Prepare"
local promptHandler: ((kind: string, data: any) -> ())? = nil

local FOG = {
	street = { color = Color3.fromRGB(10, 12, 20), endDist = 260 },
	backstreet = { color = Color3.fromRGB(6, 7, 10), endDist = 180 },
	stop = { color = Color3.fromRGB(10, 12, 20), endDist = 260 },
	junction = { color = Color3.fromRGB(10, 12, 20), endDist = 260 },
	tunnel = { color = Color3.fromRGB(4, 4, 5), endDist = 130 },
	depot = { color = Color3.fromRGB(12, 12, 14), endDist = 320 },
	depot_wrong = { color = Color3.fromRGB(30, 5, 5), endDist = 200 },
	route0 = { color = Color3.fromRGB(38, 8, 8), endDist = 170 },
	route0_stop = { color = Color3.fromRGB(38, 8, 8), endDist = 170 },
}

local WAIT_STAND = CFrame.new(Config.BOARD_START.X, 0.2, Config.BOARD_START.Z)
	* CFrame.Angles(0, math.pi / 2, 0)

-- Where the door is, in the coordinates of a segment whose centre is level with the door.
local function doorLocal(): CFrame
	return CFrame.new(Config.DOOR_X + 2.6, 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0)
end

local function signature(seg): string
	return string.format(
		"%s:%d:%s:%s",
		seg.kind,
		seg.seed,
		tostring(seg.encounterId),
		tostring(context.resolved[seg.id])
	)
end

local function isInsideRig(instance: Instance, root: Instance): boolean
	local node = instance.Parent
	while node and node ~= root do
		if node:IsA("Model") and node:GetAttribute("IsRig") then
			return true
		end
		node = node.Parent
	end
	return false
end

local function attachDepotPrompts(model: Model)
	local function add(part: Instance?, action: string, object: string, kind: string, data: any)
		if not part or not part:IsA("BasePart") then
			return
		end
		local p = Instance.new("ProximityPrompt")
		p.ActionText = action
		p.ObjectText = object
		p.KeyboardKeyCode = Enum.KeyCode.E
		p.MaxActivationDistance = 10
		p.RequiresLineOfSight = false
		p.Enabled = phase == "Prepare"
		p:SetAttribute("DepotPrompt", true)
		p.Triggered:Connect(function()
			if promptHandler then
				promptHandler(kind, data)
			end
		end)
		p.Parent = part
	end
	add(model:FindFirstChild("RosterBoard"), "Pick a job", "Roster", "roster", nil)
	add(model:FindFirstChild("Locker"), "Open", "Equipment locker", "locker", nil)
	add(model:FindFirstChild("PaintCan"), "Repaint the bus", "Paint", "paint", nil)
	local slots = model:FindFirstChild("Slots")
	if slots then
		for _, marker in ipairs(slots:GetChildren()) do
			if marker:IsA("BasePart") and marker:GetAttribute("SlotId") then
				add(
					marker,
					"Decorate",
					"Depot slot " .. tostring(marker:GetAttribute("SlotId")),
					"decorate",
					marker:GetAttribute("SlotId")
				)
			end
		end
	end
end

local function destroyEntry(id: number)
	local e = entries[id]
	if e then
		e.model:Destroy()
	end
	entries[id] = nil
end

-- Builds the segment model (at the origin) and indexes its parts for bulk moving.
local function buildEntry(seg): Entry
	local model = WorldBuilder.build(seg, context)
	local entry: Entry = {
		model = model,
		signature = signature(seg),
		kind = seg.kind,
		parts = {},
		offsets = {},
		cframes = {},
		rigs = {},
		door = nil,
		ribs = {},
		flicker = {},
	}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("IsRig") and d.Parent == model then
			table.insert(entry.rigs, { model = d, offset = d:GetPivot() })
		elseif d:IsA("BasePart") and not isInsideRig(d, model) then
			if d.Name == "RollDoor" then
				entry.door = { part = d, offset = d.CFrame }
			elseif d:GetAttribute("DoorRib") then
				table.insert(entry.ribs, { part = d, offset = d.CFrame })
			else
				table.insert(entry.parts, d)
				table.insert(entry.offsets, d.CFrame)
				table.insert(entry.cframes, d.CFrame)
			end
			if d:GetAttribute("Flicker") then
				table.insert(entry.flicker, d)
			end
		end
	end
	model.Parent = worldFolder
	if seg.kind == "depot" then
		attachDepotPrompts(model)
	end
	return entry
end

local function ensureEntry(seg): Entry
	local sig = signature(seg)
	local existing = entries[seg.id]
	if existing and existing.signature == sig then
		return existing
	end
	if existing then
		destroyEntry(seg.id)
	end
	local entry = buildEntry(seg)
	entries[seg.id] = entry
	return entry
end

-- Public API -------------------------------------------------------------------------------

function WorldRenderer.setPromptHandler(fn: (kind: string, data: any) -> ())
	promptHandler = fn
end

function WorldRenderer.setRoute(list: { any })
	segments = list or {}
	local keep: { [number]: boolean } = {}
	for _, seg in ipairs(segments) do
		keep[seg.id] = true
	end
	for id in pairs(entries) do
		if not keep[id] then
			destroyEntry(id)
		end
	end
end

function WorldRenderer.setRules(ids: { string })
	local texts = {}
	for i, id in ipairs(ids or {}) do
		local rule = RulesCatalog.ById[id]
		if rule then
			table.insert(texts, string.format("%d. %s", i, rule.text))
		end
	end
	context.rules = texts
	WorldRenderer.rebuildKind("depot")
end

function WorldRenderer.setDepot(state)
	context.depot =
		{ layout = state.layout or {}, souvenirs = state.souvenirs or {}, ownerName = state.ownerName }
	WorldRenderer.rebuildKind("depot")
end

function WorldRenderer.setNight(n: number)
	context.night = n
	WorldRenderer.rebuildKind("depot")
end

function WorldRenderer.setPhase(p: string)
	phase = p
	for _, entry in pairs(entries) do
		for _, d in ipairs(entry.model:GetDescendants()) do
			if d:IsA("ProximityPrompt") and d:GetAttribute("DepotPrompt") then
				d.Enabled = phase == "Prepare"
			end
		end
	end
end

function WorldRenderer.rebuildKind(kind: string)
	for _, seg in ipairs(segments) do
		if seg.kind == kind and entries[seg.id] then
			destroyEntry(seg.id)
		end
	end
end

-- Waiting passenger animation ---------------------------------------------------------------

function WorldRenderer.passengerWaiting(payload)
	if not payload then
		return
	end
	if payload.phase == "approaching" then
		waitingLocal[payload.segmentId] =
			{ from = WAIT_STAND, to = doorLocal(), t = 0, duration = Config.APPROACH_SECONDS }
	end
end

function WorldRenderer.stopResolved(segmentId: number, status: string)
	context.resolved[segmentId] = status
	local anim = waitingLocal[segmentId]
	local current = anim and anim.to or WAIT_STAND
	if status == "boarded" then
		waitingLocal[segmentId] = {
			from = current,
			to = doorLocal() * CFrame.new(0, 0, -1.5),
			t = 0,
			duration = 0.5,
			destroyAfter = true,
		}
	else
		waitingLocal[segmentId] = { from = current, to = WAIT_STAND, t = 0, duration = 2.2 }
	end
end

function WorldRenderer.resetResolved()
	context.resolved = {}
	waitingLocal = {}
end

function WorldRenderer.sway(direction: number)
	yawVelocity += direction * 0.35
end

-- Per frame -----------------------------------------------------------------------------------

local function currentKind(): string
	local i = math.floor(renderDistance / L + 0.5) + 1
	local seg = segments[i]
	return seg and seg.kind or "street"
end

local function placeEntry(entry: Entry, pivot: CFrame, seg, dt: number)
	local offsets = entry.offsets
	local cframes = entry.cframes
	for i = 1, #offsets do
		cframes[i] = pivot * offsets[i]
	end
	if #entry.parts > 0 then
		workspace:BulkMoveTo(entry.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	if entry.door then
		entry.door.part.CFrame = pivot * entry.door.offset * CFrame.new(0, doorLift, 0)
		for _, rib in ipairs(entry.ribs) do
			rib.part.CFrame = pivot * rib.offset * CFrame.new(0, doorLift, 0)
		end
	end

	for _, ref in ipairs(entry.rigs) do
		local rig = ref.model
		if rig.Parent then
			local anim = rig.Name == "Waiting" and waitingLocal[seg.id] or nil
			if anim then
				anim.t = math.min(anim.duration, anim.t + dt)
				local alpha = anim.duration > 0 and anim.t / anim.duration or 1
				alpha = alpha * alpha * (3 - 2 * alpha)
				rig:PivotTo(pivot * anim.from:Lerp(anim.to, alpha))
				if anim.t >= anim.duration and anim.destroyAfter then
					rig:Destroy()
					waitingLocal[seg.id] = nil
				end
			else
				rig:PivotTo(pivot * ref.offset)
			end
		end
	end
end

function WorldRenderer.step(dt: number)
	local serverDistance = ClientNet.get("Distance") or 0
	local speed = ClientNet.get("Speed") or 0
	if phase ~= "Drive" then
		renderDistance = serverDistance
	else
		renderDistance += speed * dt
		local diff = serverDistance - renderDistance
		if math.abs(diff) > 12 then
			renderDistance = serverDistance
		else
			renderDistance += diff * math.min(1, dt * 3)
		end
	end

	-- sway on turns
	yawVelocity -= yaw * 8 * dt
	yawVelocity *= math.max(0, 1 - dt * 4)
	yaw += yawVelocity * dt
	local base = CFrame.Angles(0, yaw, 0)

	-- depot roll door
	local targetLift = phase == "Prepare" and 0 or 13
	doorLift += (targetLift - doorLift) * math.min(1, dt * 2.5)

	local centreIndex = math.floor(renderDistance / L + 0.5) + 1
	local visible: { [number]: boolean } = {}
	for i = centreIndex - Config.RENDER_BEHIND, centreIndex + Config.RENDER_AHEAD do
		local seg = segments[i]
		if seg then
			visible[seg.id] = true
			local entry = ensureEntry(seg)
			local z = (i - 1) * L - renderDistance
			placeEntry(entry, base * CFrame.new(0, 0, z), seg, dt)
		end
	end
	for id in pairs(entries) do
		if not visible[id] then
			destroyEntry(id)
		end
	end

	-- flicker
	flickerTimer += dt
	if flickerTimer > 0.09 then
		flickerTimer = 0
		for id in pairs(visible) do
			local entry = entries[id]
			if entry then
				for _, part in ipairs(entry.flicker) do
					local on = math.random() < 0.7
					part.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
					local light = part:FindFirstChildOfClass("PointLight")
					if light then
						light.Enabled = on
					end
				end
			end
		end
	end

	-- fog by district
	local fog = FOG[currentKind()] or FOG.street
	Lighting.FogColor = Lighting.FogColor:Lerp(fog.color, math.min(1, dt * 1.5))
	Lighting.FogEnd += (fog.endDist - Lighting.FogEnd) * math.min(1, dt * 1.5)
end

-- Used by the HUD navigator strip.
function WorldRenderer.segments(): { any }
	return segments
end

function WorldRenderer.currentIndex(): number
	return math.floor(renderDistance / L + 0.5) + 1
end

return WorldRenderer
