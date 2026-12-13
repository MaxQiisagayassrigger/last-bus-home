--[[
	BusBuilder (server)
	Builds the one bus of the first version out of anchored parts at the world origin and returns
	a handle with everything the gameplay modules need to poke: seat, doors, switches, lights,
	prompts and seat positions. The bus never moves; the world does.

	Every dimension derives from Config.BUS_* so the bus can be resized in one place.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Util = require(Shared.Util)
local Config = require(Shared.Config)
local Liveries = require(Shared.Liveries)

local C = Color3.fromRGB

local BusBuilder = {}

export type Bus = {
	model: Model,
	driverSeat: VehicleSeat,
	door: Model,
	spawn: SpawnLocation,
	prompts: { [string]: ProximityPrompt },
	parts: { [string]: BasePart },
	seatCFrames: { CFrame },
	crewSpots: { [string]: CFrame },
	interiorLights: { { part: BasePart, light: PointLight } },
	headlights: { { part: BasePart, light: SpotLight } },
	doorOpen: boolean,
	lightsOn: boolean,
	headlightsOn: boolean,
	powerOn: boolean,
	setDoor: (boolean) -> (),
	setLights: (boolean) -> (),
	setPower: (boolean) -> (),
	setHeadlights: (boolean) -> (),
	setPaint: (string) -> (),
	setDashboard: (string) -> (),
	flicker: (number) -> (),
	freeSeat: ({ [number]: boolean }) -> number?,
	doorOutside: () -> CFrame,
	doorInside: () -> CFrame,
	isInside: (Vector3) -> boolean,
	setRules: ({ string }) -> (),
}

local function prompt(
	parent: BasePart,
	action: string,
	object: string,
	key: Enum.KeyCode?,
	hold: number?
): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.KeyboardKeyCode = key or Enum.KeyCode.E
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Default
	p.Parent = parent
	return p
end

local DARK = C(28, 28, 32)
local CHROME = C(190, 195, 205)
local SEAT_A = C(58, 82, 130)
local SEAT_B = C(46, 110, 120)

function BusBuilder.build(): Bus
	local model = Instance.new("Model")
	model.Name = "Bus"

	local parts: { [string]: BasePart } = {}
	local paintBody: { BasePart } = {}
	local paintTrim: { BasePart } = {}

	local function make(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: Enum.Material?,
		extra: { [string]: any }?
	): Part
		local p = Util.part({
			Name = name,
			Size = size,
			CFrame = cf,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Parent = model,
		})
		if extra then
			for k, v in pairs(extra) do
				(p :: any)[k] = v
			end
		end
		parts[name] = p
		return p
	end

	local function body(name: string, size: Vector3, cf: CFrame): Part
		local p = make(name, size, cf, C(38, 62, 110), Enum.Material.SmoothPlastic)
		table.insert(paintBody, p)
		return p
	end

	local function trim(name: string, size: Vector3, cf: CFrame): Part
		local p = make(name, size, cf, C(215, 220, 230), Enum.Material.Metal)
		table.insert(paintTrim, p)
		return p
	end

	local function glass(name: string, size: Vector3, cf: CFrame, transparency: number?): Part
		return make(name, size, cf, C(150, 185, 210), Enum.Material.Glass, {
			Transparency = transparency or 0.55,
			Reflectance = 0.08,
		})
	end

	local function detail(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: Enum.Material?
	): Part
		return make(name, size, cf, color, material, { CanQuery = false, CanCollide = false })
	end

	-- Dimensions --------------------------------------------------------------------------------
	local L = Config.BUS_LENGTH
	local W = Config.BUS_WIDTH
	local halfL = L / 2
	local halfW = W / 2
	local floorY = Config.BUS_FLOOR_Y
	local roofY = Config.BUS_HEIGHT -- underside of the roof
	local skirtH = 3.5
	local skirtY = floorY + skirtH / 2
	local glassH = roofY - floorY - skirtH
	local glassY = floorY + skirtH + glassH / 2
	local wallH = roofY - floorY
	local wallY = floorY + wallH / 2
	local doorZ = Config.DOOR_Z
	local doorHalf = Config.DOOR_WIDTH / 2
	local switchY = floorY + 3

	-- Floor and shell ------------------------------------------------------------------------------
	make("Floor", Vector3.new(W, 1, L), CFrame.new(0, floorY - 0.5, 0), C(52, 50, 48), Enum.Material.Fabric)
	detail(
		"AisleStripe",
		Vector3.new(2.6, 0.04, L - 12),
		CFrame.new(0, floorY + 0.02, -3),
		C(200, 170, 60),
		Enum.Material.SmoothPlastic
	)
	detail(
		"Ceiling",
		Vector3.new(W - 0.6, 0.15, L - 0.6),
		CFrame.new(0, roofY - 0.1, 0),
		C(215, 215, 220),
		Enum.Material.SmoothPlastic
	)
	make(
		"Underbody",
		Vector3.new(W - 1, 0.8, L - 2),
		CFrame.new(0, floorY - 1.3, 0),
		DARK,
		Enum.Material.Metal
	)

	body("SkirtLeft", Vector3.new(0.4, skirtH, L), CFrame.new(-halfW, skirtY, 0))
	glass("GlassLeft", Vector3.new(0.3, glassH, L), CFrame.new(-halfW, glassY, 0))
	local lenA = (doorZ - doorHalf) + halfL
	local centreA = (-halfL + doorZ - doorHalf) / 2
	body("SkirtRightA", Vector3.new(0.4, skirtH, lenA), CFrame.new(halfW, skirtY, centreA))
	glass("GlassRightA", Vector3.new(0.3, glassH, lenA), CFrame.new(halfW, glassY, centreA))
	local lenB = halfL - (doorZ + doorHalf)
	if lenB > 0.1 then
		local centreB = (doorZ + doorHalf + halfL) / 2
		body("SkirtRightB", Vector3.new(0.4, skirtH, lenB), CFrame.new(halfW, skirtY, centreB))
		glass("GlassRightB", Vector3.new(0.3, glassH, lenB), CFrame.new(halfW, glassY, centreB))
	end
	-- a chrome rub-rail where the paint meets the glass
	trim("RubRailL", Vector3.new(0.5, 0.25, L), CFrame.new(-halfW, floorY + skirtH, 0))
	trim("RubRailRA", Vector3.new(0.5, 0.25, lenA), CFrame.new(halfW, floorY + skirtH, centreA))

	trim("Roof", Vector3.new(W + 0.6, 0.5, L + 0.6), CFrame.new(0, roofY + 0.25, 0))
	detail(
		"RoofRimL",
		Vector3.new(0.5, 0.5, L + 0.6),
		CFrame.new(-halfW - 0.05, roofY + 0.7, 0),
		DARK,
		Enum.Material.Metal
	)
	detail(
		"RoofRimR",
		Vector3.new(0.5, 0.5, L + 0.6),
		CFrame.new(halfW + 0.05, roofY + 0.7, 0),
		DARK,
		Enum.Material.Metal
	)
	detail(
		"RoofAC",
		Vector3.new(5, 1.1, 8),
		CFrame.new(0, roofY + 1.05, -6),
		C(120, 122, 128),
		Enum.Material.Metal
	)
	detail(
		"RoofACVent",
		Vector3.new(4.2, 0.2, 3),
		CFrame.new(0, roofY + 1.7, -6),
		DARK,
		Enum.Material.DiamondPlate
	)
	detail(
		"RoofHatch",
		Vector3.new(2.2, 0.25, 2.2),
		CFrame.new(0, roofY + 0.62, 10),
		C(160, 162, 168),
		Enum.Material.Metal
	)

	-- Pillars between window panes; door frames either side of the door gap
	local pillarZs = {}
	for z = -halfL, halfL - 0.01, 8 do
		table.insert(pillarZs, z)
	end
	table.insert(pillarZs, halfL)
	for i, z in ipairs(pillarZs) do
		trim("PillarL" .. tostring(i), Vector3.new(0.5, wallH, 0.5), CFrame.new(-halfW, wallY, z))
		if math.abs(z - doorZ) > doorHalf + 0.8 then
			trim("PillarR" .. tostring(i), Vector3.new(0.5, wallH, 0.5), CFrame.new(halfW, wallY, z))
		end
	end
	trim("DoorFrameA", Vector3.new(0.6, wallH, 0.5), CFrame.new(halfW, wallY, doorZ - doorHalf))
	trim("DoorFrameB", Vector3.new(0.6, wallH, 0.5), CFrame.new(halfW, wallY, doorZ + doorHalf))
	trim("DoorHeader", Vector3.new(0.6, 0.6, Config.DOOR_WIDTH), CFrame.new(halfW, roofY - 0.3, doorZ))

	-- Front ----------------------------------------------------------------------------------------
	body("FrontLower", Vector3.new(W, skirtH, 0.4), CFrame.new(0, skirtY, halfL))
	glass(
		"WindshieldL",
		Vector3.new(halfW - 0.2, glassH, 0.4),
		CFrame.new(-halfW / 2 - 0.1, glassY, halfL),
		0.45
	)
	glass(
		"WindshieldR",
		Vector3.new(halfW - 0.2, glassH, 0.4),
		CFrame.new(halfW / 2 + 0.1, glassY, halfL),
		0.45
	)
	trim("WindshieldPillar", Vector3.new(0.4, glassH, 0.5), CFrame.new(0, glassY, halfL))
	trim("Bumper", Vector3.new(W + 0.4, 0.7, 0.7), CFrame.new(0, floorY + 0.35, halfL + 0.25))
	for i = 1, 3 do
		detail(
			"Grille" .. i,
			Vector3.new(W - 6, 0.25, 0.2),
			CFrame.new(0, floorY + 1.4 + i * 0.5, halfL + 0.3),
			DARK,
			Enum.Material.Metal
		)
	end
	local destSign = make(
		"DestinationSign",
		Vector3.new(W - 4, 1.1, 0.5),
		CFrame.new(0, roofY - 0.65, halfL + 0.05),
		C(12, 12, 14),
		Enum.Material.SmoothPlastic
	)
	local destLabel = Util.surfaceText(
		destSign,
		Enum.NormalId.Back,
		"12   LAST BUS HOME",
		C(255, 170, 40),
		40,
		C(12, 12, 14)
	)
	destLabel.Font = Enum.Font.Code
	Util.pointLight(destSign, C(255, 170, 40), 6, 0.4)
	for _, x in ipairs({ -1.8, 1.8 }) do
		detail(
			"Wiper" .. tostring(x),
			Vector3.new(0.12, 2.8, 0.12),
			CFrame.new(x * 1.6, glassY - 0.6, halfL + 0.25) * CFrame.Angles(0, 0, x * 0.35),
			DARK,
			Enum.Material.Metal
		)
	end
	-- mirrors
	for _, side in ipairs({ -1, 1 }) do
		detail(
			"MirrorArm" .. tostring(side),
			Vector3.new(1.8, 0.2, 0.2),
			CFrame.new(side * (halfW + 0.9), floorY + 5.6, halfL - 0.6),
			DARK,
			Enum.Material.Metal
		)
		detail(
			"MirrorPane" .. tostring(side),
			Vector3.new(0.15, 1.6, 0.9),
			CFrame.new(side * (halfW + 1.75), floorY + 5.6, halfL - 0.6),
			C(40, 40, 45),
			Enum.Material.Metal
		)
		local face = detail(
			"MirrorGlass" .. tostring(side),
			Vector3.new(0.05, 1.4, 0.7),
			CFrame.new(side * (halfW + 1.75) - side * 0.1, floorY + 5.6, halfL - 0.6),
			C(210, 215, 225),
			Enum.Material.Glass
		)
		face.Reflectance = 0.9
	end
	local sideSign = make(
		"SideSign",
		Vector3.new(0.2, 1.2, 2.6),
		CFrame.new(halfW + 0.15, floorY + 4.2, halfL - 3.2),
		C(12, 12, 14),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(sideSign, Enum.NormalId.Right, "12", C(255, 170, 40), 40, C(12, 12, 14))

	-- Rear -----------------------------------------------------------------------------------------
	body("Rear", Vector3.new(W, wallH, 0.4), CFrame.new(0, wallY, -halfL))
	glass("RearWindow", Vector3.new(W - 4, 2.4, 0.3), CFrame.new(0, roofY - 1.7, -halfL - 0.05))
	trim("RearBumper", Vector3.new(W + 0.4, 0.7, 0.7), CFrame.new(0, floorY + 0.35, -halfL - 0.25))
	for i = 1, 3 do
		detail(
			"RearGrille" .. i,
			Vector3.new(W - 6, 0.25, 0.2),
			CFrame.new(0, floorY + 1.6 + i * 0.5, -halfL - 0.3),
			DARK,
			Enum.Material.Metal
		)
	end
	local rearSign = make(
		"RearSign",
		Vector3.new(3, 0.9, 0.3),
		CFrame.new(0, roofY - 0.6, -halfL - 0.15),
		C(12, 12, 14),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(rearSign, Enum.NormalId.Front, "12", C(255, 170, 40), 40, C(12, 12, 14))

	-- Wheels: front axle ahead of the door, twin axles at the back ---------------------------------
	local axles = { halfL - 2.5, -(halfL - 8), -(halfL - 13) }
	for _, x in ipairs({ -halfW - 0.3, halfW + 0.3 }) do
		for _, z in ipairs(axles) do
			local tyre = Util.part({
				Name = "Wheel",
				Size = Vector3.new(1.4, 3.5, 3.5),
				Shape = Enum.PartType.Cylinder,
				CFrame = CFrame.new(x, 1.75, z),
				Color = C(22, 22, 25),
				Material = Enum.Material.Rubber,
				CanQuery = false,
				Parent = model,
			})
			local hub = Util.part({
				Name = "Hub",
				Size = Vector3.new(1.5, 1.8, 1.8),
				Shape = Enum.PartType.Cylinder,
				CFrame = CFrame.new(x, 1.75, z),
				Color = CHROME,
				Material = Enum.Material.Metal,
				CanQuery = false,
				Parent = model,
			})
			hub.CanCollide = false
			tyre.CanCollide = false
			-- wheel arch cut into the skirt
			detail(
				"Arch",
				Vector3.new(0.35, 2.4, 5.4),
				CFrame.new(math.sign(x) * (halfW + 0.05), floorY + 1.2, z),
				DARK,
				Enum.Material.Metal
			)
		end
	end

	-- Door: two folding leaves ---------------------------------------------------------------------
	local leaves = {}
	local doorModel: Model? = nil
	for i, dir in ipairs({ -1, 1 }) do
		local leaf = Instance.new("Model")
		leaf.Name = "Door" .. (i == 1 and "A" or "B")
		leaf.Parent = model
		local zc = doorZ + dir * doorHalf / 2
		local lower = Util.part({
			Name = "DoorLower",
			Size = Vector3.new(0.35, skirtH, doorHalf),
			CFrame = CFrame.new(halfW, skirtY, zc),
			Color = C(38, 62, 110),
			Parent = leaf,
		})
		Util.part({
			Name = "DoorUpper",
			Size = Vector3.new(0.3, glassH - 0.6, doorHalf - 0.3),
			CFrame = CFrame.new(halfW, glassY - 0.3, zc),
			Color = C(150, 185, 210),
			Material = Enum.Material.Glass,
			Transparency = 0.5,
			Parent = leaf,
		})
		Util.part({
			Name = "DoorHandle",
			Size = Vector3.new(0.2, 1.2, 0.15),
			CFrame = CFrame.new(halfW + 0.25, floorY + 3.2, zc - dir * (doorHalf / 2 - 0.35)),
			Color = CHROME,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CanQuery = false,
			Parent = leaf,
		})
		table.insert(paintBody, lower)
		leaf.PrimaryPart = lower
		local closed = leaf:GetPivot()
		table.insert(
			leaves,
			{ model = leaf, closed = closed, open = closed * CFrame.new(0.7, 0, dir * (doorHalf + 0.3)) }
		)
		doorModel = doorModel or leaf
	end
	-- step down at the door
	detail(
		"DoorStep",
		Vector3.new(1.2, 0.6, Config.DOOR_WIDTH),
		CFrame.new(halfW - 0.6, floorY - 0.7, doorZ),
		DARK,
		Enum.Material.DiamondPlate
	)

	-- Cab --------------------------------------------------------------------------------------------
	local driverX = -(halfW - 2.2)
	local dashZ = halfL - 1.5
	local dash = make(
		"Dashboard",
		Vector3.new(halfW + 1.5, 1.3, 1.8),
		CFrame.new(-halfW / 2 + 0.75, floorY + 1.15, dashZ),
		C(30, 30, 34),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(dash, Enum.NormalId.Top, "ROUTE 12 · LAST BUS", C(120, 220, 255), 16)
	local cluster = make(
		"Cluster",
		Vector3.new(2.6, 1.1, 0.25),
		CFrame.new(driverX, floorY + 2.3, dashZ - 0.8) * CFrame.Angles(-0.35, 0, 0),
		C(14, 14, 18),
		Enum.Material.SmoothPlastic
	)
	local clusterLabel = Util.surfaceText(
		cluster,
		Enum.NormalId.Front,
		"12:00 AM\n0 st/s",
		C(120, 255, 160),
		22,
		C(14, 14, 18)
	)
	clusterLabel.Font = Enum.Font.Code
	Util.pointLight(cluster, C(120, 255, 160), 4, 0.3)
	local wheel = make(
		"SteeringWheel",
		Vector3.new(0.3, 1.8, 1.8),
		CFrame.new(driverX, floorY + 2.5, dashZ - 1.1) * CFrame.Angles(0.3, math.pi / 2, 0),
		C(20, 20, 22),
		Enum.Material.SmoothPlastic
	)
	wheel.Shape = Enum.PartType.Cylinder
	wheel.CanQuery = false
	detail(
		"WheelColumn",
		Vector3.new(0.3, 1.6, 0.3),
		CFrame.new(driverX, floorY + 1.7, dashZ - 0.6) * CFrame.Angles(0.4, 0, 0),
		DARK,
		Enum.Material.Metal
	)

	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Anchored = true
	seat.Size = Vector3.new(2.2, 0.6, 2.2)
	seat.CFrame = CFrame.new(driverX, floorY + 0.9, halfL - 4.2) * CFrame.Angles(0, math.pi, 0)
	seat.Color = C(90, 40, 40)
	seat.Material = Enum.Material.Fabric
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false
	seat.Parent = model
	make(
		"DriverBack",
		Vector3.new(2.2, 2.4, 0.4),
		CFrame.new(driverX, floorY + 2.3, halfL - 5.4),
		C(90, 40, 40),
		Enum.Material.Fabric
	)
	detail(
		"DriverPedestal",
		Vector3.new(1.4, 0.6, 1.4),
		CFrame.new(driverX, floorY + 0.3, halfL - 4.2),
		DARK,
		Enum.Material.Metal
	)
	-- glass partition behind the driver
	local partition = glass(
		"Partition",
		Vector3.new(halfW - 1.4, wallH - 2.6, 0.2),
		CFrame.new(-(halfW + 1.0) / 2 - 0.2, floorY + 2.6 + (wallH - 2.6) / 2, halfL - 6.6),
		0.7
	)
	partition.CanCollide = false

	local radio = make(
		"Radio",
		Vector3.new(1.4, 0.6, 0.8),
		CFrame.new(driverX + 2.8, floorY + 2.1, dashZ),
		C(50, 50, 55),
		Enum.Material.Metal
	)
	local radioLed = detail(
		"RadioLed",
		Vector3.new(0.3, 0.15, 0.1),
		CFrame.new(driverX + 2.8, floorY + 2.2, dashZ - 0.45),
		C(60, 220, 90),
		Enum.Material.Neon
	)
	Util.pointLight(radioLed, C(60, 220, 90), 3, 0.4)
	Util.surfaceText(radio, Enum.NormalId.Top, "RADIO", C(200, 200, 200), 18)
	detail(
		"RadioMic",
		Vector3.new(0.4, 0.6, 0.3),
		CFrame.new(driverX + 3.7, floorY + 2.1, dashZ - 0.3),
		DARK,
		Enum.Material.SmoothPlastic
	)
	local headlightSwitch = make(
		"HeadlightSwitch",
		Vector3.new(0.6, 0.3, 0.4),
		CFrame.new(-halfW + 0.9, floorY + 1.95, dashZ - 0.3),
		C(230, 200, 90),
		Enum.Material.Neon
	)

	-- Ticket validator by the door
	detail(
		"ValidatorPole",
		Vector3.new(0.25, 2.6, 0.25),
		CFrame.new(halfW - 3.6, floorY + 1.3, doorZ + doorHalf + 1.7),
		CHROME,
		Enum.Material.Metal
	)
	local validator = make(
		"Validator",
		Vector3.new(0.9, 1.3, 0.7),
		CFrame.new(halfW - 3.6, floorY + 2.9, doorZ + doorHalf + 1.7),
		C(230, 200, 60),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(validator, Enum.NormalId.Front, "TAP", C(20, 20, 20), 20)
	detail(
		"ValidatorScreen",
		Vector3.new(0.6, 0.35, 0.05),
		CFrame.new(halfW - 3.6, floorY + 3.3, doorZ + doorHalf + 1.34),
		C(90, 220, 120),
		Enum.Material.Neon
	)

	-- Door and light switches (inside, right wall, either side of the door) -------------------------
	local doorButton = make(
		"DoorButton",
		Vector3.new(0.3, 0.7, 0.7),
		CFrame.new(halfW - 0.35, switchY, doorZ + doorHalf + 1.5),
		C(60, 200, 100),
		Enum.Material.Neon
	)
	local lightSwitch = make(
		"LightSwitch",
		Vector3.new(0.3, 0.7, 0.7),
		CFrame.new(halfW - 0.35, switchY, doorZ - doorHalf - 1.2),
		C(240, 230, 150),
		Enum.Material.Neon
	)

	-- Fuse box and engine hatch ----------------------------------------------------------------------
	local fuseBox = make(
		"FuseBox",
		Vector3.new(0.6, 1.6, 1.2),
		CFrame.new(-halfW + 0.5, switchY, -(halfL - 6)),
		C(110, 110, 115),
		Enum.Material.DiamondPlate
	)
	Util.surfaceText(fuseBox, Enum.NormalId.Right, "FUSES", C(230, 230, 230), 16)
	local engineHatch = make(
		"EngineHatch",
		Vector3.new(3.2, 2, 0.4),
		CFrame.new(0, floorY + 1.5, -halfL + 0.4),
		C(80, 80, 85),
		Enum.Material.DiamondPlate
	)
	Util.surfaceText(engineHatch, Enum.NormalId.Back, "ENGINE", C(230, 230, 230), 20) -- +Z, faces the aisle

	-- Mirror, rules board, map board ------------------------------------------------------------------
	local mirror = make(
		"Mirror",
		Vector3.new(halfW - 1, 1.2, 0.15),
		CFrame.new(-halfW / 2, roofY - 1.3, halfL - 0.4),
		C(200, 205, 215),
		Enum.Material.Glass
	)
	mirror.Reflectance = 0.9
	mirror.CanQuery = false
	local rulesBoard = make(
		"RulesBoard",
		Vector3.new(math.min(4.2, halfW - 1), 2.6, 0.15),
		CFrame.new(halfW / 2, roofY - 2.4, halfL - 0.3),
		C(25, 28, 36),
		Enum.Material.SmoothPlastic
	)
	local rulesLabel = Util.surfaceText(
		rulesBoard,
		Enum.NormalId.Front,
		"TONIGHT'S RULES",
		C(235, 235, 235),
		20,
		C(25, 28, 36)
	)
	rulesLabel.TextXAlignment = Enum.TextXAlignment.Left
	rulesLabel.TextYAlignment = Enum.TextYAlignment.Top
	local mapBoard = make(
		"MapBoard",
		Vector3.new(0.15, 2.6, 5.5),
		CFrame.new(-halfW + 0.25, floorY + 4.4, doorZ - 2),
		C(25, 28, 36),
		Enum.Material.SmoothPlastic
	)
	Util.surfaceText(mapBoard, Enum.NormalId.Right, "ROUTE", C(120, 220, 255), 16)

	-- Handrails and stanchions -----------------------------------------------------------------------
	for _, x in ipairs({ -2.6, 2.6 }) do
		local rail = detail(
			"Handrail" .. tostring(x),
			Vector3.new(L - 14, 0.28, 0.28),
			CFrame.new(x, roofY - 1.0, -4) * CFrame.Angles(0, math.pi / 2, 0),
			CHROME,
			Enum.Material.Metal
		)
		rail.Shape = Enum.PartType.Cylinder
	end
	for _, z in ipairs({ -18, -8, 2, 12 }) do
		for _, x in ipairs({ -2.8, 2.8 }) do
			local pole = detail(
				"Stanchion" .. tostring(x) .. "_" .. tostring(z),
				Vector3.new(0.22, wallH - 0.3, 0.22),
				CFrame.new(x, floorY + (wallH - 0.3) / 2, z),
				CHROME,
				Enum.Material.Metal
			)
			pole.Shape = Enum.PartType.Cylinder
			pole.CFrame = pole.CFrame * CFrame.Angles(0, 0, math.pi / 2)
		end
	end
	for _, z in ipairs({ doorZ - doorHalf - 0.6, doorZ + doorHalf + 0.6 }) do
		local pole = detail(
			"DoorPole" .. tostring(z),
			Vector3.new(0.22, wallH - 0.3, 0.22),
			CFrame.new(halfW - 1.4, floorY + (wallH - 0.3) / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
			CHROME,
			Enum.Material.Metal
		)
		pole.Shape = Enum.PartType.Cylinder
	end

	-- Interior lights: one fixture every 9 studs ---------------------------------------------------
	local interiorLights = {}
	for z = -halfL + 4.5, halfL - 4.49, 9 do
		local fixture = Util.part({
			Name = "CeilingLight",
			Size = Vector3.new(1.8, 0.12, 6),
			CFrame = CFrame.new(0, roofY - 0.28, z),
			Color = C(255, 240, 210),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
		local light = Util.pointLight(fixture, C(255, 235, 200), 18, 1.0)
		table.insert(interiorLights, { part = fixture, light = light })
	end

	-- Headlights & tail lights --------------------------------------------------------------------
	local headlights = {}
	for _, x in ipairs({ -(halfW - 1.8), halfW - 1.8 }) do
		detail(
			"HeadlightHousing" .. tostring(x),
			Vector3.new(2.2, 1.3, 0.4),
			CFrame.new(x, floorY + 1.4, halfL + 0.25),
			DARK,
			Enum.Material.Metal
		)
		local lamp = Util.part({
			Name = "Headlight",
			Size = Vector3.new(1.6, 0.9, 0.3),
			CFrame = CFrame.new(x, floorY + 1.4, halfL + 0.4),
			Color = C(255, 250, 230),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Back -- +Z, forward
		spot.Angle = 70
		spot.Range = 70
		spot.Brightness = 2.5
		spot.Color = C(255, 245, 220)
		spot.Shadows = false
		spot.Parent = lamp
		table.insert(headlights, { part = lamp, light = spot })
		detail(
			"FogLight" .. tostring(x),
			Vector3.new(0.7, 0.4, 0.2),
			CFrame.new(x, floorY + 0.75, halfL + 0.45),
			C(255, 200, 120),
			Enum.Material.Neon
		)
		for i, color in ipairs({ C(220, 30, 30), C(255, 150, 40), C(220, 30, 30) }) do
			local tail = detail(
				"TailLight" .. tostring(x) .. i,
				Vector3.new(1.0, 0.45, 0.3),
				CFrame.new(x, floorY + 0.9 + i * 0.55, -halfL - 0.3),
				color,
				Enum.Material.Neon
			)
			if i == 1 then
				Util.pointLight(tail, C(255, 40, 40), 8, 0.6)
			end
		end
	end

	-- Passenger seats ----------------------------------------------------------------------------------
	local seatCFrames: { CFrame } = {}
	local seatX = halfW - 1.6
	local seatW = 2.1
	local rowIndex = 0
	local function passengerSeat(x: number, z: number)
		rowIndex += 1
		local tag = string.format("%s_%s", x < 0 and "L" or "R", tostring(math.abs(z)))
		local colour = rowIndex % 2 == 0 and SEAT_A or SEAT_B
		make(
			"Seat_" .. tag,
			Vector3.new(seatW, 0.5, 1.9),
			CFrame.new(x, floorY + 0.85, z),
			colour,
			Enum.Material.Fabric
		)
		make(
			"SeatBack_" .. tag,
			Vector3.new(seatW, 2.0, 0.35),
			CFrame.new(x, floorY + 2.05, z - 0.95) * CFrame.Angles(-0.12, 0, 0),
			colour,
			Enum.Material.Fabric
		)
		detail(
			"SeatFrame_" .. tag,
			Vector3.new(seatW - 0.4, 0.6, 1.5),
			CFrame.new(x, floorY + 0.3, z),
			DARK,
			Enum.Material.Metal
		)
		local aisleSide = x < 0 and 1 or -1
		detail(
			"Armrest_" .. tag,
			Vector3.new(0.2, 0.25, 1.4),
			CFrame.new(x + aisleSide * (seatW / 2 + 0.1), floorY + 1.6, z - 0.1),
			DARK,
			Enum.Material.SmoothPlastic
		)
		table.insert(seatCFrames, CFrame.new(x, floorY + 1.1, z) * CFrame.Angles(0, math.pi, 0)) -- faces +Z
	end
	local rearRow = -(halfL - 4)
	for z = rearRow, halfL - 10, 4 do
		passengerSeat(-seatX, z)
	end
	for z = rearRow, doorZ - doorHalf - 4, 4 do
		passengerSeat(seatX, z)
	end

	-- Crew standing spots
	local crewSpots = {
		Conductor = CFrame.new(halfW - 2.2, floorY, doorZ - doorHalf - 1.8) * CFrame.Angles(0, 0, 0), -- by the door, watching the aisle
		Navigator = CFrame.new(-(halfW - 2.0), floorY, doorZ - 2) * CFrame.Angles(0, math.pi / 2, 0), -- facing the map board
		Mechanic = CFrame.new(0, floorY, -(halfL - 2.6)) * CFrame.Angles(0, 0, 0), -- at the back, facing the engine hatch
	}

	-- Spawn -----------------------------------------------------------------------------------------
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(2.4, 0.2, 10)
	spawn.CFrame = CFrame.new(0, floorY + 0.1, -4)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = model

	-- Prompts ---------------------------------------------------------------------------------------
	local prompts: { [string]: ProximityPrompt } = {}
	prompts.Door = prompt(doorButton, "Open door", "Door")
	prompts.Lights = prompt(lightSwitch, "Lights off", "Interior lights")
	prompts.Headlights = prompt(headlightSwitch, "Headlights", "Dashboard")
	prompts.Radio = prompt(radio, "Answer", "Radio")
	prompts.Radio.Enabled = false
	prompts.Fuse = prompt(fuseBox, "Repair", "Fuse box")
	prompts.Fuse.Enabled = false
	prompts.Engine = prompt(engineHatch, "Restart", "Engine")
	prompts.Engine.Enabled = false
	prompts.StartShift = prompt(dash, "Start shift", "Dashboard", Enum.KeyCode.F)

	model.PrimaryPart = parts.Floor
	model.Parent = workspace

	-- Handle ------------------------------------------------------------------------------------------
	local bus = {} :: Bus
	bus.model = model
	bus.driverSeat = seat
	bus.door = doorModel :: Model
	bus.spawn = spawn
	bus.prompts = prompts
	bus.parts = parts
	bus.seatCFrames = seatCFrames
	bus.crewSpots = crewSpots
	bus.interiorLights = interiorLights
	bus.headlights = headlights
	bus.doorOpen = false
	bus.lightsOn = true
	bus.headlightsOn = true
	bus.powerOn = true

	function bus.setDoor(open: boolean)
		bus.doorOpen = open
		prompts.Door.ActionText = open and "Close door" or "Open door"
		for _, leaf in ipairs(leaves) do
			task.spawn(function()
				local from = leaf.model:GetPivot()
				local to = open and leaf.open or leaf.closed
				local t = 0
				while t < 0.7 do
					t += task.wait()
					local alpha = math.clamp(t / 0.7, 0, 1)
					alpha = alpha * alpha * (3 - 2 * alpha)
					leaf.model:PivotTo(from:Lerp(to, alpha))
				end
				leaf.model:PivotTo(to)
			end)
		end
	end

	local flickering = false
	local function applyLights(on: boolean)
		local lit = on and bus.powerOn
		for _, entry in ipairs(interiorLights) do
			entry.light.Enabled = lit
			entry.part.Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
			entry.part.Color = lit and C(255, 240, 210) or C(90, 85, 80)
		end
		clusterLabel.TextColor3 = lit and C(120, 255, 160) or C(40, 90, 60)
	end

	function bus.setLights(on: boolean)
		bus.lightsOn = on
		prompts.Lights.ActionText = on and "Lights off" or "Lights on"
		if not flickering then
			applyLights(on)
		end
	end

	-- Power is the fuse. When it's out the switch position no longer matters.
	function bus.setPower(on: boolean)
		bus.powerOn = on
		if not flickering then
			applyLights(bus.lightsOn)
		end
	end

	function bus.setHeadlights(on: boolean)
		bus.headlightsOn = on
		for _, entry in ipairs(headlights) do
			entry.light.Enabled = on
			entry.part.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
		end
	end

	function bus.flicker(seconds: number)
		if flickering then
			return
		end
		flickering = true
		task.spawn(function()
			local t = 0
			local rng = Random.new()
			while t < seconds do
				local dt = task.wait(rng:NextNumber(0.04, 0.16))
				t += dt
				applyLights(rng:NextNumber() < 0.5)
			end
			flickering = false
			applyLights(bus.lightsOn)
		end)
	end

	function bus.setPaint(liveryId: string)
		local livery = Liveries.ById[liveryId] or Liveries.ById[Liveries.DEFAULT]
		for _, p in ipairs(paintBody) do
			p.Color = livery.body
		end
		for _, p in ipairs(paintTrim) do
			p.Color = livery.trim
		end
		model:SetAttribute("Livery", livery.id)
	end

	function bus.setDashboard(text: string)
		clusterLabel.Text = text
	end

	function bus.freeSeat(occupied: { [number]: boolean }): number?
		-- fill from the front so the conductor sees new faces first
		local order = {}
		for i = 1, #seatCFrames do
			table.insert(order, i)
		end
		table.sort(order, function(a, b)
			return seatCFrames[a].Position.Z > seatCFrames[b].Position.Z
		end)
		for _, i in ipairs(order) do
			if not occupied[i] then
				return i
			end
		end
		return nil
	end

	function bus.doorOutside(): CFrame
		return CFrame.new(Config.DOOR_X + 2.6, 0.2, Config.DOOR_Z) * CFrame.Angles(0, math.pi / 2, 0)
	end

	function bus.doorInside(): CFrame
		return CFrame.new(Config.DOOR_X - 2.6, Config.BUS_FLOOR_Y, Config.DOOR_Z) * CFrame.Angles(0, 0, 0)
	end

	function bus.isInside(position: Vector3): boolean
		return math.abs(position.X) <= halfW + 0.8
			and math.abs(position.Z) <= halfL + 0.8
			and position.Y >= Config.BUS_FLOOR_Y - 1.5
			and position.Y <= roofY + 3
	end

	function bus.setRules(lines: { string })
		local text = "TONIGHT'S RULES\n"
		for i, line in ipairs(lines) do
			text ..= string.format("\n%d. %s", i, line)
		end
		rulesLabel.Text = text
	end

	bus.setPaint(Liveries.DEFAULT)
	return bus
end

return BusBuilder
