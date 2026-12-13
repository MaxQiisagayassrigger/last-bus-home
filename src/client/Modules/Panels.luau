--[[
	Panels (client)
	Everything that pops up: the boarding decision at the door, passenger inspection, fork choice,
	the end-of-run summary, and the depot menus (roster, locker, paint, decorate).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Equipment = require(Shared.Equipment)
local Decorations = require(Shared.Decorations)
local Liveries = require(Shared.Liveries)

local UI = require(script.Parent.UI)
local ClientNet = require(script.Parent.ClientNet)

local Panels = {}

local player = Players.LocalPlayer
local gui: ScreenGui
local refs: { [string]: any } = {}
local depotState = {
	layout = {},
	souvenirs = {},
	rep = 0,
	ownerName = "?",
	paint = Liveries.DEFAULT,
	unlockedDecor = {},
	unlockedLiveries = {},
}
local waitingUid: string? = nil
local inspectUid: string? = nil

local function centrePanel(name: string, width: number, height: number, yScale: number): Frame
	local f = UI.frame(gui, {
		Name = name,
		Size = UDim2.fromOffset(width, height),
		Position = UDim2.fromScale(0.5, yScale),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Transparency = 0.15,
		Visible = false,
		ZIndex = 5,
	})
	UI.pad(f, 12)
	return f
end

local function inspectButtons(
	parent: Instance,
	y: number,
	includeReflection: boolean,
	includeEvict: boolean,
	getUid: () -> string?
): Frame
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 34)
	row.Position = UDim2.fromOffset(0, y)
	row.Parent = parent
	UI.list(row, 6, true)
	local function action(label: string, id: string, color: Color3?)
		UI.button(row, label, {
			Size = UDim2.fromOffset(includeReflection and 78 or 96, 30),
			TextSize = 12,
			Color = color,
			ZIndex = 6,
		}, function()
			local uid = getUid()
			if uid then
				ClientNet.fire("InspectAction", uid, id)
			end
		end)
	end
	action("Ticket", "ticket")
	action("Luggage", "luggage")
	if includeReflection then
		action("Mirror", "reflection")
	end
	action("Ask", "ask")
	if includeEvict then
		action("EVICT", "evict", UI.Colors.Danger)
	end
	return row
end

local function build()
	-- Boarding decision -----------------------------------------------------------------
	local d = centrePanel("Decision", 520, 250, 0.62)
	refs.decision = d
	refs.decisionTitle = UI.label(d, "AT THE DOOR", {
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		Color = UI.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 20),
		ZIndex = 6,
	})
	refs.decisionLook = UI.label(d, "", {
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 24),
		YAlign = Enum.TextYAlignment.Top,
		ZIndex = 6,
	})
	refs.decisionResult = UI.label(d, "", {
		TextSize = 13,
		Color = UI.Colors.Warn,
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 70),
		YAlign = Enum.TextYAlignment.Top,
		ZIndex = 6,
	})
	inspectButtons(d, 116, false, false, function()
		return waitingUid
	end)
	refs.decisionHint = UI.label(d, "", {
		TextSize = 11,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, 154),
		ZIndex = 6,
	})
	local dRow = Instance.new("Frame")
	dRow.BackgroundTransparency = 1
	dRow.Size = UDim2.new(1, 0, 0, 44)
	dRow.Position = UDim2.fromOffset(0, 176)
	dRow.Parent = d
	UI.list(dRow, 10, true, Enum.HorizontalAlignment.Center)
	UI.button(
		dRow,
		"ADMIT",
		{ Size = UDim2.fromOffset(180, 40), Color = Color3.fromRGB(30, 90, 60), TextSize = 15, ZIndex = 6 },
		function()
			ClientNet.fire("BoardingDecision", "admit")
		end
	)
	UI.button(
		dRow,
		"DENY",
		{ Size = UDim2.fromOffset(180, 40), Color = UI.Colors.Danger, TextSize = 15, ZIndex = 6 },
		function()
			ClientNet.fire("BoardingDecision", "deny")
		end
	)

	-- Inspect (aboard) ---------------------------------------------------------------------
	local ins = centrePanel("Inspect", 520, 220, 0.6)
	refs.inspect = ins
	UI.label(ins, "PASSENGER", {
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		Color = UI.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 20),
		ZIndex = 6,
	})
	refs.inspectLook = UI.label(ins, "", {
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 24),
		YAlign = Enum.TextYAlignment.Top,
		ZIndex = 6,
	})
	refs.inspectResult = UI.label(ins, "", {
		TextSize = 13,
		Color = UI.Colors.Warn,
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 70),
		YAlign = Enum.TextYAlignment.Top,
		ZIndex = 6,
	})
	inspectButtons(ins, 120, true, true, function()
		return inspectUid
	end)
	UI.button(ins, "Close", {
		Size = UDim2.fromOffset(80, 26),
		Position = UDim2.new(1, 0, 0, 160),
		AnchorPoint = Vector2.new(1, 0),
		TextSize = 11,
		ZIndex = 6,
	}, function()
		refs.inspect.Visible = false
		inspectUid = nil
	end)

	-- Fork ------------------------------------------------------------------------------------
	local j = UI.frame(gui, {
		Name = "Junction",
		Size = UDim2.fromOffset(560, 84),
		Position = UDim2.new(0.5, 0, 0, 170),
		AnchorPoint = Vector2.new(0.5, 0),
		Transparency = 0.15,
		Visible = false,
		ZIndex = 5,
	})
	refs.junction = j
	refs.junctionTitle = UI.label(j, "FORK AHEAD", {
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Color = UI.Colors.Accent,
		Size = UDim2.new(1, -20, 0, 18),
		Position = UDim2.fromOffset(10, 4),
		XAlign = Enum.TextXAlignment.Center,
		ZIndex = 6,
	})
	refs.junctionLeft = UI.button(
		j,
		"< LEFT",
		{ Size = UDim2.fromOffset(240, 44), Position = UDim2.fromOffset(20, 30), TextSize = 14, ZIndex = 6 },
		function()
			ClientNet.fire("JunctionChoice", "left")
		end
	)
	refs.junctionRight = UI.button(j, "RIGHT >", {
		Size = UDim2.fromOffset(240, 44),
		Position = UDim2.new(1, -20, 0, 30),
		AnchorPoint = Vector2.new(1, 0),
		TextSize = 14,
		ZIndex = 6,
	}, function()
		ClientNet.fire("JunctionChoice", "right")
	end)

	-- Summary -----------------------------------------------------------------------------------
	local s = UI.frame(gui, {
		Name = "Summary",
		Size = UDim2.fromScale(0.7, 0.8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Transparency = 0.08,
		Visible = false,
		ZIndex = 10,
	})
	UI.pad(s, 20)
	refs.summary = s
	refs.summaryTitle = UI.label(
		s,
		"",
		{ Font = Enum.Font.GothamBlack, TextSize = 30, Size = UDim2.new(1, 0, 0, 40), ZIndex = 11 }
	)
	refs.summarySub = UI.label(s, "", {
		TextSize = 14,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 42),
		ZIndex = 11,
	})
	refs.summaryLeft = UI.scroll(s, {
		Size = UDim2.new(0.42, -10, 1, -130),
		Position = UDim2.fromOffset(0, 74),
		Transparency = 1,
		ZIndex = 11,
	})
	refs.summaryRight = UI.scroll(s, {
		Size = UDim2.new(0.58, -10, 1, -130),
		Position = UDim2.new(0.42, 10, 0, 74),
		Transparency = 1,
		ZIndex = 11,
	})
	UI.button(s, "CONTINUE — NEXT NIGHT", {
		Size = UDim2.fromOffset(260, 42),
		Position = UDim2.new(0.5, 0, 1, 0),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = Color3.fromRGB(30, 90, 60),
		TextSize = 15,
		ZIndex = 12,
	}, function()
		ClientNet.fire("ContinueSummary")
		refs.summary.Visible = false
	end)

	-- Generic modal for depot menus ----------------------------------------------------------------
	local m = centrePanel("Modal", 460, 360, 0.5)
	refs.modal = m
	refs.modalTitle = UI.label(m, "", {
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		Color = UI.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 22),
		ZIndex = 6,
	})
	refs.modalSub = UI.label(m, "", {
		TextSize = 12,
		Color = UI.Colors.Dim,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 24),
		YAlign = Enum.TextYAlignment.Top,
		ZIndex = 6,
	})
	refs.modalList = UI.scroll(
		m,
		{ Size = UDim2.new(1, 0, 1, -100), Position = UDim2.fromOffset(0, 58), Transparency = 1, ZIndex = 6 }
	)
	UI.button(m, "Close", {
		Size = UDim2.fromOffset(90, 30),
		Position = UDim2.new(1, 0, 1, 0),
		AnchorPoint = Vector2.new(1, 1),
		TextSize = 12,
		ZIndex = 6,
	}, function()
		refs.modal.Visible = false
	end)
end

-- Boarding ------------------------------------------------------------------------------------

function Panels.showWaiting(payload)
	if not payload or payload.phase == "boarding" then
		refs.decision.Visible = false
		waitingUid = nil
		return
	end
	waitingUid = payload.uid
	refs.decision.Visible = true
	refs.decisionTitle.Text = string.format("AT THE DOOR — %s", string.upper(payload.stopName or ""))
	refs.decisionLook.Text = payload.info.look
	refs.decisionLook.TextColor3 = payload.info.wearsRed and UI.Colors.Rule or UI.Colors.Text
	if payload.phase == "approaching" then
		refs.decisionResult.Text = "They're walking over."
	else
		refs.decisionResult.Text = ""
	end
end

function Panels.updateWaitingHint()
	if not refs.decision.Visible then
		return
	end
	local doorOpen = ClientNet.get("DoorOpen") == true
	local role = player:GetAttribute("Role")
	local decider = role == "Conductor" and "You decide."
		or "The conductor decides (or anyone, if the conductor is an NPC)."
	if doorOpen then
		refs.decisionHint.Text = string.format(
			"Door OPEN — they board on their own in about %d seconds unless someone decides. %s",
			Config.BOARD_TIMEOUT,
			decider
		)
	else
		refs.decisionHint.Text = "Door CLOSED — they'll wait a while, then give up. " .. decider
	end
end

-- Inspection -----------------------------------------------------------------------------------

function Panels.openInspect(uid: string, info, _aboard: boolean)
	inspectUid = uid
	refs.inspect.Visible = true
	refs.inspectLook.Text = info.look
	refs.inspectLook.TextColor3 = info.wearsRed and UI.Colors.Rule or UI.Colors.Text
	refs.inspectResult.Text = ""
end

function Panels.inspectResult(uid: string, action: string, text: string)
	if uid == waitingUid then
		refs.decisionResult.Text = string.format("%s: %s", string.upper(action), text)
	end
	if uid == inspectUid then
		refs.inspectResult.Text = string.format("%s: %s", string.upper(action), text)
	end
end

function Panels.closeInspect()
	refs.inspect.Visible = false
	inspectUid = nil
end

-- Fork --------------------------------------------------------------------------------------------

function Panels.showJunction(data)
	if not data then
		refs.junction.Visible = false
		return
	end
	refs.junction.Visible = true
	refs.junctionLeft.Text = "<  " .. data.left.label
	refs.junctionRight.Text = data.right.label .. "  >"
	local isDriver = player:GetAttribute("Role") == "Driver"
	refs.junctionTitle.Text = isDriver and "FORK AHEAD — steer A/D or tap a side"
		or "FORK AHEAD — tell the driver which way"
	refs.junctionLeft.Active = isDriver
	refs.junctionRight.Active = isDriver
end

-- Summary -----------------------------------------------------------------------------------------

local function line(parent: Instance, text: string, color: Color3?, size: number?, order: number)
	local l = UI.label(parent, text, {
		TextSize = size or 13,
		Color = color,
		Size = UDim2.new(1, -8, 0, 18),
		AutoHeight = true,
		YAlign = Enum.TextYAlignment.Top,
		Rich = true,
		ZIndex = 12,
	})
	l.LayoutOrder = order
	return l
end

function Panels.showSummary(data)
	refs.summary.Visible = true
	refs.summaryTitle.Text = data.title
	refs.summaryTitle.TextColor3 = data.reason == "depot" and UI.Colors.Good
		or (data.reason == "sunrise" and UI.Colors.Warn or UI.Colors.Rule)
	refs.summarySub.Text = data.subtitle
	for _, child in ipairs(refs.summaryLeft:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for _, child in ipairs(refs.summaryRight:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local left = refs.summaryLeft
	local n = 0
	local function L(text: string, color: Color3?, size: number?)
		n += 1
		line(left, text, color, size, n)
	end
	L(string.format("NIGHT %d", data.night), UI.Colors.Dim, 12)
	L(
		string.format(
			"Fares kept: <b>%d</b>%s",
			data.fares,
			data.faresBeforeCut ~= data.fares and string.format(" (of %d)", data.faresBeforeCut) or ""
		)
	)
	L(
		string.format("Reputation: <b>%+d</b>", data.repDelta),
		data.repDelta >= 0 and UI.Colors.Good or UI.Colors.Rule
	)
	L(string.format("Static at the end: %d", data.dread), UI.Colors.Dim)
	L("")
	local s = data.stats
	L(
		string.format(
			"Correct calls %d · Wrong admits %d · Wrong refusals %d",
			s.correct,
			s.wrongAdmit,
			s.wrongDeny
		)
	)
	L(
		string.format(
			"Boarded unattended %d · Evicted (human) %d · Evicted (other) %d",
			s.autoBoard,
			s.evictedHuman,
			s.evictedNonHuman
		)
	)
	L(
		string.format(
			"Vanished %d · Left at stops %d · Repairs %d · Events survived %d",
			s.vanished,
			s.missedHuman,
			s.repaired,
			s.survived
		)
	)
	L("")
	L("RULES BROKEN", UI.Colors.Dim, 12)
	if #data.rulesBroken == 0 then
		L("None. The city noticed.", UI.Colors.Good)
	else
		for _, text in ipairs(data.rulesBroken) do
			L("✕ " .. text, UI.Colors.Rule)
		end
	end
	L("")
	L("SOUVENIRS", UI.Colors.Dim, 12)
	if #data.souvenirs == 0 then
		L("Nothing followed you home.", UI.Colors.Dim)
	else
		for _, name in ipairs(data.souvenirs) do
			L("★ " .. name, UI.Colors.Warn)
		end
	end
	if #data.unlocks > 0 then
		L("")
		L("UNLOCKED", UI.Colors.Dim, 12)
		for _, text in ipairs(data.unlocks) do
			L("+ " .. text, UI.Colors.Accent)
		end
	end

	local right = refs.summaryRight
	local m = 0
	local function R(text: string, color: Color3?, size: number?)
		m += 1
		line(right, text, color, size, m)
	end
	R("WHO WAS ACTUALLY ON YOUR BUS", UI.Colors.Dim, 12)
	for _, t in ipairs(data.truth) do
		local tag = t.human and "<font color='#78dc8c'>HUMAN</font>"
			or "<font color='#eb4646'>NOT HUMAN</font>"
		R(string.format("%s · <i>%s</i>", tag, t.outcome), nil, 12)
		R(t.look, t.wearsRed and UI.Colors.Rule or UI.Colors.Text, 12)
		R("— " .. t.tell, UI.Colors.Dim, 11)
		R("")
	end
end

function Panels.hideSummary()
	refs.summary.Visible = false
end

-- Depot menus -----------------------------------------------------------------------------------------

function Panels.setDepotState(state)
	depotState = state
end

local function clearModal()
	for _, child in ipairs(refs.modalList:GetChildren()) do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function modalButton(text: string, order: number, enabled: boolean, onClick: () -> ())
	local b = UI.button(refs.modalList, text, {
		Size = UDim2.new(1, -8, 0, 36),
		TextSize = 13,
		ZIndex = 7,
		LayoutOrder = order,
		Color = enabled and UI.Colors.Button or Color3.fromRGB(28, 28, 34),
		TextColor = enabled and UI.Colors.Text or UI.Colors.Dim,
	}, function()
		if enabled then
			onClick()
		end
	end)
	b.TextXAlignment = Enum.TextXAlignment.Left
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.Parent = b
	return b
end

function Panels.openModal(kind: string, data: any)
	clearModal()
	refs.modal.Visible = true
	if kind == "roster" then
		refs.modalTitle.Text = "ROSTER — pick tonight's job"
		refs.modalSub.Text = "Empty jobs are covered by NPC coworkers. They're fine. They're not great."
		for i, roleName in ipairs(Config.ROLES) do
			modalButton(roleName, i, true, function()
				ClientNet.fire("SetRole", roleName)
				refs.modal.Visible = false
			end)
		end
		modalButton("Crew (no fixed job)", 9, true, function()
			ClientNet.fire("SetRole", "Crew")
			refs.modal.Visible = false
		end)
	elseif kind == "locker" then
		refs.modalTitle.Text = "LOCKER — one item per crew member"
		refs.modalSub.Text = "Carried for the whole shift."
		for i, item in ipairs(Equipment.List) do
			modalButton(string.format("%s — %s", item.name, item.description), i, true, function()
				ClientNet.fire("ChooseEquipment", item.id)
				refs.modal.Visible = false
			end)
		end
	elseif kind == "paint" then
		refs.modalTitle.Text = "PAINT — bus livery"
		refs.modalSub.Text = string.format(
			"Unlocked by %s's reputation (%d). Cosmetic only.",
			depotState.ownerName,
			depotState.rep
		)
		for i, livery in ipairs(Liveries.List) do
			local unlocked = table.find(depotState.unlockedLiveries, livery.id) ~= nil
			modalButton(
				unlocked and livery.name
					or string.format("%s — needs %d rep", livery.name, livery.unlockRep),
				i,
				unlocked,
				function()
					ClientNet.fire("SetPaint", livery.id)
					refs.modal.Visible = false
				end
			)
		end
	elseif kind == "decorate" then
		local slot = tostring(data)
		refs.modalTitle.Text = "DECORATE — slot " .. slot
		refs.modalSub.Text =
			string.format("%s's depot. Reputation %d unlocks more.", depotState.ownerName, depotState.rep)
		for i, decor in ipairs(Decorations.List) do
			local unlocked = table.find(depotState.unlockedDecor, decor.id) ~= nil
			local current = depotState.layout[slot] == decor.id
			local label = unlocked and decor.name
				or string.format("%s — needs %d rep", decor.name, decor.unlockRep)
			if current then
				label = "✓ " .. label
			end
			modalButton(label, i, unlocked, function()
				ClientNet.fire("PlaceDecoration", slot, decor.id)
				refs.modal.Visible = false
			end)
		end
		modalButton("Clear this slot", 99, true, function()
			ClientNet.fire("PlaceDecoration", slot, "")
			refs.modal.Visible = false
		end)
	end
end

function Panels.closeAll()
	refs.modal.Visible = false
	refs.inspect.Visible = false
	refs.decision.Visible = false
	refs.junction.Visible = false
	inspectUid = nil
	waitingUid = nil
end

function Panels.init(screenGui: ScreenGui)
	gui = screenGui
	build()
end

return Panels
