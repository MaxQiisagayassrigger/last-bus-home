--[[
	Input (client)
	Driver controls (keyboard + on-screen touch buttons) and the flashlight key. The VehicleSeat
	also replicates throttle/steer on its own; the DriveInput remote is the fresher, explicit path
	and the only one touch devices have.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local ClientNet = require(script.Parent.ClientNet)

local Input = {}

local player = Players.LocalPlayer
local keys = { forward = false, back = false, left = false, right = false }
local touch = { up = false, down = false, left = false, right = false }
local lastSent = { throttle = 0, steer = 0, at = 0 }

local function isDriving(): boolean
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and seat.Name == "DriverSeat"
end

local function current(): (number, number)
	local throttle = 0
	local steer = 0
	if keys.forward or touch.up then
		throttle += 1
	end
	if keys.back or touch.down then
		throttle -= 1
	end
	if keys.right or touch.right then
		steer += 1
	end
	if keys.left or touch.left then
		steer -= 1
	end
	return throttle, steer
end

local KEYMAP = {
	[Enum.KeyCode.W] = "forward",
	[Enum.KeyCode.Up] = "forward",
	[Enum.KeyCode.S] = "back",
	[Enum.KeyCode.Down] = "back",
	[Enum.KeyCode.A] = "left",
	[Enum.KeyCode.Left] = "left",
	[Enum.KeyCode.D] = "right",
	[Enum.KeyCode.Right] = "right",
}

function Input.init(touchButtons: { [string]: TextButton })
	UserInputService.InputBegan:Connect(function(input, _processed)
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local key = KEYMAP[input.KeyCode]
		if key then
			keys[key] = true
		elseif input.KeyCode == Enum.KeyCode.F then
			ClientNet.fire("ToggleFlashlight")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local key = KEYMAP[input.KeyCode]
		if key then
			keys[key] = false
		end
	end)

	for name, button in pairs(touchButtons) do
		button.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				touch[name] = true
			end
		end)
		button.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				touch[name] = false
			end
		end)
	end

	RunService.Heartbeat:Connect(function()
		if not isDriving() then
			return
		end
		local throttle, steer = current()
		local now = os.clock()
		local changed = throttle ~= lastSent.throttle or steer ~= lastSent.steer
		local keepAlive = (throttle ~= 0 or steer ~= 0) and now - lastSent.at > 0.25
		if changed or keepAlive then
			lastSent.throttle, lastSent.steer, lastSent.at = throttle, steer, now
			ClientNet.fire("DriveInput", throttle, steer)
		end
	end)
end

return Input
