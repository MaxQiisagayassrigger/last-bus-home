--[[
	WorldBuilder
	Builds one route segment as an anchored Model whose pivot sits at the segment centre on the
	road surface. The client positions these models each frame so the city slides past the bus.

	Everything here is cosmetic and client-side. Interactive depot furniture is created with
	well-known names (RosterBoard, Locker, PaintCan, Slot_n) so the renderer can attach prompts.
	NPC rigs carry the "IsRig" attribute so the renderer can move them separately from the
	bulk-moved scenery.
]]

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local RigBuilder = require(script.Parent.RigBuilder)
local Encounters = require(script.Parent.Encounters)
local Decorations = require(script.Parent.Decorations)

local C = Color3.fromRGB
local L = Config.SEGMENT_LENGTH
local HALF = L / 2
local ROAD_W = Config.ROAD_WIDTH
local KERB = ROAD_W / 2 -- x of the kerb
local WALK_W = 8 -- sidewalk width
local FACADE = KERB + WALK_W + 0.5 -- x where building fronts start

local WorldBuilder = {}

export type BuildContext = {
	rules: { string }?,
	night: number?,
	depot: { layout: { [string]: string }?, souvenirs: { [string]: boolean }?, ownerName: string? }?,
	resolved: { [number]: string }?, -- segment id -> "boarded" | "denied" | "missed"
	driverName: string?,
}

-- Palettes ---------------------------------------------------------------------------------

local WALLS = {
	{ color = C(112, 66, 52), material = Enum.Material.Brick, trim = C(190, 175, 150) }, -- red brick
	{ color = C(78, 58, 50), material = Enum.Material.Brick, trim = C(160, 150, 135) }, -- dark brick
	{ color = C(150, 140, 120), material = Enum.Material.Concrete, trim = C(200, 195, 185) }, -- sandstone
	{ color = C(86, 92, 104), material = Enum.Material.Concrete, trim = C(150, 155, 165) }, -- grey concrete
	{ color = C(60, 66, 78), material = Enum.Material.Slate, trim = C(120, 128, 140) }, -- slate office
	{ color = C(130, 105, 80), material = Enum.Material.Brick, trim = C(210, 200, 180) }, -- tan brick
	{ color = C(40, 44, 52), material = Enum.Material.Metal, trim = C(90, 95, 105) }, -- steel/glass tower
}
local WINDOW_WARM = { C(255, 214, 140), C(255, 200, 120), C(240, 225, 170) }
local WINDOW_COLD = { C(170, 200, 255), C(140, 190, 230) }
local CURTAINS = { C(190, 170, 140), C(120, 130, 100), C(150, 90, 80), C(90, 100, 120) }
local CAR_COLORS = {
	C(200, 200, 205),
	C(30, 30, 35),
	C(120, 20, 25),
	C(40, 60, 110),
	C(90, 90, 95),
	C(150, 120, 60),
	C(35, 80, 60),
}
local SHOP_NAMES = {
	"LAUNDROMAT",
	"24H PHARMACY",
	"NOODLE HOUSE",
	"PAWN · LOANS",
	"HOTEL",
	"BAR",
	"DENTIST",
	"TAXI",
	"GROCER",
	"KEYS CUT",
	"TATTOO",
	"CAFÉ",
	"REPAIRS",
	"BOOKS",
	"CINEMA",
	"ARCADE",
}
local SHOP_NEON = { C(255, 80, 120), C(80, 220, 255), C(255, 190, 60), C(120, 255, 140), C(255, 120, 60) }
local BILLBOARDS = { "EAT", "OPEN LATE", "MOTEL — VACANCY", "ROUTE 12", "DRINK", "SLEEP", "STAY AWAKE" }

-- Basics -----------------------------------------------------------------------------------

local function newModel(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local anchor = Util.part({
		Name = "Anchor",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = CFrame.new(0, 0, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	model.PrimaryPart = anchor
	return model
end

local function scenery(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	collide: boolean?
): Part
	return Util.part({
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		CanCollide = collide == true,
		CanQuery = false,
		Parent = parent,
	})
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function cylinder(
	parent: Instance,
	name: string,
	diameter: number,
	length: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	-- Cylinder axis is X; `cf` should orient it.
	local p = scenery(parent, name, Vector3.new(length, diameter, diameter), cf, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local VERTICAL = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis X -> Y
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0) -- cylinder axis X -> Z

local function road(parent: Instance, color: Color3?, markings: boolean?)
	scenery(
		parent,
		"Road",
		Vector3.new(ROAD_W, 1, L),
		at(0, -0.5, 0),
		color or C(40, 40, 44),
		Enum.Material.Asphalt,
		true
	)
	if markings ~= false then
		for i = -2, 2 do
			scenery(parent, "Dash", Vector3.new(0.35, 0.04, 6), at(0, 0.02, i * (L / 5)), C(205, 205, 195))
		end
		for _, side in ipairs({ -1, 1 }) do
			scenery(
				parent,
				"EdgeLine",
				Vector3.new(0.25, 0.04, L),
				at(side * (KERB - 1.2), 0.02, 0),
				C(200, 200, 190)
			)
		end
	end
end

local function kerbsAndSidewalks(parent: Instance, color: Color3?)
	for _, side in ipairs({ -1, 1 }) do
		scenery(
			parent,
			"Sidewalk",
			Vector3.new(WALK_W, 1.2, L),
			at(side * (KERB + WALK_W / 2), -0.4, 0),
			color or C(105, 105, 110),
			Enum.Material.Concrete,
			true
		)
		scenery(
			parent,
			"Kerb",
			Vector3.new(0.5, 0.5, L),
			at(side * KERB, 0.02, 0),
			C(150, 150, 155),
			Enum.Material.Concrete,
			true
		)
		-- paving joints
		for z = -HALF + 6, HALF - 6, 12 do
			scenery(
				parent,
				"Joint",
				Vector3.new(WALK_W - 0.4, 0.03, 0.15),
				at(side * (KERB + WALK_W / 2), 0.21, z),
				C(80, 80, 85)
			)
		end
	end
end

local function streetLamp(
	parent: Instance,
	side: number,
	z: number,
	color: Color3,
	range: number,
	brightness: number,
	flicker: boolean?
)
	local x = side * (KERB + 1.2)
	cylinder(parent, "LampPole", 0.45, 10.5, at(x, 5.45, z) * VERTICAL, C(45, 45, 50), Enum.Material.Metal)
	scenery(parent, "LampBase", Vector3.new(1, 0.6, 1), at(x, 0.5, z), C(45, 45, 50), Enum.Material.Metal)
	-- arm bends over the road
	scenery(
		parent,
		"LampArm",
		Vector3.new(3.2, 0.3, 0.3),
		at(x - side * 1.6, 10.6, z),
		C(45, 45, 50),
		Enum.Material.Metal
	)
	local head = scenery(
		parent,
		"LampHead",
		Vector3.new(1.8, 0.45, 0.9),
		at(x - side * 3.2, 10.4, z),
		color,
		Enum.Material.Neon
	)
	scenery(
		parent,
		"LampHood",
		Vector3.new(2.0, 0.2, 1.1),
		at(x - side * 3.2, 10.75, z),
		C(45, 45, 50),
		Enum.Material.Metal
	)
	Util.pointLight(head, color, range, brightness)
	if flicker then
		head:SetAttribute("Flicker", true)
	end
end

-- Buildings ----------------------------------------------------------------------------------

type BuildingOpts = {
	minFloors: number,
	maxFloors: number,
	litChance: number,
	shopChance: number,
	escapeChance: number?,
}

local function roadFace(side: number): Enum.NormalId
	return side < 0 and Enum.NormalId.Right or Enum.NormalId.Left
end

local function building(
	parent: Instance,
	rng: Random,
	side: number,
	z0: number,
	width: number,
	opts: BuildingOpts
)
	local floors = rng:NextInteger(opts.minFloors, opts.maxFloors)
	local floorH = 4.6
	local height = floors * floorH + 1.2
	local depth = rng:NextInteger(16, 24)
	local facadeX = side * FACADE
	local cx = side * (FACADE + depth / 2)
	local zc = z0 + width / 2
	local wall = WALLS[rng:NextInteger(1, #WALLS)]
	local isTower = wall.material == Enum.Material.Metal

	scenery(
		parent,
		"Building",
		Vector3.new(depth, height, width - 1.2),
		at(cx, height / 2 - 0.2, zc),
		wall.color,
		wall.material,
		true
	)

	-- setback on taller buildings
	local topY = height
	if floors >= 6 and rng:NextNumber() < 0.45 then
		local setH = floorH * rng:NextInteger(1, 2)
		scenery(
			parent,
			"Setback",
			Vector3.new(depth - 5, setH, width - 7),
			at(cx + side * 2, height + setH / 2 - 0.2, zc),
			wall.color,
			wall.material
		)
		scenery(
			parent,
			"SetbackCornice",
			Vector3.new(depth - 4.4, 0.5, width - 6.4),
			at(cx + side * 2, height + setH - 0.05, zc),
			wall.trim,
			Enum.Material.Concrete
		)
		topY = height + setH
	end

	-- cornice and parapet
	scenery(
		parent,
		"Cornice",
		Vector3.new(depth + 0.8, 0.6, width - 0.6),
		at(cx, height - 0.1, zc),
		wall.trim,
		Enum.Material.Concrete
	)
	scenery(
		parent,
		"Parapet",
		Vector3.new(0.5, 1.0, width - 1.2),
		at(facadeX - side * 0.15, height + 0.5, zc),
		wall.trim,
		Enum.Material.Concrete
	)

	-- floor ledges
	for f = 1, floors - 1 do
		scenery(
			parent,
			"Ledge",
			Vector3.new(0.6, 0.25, width - 1.4),
			at(facadeX - side * 0.2, f * floorH + 0.9, zc),
			wall.trim,
			Enum.Material.Concrete
		)
	end

	-- windows (upper floors)
	local cols = math.max(1, math.floor((width - 3) / 3.8))
	local span = (width - 3) / cols
	local windowColor = isTower and WINDOW_COLD or WINDOW_WARM
	for f = 1, floors - 1 do
		local wy = f * floorH + 2.9
		for c = 1, cols do
			local wz = z0 + 1.5 + span * (c - 0.5)
			local roll = rng:NextNumber()
			local win: Part
			if roll < opts.litChance then
				win = scenery(
					parent,
					"Window",
					Vector3.new(0.25, 2.6, 2.1),
					at(facadeX - side * 0.08, wy, wz),
					windowColor[rng:NextInteger(1, #windowColor)],
					Enum.Material.Neon
				)
			elseif roll < opts.litChance + 0.18 then
				win = scenery(
					parent,
					"Curtain",
					Vector3.new(0.25, 2.6, 2.1),
					at(facadeX - side * 0.08, wy, wz),
					CURTAINS[rng:NextInteger(1, #CURTAINS)],
					Enum.Material.Fabric
				)
			elseif roll > 0.97 then
				win = scenery(
					parent,
					"Boarded",
					Vector3.new(0.3, 2.6, 2.1),
					at(facadeX - side * 0.1, wy, wz),
					C(90, 70, 45),
					Enum.Material.WoodPlanks
				)
			else
				win = scenery(
					parent,
					"DarkWindow",
					Vector3.new(0.25, 2.6, 2.1),
					at(facadeX - side * 0.08, wy, wz),
					C(22, 30, 45),
					Enum.Material.Glass
				)
				win.Reflectance = 0.15
			end
			-- sill
			scenery(
				parent,
				"Sill",
				Vector3.new(0.5, 0.15, 2.4),
				at(facadeX - side * 0.2, wy - 1.4, wz),
				wall.trim,
				Enum.Material.Concrete
			)
		end
	end

	-- ground floor
	local groundY = 0.2
	if rng:NextNumber() < opts.shopChance then
		-- storefront: recessed dark band, big window, door, awning, lit sign
		scenery(
			parent,
			"ShopFront",
			Vector3.new(0.5, floorH - 0.4, width - 1.8),
			at(facadeX - side * 0.15, groundY + floorH / 2 - 0.2, zc),
			C(30, 30, 34),
			Enum.Material.Metal
		)
		local shopWin = scenery(
			parent,
			"ShopWindow",
			Vector3.new(0.3, 2.8, (width - 1.8) * 0.55),
			at(facadeX - side * 0.45, groundY + 2.3, zc + (width - 1.8) * 0.12),
			C(200, 220, 240),
			Enum.Material.Glass
		)
		shopWin.Transparency = 0.35
		shopWin.Reflectance = 0.1
		scenery(
			parent,
			"ShopDoor",
			Vector3.new(0.3, 3.6, 2.2),
			at(facadeX - side * 0.45, groundY + 1.8, z0 + 2.6),
			C(60, 50, 45),
			Enum.Material.Wood
		)
		local neon = SHOP_NEON[rng:NextInteger(1, #SHOP_NEON)]
		local sign = scenery(
			parent,
			"ShopSign",
			Vector3.new(0.4, 1.2, (width - 1.8) * 0.8),
			at(facadeX - side * 0.55, groundY + floorH - 0.5, zc),
			C(14, 14, 18),
			Enum.Material.SmoothPlastic
		)
		local label = Util.surfaceText(
			sign,
			roadFace(side),
			SHOP_NAMES[rng:NextInteger(1, #SHOP_NAMES)],
			neon,
			nil,
			C(14, 14, 18)
		)
		label.Font = Enum.Font.Arcade
		Util.pointLight(sign, neon, 14, 0.7)
		local awningW = (width - 1.8) * 0.6
		scenery(
			parent,
			"Awning",
			Vector3.new(2.8, 0.2, awningW),
			at(facadeX - side * 1.6, groundY + 3.6, zc + (width - 1.8) * 0.1)
				* CFrame.Angles(0, 0, side * 0.28),
			rng:NextNumber() < 0.5 and C(150, 40, 45) or C(40, 80, 60),
			Enum.Material.Fabric
		)
		-- interior glow behind the glass
		local glow = scenery(
			parent,
			"ShopGlow",
			Vector3.new(0.1, 2.4, (width - 1.8) * 0.5),
			at(facadeX + side * 0.2, groundY + 2.3, zc + (width - 1.8) * 0.12),
			WINDOW_WARM[1],
			Enum.Material.Neon
		)
		glow.Transparency = 0.3
	else
		-- plain entrance: steps, door, two barred windows
		scenery(
			parent,
			"Steps",
			Vector3.new(1.6, 0.6, 3.2),
			at(facadeX - side * 0.9, groundY + 0.3, zc),
			wall.trim,
			Enum.Material.Concrete
		)
		scenery(
			parent,
			"Door",
			Vector3.new(0.3, 3.4, 2.0),
			at(facadeX - side * 0.15, groundY + 2.2, zc),
			C(50, 40, 35),
			Enum.Material.Wood
		)
		local porch = scenery(
			parent,
			"PorchLight",
			Vector3.new(0.5, 0.4, 0.5),
			at(facadeX - side * 0.5, groundY + 4.2, zc),
			C(255, 220, 160),
			Enum.Material.Neon
		)
		Util.pointLight(porch, C(255, 220, 160), 9, 0.6)
		for _, dz in ipairs({ -width / 4, width / 4 }) do
			local gw = scenery(
				parent,
				"GroundWindow",
				Vector3.new(0.25, 2.2, 2.0),
				at(facadeX - side * 0.08, groundY + 2.6, zc + dz),
				rng:NextNumber() < 0.4 and WINDOW_WARM[2] or C(22, 30, 45),
				rng:NextNumber() < 0.4 and Enum.Material.Neon or Enum.Material.Glass
			)
			gw.Reflectance = 0.1
			scenery(
				parent,
				"Bars",
				Vector3.new(0.1, 2.2, 0.12),
				at(facadeX - side * 0.3, groundY + 2.6, zc + dz),
				C(40, 40, 45),
				Enum.Material.Metal
			)
		end
	end

	-- drainpipe down one corner
	cylinder(
		parent,
		"Drainpipe",
		0.35,
		height - 0.5,
		at(facadeX - side * 0.3, height / 2 - 0.1, z0 + 0.9) * VERTICAL,
		C(60, 60, 65),
		Enum.Material.Metal
	)

	-- fire escape
	if floors >= 3 and rng:NextNumber() < (opts.escapeChance or 0.3) then
		local ez = zc + width / 4
		for f = 1, floors - 1 do
			local py = f * floorH + 1.3
			scenery(
				parent,
				"Escape",
				Vector3.new(1.6, 0.15, 4.2),
				at(facadeX - side * 1.0, py, ez),
				C(50, 45, 45),
				Enum.Material.DiamondPlate
			)
			scenery(
				parent,
				"EscapeRail",
				Vector3.new(0.1, 1.0, 4.2),
				at(facadeX - side * 1.8, py + 0.55, ez),
				C(50, 45, 45),
				Enum.Material.Metal
			)
			scenery(
				parent,
				"EscapeStair",
				Vector3.new(1.4, 0.15, 3.6),
				at(facadeX - side * 1.0, py + floorH / 2, ez + 3.4) * CFrame.Angles(0.95, 0, 0),
				C(50, 45, 45),
				Enum.Material.DiamondPlate
			)
		end
	end

	-- rooftop clutter
	local roofY = topY - 0.1
	if rng:NextNumber() < 0.3 then
		cylinder(
			parent,
			"WaterTank",
			3.6,
			3.4,
			at(cx + side * 3, roofY + 3.2, zc - width / 5) * VERTICAL,
			C(80, 60, 45),
			Enum.Material.Wood
		)
		scenery(
			parent,
			"TankLegs",
			Vector3.new(3.2, 1.6, 3.2),
			at(cx + side * 3, roofY + 0.8, zc - width / 5),
			C(60, 60, 65),
			Enum.Material.Metal
		)
		scenery(
			parent,
			"TankCap",
			Vector3.new(3.8, 0.4, 3.8),
			at(cx + side * 3, roofY + 5.1, zc - width / 5),
			C(60, 60, 65),
			Enum.Material.Metal
		)
	end
	if rng:NextNumber() < 0.6 then
		for i = 1, rng:NextInteger(1, 2) do
			scenery(
				parent,
				"ACUnit",
				Vector3.new(2.4, 1.6, 2.4),
				at(cx - side * 2 + i * 1.5, roofY + 0.8, zc + width / 5 - i * 3),
				C(140, 142, 148),
				Enum.Material.Metal
			)
		end
	end
	if rng:NextNumber() < 0.35 then
		cylinder(
			parent,
			"Antenna",
			0.15,
			6,
			at(cx + side * 4, roofY + 3, zc + width / 3) * VERTICAL,
			C(90, 90, 95),
			Enum.Material.Metal
		)
	end
	if floors >= 5 and rng:NextNumber() < 0.25 then
		local bb = scenery(
			parent,
			"Billboard",
			Vector3.new(0.4, 5, math.min(width - 4, 18)),
			at(facadeX + side * 1.5, roofY + 3.5, zc),
			C(20, 20, 24),
			Enum.Material.SmoothPlastic
		)
		local neon = SHOP_NEON[rng:NextInteger(1, #SHOP_NEON)]
		Util.surfaceText(
			bb,
			roadFace(side),
			BILLBOARDS[rng:NextInteger(1, #BILLBOARDS)],
			neon,
			nil,
			C(20, 20, 24)
		)
		Util.pointLight(bb, neon, 18, 0.6)
		scenery(
			parent,
			"BillboardPostA",
			Vector3.new(0.3, 3.5, 0.3),
			at(facadeX + side * 1.5, roofY + 1, zc - 4),
			C(60, 60, 65),
			Enum.Material.Metal
		)
		scenery(
			parent,
			"BillboardPostB",
			Vector3.new(0.3, 3.5, 0.3),
			at(facadeX + side * 1.5, roofY + 1, zc + 4),
			C(60, 60, 65),
			Enum.Material.Metal
		)
	end
end

local function buildingRow(parent: Instance, rng: Random, opts: BuildingOpts)
	for _, side in ipairs({ -1, 1 }) do
		local z = -HALF + rng:NextInteger(0, 2)
		while z < HALF - 12 do
			local width = rng:NextInteger(20, 34)
			if z + width > HALF - 1 then
				width = HALF - 1 - z
			end
			if width < 12 then
				break
			end
			building(parent, rng, side, z, width, opts)
			z += width + rng:NextInteger(1, 3)
		end
	end
end

-- Street furniture ----------------------------------------------------------------------------

local function tree(parent: Instance, x: number, z: number, rng: Random, dead: boolean?)
	local trunkH = rng:NextNumber(4.5, 6.5)
	cylinder(
		parent,
		"Trunk",
		0.7,
		trunkH,
		at(x, 0.2 + trunkH / 2, z) * VERTICAL,
		C(70, 55, 40),
		Enum.Material.Wood
	)
	if dead then
		cylinder(
			parent,
			"Branch",
			0.3,
			3.5,
			at(x + 1, trunkH + 1.2, z) * CFrame.Angles(0, 0, 0.7),
			C(60, 50, 40),
			Enum.Material.Wood
		)
		cylinder(
			parent,
			"Branch",
			0.3,
			3,
			at(x - 0.8, trunkH + 1.6, z + 0.5) * CFrame.Angles(0.4, 0, -0.9),
			C(60, 50, 40),
			Enum.Material.Wood
		)
		return
	end
	local green = rng:NextNumber() < 0.5 and C(40, 90, 45) or C(60, 100, 40)
	for i = 1, 3 do
		local d = rng:NextNumber(3.6, 5.6)
		local ball = scenery(
			parent,
			"Canopy",
			Vector3.new(d, d, d),
			at(
				x + rng:NextNumber(-1.2, 1.2),
				trunkH + 1.2 + rng:NextNumber(-0.6, 1.4),
				z + rng:NextNumber(-1.2, 1.2)
			),
			green,
			Enum.Material.Grass
		)
		ball.Shape = Enum.PartType.Ball
		if i == 1 then
			ball.Size = Vector3.new(d + 1, d + 1, d + 1)
		end
	end
	scenery(
		parent,
		"TreeGrate",
		Vector3.new(3, 0.1, 3),
		at(x, 0.24, z),
		C(60, 60, 65),
		Enum.Material.DiamondPlate
	)
end

local function car(parent: Instance, x: number, z: number, facing: number, color: Color3, lit: boolean?)
	local rot = CFrame.Angles(0, facing > 0 and 0 or math.pi, 0)
	local base = at(x, 0, z) * rot
	scenery(
		parent,
		"CarBody",
		Vector3.new(5.2, 1.5, 11),
		base * CFrame.new(0, 1.35, 0),
		color,
		Enum.Material.Metal,
		true
	)
	local cabin = scenery(
		parent,
		"CarCabin",
		Vector3.new(4.6, 1.5, 5.6),
		base * CFrame.new(0, 2.85, -0.4),
		C(20, 28, 40),
		Enum.Material.Glass
	)
	cabin.Transparency = 0.3
	cabin.Reflectance = 0.2
	scenery(
		parent,
		"CarRoof",
		Vector3.new(4.6, 0.2, 4.4),
		base * CFrame.new(0, 3.65, -0.4),
		color,
		Enum.Material.Metal
	)
	scenery(
		parent,
		"CarBumperF",
		Vector3.new(5.3, 0.5, 0.4),
		base * CFrame.new(0, 0.9, -5.6),
		C(30, 30, 32),
		Enum.Material.SmoothPlastic
	)
	scenery(
		parent,
		"CarBumperR",
		Vector3.new(5.3, 0.5, 0.4),
		base * CFrame.new(0, 0.9, 5.6),
		C(30, 30, 32),
		Enum.Material.SmoothPlastic
	)
	for _, wx in ipairs({ -2.5, 2.5 }) do
		for _, wz in ipairs({ -3.6, 3.6 }) do
			cylinder(
				parent,
				"CarWheel",
				2.0,
				0.8,
				base * CFrame.new(wx, 1.0, wz),
				C(20, 20, 22),
				Enum.Material.Rubber
			)
			cylinder(
				parent,
				"CarHub",
				1.0,
				0.85,
				base * CFrame.new(wx, 1.0, wz),
				C(160, 160, 165),
				Enum.Material.Metal
			)
		end
	end
	for _, lx in ipairs({ -1.8, 1.8 }) do
		scenery(
			parent,
			"CarTail",
			Vector3.new(1.0, 0.4, 0.15),
			base * CFrame.new(lx, 1.7, 5.55),
			lit and C(255, 40, 40) or C(120, 30, 30),
			lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
		)
		scenery(
			parent,
			"CarHead",
			Vector3.new(1.0, 0.4, 0.15),
			base * CFrame.new(lx, 1.7, -5.55),
			lit and C(255, 250, 220) or C(200, 200, 190),
			lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
		)
	end
end

local function furniture(
	parent: Instance,
	rng: Random,
	opts: { trees: number, cars: number, litCars: boolean? }
)
	for _, side in ipairs({ -1, 1 }) do
		-- trees along the back of the sidewalk
		for _ = 1, rng:NextInteger(0, opts.trees) do
			tree(parent, side * (KERB + WALK_W - 2), rng:NextNumber(-HALF + 6, HALF - 6), rng)
		end
		-- parked cars against the kerb
		local carZ = -HALF + 8
		for _ = 1, rng:NextInteger(0, opts.cars) do
			carZ += rng:NextNumber(0, 18)
			if carZ > HALF - 8 then
				break
			end
			car(
				parent,
				side * (KERB - 2.6), -- against the kerb, clear of the bus mirrors
				carZ,
				side,
				CAR_COLORS[rng:NextInteger(1, #CAR_COLORS)],
				opts.litCars and rng:NextNumber() < 0.15
			)
			carZ += 13
		end
		-- small stuff
		if rng:NextNumber() < 0.6 then
			local z = rng:NextNumber(-HALF + 5, HALF - 5)
			cylinder(
				parent,
				"Bin",
				1.4,
				2.4,
				at(side * (KERB + 1.4), 1.4, z) * VERTICAL,
				C(50, 60, 55),
				Enum.Material.Metal
			)
			scenery(
				parent,
				"BinLid",
				Vector3.new(1.6, 0.2, 1.6),
				at(side * (KERB + 1.4), 2.7, z),
				C(40, 45, 45),
				Enum.Material.Metal
			)
		end
		if rng:NextNumber() < 0.5 then
			local z = rng:NextNumber(-HALF + 5, HALF - 5)
			scenery(
				parent,
				"Hydrant",
				Vector3.new(0.7, 1.6, 0.7),
				at(side * (KERB + 1.0), 1.0, z),
				C(180, 40, 40),
				Enum.Material.Metal
			)
			scenery(
				parent,
				"HydrantCap",
				Vector3.new(0.9, 0.3, 0.9),
				at(side * (KERB + 1.0), 1.9, z),
				C(180, 40, 40),
				Enum.Material.Metal
			)
			scenery(
				parent,
				"HydrantArm",
				Vector3.new(1.3, 0.4, 0.4),
				at(side * (KERB + 1.0), 1.3, z),
				C(180, 40, 40),
				Enum.Material.Metal
			)
		end
		if rng:NextNumber() < 0.35 then
			local z = rng:NextNumber(-HALF + 5, HALF - 5)
			scenery(
				parent,
				"Mailbox",
				Vector3.new(1.3, 2.4, 1.3),
				at(side * (KERB + 2.2), 1.4, z),
				C(40, 70, 130),
				Enum.Material.Metal
			)
			scenery(
				parent,
				"MailboxTop",
				Vector3.new(1.3, 0.5, 1.3),
				at(side * (KERB + 2.2), 2.85, z),
				C(40, 70, 130),
				Enum.Material.Metal
			)
		end
		if rng:NextNumber() < 0.4 then
			local z = rng:NextNumber(-HALF + 8, HALF - 8)
			scenery(
				parent,
				"Bench",
				Vector3.new(1.4, 0.25, 5),
				at(side * (KERB + WALK_W - 1.8), 1.3, z),
				C(100, 75, 50),
				Enum.Material.Wood
			)
			scenery(
				parent,
				"BenchLegs",
				Vector3.new(1.0, 1.1, 4.2),
				at(side * (KERB + WALK_W - 1.8), 0.75, z),
				C(50, 50, 55),
				Enum.Material.Metal
			)
		end
	end
	-- manhole and puddles
	if rng:NextNumber() < 0.7 then
		cylinder(
			parent,
			"Manhole",
			2.2,
			0.08,
			at(rng:NextNumber(-5, 5), 0.02, rng:NextNumber(-HALF + 5, HALF - 5)) * VERTICAL,
			C(70, 70, 72),
			Enum.Material.Metal
		)
	end
	for _ = 1, rng:NextInteger(0, 2) do
		local puddle = scenery(
			parent,
			"Puddle",
			Vector3.new(rng:NextNumber(3, 7), 0.03, rng:NextNumber(2, 5)),
			at(rng:NextNumber(-KERB + 3, KERB - 3), 0.015, rng:NextNumber(-HALF + 5, HALF - 5)),
			C(20, 24, 34),
			Enum.Material.Glass
		)
		puddle.Transparency = 0.25
		puddle.Reflectance = 0.6
	end
end

local function crossing(parent: Instance, z: number)
	for x = -KERB + 3, KERB - 3, 3.4 do
		scenery(parent, "Crossing", Vector3.new(2.2, 0.04, 6), at(x, 0.025, z), C(210, 210, 200))
	end
end

-- Shelter ------------------------------------------------------------------------------------

local function shelter(parent: Instance, name: string, signColor: Color3?, withBench: boolean?)
	local sx = KERB + WALK_W / 2 -- centre of the right sidewalk
	scenery(parent, "ShelterRoof", Vector3.new(8, 0.3, 7), at(sx, 4.8, 0), C(60, 65, 75), Enum.Material.Metal)
	scenery(
		parent,
		"ShelterRoofTrim",
		Vector3.new(8.4, 0.15, 7.4),
		at(sx, 4.6, 0),
		C(40, 42, 50),
		Enum.Material.Metal
	)
	local back = scenery(
		parent,
		"ShelterBack",
		Vector3.new(0.2, 4.0, 7),
		at(sx + 3.9, 2.6, 0),
		C(150, 190, 210),
		Enum.Material.Glass
	)
	back.Transparency = 0.5
	back.Reflectance = 0.1
	-- advert panel on the back glass
	local ad = scenery(
		parent,
		"ShelterAd",
		Vector3.new(0.15, 2.6, 2.4),
		at(sx + 3.75, 2.6, -2),
		C(240, 235, 225),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(ad, Enum.NormalId.Left, "LAST BUS\n00:12", C(40, 40, 60), 22, C(240, 235, 225))
	for _, z in ipairs({ -3.4, 3.4 }) do
		scenery(
			parent,
			"ShelterPost",
			Vector3.new(0.3, 4.6, 0.3),
			at(sx - 3.8, 2.5, z),
			C(60, 65, 75),
			Enum.Material.Metal,
			true
		)
		scenery(
			parent,
			"ShelterPostBack",
			Vector3.new(0.3, 4.6, 0.3),
			at(sx + 3.8, 2.5, z),
			C(60, 65, 75),
			Enum.Material.Metal,
			true
		)
	end
	if withBench ~= false then
		scenery(
			parent,
			"Bench",
			Vector3.new(1.4, 0.25, 5.4),
			at(sx + 2.6, 1.5, 0),
			C(110, 80, 55),
			Enum.Material.Wood
		)
		scenery(
			parent,
			"BenchLegs",
			Vector3.new(1.0, 1.1, 4.6),
			at(sx + 2.6, 0.9, 0),
			C(50, 50, 55),
			Enum.Material.Metal
		)
	end
	local shelterLight = scenery(
		parent,
		"ShelterLight",
		Vector3.new(3, 0.15, 1),
		at(sx, 4.55, 0),
		signColor or C(220, 235, 255),
		Enum.Material.Neon
	)
	Util.pointLight(shelterLight, signColor or C(200, 220, 255), 18, 0.9)

	scenery(
		parent,
		"SignPole",
		Vector3.new(0.3, 7.4, 0.3),
		at(sx - 3.2, 3.9, 5.2),
		C(70, 70, 75),
		Enum.Material.Metal,
		true
	)
	local sign = scenery(
		parent,
		"StopSign",
		Vector3.new(0.2, 1.7, 3.4),
		at(sx - 3.2, 7.6, 5.2),
		signColor or C(30, 80, 160),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(sign, Enum.NormalId.Left, "BUS · " .. name, C(255, 255, 255), 26)
	Util.surfaceText(sign, Enum.NormalId.Right, "BUS · " .. name, C(255, 255, 255), 26)
	-- timetable box
	local table_ = scenery(
		parent,
		"Timetable",
		Vector3.new(0.15, 1.2, 0.9),
		at(sx - 3.05, 4.4, 5.2),
		C(230, 230, 225),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(table_, Enum.NormalId.Left, "12", C(30, 30, 40), 20, C(230, 230, 225))
end

-- The waiting passenger. Named "Waiting" so the renderer can find and animate it.
local function waitingPassenger(parent: Instance, encounterId: string?, context: BuildContext?, segment)
	if not encounterId then
		return
	end
	local e = Encounters.ById[encounterId]
	if not e then
		return
	end
	local status = context and context.resolved and context.resolved[segment.id]
	if status == "boarded" then
		return
	end
	local pos = Config.BOARD_START
	local cf = CFrame.new(pos.X, 0.2, pos.Z) * CFrame.Angles(0, math.pi / 2, 0) -- faces -X, toward the road
	local rig = RigBuilder.build(e.rig, cf, { parent = parent, castShadow = true })
	rig.Name = "Waiting"
	rig:SetAttribute("EncounterId", encounterId)
end

-- Depot -----------------------------------------------------------------------------------------

local function board(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	title: string,
	body: string?,
	color: Color3?
)
	local b = scenery(parent, name, size, cf, color or C(35, 38, 45), Enum.Material.SmoothPlastic, true)
	local text = body and (title .. "\n\n" .. body) or title
	Util.surfaceText(b, Enum.NormalId.Front, text, C(235, 235, 235), 22, color or C(35, 38, 45))
	return b
end

local function depotHall(model: Model, wrong: boolean, rng: Random, context: BuildContext?)
	local floorColor = wrong and C(40, 32, 34) or C(118, 116, 110)
	scenery(model, "Floor", Vector3.new(46, 1, L), at(0, -0.5, 0), floorColor, Enum.Material.Concrete, true)
	scenery(
		model,
		"Lane",
		Vector3.new(15, 0.05, L - 4),
		at(0, 0.03, 0),
		wrong and C(80, 20, 20) or C(200, 170, 60),
		Enum.Material.SmoothPlastic
	)
	scenery(
		model,
		"LaneInner",
		Vector3.new(13.5, 0.06, L - 6),
		at(0, 0.03, 0),
		floorColor,
		Enum.Material.Concrete
	)
	for _ = 1, 4 do
		local stain = scenery(
			model,
			"OilStain",
			Vector3.new(rng:NextNumber(3, 6), 0.04, rng:NextNumber(2, 5)),
			at(rng:NextNumber(-18, 18), 0.02, rng:NextNumber(-HALF + 6, HALF - 6)),
			C(25, 25, 28),
			Enum.Material.SmoothPlastic
		)
		stain.Transparency = 0.3
	end
	local wallColor = wrong and C(30, 25, 28) or C(74, 76, 84)
	for _, side in ipairs({ -1, 1 }) do
		scenery(
			model,
			"Wall",
			Vector3.new(1, 18, L),
			at(side * 22.5, 9, 0),
			wallColor,
			Enum.Material.Concrete,
			true
		)
		-- painted safety band and pilasters
		scenery(
			model,
			"WallBand",
			Vector3.new(0.15, 1.2, L),
			at(side * 21.95, 3.6, 0),
			wrong and C(90, 20, 20) or C(200, 170, 60),
			Enum.Material.SmoothPlastic
		)
		for z = -HALF + 15, HALF - 15, 30 do
			scenery(
				model,
				"Pilaster",
				Vector3.new(1.2, 18, 1.6),
				at(side * 21.6, 9, z),
				wallColor,
				Enum.Material.Concrete
			)
		end
	end
	scenery(model, "Ceiling", Vector3.new(46, 1, L), at(0, 18.5, 0), C(40, 40, 45), Enum.Material.Metal, true)
	-- roof trusses
	for z = -HALF + 12, HALF - 12, 22 do
		scenery(model, "Truss", Vector3.new(44, 1.0, 0.8), at(0, 17.4, z), C(90, 60, 50), Enum.Material.Metal)
		for x = -16, 16, 8 do
			scenery(
				model,
				"TrussWeb",
				Vector3.new(0.4, 1.0, 0.4),
				at(x, 16.6, z) * CFrame.Angles(0, 0, 0.5),
				C(90, 60, 50),
				Enum.Material.Metal
			)
		end
	end
	-- end walls with a 26-stud opening for the road
	for _, zSide in ipairs({ -1, 1 }) do
		for _, xSide in ipairs({ -1, 1 }) do
			scenery(
				model,
				"EndWall",
				Vector3.new(10, 18, 1),
				at(xSide * 18, 9, zSide * (HALF - 0.5)),
				wallColor,
				Enum.Material.Concrete,
				true
			)
		end
		scenery(
			model,
			"Lintel",
			Vector3.new(26, 4, 1),
			at(0, 16, zSide * (HALF - 0.5)),
			wallColor,
			Enum.Material.Concrete,
			true
		)
		scenery(
			model,
			"LintelStripe",
			Vector3.new(26.2, 0.6, 0.2),
			at(0, 14.3, zSide * (HALF - 0.5) - zSide * 0.5),
			wrong and C(120, 20, 20) or C(230, 200, 60),
			Enum.Material.SmoothPlastic
		)
	end
	local door = scenery(
		model,
		"RollDoor",
		Vector3.new(26, 14, 0.6),
		at(0, 7, HALF - 0.5),
		wrong and C(60, 20, 20) or C(120, 125, 135),
		Enum.Material.CorrodedMetal,
		true
	)
	door:SetAttribute("Closed", true)
	for y = 1.5, 13, 1.7 do
		scenery(
			model,
			"DoorRib",
			Vector3.new(26, 0.15, 0.7),
			at(0, y, HALF - 0.5),
			C(60, 62, 70),
			Enum.Material.Metal
		):SetAttribute("DoorRib", y)
	end

	-- lamps
	for _, x in ipairs({ -9, 9 }) do
		for _, z in ipairs({ -28, 0, 28 }) do
			scenery(
				model,
				"LampHousing",
				Vector3.new(4.6, 0.5, 4.6),
				at(x, 17.75, z),
				C(70, 72, 78),
				Enum.Material.Metal
			)
			local fixture = scenery(
				model,
				"HallLamp",
				Vector3.new(4, 0.25, 4),
				at(x, 17.45, z),
				wrong and C(120, 20, 20) or C(255, 236, 200),
				Enum.Material.Neon
			)
			Util.pointLight(fixture, wrong and C(150, 30, 30) or C(255, 230, 190), 44, wrong and 0.5 or 1.1)
			if wrong then
				fixture:SetAttribute("Flicker", true)
			end
		end
	end

	-- big sign on the left wall
	local sign = scenery(
		model,
		"DepotSign",
		Vector3.new(0.3, 5, 22),
		at(-21.8, 13, -20),
		C(20, 22, 28),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(
		sign,
		Enum.NormalId.Right,
		wrong and "DEP0T 7" or "DEPOT 7",
		wrong and C(200, 40, 40) or C(120, 220, 255),
		nil,
		C(20, 22, 28)
	)
	Util.pointLight(sign, wrong and C(200, 40, 40) or C(120, 220, 255), 20, 0.5)

	-- garage clutter along the right wall
	for i = 1, 3 do
		cylinder(
			model,
			"Tyre",
			3.4,
			1.1,
			at(19, 0.55 + (i - 1) * 1.1, -30) * VERTICAL,
			C(25, 25, 28),
			Enum.Material.Rubber
		)
	end
	for i = 1, 3 do
		cylinder(
			model,
			"Drum",
			2.2,
			3.2,
			at(19.5, 1.6, -22 + i * 2.6) * VERTICAL,
			i == 2 and C(150, 40, 40) or C(60, 90, 140),
			Enum.Material.Metal
		)
	end
	scenery(
		model,
		"Workbench",
		Vector3.new(3, 2.6, 10),
		at(20.2, 1.3, -6),
		C(90, 70, 50),
		Enum.Material.WoodPlanks,
		true
	)
	scenery(
		model,
		"Toolboard",
		Vector3.new(0.3, 4, 10),
		at(21.7, 6, -6),
		C(60, 50, 45),
		Enum.Material.WoodPlanks
	)
	for i = 1, 6 do
		scenery(
			model,
			"Tool",
			Vector3.new(0.2, rng:NextNumber(1, 2.4), 0.3),
			at(21.5, 6, -10 + i * 1.5),
			C(160, 160, 170),
			Enum.Material.Metal
		)
	end
	local vending = scenery(
		model,
		"Vending",
		Vector3.new(2.6, 6.2, 3),
		at(20.5, 3.1, 12),
		C(40, 60, 120),
		Enum.Material.SmoothPlastic,
		true
	)
	local vendPanel = scenery(
		model,
		"VendingPanel",
		Vector3.new(0.1, 4.6, 2.2),
		at(19.15, 3.6, 12),
		C(120, 200, 255),
		Enum.Material.Neon
	)
	Util.pointLight(vendPanel, C(120, 200, 255), 10, 0.5)
	Util.surfaceText(vending, Enum.NormalId.Left, "COLD\nDRINKS", C(255, 255, 255), 24)
	-- office in the far right corner
	scenery(model, "Office", Vector3.new(8, 8, 12), at(18, 4, 34), wallColor, Enum.Material.Concrete, true)
	local officeWin = scenery(
		model,
		"OfficeWindow",
		Vector3.new(0.2, 3, 8),
		at(13.9, 4.8, 34),
		wrong and C(120, 20, 20) or C(255, 220, 160),
		Enum.Material.Neon
	)
	Util.pointLight(officeWin, wrong and C(120, 20, 20) or C(255, 220, 160), 16, 0.6)
	local officeSign = scenery(
		model,
		"OfficeSign",
		Vector3.new(0.2, 1, 5),
		at(13.85, 7.2, 34),
		C(20, 22, 28),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(
		officeSign,
		Enum.NormalId.Left,
		wrong and "D1SPATCH" or "DISPATCH",
		C(230, 230, 230),
		22,
		C(20, 22, 28)
	)

	if wrong then
		-- someone is standing at the far end, wearing your uniform
		local rig = RigBuilder.build(Encounters.ById.lookalike.rig, at(-8, 0.2, 38), { parent = model })
		rig.Name = "Someone"
		return
	end

	-- interactive furniture along the left wall (the renderer attaches prompts by name)
	local rulesText = "No rules posted."
	if context and context.rules then
		rulesText = table.concat(context.rules, "\n\n")
	end
	local nightText = context and context.night and ("NIGHT " .. tostring(context.night)) or "TONIGHT"
	board(
		model,
		"RulesBoard",
		Vector3.new(7, 5, 0.3),
		at(-21.6, 7.5, -6) * CFrame.Angles(0, -math.pi / 2, 0),
		nightText .. " · THREE RULES",
		rulesText,
		C(30, 34, 44)
	)
	board(
		model,
		"RosterBoard",
		Vector3.new(5, 3.5, 0.3),
		at(-21.6, 6.5, 4) * CFrame.Angles(0, -math.pi / 2, 0),
		"ROSTER",
		"Driver · Conductor\nNavigator · Mechanic",
		C(48, 36, 30)
	)
	scenery(
		model,
		"Locker",
		Vector3.new(1.4, 7, 3.2),
		at(-21.2, 3.5, 12),
		C(70, 90, 110),
		Enum.Material.Metal,
		true
	)
	scenery(
		model,
		"LockerSeam",
		Vector3.new(0.1, 6.6, 0.08),
		at(-20.45, 3.5, 12),
		C(30, 30, 35),
		Enum.Material.Metal
	)
	scenery(
		model,
		"LockerVentA",
		Vector3.new(0.1, 0.6, 1.2),
		at(-20.45, 6.2, 11.2),
		C(30, 30, 35),
		Enum.Material.Metal
	)
	scenery(
		model,
		"LockerVentB",
		Vector3.new(0.1, 0.6, 1.2),
		at(-20.45, 6.2, 12.8),
		C(30, 30, 35),
		Enum.Material.Metal
	)
	local paintCan = cylinder(
		model,
		"PaintCan",
		1.6,
		2,
		at(-19.5, 1, 20) * VERTICAL,
		C(200, 200, 205),
		Enum.Material.Metal
	)
	paintCan.CanCollide = true
	scenery(
		model,
		"PaintDrip",
		Vector3.new(1.0, 0.05, 1.4),
		at(-19.2, 0.03, 20.6),
		C(38, 62, 110),
		Enum.Material.SmoothPlastic
	)
	scenery(
		model,
		"Brush",
		Vector3.new(0.25, 0.25, 1.8),
		at(-18.6, 0.15, 19.4) * CFrame.Angles(0, 0.6, 0),
		C(120, 80, 50),
		Enum.Material.Wood
	)

	-- decoration slots
	local slots = Instance.new("Folder")
	slots.Name = "Slots"
	slots.Parent = model
	local layout = context and context.depot and context.depot.layout or {}
	for _, slot in ipairs(Decorations.Slots) do
		local marker = Util.part({
			Name = "Slot_" .. tostring(slot.id),
			Size = Vector3.new(4, 0.1, 4),
			Position = slot.position + Vector3.new(0, 0.06, 0),
			Color = C(150, 150, 160),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.6,
			CanCollide = false,
			Parent = slots,
		})
		marker:SetAttribute("SlotId", slot.id)
		local decorId = layout[tostring(slot.id)]
		local decor = decorId and Decorations.ById[decorId]
		if decor then
			marker.Transparency = 1
			local holder = Instance.new("Model")
			holder.Name = "Decor_" .. decorId
			holder.Parent = slots
			local cf = CFrame.new(slot.position) * CFrame.Angles(0, slot.yaw, 0)
			decor.build(
				holder,
				cf,
				{ souvenirs = context and context.depot and context.depot.souvenirs or {} }
			)
		end
	end
end

-- Kinds -------------------------------------------------------------------------------------------

local builders = {}

builders.street = function(model: Model, rng: Random)
	road(model)
	kerbsAndSidewalks(model)
	buildingRow(model, rng, { minFloors = 3, maxFloors = 9, litChance = 0.32, shopChance = 0.55 })
	furniture(model, rng, { trees = 2, cars = 2, litCars = true })
	for _, side in ipairs({ -1, 1 }) do
		streetLamp(model, side, side * L / 4, C(255, 214, 150), 36, 1.1)
	end
end

builders.backstreet = function(model: Model, rng: Random)
	road(model, C(30, 30, 33), false)
	kerbsAndSidewalks(model, C(72, 72, 75))
	buildingRow(
		model,
		rng,
		{ minFloors = 2, maxFloors = 4, litChance = 0.06, shopChance = 0.1, escapeChance = 0.6 }
	)
	furniture(model, rng, { trees = 0, cars = 1 })
	for i = 1, 3 do
		local side = rng:NextInteger(0, 1) == 0 and -1 or 1
		local z = -HALF + i * (L / 4) + rng:NextInteger(-6, 6)
		scenery(
			model,
			"Dumpster",
			Vector3.new(3.2, 2.6, 5.5),
			at(side * (KERB + 2.2), 1.5, z),
			C(40, 70, 50),
			Enum.Material.Metal,
			true
		)
		scenery(
			model,
			"DumpsterLid",
			Vector3.new(3.4, 0.3, 5.7),
			at(side * (KERB + 2.2), 2.9, z) * CFrame.Angles(0, 0, side * 0.15),
			C(30, 55, 40),
			Enum.Material.Metal
		)
		scenery(
			model,
			"Bags",
			Vector3.new(1.6, 1.2, 1.6),
			at(side * (KERB + 2.2), 0.8, z + 3.8),
			C(25, 25, 28),
			Enum.Material.SmoothPlastic
		)
	end
	-- one buzzing wall lamp
	local lamp = scenery(
		model,
		"WallLamp",
		Vector3.new(0.6, 0.4, 0.6),
		at(FACADE - 0.8, 8, rng:NextNumber(-20, 20)),
		C(200, 255, 200),
		Enum.Material.Neon
	)
	Util.pointLight(lamp, C(180, 255, 190), 20, 0.7)
	lamp:SetAttribute("Flicker", true)
end

builders.stop = function(model: Model, rng: Random, segment, context)
	road(model)
	kerbsAndSidewalks(model)
	buildingRow(model, rng, { minFloors = 3, maxFloors = 8, litChance = 0.32, shopChance = 0.6 })
	furniture(model, rng, { trees = 1, cars = 1, litCars = true })
	for _, side in ipairs({ -1, 1 }) do
		streetLamp(model, side, side * L / 4, C(255, 214, 150), 36, 1.1)
	end
	crossing(model, -12)
	shelter(model, segment.name or "STOP")
	waitingPassenger(model, segment.encounterId, context, segment)
end

builders.tunnel = function(model: Model, rng: Random)
	road(model, C(30, 30, 32))
	for _, side in ipairs({ -1, 1 }) do
		scenery(
			model,
			"TunnelWall",
			Vector3.new(2, 16, L),
			at(side * (KERB + 1), 8, 0),
			C(58, 55, 52),
			Enum.Material.Concrete,
			true
		)
		scenery(
			model,
			"TileBand",
			Vector3.new(0.2, 2.4, L),
			at(side * (KERB - 0.05), 3.2, 0),
			C(200, 200, 190),
			Enum.Material.SmoothPlastic
		)
		scenery(
			model,
			"Soot",
			Vector3.new(0.15, 4, L),
			at(side * (KERB - 0.05), 13, 0),
			C(30, 28, 26),
			Enum.Material.Concrete
		)
		for _, y in ipairs({ 11.5, 12.4 }) do
			cylinder(
				model,
				"Pipe",
				0.5,
				L,
				at(side * (KERB - 0.5), y, 0) * ALONG_Z,
				C(90, 80, 70),
				Enum.Material.Metal
			)
		end
		scenery(
			model,
			"CableTray",
			Vector3.new(0.6, 0.2, L),
			at(side * (KERB - 0.5), 13.4, 0),
			C(60, 60, 62),
			Enum.Material.Metal
		)
	end
	scenery(
		model,
		"TunnelCeiling",
		Vector3.new(ROAD_W + 4, 2, L),
		at(0, 17, 0),
		C(45, 42, 40),
		Enum.Material.Concrete,
		true
	)
	for i = -1, 1 do
		local z = i * (L / 3)
		scenery(
			model,
			"LampBox",
			Vector3.new(3, 0.6, 1.2),
			at(0, 15.7, z),
			C(40, 40, 45),
			Enum.Material.Metal
		)
		local fixture = scenery(
			model,
			"TunnelLamp",
			Vector3.new(2.4, 0.2, 0.8),
			at(0, 15.35, z),
			C(255, 150, 60),
			Enum.Material.Neon
		)
		Util.pointLight(fixture, C(255, 140, 60), 22, 0.45)
		if rng:NextNumber() < 0.25 then
			fixture:SetAttribute("Flicker", true)
		end
	end
	local exit = scenery(
		model,
		"ExitSign",
		Vector3.new(0.2, 1.2, 3),
		at(-(KERB - 0.1), 9, HALF / 2),
		C(20, 80, 40),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(exit, Enum.NormalId.Right, "EXIT  →", C(120, 255, 140), 30, C(20, 80, 40))
	Util.pointLight(exit, C(120, 255, 140), 8, 0.5)
	local km = scenery(
		model,
		"Marker",
		Vector3.new(0.15, 0.8, 1.2),
		at(KERB - 0.1, 6, -HALF / 2),
		C(240, 240, 240),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(
		km,
		Enum.NormalId.Left,
		tostring(rng:NextInteger(100, 999)),
		C(20, 20, 20),
		24,
		C(240, 240, 240)
	)
end

builders.junction = function(model: Model, rng: Random, segment)
	road(model)
	kerbsAndSidewalks(model)
	buildingRow(model, rng, { minFloors = 3, maxFloors = 7, litChance = 0.3, shopChance = 0.5 })
	furniture(model, rng, { trees = 1, cars = 1 })
	local j = segment.junction
	local leftLabel = j and j.left.label or "LEFT"
	local rightLabel = j and j.right.label or "RIGHT"
	local gz = -HALF + 14
	for _, side in ipairs({ -1, 1 }) do
		scenery(
			model,
			"GantryPost",
			Vector3.new(0.8, 13.5, 0.8),
			at(side * (KERB + 0.6), 6.75, gz),
			C(60, 62, 70),
			Enum.Material.Metal,
			true
		)
	end
	scenery(
		model,
		"GantryBeam",
		Vector3.new(ROAD_W + 2, 1.2, 0.8),
		at(0, 13.4, gz),
		C(60, 62, 70),
		Enum.Material.Metal
	)
	scenery(
		model,
		"GantryTruss",
		Vector3.new(ROAD_W + 2, 0.4, 0.4),
		at(0, 12.4, gz),
		C(60, 62, 70),
		Enum.Material.Metal
	)
	local leftSign = scenery(
		model,
		"SignLeft",
		Vector3.new(10, 3.2, 0.3),
		at(-7, 10.4, gz),
		C(20, 70, 40),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(leftSign, Enum.NormalId.Front, "<  " .. leftLabel, C(255, 255, 255), 34, C(20, 70, 40))
	local rightSign = scenery(
		model,
		"SignRight",
		Vector3.new(10, 3.2, 0.3),
		at(7, 10.4, gz),
		C(20, 70, 40),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(rightSign, Enum.NormalId.Front, rightLabel .. "  >", C(255, 255, 255), 34, C(20, 70, 40))
	local signLight = scenery(
		model,
		"SignLight",
		Vector3.new(ROAD_W - 4, 0.2, 0.6),
		at(0, 12.2, gz - 0.6),
		C(255, 255, 240),
		Enum.Material.Neon
	)
	Util.pointLight(signLight, C(255, 255, 255), 14, 0.7)
	-- traffic light on the left kerb
	scenery(
		model,
		"TLPole",
		Vector3.new(0.4, 9, 0.4),
		at(-(KERB + 1), 4.5, gz + 12),
		C(45, 45, 50),
		Enum.Material.Metal
	)
	scenery(
		model,
		"TLBox",
		Vector3.new(1.2, 3.4, 1.0),
		at(-(KERB + 1), 8.4, gz + 12),
		C(30, 30, 34),
		Enum.Material.Metal
	)
	for i, color in ipairs({ C(255, 40, 40), C(255, 170, 40), C(60, 220, 80) }) do
		local lit = i == 3
		local lamp = scenery(
			model,
			"TLLamp" .. i,
			Vector3.new(0.7, 0.7, 0.2),
			at(-(KERB + 1), 9.5 - i * 1.0, gz + 11.4),
			lit and color or color:Lerp(C(0, 0, 0), 0.7),
			lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
		)
		if lit then
			Util.pointLight(lamp, color, 10, 0.6)
		end
	end
	-- exit slabs to suggest the fork
	for _, side in ipairs({ -1, 1 }) do
		scenery(
			model,
			"Exit",
			Vector3.new(12, 0.9, 40),
			at(side * 18, -0.55, 25) * CFrame.Angles(0, -side * 0.35, 0),
			C(40, 40, 44),
			Enum.Material.Asphalt
		)
	end
end

builders.route0 = function(model: Model, rng: Random)
	road(model, C(24, 24, 28), false)
	scenery(
		model,
		"Waste",
		Vector3.new(180, 1, L),
		at(0, -0.55, 0),
		C(28, 26, 30),
		Enum.Material.Ground,
		true
	)
	-- broken slabs
	for _ = 1, 3 do
		local slab = scenery(
			model,
			"Slab",
			Vector3.new(rng:NextNumber(4, 9), 0.3, rng:NextNumber(4, 9)),
			at(rng:NextNumber(-KERB + 4, KERB - 4), 0.05, rng:NextNumber(-HALF + 6, HALF - 6))
				* CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.05, 0.05)),
			C(35, 35, 40),
			Enum.Material.Concrete
		)
		slab.CanCollide = false
	end
	for _, side in ipairs({ -1, 1 }) do
		streetLamp(model, side, side * L / 4, C(255, 40, 40), 30, 0.9, true)
		for _ = 1, rng:NextInteger(1, 2) do
			tree(model, side * (KERB + rng:NextNumber(4, 12)), rng:NextNumber(-HALF + 6, HALF - 6), rng, true)
		end
		-- dead silhouettes far back
		for i = 1, 3 do
			local h = rng:NextInteger(40, 90)
			scenery(
				model,
				"Silhouette",
				Vector3.new(rng:NextInteger(14, 24), h, rng:NextInteger(18, 30)),
				at(side * rng:NextInteger(50, 75), h / 2 - 1, -HALF + i * (L / 3) + rng:NextInteger(-10, 10)),
				C(10, 8, 10),
				Enum.Material.Concrete
			)
			for _ = 1, rng:NextInteger(0, 2) do
				scenery(
					model,
					"RedWindow",
					Vector3.new(0.3, 2, 2),
					at(
						side * (rng:NextInteger(50, 75) - side * 8),
						rng:NextNumber(10, h - 5),
						-HALF + i * (L / 3) + rng:NextInteger(-8, 8)
					),
					C(200, 30, 30),
					Enum.Material.Neon
				)
			end
		end
	end
	if rng:NextNumber() < 0.6 then
		car(
			model,
			rng:NextInteger(0, 1) == 0 and -(KERB - 3) or (KERB - 3),
			rng:NextNumber(-HALF + 10, HALF - 10),
			1,
			C(45, 45, 48),
			false
		)
	end
	if rng:NextNumber() < 0.7 then
		local sign = scenery(
			model,
			"NoService",
			Vector3.new(6, 2, 0.3),
			at(-(KERB + 3), 4, rng:NextInteger(-30, 30)),
			C(20, 20, 20),
			Enum.Material.SmoothPlastic
		)
		Util.surfaceText(sign, Enum.NormalId.Front, "NO SERVICE", C(200, 40, 40), 30, C(20, 20, 20))
		scenery(
			model,
			"NoServicePost",
			Vector3.new(0.3, 3, 0.3),
			at(-(KERB + 3), 1.5, rng:NextInteger(-30, 30)),
			C(40, 40, 40),
			Enum.Material.Metal
		)
	end
end

builders.route0_stop = function(model: Model, rng: Random, segment, context)
	builders.route0(model, rng)
	shelter(model, "ROUTE 0", C(200, 30, 30), false)
	waitingPassenger(model, segment.encounterId, context, segment)
end

builders.depot = function(model: Model, rng: Random, _segment, context)
	depotHall(model, false, rng, context)
end

builders.depot_wrong = function(model: Model, rng: Random, _segment, context)
	depotHall(model, true, rng, context)
end

function WorldBuilder.build(segment, context: BuildContext?): Model
	local model = newModel(string.format("Seg_%d_%s", segment.id, segment.kind))
	local rng = Random.new(segment.seed)
	local builder = builders[segment.kind] or builders.street
	builder(model, rng, segment, context)
	model:SetAttribute("SegmentId", segment.id)
	model:SetAttribute("Kind", segment.kind)
	if segment.echo then
		model:SetAttribute("Echo", true)
	end
	return model
end

return WorldBuilder
