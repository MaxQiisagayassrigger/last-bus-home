--[[
	Decorations
	Things you can put in the depot. Each has a reputation unlock and a build function that
	creates its parts under a parent at a given CFrame (client-side; the depot is client-rendered).
]]

local Util = require(script.Parent.Util)
local Events = require(script.Parent.Events)

local C = Color3.fromRGB

local Decorations = {}

-- Slots inside the depot hall, in segment-local coordinates (segment centre = bus centre).
-- yaw turns each piece so its front (-Z) faces the middle of the hall.
Decorations.Slots = {
	{ id = 1, position = Vector3.new(-14, 0, -30), yaw = -math.pi / 2 },
	{ id = 2, position = Vector3.new(-14, 0, -10), yaw = -math.pi / 2 },
	{ id = 3, position = Vector3.new(-14, 0, 10), yaw = -math.pi / 2 },
	{ id = 4, position = Vector3.new(-14, 0, 30), yaw = -math.pi / 2 },
	{ id = 5, position = Vector3.new(14, 0, -30), yaw = math.pi / 2 },
	{ id = 6, position = Vector3.new(14, 0, 20), yaw = math.pi / 2 },
}

local function buildPlant(parent: Instance, cf: CFrame)
	Util.part({
		Name = "Pot",
		Size = Vector3.new(2, 2, 2),
		CFrame = cf * CFrame.new(0, 1, 0),
		Color = C(120, 70, 50),
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	Util.part({
		Name = "Leaves",
		Size = Vector3.new(3.5, 3.5, 3.5),
		Shape = Enum.PartType.Ball,
		CFrame = cf * CFrame.new(0, 3.6, 0),
		Color = C(40, 110, 50),
		Material = Enum.Material.Grass,
		CanCollide = false,
		Parent = parent,
	})
end

local function buildRug(parent: Instance, cf: CFrame)
	Util.part({
		Name = "Rug",
		Size = Vector3.new(8, 0.15, 5),
		CFrame = cf * CFrame.new(0, 0.08, 0),
		Color = C(130, 40, 45),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = parent,
	})
	Util.part({
		Name = "Trim",
		Size = Vector3.new(6.5, 0.16, 3.5),
		CFrame = cf * CFrame.new(0, 0.09, 0),
		Color = C(200, 170, 90),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = parent,
	})
end

local function buildCoffee(parent: Instance, cf: CFrame)
	Util.part({
		Name = "Table",
		Size = Vector3.new(3, 3, 2),
		CFrame = cf * CFrame.new(0, 1.5, 0),
		Color = C(90, 90, 95),
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	local machine = Util.part({
		Name = "Machine",
		Size = Vector3.new(1.6, 1.8, 1.4),
		CFrame = cf * CFrame.new(0, 3.9, 0),
		Color = C(30, 30, 35),
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	local led = Util.part({
		Name = "Led",
		Size = Vector3.new(0.3, 0.3, 0.1),
		CFrame = cf * CFrame.new(0.5, 4.3, 0.75),
		Color = C(255, 120, 40),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = parent,
	})
	Util.pointLight(led, C(255, 140, 60), 6, 0.6)
	Util.surfaceText(machine, Enum.NormalId.Front, "COFFEE", C(220, 220, 220), 28)
end

local function buildPoster(parent: Instance, cf: CFrame)
	local board = Util.part({
		Name = "Poster",
		Size = Vector3.new(6, 8, 0.3),
		CFrame = cf * CFrame.new(0, 6, -1.2),
		Color = C(245, 240, 230),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = parent,
	})
	Util.surfaceText(
		board,
		Enum.NormalId.Front,
		"DON'T\nOPEN\nTHE\nDOOR",
		C(180, 20, 20),
		nil,
		C(245, 240, 230)
	)
	Util.part({
		Name = "Smile",
		Size = Vector3.new(2.2, 2.2, 0.2),
		Shape = Enum.PartType.Ball,
		CFrame = cf * CFrame.new(0, 3.2, -0.9),
		Color = C(255, 220, 190),
		CanCollide = false,
		Parent = parent,
	})
end

local function buildLamp(parent: Instance, cf: CFrame)
	Util.part({
		Name = "Base",
		Size = Vector3.new(1.4, 0.3, 1.4),
		CFrame = cf * CFrame.new(0, 0.15, 0),
		Color = C(40, 40, 45),
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	Util.part({
		Name = "Pole",
		Size = Vector3.new(0.25, 6, 0.25),
		CFrame = cf * CFrame.new(0, 3.2, 0),
		Color = C(60, 60, 65),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	local shade = Util.part({
		Name = "Shade",
		Size = Vector3.new(2.2, 1.4, 2.2),
		CFrame = cf * CFrame.new(0, 6.6, 0),
		Color = C(250, 220, 160),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = parent,
	})
	Util.pointLight(shade, C(255, 210, 150), 22, 1.4)
end

local function buildNeon(parent: Instance, cf: CFrame)
	local sign = Util.part({
		Name = "Neon",
		Size = Vector3.new(9, 2.4, 0.3),
		CFrame = cf * CFrame.new(0, 9, -1.2),
		Color = C(20, 20, 25),
		CanCollide = false,
		Parent = parent,
	})
	Util.surfaceText(sign, Enum.NormalId.Front, "DEPOT 7 · NIGHT CREW", C(90, 230, 255), 48, C(20, 20, 25))
	Util.pointLight(sign, C(90, 230, 255), 26, 1.6)
end

local function buildRadio(parent: Instance, cf: CFrame)
	Util.part({
		Name = "Crate",
		Size = Vector3.new(2.5, 2, 2),
		CFrame = cf * CFrame.new(0, 1, 0),
		Color = C(100, 75, 50),
		Material = Enum.Material.WoodPlanks,
		Parent = parent,
	})
	local radio = Util.part({
		Name = "Radio",
		Size = Vector3.new(2, 1.2, 1),
		CFrame = cf * CFrame.new(0, 2.6, 0),
		Color = C(120, 90, 60),
		Material = Enum.Material.Wood,
		Parent = parent,
	})
	local dial = Util.part({
		Name = "Dial",
		Size = Vector3.new(0.8, 0.3, 0.1),
		CFrame = cf * CFrame.new(0, 2.7, 0.55),
		Color = C(255, 160, 60),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = parent,
	})
	Util.pointLight(dial, C(255, 160, 60), 5, 0.5)
	Util.surfaceText(radio, Enum.NormalId.Front, "12", C(255, 200, 120), 24)
end

-- The shelf renders whichever souvenirs the depot owner has collected.
local function buildShelf(parent: Instance, cf: CFrame, context)
	Util.part({
		Name = "Shelf",
		Size = Vector3.new(8, 0.3, 1.6),
		CFrame = cf * CFrame.new(0, 3.5, -0.6),
		Color = C(80, 60, 45),
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = parent,
	})
	Util.part({
		Name = "Shelf2",
		Size = Vector3.new(8, 0.3, 1.6),
		CFrame = cf * CFrame.new(0, 6, -0.6),
		Color = C(80, 60, 45),
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = parent,
	})
	Util.part({
		Name = "Back",
		Size = Vector3.new(8, 4, 0.2),
		CFrame = cf * CFrame.new(0, 4.9, -1.3),
		Color = C(60, 45, 35),
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = parent,
	})
	local souvenirs = context and context.souvenirs or {}
	local i = 0
	for id in pairs(souvenirs) do
		local info = Events.Souvenirs[id]
		if info then
			local row = i < 5 and 3.5 or 6
			local col = i % 5
			local x = -3 + col * 1.5
			local trophy = Util.part({
				Name = "Souvenir_" .. id,
				Size = Vector3.new(0.9, 1.1, 0.9),
				CFrame = cf * CFrame.new(x, row + 0.7, -0.6),
				Color = info.color,
				Material = Enum.Material.Glass,
				Reflectance = 0.15,
				CanCollide = false,
				Parent = parent,
			})
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(120, 24)
			bb.StudsOffset = Vector3.new(0, 1, 0)
			bb.MaxDistance = 25
			bb.AlwaysOnTop = false
			bb.Parent = trophy
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.Gotham
			label.TextSize = 12
			label.TextColor3 = C(230, 230, 230)
			label.TextStrokeTransparency = 0.4
			label.Text = info.name
			label.Parent = bb
			i += 1
		end
	end
end

Decorations.List = {
	{ id = "plant", name = "Potted Plant", unlockRep = 0, build = buildPlant },
	{ id = "rug", name = "Depot Rug", unlockRep = 0, build = buildRug },
	{ id = "coffee", name = "Coffee Machine", unlockRep = 0, build = buildCoffee },
	{ id = "shelf", name = "Souvenir Shelf", unlockRep = 5, build = buildShelf },
	{ id = "poster", name = "Poster: DON'T OPEN THE DOOR", unlockRep = 12, build = buildPoster },
	{ id = "lamp", name = "Standing Lamp", unlockRep = 25, build = buildLamp },
	{ id = "neon", name = "Neon Sign", unlockRep = 50, build = buildNeon },
	{ id = "radio", name = "Old Radio", unlockRep = 80, build = buildRadio },
}

Decorations.ById = {}
for _, d in ipairs(Decorations.List) do
	Decorations.ById[d.id] = d
end

function Decorations.isUnlocked(id: string, reputation: number, owned: { [string]: boolean }?): boolean
	local d = Decorations.ById[id]
	if not d then
		return false
	end
	if owned and owned[id] then
		return true
	end
	return reputation >= d.unlockRep
end

return Decorations
