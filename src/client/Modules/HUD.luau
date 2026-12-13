--[[
	HUD (client)
	Always-on overlay: clock, speed and warnings, tonight's rules, the dread ("static") meter,
	the dispatch log, and a role card whose contents depend on your job.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Util = require(Shared.Util)
local RulesCatalog = require(Shared.RulesCatalog)
local Config = require(Shared.Config)

local UI = require(script.Parent.UI)
local ClientNet = require(script.Parent.ClientNet)
local WorldRenderer = require(script.Parent.WorldRenderer)

local HUD = {}

local player = Players.LocalPlayer
local gui: ScreenGui
local refs: { [string]: any } = {}
local aboardList: { any } = {}
local role = "Crew"
local phase = "Prepare"
local logLines = 0

HUD.touchButtons = {} :: { [string]: TextButton }

local ROLE_TIPS = {
	Driver = "W/S throttle & brake · A/D pick a fork · Watch the door light before you move",
	Conductor = "Walk up to passengers and press E to inspect · You make the boarding call",
	Navigator = "Read the strip below · Call forks early · Listen to dispatch for closures",
	Mechanic = "Fuse box: left wall, rear · Engine hatch: back wall · Hold E to repair",
	Crew = "Help wherever needed · Anyone can flip switches and repair",
}

local KIND_GLYPH = {
	depot = "DEPOT",
	depot_wrong = "DEP0T",
	street = "·",
	backstreet = "∙",
	stop = "⌂",
	tunnel = "▬",
	junction = "Y",
	route0 = "0",
	route0_stop = "0⌂",
}

local function build()
	-- Clock (top-left)
	local clockPanel = UI.frame(
		gui,
		{ Name = "Clock", Size = UDim2.fromOffset(190, 74), Position = UDim2.fromOffset(16, 16) }
	)
	refs.clock = UI.label(clockPanel, "12:00 AM", {
		Font = Enum.Font.GothamBold,
		TextSize = 30,
		Size = UDim2.new(1, -16, 0, 40),
		Position = UDim2.fromOffset(12, 4),
	})
	refs.night = UI.label(clockPanel, "NIGHT 1 · PREPARE", {
		TextSize = 12,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, -16, 0, 20),
		Position = UDim2.fromOffset(12, 44),
	})

	-- Speed and warnings (top-centre)
	local speedPanel = UI.frame(gui, {
		Name = "Speed",
		Size = UDim2.fromOffset(240, 74),
		Position = UDim2.new(0.5, 0, 0, 16),
		AnchorPoint = Vector2.new(0.5, 0),
	})
	refs.speed = UI.label(speedPanel, "0", {
		Font = Enum.Font.GothamBold,
		TextSize = 34,
		Size = UDim2.new(0, 90, 0, 44),
		Position = UDim2.fromOffset(12, 2),
		XAlign = Enum.TextXAlignment.Right,
	})
	UI.label(speedPanel, "studs/s", {
		TextSize = 11,
		Color = UI.Colors.Dim,
		Size = UDim2.new(0, 90, 0, 16),
		Position = UDim2.fromOffset(12, 46),
		XAlign = Enum.TextXAlignment.Right,
	})
	local warnBox = Instance.new("Frame")
	warnBox.BackgroundTransparency = 1
	warnBox.Size = UDim2.new(1, -120, 1, -8)
	warnBox.Position = UDim2.fromOffset(112, 4)
	warnBox.Parent = speedPanel
	UI.list(warnBox, 2)
	refs.warnBox = warnBox
	refs.warnings = {}
	for _, key in ipairs({ "door", "lights", "tunnel", "engine", "fuse", "route0" }) do
		local l = UI.label(
			warnBox,
			"",
			{ Font = Enum.Font.GothamBold, TextSize = 11, Size = UDim2.new(1, 0, 0, 13) }
		)
		l.Visible = false
		refs.warnings[key] = l
	end

	-- Rules + dread (top-right)
	local rulesPanel = UI.frame(gui, {
		Name = "Rules",
		Size = UDim2.fromOffset(300, 132),
		Position = UDim2.new(1, -16, 0, 16),
		AnchorPoint = Vector2.new(1, 0),
	})
	UI.pad(rulesPanel, 10)
	UI.list(rulesPanel, 4)
	local rulesHeader = UI.header(rulesPanel, "TONIGHT'S RULES")
	rulesHeader.LayoutOrder = 0
	refs.rules = {}
	for i = 1, 3 do
		local l = UI.label(rulesPanel, "", { TextSize = 13, Size = UDim2.new(1, 0, 0, 18) })
		l.LayoutOrder = i
		refs.rules[i] = l
	end
	local dreadRow = Instance.new("Frame")
	dreadRow.BackgroundTransparency = 1
	dreadRow.Size = UDim2.new(1, 0, 0, 22)
	dreadRow.LayoutOrder = 10
	dreadRow.Parent = rulesPanel
	refs.dreadLabel = UI.label(
		dreadRow,
		"STATIC",
		{ Font = Enum.Font.GothamBold, TextSize = 11, Color = UI.Colors.Dim, Size = UDim2.new(0, 60, 1, 0) }
	)
	refs.dread = UI.bar(dreadRow, {
		Size = UDim2.new(1, -66, 0, 10),
		Position = UDim2.new(0, 64, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Corner = 5,
		Stroke = false,
	}, UI.Colors.Rule)

	-- Log (bottom-left)
	local logPanel = UI.frame(gui, {
		Name = "Log",
		Size = UDim2.fromOffset(420, 190),
		Position = UDim2.new(0, 16, 1, -16),
		AnchorPoint = Vector2.new(0, 1),
	})
	UI.pad(logPanel, 8)
	refs.log = UI.scroll(logPanel, { Name = "Lines", Size = UDim2.fromScale(1, 1), Transparency = 1 })

	-- Role card (bottom-right)
	local rolePanel = UI.frame(gui, {
		Name = "Role",
		Size = UDim2.fromOffset(340, 250),
		Position = UDim2.new(1, -16, 1, -16),
		AnchorPoint = Vector2.new(1, 1),
	})
	UI.pad(rolePanel, 10)
	refs.roleTitle = UI.label(rolePanel, "YOU ARE THE CREW", {
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		Color = UI.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 20),
	})
	refs.roleTip = UI.label(rolePanel, "", {
		TextSize = 11,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 20),
		YAlign = Enum.TextYAlignment.Top,
	})
	refs.counts = UI.label(
		rolePanel,
		"Passengers 0 · Fares 0",
		{ TextSize = 12, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 52) }
	)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 1, -72)
	body.Position = UDim2.fromOffset(0, 72)
	body.Parent = rolePanel
	refs.roleBody = body

	-- Countdown (centre)
	refs.countdown = UI.label(gui, "", {
		Font = Enum.Font.GothamBlack,
		TextSize = 96,
		Size = UDim2.fromOffset(300, 120),
		Position = UDim2.fromScale(0.5, 0.35),
		AnchorPoint = Vector2.new(0.5, 0.5),
		XAlign = Enum.TextXAlignment.Center,
		Color = UI.Colors.Accent,
	})
	refs.countdown.Visible = false

	-- Radio banner (under the speed panel)
	local radio = UI.frame(gui, {
		Name = "Radio",
		Size = UDim2.fromOffset(520, 56),
		Position = UDim2.new(0.5, 0, 0, 100),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = Color3.fromRGB(30, 22, 50),
		Visible = false,
	})
	refs.radio = radio
	refs.radioText = UI.label(radio, "", {
		TextSize = 13,
		Color = UI.Colors.Dispatch,
		Size = UDim2.new(1, -130, 1, -8),
		Position = UDim2.fromOffset(12, 4),
		Font = Enum.Font.GothamMedium,
	})
	UI.button(radio, "Answer (E at radio)", {
		Size = UDim2.fromOffset(110, 34),
		Position = UDim2.new(1, -120, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		TextSize = 11,
	}, function()
		ClientNet.fire("AnswerRadio")
	end)

	-- Repair progress (centre-bottom)
	local repair = UI.frame(gui, {
		Name = "Repair",
		Size = UDim2.fromOffset(260, 40),
		Position = UDim2.new(0.5, 0, 1, -230),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
	})
	refs.repair = repair
	refs.repairLabel = UI.label(
		repair,
		"Repairing...",
		{ TextSize = 12, Size = UDim2.new(1, -20, 0, 16), Position = UDim2.fromOffset(10, 2) }
	)
	refs.repairBar = UI.bar(
		repair,
		{ Size = UDim2.new(1, -20, 0, 10), Position = UDim2.new(0, 10, 0, 22), Corner = 5, Stroke = false },
		UI.Colors.Good
	)

	-- Touch driving controls (bottom-centre, driver on touch devices only)
	local touch = Instance.new("Frame")
	touch.Name = "Touch"
	touch.BackgroundTransparency = 1
	touch.Size = UDim2.fromOffset(300, 120)
	touch.Position = UDim2.new(0.5, 0, 1, -20)
	touch.AnchorPoint = Vector2.new(0.5, 1)
	touch.Visible = false
	touch.Parent = gui
	refs.touch = touch
	HUD.touchButtons.left = UI.button(
		touch,
		"◀",
		{ Size = UDim2.fromOffset(70, 60), Position = UDim2.fromOffset(0, 60), TextSize = 24 }
	)
	HUD.touchButtons.right = UI.button(
		touch,
		"▶",
		{ Size = UDim2.fromOffset(70, 60), Position = UDim2.fromOffset(230, 60), TextSize = 24 }
	)
	HUD.touchButtons.up = UI.button(
		touch,
		"▲ GO",
		{ Size = UDim2.fromOffset(140, 56), Position = UDim2.fromOffset(80, 0), TextSize = 18 }
	)
	HUD.touchButtons.down = UI.button(
		touch,
		"▼ BRAKE",
		{ Size = UDim2.fromOffset(140, 56), Position = UDim2.fromOffset(80, 62), TextSize = 18 }
	)
end

-- Role body -----------------------------------------------------------------------------------

local function clearBody()
	for _, child in ipairs(refs.roleBody:GetChildren()) do
		child:Destroy()
	end
end

local function buildDriverBody()
	local body = refs.roleBody
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 36)
	row.Parent = body
	UI.list(row, 6, true)
	refs.doorBtn = UI.button(row, "Door", { Size = UDim2.fromOffset(74, 32), TextSize = 12 }, function()
		ClientNet.fire("ToggleDoor")
	end)
	refs.lightsBtn = UI.button(row, "Lights", { Size = UDim2.fromOffset(74, 32), TextSize = 12 }, function()
		ClientNet.fire("ToggleLights")
	end)
	refs.headBtn = UI.button(row, "Headlights", { Size = UDim2.fromOffset(84, 32), TextSize = 12 }, function()
		ClientNet.fire("ToggleHeadlights")
	end)
	refs.startBtn = UI.button(body, "START SHIFT", {
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 44),
		Color = Color3.fromRGB(30, 90, 60),
		TextSize = 15,
	}, function()
		ClientNet.fire("StartShift")
	end)
	refs.startBtn.Visible = phase == "Prepare"
	UI.label(body, "Sit in the driver's seat. The bus only moves for the driver.", {
		TextSize = 11,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 90),
		YAlign = Enum.TextYAlignment.Top,
	})
end

local function buildConductorBody()
	local body = refs.roleBody
	UI.header(body, "ABOARD")
	refs.aboardScroll = UI.scroll(
		body,
		{ Size = UDim2.new(1, 0, 1, -20), Position = UDim2.fromOffset(0, 20), Transparency = 1 }
	)
	HUD.setAboard(aboardList)
end

local function buildNavigatorBody()
	local body = refs.roleBody
	UI.header(body, "ROUTE AHEAD")
	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(1, 0, 0, 44)
	strip.Position = UDim2.fromOffset(0, 20)
	strip.Parent = body
	UI.list(strip, 3, true)
	refs.strip = strip
	refs.stripCells = {}
	for i = 1, 8 do
		local cell = UI.frame(
			strip,
			{ Size = UDim2.fromOffset(36, 44), Transparency = 0.2, Corner = 4, Stroke = false }
		)
		cell.LayoutOrder = i
		local glyph = UI.label(cell, "", {
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			Size = UDim2.new(1, 0, 0, 22),
			XAlign = Enum.TextXAlignment.Center,
		})
		local sub = UI.label(cell, "", {
			TextSize = 8,
			Size = UDim2.new(1, -2, 0, 20),
			Position = UDim2.fromOffset(1, 22),
			XAlign = Enum.TextXAlignment.Center,
			Color = UI.Colors.Dim,
			YAlign = Enum.TextYAlignment.Top,
		})
		refs.stripCells[i] = { frame = cell, glyph = glyph, sub = sub }
	end
	refs.navText = UI.label(body, "", {
		TextSize = 12,
		Size = UDim2.new(1, 0, 1, -70),
		Position = UDim2.fromOffset(0, 70),
		YAlign = Enum.TextYAlignment.Top,
	})
end

local function buildMechanicBody()
	local body = refs.roleBody
	UI.list(body, 4)
	UI.header(body, "BUS STATUS")
	refs.mechEngine = UI.label(body, "", { TextSize = 13, Size = UDim2.new(1, 0, 0, 18) })
	refs.mechFuse = UI.label(body, "", { TextSize = 13, Size = UDim2.new(1, 0, 0, 18) })
	refs.mechDoor = UI.label(body, "", { TextSize = 13, Size = UDim2.new(1, 0, 0, 18) })
	refs.mechLights = UI.label(body, "", { TextSize = 13, Size = UDim2.new(1, 0, 0, 18) })
	UI.label(body, "Repairs: stand at the part and hold E. A toolkit halves the time.", {
		TextSize = 11,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 40),
		YAlign = Enum.TextYAlignment.Top,
	})
end

local function rebuildRoleBody()
	clearBody()
	refs.roleTitle.Text = "YOU ARE THE " .. string.upper(role)
	refs.roleTip.Text = ROLE_TIPS[role] or ROLE_TIPS.Crew
	if role == "Driver" then
		buildDriverBody()
	elseif role == "Conductor" then
		buildConductorBody()
	elseif role == "Navigator" then
		buildNavigatorBody()
	elseif role == "Mechanic" then
		buildMechanicBody()
	else
		UI.label(
			refs.roleBody,
			"You're extra crew tonight. Inspect passengers (E), flip switches, fix things, argue.",
			{ TextSize = 12, Size = UDim2.new(1, 0, 0, 60), YAlign = Enum.TextYAlignment.Top }
		)
	end
	refs.touch.Visible = role == "Driver" and UserInputService.TouchEnabled
end

-- Public API -----------------------------------------------------------------------------------

function HUD.init(screenGui: ScreenGui)
	gui = screenGui
	build()
	rebuildRoleBody()

	player:GetAttributeChangedSignal("Role"):Connect(function()
		role = player:GetAttribute("Role") or "Crew"
		rebuildRoleBody()
	end)
	role = player:GetAttribute("Role") or "Crew"
	rebuildRoleBody()
end

function HUD.setPhase(p: string)
	phase = p
	if refs.startBtn then
		refs.startBtn.Visible = phase == "Prepare"
	end
end

function HUD.setCountdown(n: number)
	refs.countdown.Visible = n > 0
	refs.countdown.Text = tostring(n)
end

function HUD.setRules(ids: { string })
	for i = 1, 3 do
		local id = ids and ids[i]
		local rule = id and RulesCatalog.ById[id]
		refs.rules[i].Text = rule and string.format("%d. %s", i, rule.text) or ""
	end
end

function HUD.setRadio(active: boolean, text: string)
	refs.radio.Visible = active
	refs.radioText.Text = text or ""
end

function HUD.setRepair(kind: string, alpha: number)
	if alpha <= 0 or alpha >= 1 then
		refs.repair.Visible = false
		return
	end
	refs.repair.Visible = true
	refs.repairLabel.Text = kind == "fuse" and "Replacing fuse..." or "Restarting engine..."
	refs.repairBar.set(alpha)
end

function HUD.setAboard(list: { any })
	aboardList = list or {}
	if not refs.aboardScroll then
		return
	end
	for _, child in ipairs(refs.aboardScroll:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	if #aboardList == 0 then
		UI.label(
			refs.aboardScroll,
			"Nobody aboard.",
			{ TextSize = 12, Color = UI.Colors.Dim, Size = UDim2.new(1, 0, 0, 18) }
		)
	end
	for i, entry in ipairs(aboardList) do
		local l = UI.label(refs.aboardScroll, string.format("Seat %d · %s", entry.seat, entry.look), {
			TextSize = 11,
			Size = UDim2.new(1, -6, 0, 30),
			Color = entry.wearsRed and UI.Colors.Rule or UI.Colors.Text,
			YAlign = Enum.TextYAlignment.Top,
		})
		l.LayoutOrder = i
	end
end

local KIND_COLORS = {
	info = UI.Colors.Text,
	good = UI.Colors.Good,
	warn = UI.Colors.Warn,
	rule = UI.Colors.Rule,
	dispatch = UI.Colors.Dispatch,
	npc = UI.Colors.Npc,
}

function HUD.log(text: string, kind: string?, speaker: string?)
	logLines += 1
	local color = KIND_COLORS[kind or "info"] or UI.Colors.Text
	local line = speaker and string.format("<b>%s:</b> %s", speaker, text) or text
	local l = UI.label(refs.log, line, {
		TextSize = 12,
		Size = UDim2.new(1, -8, 0, 16),
		Color = color,
		Rich = true,
		AutoHeight = true,
		YAlign = Enum.TextYAlignment.Top,
	})
	l.LayoutOrder = logLines
	if logLines > 60 then
		for _, child in ipairs(refs.log:GetChildren()) do
			if child:IsA("TextLabel") and child.LayoutOrder <= logLines - 60 then
				child:Destroy()
			end
		end
	end
	task.defer(function()
		refs.log.CanvasPosition =
			Vector2.new(0, math.max(0, refs.log.AbsoluteCanvasSize.Y - refs.log.AbsoluteSize.Y))
	end)
end

local function setWarning(key: string, visible: boolean, text: string, color: Color3)
	local l = refs.warnings[key]
	l.Visible = visible
	l.Text = text
	l.TextColor3 = color
end

local function updateNavigator()
	if not refs.stripCells then
		return
	end
	local segs = WorldRenderer.segments()
	local start = WorldRenderer.currentIndex()
	local nextFork = nil
	for i = 1, 8 do
		local seg = segs[start + i - 1]
		local cell = refs.stripCells[i]
		if seg then
			cell.frame.Visible = true
			cell.glyph.Text = KIND_GLYPH[seg.kind] or "?"
			cell.sub.Text = seg.kind == "stop" and (seg.name or "")
				or (seg.kind == "junction" and "fork" or "")
			local colour = UI.Colors.Panel
			if seg.kind == "tunnel" then
				colour = Color3.fromRGB(40, 30, 20)
			elseif seg.kind == "junction" then
				colour = Color3.fromRGB(20, 60, 40)
			elseif string.sub(seg.kind, 1, 6) == "route0" or seg.kind == "depot_wrong" then
				colour = Color3.fromRGB(80, 15, 15)
			elseif seg.kind == "stop" then
				colour = Color3.fromRGB(30, 50, 90)
			elseif seg.kind == "depot" then
				colour = Color3.fromRGB(60, 55, 30)
			end
			if seg.echo then
				colour = Color3.fromRGB(70, 40, 80)
				cell.sub.Text = "again?"
			end
			cell.frame.BackgroundColor3 = colour
			if seg.kind == "junction" and seg.junction and not seg.junction.resolved and not nextFork then
				nextFork = seg
			end
		else
			cell.frame.Visible = false
		end
	end
	if nextFork then
		local j = nextFork.junction
		refs.navText.Text = string.format(
			"Next fork — LEFT: %s · RIGHT: %s\nOne side stays on route. Dispatch may say which road is closed.",
			j.left.label,
			j.right.label
		)
	else
		local remaining = #segs - start
		refs.navText.Text =
			string.format("%d segments to the depot. No forks in view.", math.max(0, remaining))
	end
end

function HUD.update(_dt: number)
	local clock = ClientNet.get("Clock") or 0
	refs.clock.Text = Util.formatClock(clock)
	local night = ClientNet.get("Night") or 1
	refs.night.Text =
		string.format("NIGHT %d · %s", night, string.upper(phase == "Drive" and "driving" or phase))
	local speed = ClientNet.get("Speed") or 0
	refs.speed.Text = tostring(math.floor(speed + 0.5))

	local doorOpen = ClientNet.get("DoorOpen") == true
	local lightsOn = ClientNet.get("LightsOn") ~= false
	local inTunnel = ClientNet.get("InTunnel") == true
	local engineOK = ClientNet.get("EngineOK") ~= false
	local fuseOK = ClientNet.get("FuseOK") ~= false
	local route0 = ClientNet.get("Route0") == true
	setWarning(
		"door",
		doorOpen,
		speed > 3 and "DOOR OPEN — MOVING" or "DOOR OPEN",
		speed > 3 and UI.Colors.Rule or UI.Colors.Warn
	)
	setWarning(
		"lights",
		true,
		lightsOn and (fuseOK and "LIGHTS ON" or "LIGHTS ON (NO POWER)") or "LIGHTS OFF",
		(inTunnel and lightsOn) and UI.Colors.Rule or UI.Colors.Dim
	)
	setWarning("tunnel", inTunnel, "TUNNEL", UI.Colors.Warn)
	setWarning("engine", not engineOK, "ENGINE STALLED", UI.Colors.Rule)
	setWarning("fuse", not fuseOK, "FUSE BLOWN", UI.Colors.Rule)
	setWarning("route0", route0, "ROUTE 0", UI.Colors.Rule)

	local dread = ClientNet.get("Dread") or 0
	refs.dread.set(dread / Config.DREAD_TAKEN)
	refs.dreadLabel.Text = dread >= 70 and "STATIC!!" or (dread >= 40 and "STATIC!" or "STATIC")
	refs.dreadLabel.TextColor3 = dread >= 40 and UI.Colors.Rule or UI.Colors.Dim

	refs.counts.Text = string.format(
		"Passengers %d · Fares %d · Rep %d",
		ClientNet.get("PassengerCount") or 0,
		ClientNet.get("Fares") or 0,
		player:GetAttribute("Reputation") or 0
	)

	if refs.doorBtn then
		refs.doorBtn.Text = doorOpen and "Close door" or "Open door"
		refs.lightsBtn.Text = lightsOn and "Lights off" or "Lights on"
		refs.headBtn.Text = (ClientNet.get("HeadlightsOn") == true) and "Headlights off" or "Headlights on"
	end
	if refs.mechEngine then
		refs.mechEngine.Text = engineOK and "Engine: running"
			or "Engine: STALLED — restart at the back hatch"
		refs.mechEngine.TextColor3 = engineOK and UI.Colors.Good or UI.Colors.Rule
		refs.mechFuse.Text = fuseOK and "Fuse box: OK" or "Fuse box: BLOWN — left wall, rear"
		refs.mechFuse.TextColor3 = fuseOK and UI.Colors.Good or UI.Colors.Rule
		refs.mechDoor.Text = doorOpen and "Door: open" or "Door: closed"
		refs.mechLights.Text = lightsOn and "Interior lights: on" or "Interior lights: off"
	end
	if role == "Navigator" then
		updateNavigator()
	end
end

return HUD
