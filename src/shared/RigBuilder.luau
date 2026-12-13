--[[
	RigBuilder
	NPC figures. The server builds one R15 humanoid rig from a blank HumanoidDescription and
	parks it in ReplicatedStorage.Templates; both sides clone it, recolour the limbs, weld on
	part-built clothing/props (hats, hoods, scarves, luggage...) and play the standard Roblox
	idle / sit / walk animations. If the template is unavailable we fall back to a blocky figure.

	The pivot is at the feet (standing) or at the seat surface (seated). The figure faces the
	pivot's LookVector (-Z of the CFrame you pass in).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = require(script.Parent.Util)

local RigBuilder = {}

export type Luggage = { kind: string, color: Color3 }

export type RigColors = {
	shirt: Color3,
	pants: Color3,
	skin: Color3,
	shoes: Color3?,
	hair: Color3?,
	hat: Color3?, -- flat cap / beanie
	hood: Color3?, -- raincoat hood + coat
	scarf: Color3?,
	vest: Color3?, -- hi-vis over the torso
	collar: Color3?, -- clerical collar
	hardhat: Color3?,
	headphones: boolean?,
	cone: boolean?, -- traffic cone worn as a hat
	glasses: boolean?,
	luggage: Luggage?, -- briefcase | tote | suitcase | cage | bundle | umbrella | thermos | clipboard | keys | cone
	faceless: boolean?,
	barefoot: boolean?,
	scale: number?,
}

export type RigOptions = {
	seated: boolean?,
	walking: boolean?,
	name: string?,
	nameColor: Color3?,
	transparency: number?,
	parent: Instance?,
	castShadow: boolean?,
}

local TEMPLATE_FOLDER = "Templates"
local TEMPLATE_NAME = "R15Rig"

local ANIMATIONS = {
	idle = "rbxassetid://507766666",
	sit = "rbxassetid://2506281703",
	walk = "rbxassetid://507777826",
}

local SEATED_HIP_HEIGHT = 1.25 -- HumanoidRootPart centre above the seat surface when sitting

local C = Color3.fromRGB
local DEFAULT_SHOES = C(35, 30, 30)

-- Template ---------------------------------------------------------------------------------

local templateCache: Model? = nil
local templateFailed = false

local function templateFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(TEMPLATE_FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = TEMPLATE_FOLDER
		folder.Parent = ReplicatedStorage
	end
	return folder :: Folder
end

-- Server only. Builds the shared R15 rig once. Returns nil if Roblox can't build one here.
function RigBuilder.ensureTemplate(): Model?
	if templateCache then
		return templateCache
	end
	if not RunService:IsServer() then
		return nil
	end
	local folder = templateFolder()
	local existing = folder:FindFirstChild(TEMPLATE_NAME)
	if existing and existing:IsA("Model") then
		templateCache = existing
		return existing
	end

	local ok, result = pcall(function()
		local description = Instance.new("HumanoidDescription")
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or typeof(result) ~= "Instance" then
		warn("[RigBuilder] Could not build an R15 template; using blocky rigs. " .. tostring(result))
		templateFailed = true
		return nil
	end
	local model = result :: Model
	model.Name = TEMPLATE_NAME

	for _, d in ipairs(model:GetDescendants()) do
		if
			d:IsA("BaseScript")
			or d:IsA("BodyColors")
			or d:IsA("Shirt")
			or d:IsA("Pants")
			or d:IsA("ShirtGraphic")
		then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.AutoRotate = false
		humanoid.BreakJointsOnDeath = false
		pcall(function()
			(humanoid :: any).EvaluateStateMachine = false
		end)
		if not humanoid:FindFirstChildOfClass("Animator") then
			local animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
	end
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		hrp.Anchored = true
		model.PrimaryPart = hrp
	end
	model.Parent = folder
	templateCache = model
	return model
end

local function getTemplate(): Model?
	if templateCache then
		return templateCache
	end
	if RunService:IsServer() then
		return RigBuilder.ensureTemplate()
	end
	if templateFailed then
		return nil
	end
	local folder = ReplicatedStorage:FindFirstChild(TEMPLATE_FOLDER)
		or ReplicatedStorage:WaitForChild(TEMPLATE_FOLDER, 5)
	local model = folder and folder:WaitForChild(TEMPLATE_NAME, 5)
	if model and model:IsA("Model") then
		templateCache = model
		return model
	end
	templateFailed = true
	return nil
end

-- Helpers -----------------------------------------------------------------------------------

local function part(model: Model, name: string): BasePart?
	local p = model:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end

local function tint(model: Model, names: { string }, color: Color3)
	for _, name in ipairs(names) do
		local p = part(model, name)
		if p then
			p.Color = color
			if p:IsA("MeshPart") then
				p.TextureID = ""
			end
		end
	end
end

-- A prop welded to a limb. `offset` is relative to the limb's CFrame.
local function prop(
	model: Model,
	limbName: string,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
): BasePart?
	local limb = part(model, limbName)
	if not limb then
		return nil
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	if shape then
		p.Shape = shape
	end
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.Anchored = false
	p.CFrame = limb.CFrame * offset
	p.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = limb
	weld.Part1 = p
	weld.Parent = p
	return p
end

local function addClothing(model: Model, colors: RigColors)
	-- Hair (a cap of colour on top of the head) unless something else covers it
	if colors.hair and not (colors.hat or colors.hood or colors.hardhat or colors.cone) then
		prop(
			model,
			"Head",
			"Hair",
			Vector3.new(1.25, 0.5, 1.25),
			CFrame.new(0, 0.55, 0),
			colors.hair,
			Enum.Material.Fabric
		)
		prop(
			model,
			"Head",
			"HairBack",
			Vector3.new(1.25, 0.7, 0.35),
			CFrame.new(0, 0.2, 0.5),
			colors.hair,
			Enum.Material.Fabric
		)
	end
	if colors.hat then
		prop(
			model,
			"Head",
			"HatBand",
			Vector3.new(1.35, 0.55, 1.35),
			CFrame.new(0, 0.55, 0),
			colors.hat,
			Enum.Material.Fabric
		)
		prop(
			model,
			"Head",
			"HatBrim",
			Vector3.new(1.4, 0.12, 0.8),
			CFrame.new(0, 0.32, -0.75),
			colors.hat,
			Enum.Material.Fabric
		)
	end
	if colors.hood then
		-- coat body over the torso, hood behind and above the head
		prop(
			model,
			"UpperTorso",
			"Coat",
			Vector3.new(2.25, 2.1, 1.2),
			CFrame.new(0, -0.05, 0),
			colors.hood,
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"HoodTop",
			Vector3.new(1.45, 0.6, 1.45),
			CFrame.new(0, 0.5, 0.05),
			colors.hood,
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"HoodBack",
			Vector3.new(1.45, 1.3, 0.4),
			CFrame.new(0, -0.05, 0.65),
			colors.hood,
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"HoodL",
			Vector3.new(0.3, 1.2, 1.2),
			CFrame.new(-0.72, 0, 0.15),
			colors.hood,
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"HoodR",
			Vector3.new(0.3, 1.2, 1.2),
			CFrame.new(0.72, 0, 0.15),
			colors.hood,
			Enum.Material.Plastic
		)
	end
	if colors.scarf then
		prop(
			model,
			"UpperTorso",
			"Scarf",
			Vector3.new(1.5, 0.55, 1.3),
			CFrame.new(0, 0.85, 0),
			colors.scarf,
			Enum.Material.Fabric
		)
		prop(
			model,
			"UpperTorso",
			"ScarfTail",
			Vector3.new(0.5, 1.4, 0.25),
			CFrame.new(0.4, 0.05, -0.62),
			colors.scarf,
			Enum.Material.Fabric
		)
	end
	if colors.vest then
		prop(
			model,
			"UpperTorso",
			"Vest",
			Vector3.new(2.15, 1.7, 1.15),
			CFrame.new(0, 0, 0),
			colors.vest,
			Enum.Material.Fabric
		)
		prop(
			model,
			"UpperTorso",
			"VestStripe",
			Vector3.new(2.2, 0.25, 1.2),
			CFrame.new(0, -0.3, 0),
			C(220, 220, 220),
			Enum.Material.Neon
		)
	end
	if colors.collar then
		prop(
			model,
			"UpperTorso",
			"Collar",
			Vector3.new(1.1, 0.25, 0.3),
			CFrame.new(0, 0.9, -0.45),
			colors.collar
		)
	end
	if colors.hardhat then
		prop(
			model,
			"Head",
			"HardHat",
			Vector3.new(1.45, 0.7, 1.45),
			CFrame.new(0, 0.55, 0),
			colors.hardhat,
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"HardHatBrim",
			Vector3.new(1.7, 0.1, 1.7),
			CFrame.new(0, 0.25, 0),
			colors.hardhat,
			Enum.Material.Plastic
		)
	end
	if colors.headphones then
		prop(model, "Head", "PhonesBand", Vector3.new(1.5, 0.15, 0.3), CFrame.new(0, 0.7, 0), C(30, 30, 30))
		prop(model, "Head", "PhonesL", Vector3.new(0.25, 0.7, 0.7), CFrame.new(-0.72, 0, 0), C(30, 30, 30))
		prop(model, "Head", "PhonesR", Vector3.new(0.25, 0.7, 0.7), CFrame.new(0.72, 0, 0), C(30, 30, 30))
	end
	if colors.cone then
		prop(
			model,
			"Head",
			"ConeBase",
			Vector3.new(1.4, 0.15, 1.4),
			CFrame.new(0, 0.62, 0),
			C(240, 120, 30),
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"Cone1",
			Vector3.new(0.9, 0.5, 0.9),
			CFrame.new(0, 0.95, 0),
			C(240, 120, 30),
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"Cone2",
			Vector3.new(0.6, 0.5, 0.6),
			CFrame.new(0, 1.45, 0),
			C(245, 245, 245),
			Enum.Material.Plastic
		)
		prop(
			model,
			"Head",
			"Cone3",
			Vector3.new(0.3, 0.5, 0.3),
			CFrame.new(0, 1.95, 0),
			C(240, 120, 30),
			Enum.Material.Plastic
		)
	end
	if colors.glasses then
		prop(
			model,
			"Head",
			"Glasses",
			Vector3.new(1.1, 0.25, 0.1),
			CFrame.new(0, 0.15, -0.62),
			C(20, 20, 20),
			Enum.Material.Glass,
			nil,
			0.3
		)
	end
end

local function addLuggage(model: Model, luggage: Luggage?)
	if not luggage then
		return
	end
	local kind, color = luggage.kind, luggage.color
	if kind == "briefcase" then
		prop(
			model,
			"RightHand",
			"Briefcase",
			Vector3.new(0.5, 1.3, 1.7),
			CFrame.new(0.05, -1.05, 0),
			color,
			Enum.Material.Leather
		)
		prop(
			model,
			"RightHand",
			"BriefcaseHandle",
			Vector3.new(0.15, 0.3, 0.6),
			CFrame.new(0.05, -0.35, 0),
			C(40, 30, 25)
		)
	elseif kind == "tote" then
		prop(
			model,
			"LeftHand",
			"Tote",
			Vector3.new(0.6, 1.5, 1.4),
			CFrame.new(-0.05, -1.1, 0.1),
			color,
			Enum.Material.Fabric
		)
	elseif kind == "suitcase" then
		prop(
			model,
			"RightHand",
			"Suitcase",
			Vector3.new(0.8, 2.2, 1.6),
			CFrame.new(0.1, -1.5, 0),
			color,
			Enum.Material.Leather
		)
		prop(
			model,
			"RightHand",
			"SuitcaseTag",
			Vector3.new(0.1, 0.4, 0.6),
			CFrame.new(0.55, -0.7, 0.4),
			C(230, 220, 190)
		)
	elseif kind == "cage" then
		prop(
			model,
			"LeftHand",
			"CageCloth",
			Vector3.new(1.4, 1.6, 1.4),
			CFrame.new(-0.1, -1.4, 0),
			color,
			Enum.Material.Fabric
		)
		prop(
			model,
			"LeftHand",
			"CageTop",
			Vector3.new(0.5, 0.3, 0.5),
			CFrame.new(-0.1, -0.5, 0),
			C(90, 90, 95),
			Enum.Material.Metal
		)
	elseif kind == "bundle" then
		prop(
			model,
			"UpperTorso",
			"Bundle",
			Vector3.new(1.6, 1.0, 1.0),
			CFrame.new(0, -0.2, -0.95),
			color,
			Enum.Material.Fabric
		)
		prop(
			model,
			"UpperTorso",
			"BundleFold",
			Vector3.new(0.9, 0.5, 0.6),
			CFrame.new(0.2, 0.35, -1.0),
			color,
			Enum.Material.Fabric
		)
	elseif kind == "umbrella" then
		prop(
			model,
			"RightHand",
			"Umbrella",
			Vector3.new(0.18, 3.4, 0.18),
			CFrame.new(0.05, -1.2, 0),
			color,
			Enum.Material.Fabric
		)
		prop(
			model,
			"RightHand",
			"UmbrellaHandle",
			Vector3.new(0.18, 0.18, 0.5),
			CFrame.new(0.05, 0.5, -0.2),
			C(60, 40, 30),
			Enum.Material.Wood
		)
	elseif kind == "thermos" then
		prop(
			model,
			"RightHand",
			"Thermos",
			Vector3.new(0.5, 1.1, 0.5),
			CFrame.new(0.05, -0.4, -0.2),
			color,
			Enum.Material.Metal
		)
	elseif kind == "clipboard" then
		prop(
			model,
			"LeftHand",
			"Clipboard",
			Vector3.new(0.1, 1.4, 1.0),
			CFrame.new(-0.2, -0.2, -0.2) * CFrame.Angles(0, 0, 0.3),
			color
		)
	elseif kind == "keys" then
		prop(
			model,
			"RightHand",
			"KeyRing",
			Vector3.new(0.4, 0.4, 0.08),
			CFrame.new(0, -0.5, -0.2),
			C(200, 180, 90),
			Enum.Material.Metal
		)
	elseif kind == "cone" then
		prop(
			model,
			"LeftHand",
			"ConeProp",
			Vector3.new(0.9, 1.4, 0.9),
			CFrame.new(-0.1, -1.1, 0),
			C(240, 120, 30),
			Enum.Material.Plastic
		)
	end
end

local function startAnimation(model: Model, humanoid: Humanoid, animName: string)
	local id = ANIMATIONS[animName]
	if not id then
		return
	end
	task.spawn(function()
		-- LoadAnimation needs the rig in the workspace; the world renderer parents segments later.
		local waited = 0
		while model.Parent and not model:IsDescendantOf(workspace) and waited < 10 do
			waited += task.wait(0.1)
		end
		if not model.Parent or not model:IsDescendantOf(workspace) then
			return
		end
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
		local animation = Instance.new("Animation")
		animation.Name = animName
		animation.AnimationId = id
		animation.Parent = model
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(animation)
		end)
		if ok and track then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Idle
			track:Play(0.2)
			-- desync crowds a little so they don't all breathe in unison
			track.TimePosition = math.random() * math.max(0.1, track.Length)
		end
	end)
end

-- Blocky fallback ---------------------------------------------------------------------------

local function buildBlocky(colors: RigColors, cf: CFrame, opts: RigOptions): Model
	local model = Instance.new("Model")
	model.Name = opts.name or "Rig"
	model:SetAttribute("IsRig", true)
	local t = opts.transparency or 0
	local scale = colors.scale or 1

	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?)
		return Util.part({
			Name = name,
			Size = size * scale,
			CFrame = cf * CFrame.new(offset.Position * scale) * (offset - offset.Position),
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			Transparency = t,
			Shape = shape,
			CanCollide = false,
			CanQuery = true,
			CastShadow = opts.castShadow ~= false,
			Parent = model,
		})
	end

	local root = piece("HumanoidRootPart", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0, 0), colors.skin)
	root.Transparency = 1
	root.CanQuery = false
	model.PrimaryPart = root
	local seated = opts.seated == true
	local torsoY = seated and 2 or 3
	piece(
		"UpperTorso",
		Vector3.new(2, 2, 1),
		CFrame.new(0, torsoY, 0),
		colors.hood or colors.vest or colors.shirt
	)
	piece("LeftArm", Vector3.new(0.9, 2, 0.9), CFrame.new(-1.45, torsoY, 0), colors.hood or colors.shirt)
	piece("RightArm", Vector3.new(0.9, 2, 0.9), CFrame.new(1.45, torsoY, 0), colors.hood or colors.shirt)
	local head = piece(
		"Head",
		Vector3.new(1.3, 1.3, 1.3),
		CFrame.new(0, torsoY + 1.65, 0),
		colors.skin,
		Enum.PartType.Ball
	)
	if seated then
		piece("LeftLeg", Vector3.new(0.9, 0.9, 2), CFrame.new(-0.5, 0.55, -1.0), colors.pants)
		piece("RightLeg", Vector3.new(0.9, 0.9, 2), CFrame.new(0.5, 0.55, -1.0), colors.pants)
	else
		piece("LeftLeg", Vector3.new(0.9, 2, 0.9), CFrame.new(-0.5, 1, 0), colors.pants)
		piece("RightLeg", Vector3.new(0.9, 2, 0.9), CFrame.new(0.5, 1, 0), colors.pants)
	end
	local hatColor = colors.hat or colors.hood or colors.hardhat or colors.scarf
	if hatColor then
		piece("Hat", Vector3.new(1.5, 0.5, 1.5), CFrame.new(0, torsoY + 2.45, 0), hatColor)
	end
	if colors.luggage then
		piece(
			"Luggage",
			Vector3.new(0.7, 1.4, 1.2),
			CFrame.new(2.2, seated and 0.8 or 1.1, 0),
			colors.luggage.color
		)
	end
	if not colors.faceless then
		piece("EyeL", Vector3.new(0.18, 0.18, 0.1), CFrame.new(-0.25, torsoY + 1.75, -0.62), C(20, 20, 20)).CanQuery =
			false
		piece("EyeR", Vector3.new(0.18, 0.18, 0.1), CFrame.new(0.25, torsoY + 1.75, -0.62), C(20, 20, 20)).CanQuery =
			false
	end
	if opts.name then
		local bb = Instance.new("BillboardGui")
		bb.Name = "NameTag"
		bb.Size = UDim2.fromOffset(160, 28)
		bb.StudsOffset = Vector3.new(0, 1.4, 0)
		bb.MaxDistance = 40
		bb.Parent = head
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 14
		label.TextColor3 = opts.nameColor or C(235, 235, 235)
		label.TextStrokeTransparency = 0.5
		label.Text = opts.name
		label.Parent = bb
	end
	if opts.parent then
		model.Parent = opts.parent
	end
	return model
end

-- Public --------------------------------------------------------------------------------------

function RigBuilder.build(colors: RigColors, cf: CFrame, options: RigOptions?): Model
	local opts: RigOptions = options or {}
	local template = getTemplate()
	if not template then
		return buildBlocky(colors, cf, opts)
	end

	local model = template:Clone()
	model.Name = opts.name or "Rig"
	model:SetAttribute("IsRig", true)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hrp = part(model, "HumanoidRootPart")
	if not humanoid or not hrp then
		model:Destroy()
		return buildBlocky(colors, cf, opts)
	end

	-- Colours
	tint(model, { "Head", "LeftHand", "RightHand" }, colors.skin)
	local sleeve = colors.hood or colors.shirt
	tint(model, { "UpperTorso", "LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm" }, sleeve)
	tint(
		model,
		{ "LowerTorso", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg" },
		colors.pants
	)
	tint(
		model,
		{ "LeftFoot", "RightFoot" },
		colors.barefoot and colors.skin or (colors.shoes or DEFAULT_SHOES)
	)

	local head = part(model, "Head")
	if head and colors.faceless then
		local face = head:FindFirstChildOfClass("Decal")
		if face then
			face:Destroy()
		end
	end

	addClothing(model, colors)
	addLuggage(model, colors.luggage)

	if opts.transparency and opts.transparency > 0 then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				d.Transparency = opts.transparency
			end
		end
	end
	if opts.castShadow == false then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CastShadow = false
			end
		end
	end

	local scale = colors.scale or 1
	if scale ~= 1 then
		pcall(function()
			(model :: any):ScaleTo(scale)
		end)
	end

	-- Put the pivot at the feet (standing) or the seat surface (seated).
	model.PrimaryPart = hrp
	if opts.seated then
		hrp.PivotOffset = CFrame.new(0, -SEATED_HIP_HEIGHT * scale, 0)
	else
		local boundsCF, boundsSize = model:GetBoundingBox()
		local bottom = boundsCF.Position.Y - boundsSize.Y / 2
		hrp.PivotOffset = CFrame.new(0, -(hrp.Position.Y - bottom), 0)
	end
	model:PivotTo(cf)

	if opts.name then
		humanoid.DisplayName = opts.name
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		humanoid.NameDisplayDistance = 45
		humanoid.HealthDisplayDistance = 0
	end

	if opts.parent then
		model.Parent = opts.parent
	end
	startAnimation(model, humanoid, opts.seated and "sit" or (opts.walking and "walk" or "idle"))
	return model
end

-- The part a ProximityPrompt should hang off.
function RigBuilder.promptPart(model: Model): BasePart?
	return part(model, "UpperTorso") or part(model, "Torso") or part(model, "Head")
end

-- Smoothly moves an anchored rig from its current pivot to `goal` over `seconds`. Yields.
function RigBuilder.glide(model: Model, goal: CFrame, seconds: number)
	local start = model:GetPivot()
	local elapsed = 0
	while elapsed < seconds and model.Parent do
		local dt = task.wait()
		elapsed += dt
		local alpha = math.clamp(elapsed / seconds, 0, 1)
		alpha = alpha * alpha * (3 - 2 * alpha)
		model:PivotTo(start:Lerp(goal, alpha))
	end
	if model.Parent then
		model:PivotTo(goal)
	end
end

return RigBuilder
