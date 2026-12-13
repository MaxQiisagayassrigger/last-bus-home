--[[
	UI
	Small builders so the HUD code stays readable. Dark translucent panels, one accent colour.
]]

local UI = {}

UI.Colors = {
	Panel = Color3.fromRGB(10, 12, 18),
	PanelStroke = Color3.fromRGB(60, 70, 90),
	Text = Color3.fromRGB(232, 234, 240),
	Dim = Color3.fromRGB(150, 158, 175),
	Accent = Color3.fromRGB(120, 220, 255),
	Good = Color3.fromRGB(120, 220, 140),
	Warn = Color3.fromRGB(240, 200, 90),
	Rule = Color3.fromRGB(235, 70, 70),
	Dispatch = Color3.fromRGB(190, 170, 255),
	Npc = Color3.fromRGB(255, 200, 150),
	Button = Color3.fromRGB(34, 40, 56),
	ButtonHover = Color3.fromRGB(48, 58, 80),
	Danger = Color3.fromRGB(120, 30, 30),
}

export type FrameProps = {
	Name: string?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	Transparency: number?,
	Visible: boolean?,
	Stroke: boolean?,
	Corner: number?,
	ZIndex: number?,
}

function UI.screen(name: string, parent: Instance): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = parent
	return gui
end

function UI.frame(parent: Instance, props: FrameProps): Frame
	local f = Instance.new("Frame")
	f.Name = props.Name or "Frame"
	f.Size = props.Size or UDim2.fromOffset(200, 100)
	f.Position = props.Position or UDim2.fromOffset(0, 0)
	f.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
	f.BackgroundColor3 = props.Color or UI.Colors.Panel
	f.BackgroundTransparency = props.Transparency or 0.35
	f.BorderSizePixel = 0
	f.Visible = props.Visible ~= false
	f.ZIndex = props.ZIndex or 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, props.Corner or 8)
	corner.Parent = f
	if props.Stroke ~= false then
		local stroke = Instance.new("UIStroke")
		stroke.Color = UI.Colors.PanelStroke
		stroke.Thickness = 1
		stroke.Transparency = 0.4
		stroke.Parent = f
	end
	f.Parent = parent
	return f
end

export type LabelProps = {
	Name: string?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	Color: Color3?,
	Font: Enum.Font?,
	XAlign: Enum.TextXAlignment?,
	YAlign: Enum.TextYAlignment?,
	Wrap: boolean?,
	Rich: boolean?,
	Scaled: boolean?,
	Transparency: number?,
	ZIndex: number?,
	AutoHeight: boolean?,
}

function UI.label(parent: Instance, text: string, props: LabelProps?): TextLabel
	local p: LabelProps = props or {}
	local l = Instance.new("TextLabel")
	l.Name = p.Name or "Label"
	l.Size = p.Size or UDim2.new(1, 0, 0, 20)
	l.Position = p.Position or UDim2.fromOffset(0, 0)
	l.AnchorPoint = p.AnchorPoint or Vector2.new(0, 0)
	l.BackgroundTransparency = 1
	l.Font = p.Font or Enum.Font.Gotham
	l.TextSize = p.TextSize or 14
	l.TextColor3 = p.Color or UI.Colors.Text
	l.TextXAlignment = p.XAlign or Enum.TextXAlignment.Left
	l.TextYAlignment = p.YAlign or Enum.TextYAlignment.Center
	l.TextWrapped = p.Wrap ~= false
	l.RichText = p.Rich == true
	l.TextScaled = p.Scaled == true
	l.TextTransparency = p.Transparency or 0
	l.ZIndex = p.ZIndex or 2
	l.Text = text
	if p.AutoHeight then
		l.AutomaticSize = Enum.AutomaticSize.Y
	end
	l.Parent = parent
	return l
end

export type ButtonProps = {
	Name: string?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	Color: Color3?,
	TextColor: Color3?,
	ZIndex: number?,
	LayoutOrder: number?,
}

function UI.button(parent: Instance, text: string, props: ButtonProps?, onClick: (() -> ())?): TextButton
	local p: ButtonProps = props or {}
	local b = Instance.new("TextButton")
	b.Name = p.Name or "Button"
	b.Size = p.Size or UDim2.fromOffset(120, 34)
	b.Position = p.Position or UDim2.fromOffset(0, 0)
	b.AnchorPoint = p.AnchorPoint or Vector2.new(0, 0)
	b.BackgroundColor3 = p.Color or UI.Colors.Button
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = p.TextSize or 14
	b.TextColor3 = p.TextColor or UI.Colors.Text
	b.TextWrapped = true
	b.Text = text
	b.ZIndex = p.ZIndex or 3
	b.LayoutOrder = p.LayoutOrder or 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = b
	if onClick then
		b.Activated:Connect(onClick)
	end
	b.Parent = parent
	return b
end

function UI.list(
	parent: Instance,
	padding: number?,
	horizontal: boolean?,
	align: Enum.HorizontalAlignment?
): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding or 6)
	layout.FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = align or Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = parent
	return layout
end

function UI.pad(parent: Instance, px: number)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, px)
	pad.PaddingBottom = UDim.new(0, px)
	pad.PaddingLeft = UDim.new(0, px)
	pad.PaddingRight = UDim.new(0, px)
	pad.Parent = parent
end

function UI.scroll(parent: Instance, props: FrameProps): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Name = props.Name or "Scroll"
	s.Size = props.Size or UDim2.fromScale(1, 1)
	s.Position = props.Position or UDim2.fromOffset(0, 0)
	s.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
	s.BackgroundColor3 = props.Color or UI.Colors.Panel
	s.BackgroundTransparency = props.Transparency or 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 4
	s.ScrollBarImageColor3 = UI.Colors.Dim
	s.CanvasSize = UDim2.new(0, 0, 0, 0)
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.ZIndex = props.ZIndex or 2
	s.Parent = parent
	UI.list(s, 4)
	return s
end

export type Bar = { frame: Frame, fill: Frame, set: (number) -> () }

function UI.bar(parent: Instance, props: FrameProps, fillColor: Color3): Bar
	local frame = UI.frame(parent, props)
	frame.BackgroundTransparency = 0.5
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, props.Corner or 8)
	corner.Parent = fill
	fill.Parent = frame
	return {
		frame = frame,
		fill = fill,
		set = function(alpha: number)
			fill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		end,
	}
end

function UI.header(parent: Instance, text: string, color: Color3?): TextLabel
	return UI.label(parent, text, {
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		Color = color or UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 16),
	})
end

return UI
