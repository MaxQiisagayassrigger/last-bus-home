--[[
	Util
	Small helpers shared by both sides: part construction, seeded shuffles, clock formatting.
]]

local Util = {}

export type PartProps = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3?,
	Material: Enum.Material?,
	Transparency: number?,
	Reflectance: number?,
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CanTouch: boolean?,
	CastShadow: boolean?,
	Parent: Instance?,
}

-- Creates an anchored Part. Everything in this game is anchored; the world moves, not the bus.
function Util.part(props: PartProps): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Name = props.Name or "Part"
	p.Size = props.Size
	if props.Shape then
		p.Shape = props.Shape
	end
	if props.CFrame then
		p.CFrame = props.CFrame
	elseif props.Position then
		p.CFrame = CFrame.new(props.Position)
	end
	p.Color = props.Color or Color3.fromRGB(120, 120, 120)
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.Reflectance = props.Reflectance or 0
	if props.CanCollide ~= nil then
		p.CanCollide = props.CanCollide
	end
	if props.CanQuery ~= nil then
		p.CanQuery = props.CanQuery
	end
	if props.CanTouch ~= nil then
		p.CanTouch = props.CanTouch
	else
		p.CanTouch = false
	end
	if props.CastShadow ~= nil then
		p.CastShadow = props.CastShadow
	end
	if props.Parent then
		p.Parent = props.Parent
	end
	return p
end

function Util.pointLight(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- A flat text panel on one face of a part.
function Util.surfaceText(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	textColor: Color3?,
	textSize: number?,
	bgColor: Color3?
): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.2
	gui.AlwaysOnTop = false
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = bgColor or Color3.fromRGB(0, 0, 0)
	label.BackgroundTransparency = bgColor and 0 or 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = textColor or Color3.fromRGB(240, 240, 240)
	label.TextSize = textSize or 40
	label.TextWrapped = true
	label.TextScaled = textSize == nil
	label.Text = text
	label.Parent = gui
	return label
end

function Util.shuffle<T>(list: { T }, rng: Random): { T }
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = rng:NextInteger(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

function Util.pick<T>(list: { T }, rng: Random): T
	return list[rng:NextInteger(1, #list)]
end

-- Seconds since midnight -> "1:47 AM"
function Util.formatClock(secondsSinceMidnight: number): string
	local total = math.floor(secondsSinceMidnight)
	local hours = math.floor(total / 3600) % 24
	local minutes = math.floor((total % 3600) / 60)
	local suffix = hours < 12 and "AM" or "PM"
	local displayHour = hours % 12
	if displayHour == 0 then
		displayHour = 12
	end
	return string.format("%d:%02d %s", displayHour, minutes, suffix)
end

function Util.clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

function Util.round(x: number, places: number?): number
	local mult = 10 ^ (places or 0)
	return math.floor(x * mult + 0.5) / mult
end

-- Deep-ish copy for plain data tables.
function Util.deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Util.deepCopy(v)
	end
	return out
end

function Util.count(t: { [any]: any }): number
	local n = 0
	for _ in pairs(t) do
		n += 1
	end
	return n
end

return Util
