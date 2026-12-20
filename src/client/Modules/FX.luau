--[[
	FX (client)
	Sounds, camera shake, a red vignette, and the sway on turns. All driven by the "FX" remote.
]]

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)

local WorldRenderer = require(script.Parent.WorldRenderer)

local FX = {}

local sounds: { [string]: Sound } = {}
local shake = 0
local vignette: Frame
local rng = Random.new()

local function sound(name: string, volume: number): Sound?
	local id = Config.SOUNDS[name]
	if not id then
		return nil
	end
	local s = sounds[name]
	if not s then
		s = Instance.new("Sound")
		s.Name = name
		s.SoundId = id
		s.Volume = volume
		s.Parent = SoundService
		sounds[name] = s
	end
	s.Volume = volume
	return s
end

local function play(name: string, volume: number?, pitch: number?)
	local s = sound(name, volume or 0.5)
	if s then
		s.PlaybackSpeed = pitch or 1
		pcall(function()
			s:Play()
		end)
	end
end

local function flash(color: Color3, strength: number)
	vignette.BackgroundColor3 = color
	vignette.BackgroundTransparency = 1 - strength
end

function FX.init(gui: ScreenGui)
	vignette = Instance.new("Frame")
	vignette.Name = "Vignette"
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.Position = UDim2.fromScale(0, 0)
	vignette.BackgroundColor3 = Color3.fromRGB(180, 20, 20)
	vignette.BackgroundTransparency = 1
	vignette.BorderSizePixel = 0
	vignette.ZIndex = 0
	vignette.Parent = gui

	RunService:BindToRenderStep("LBH_Shake", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if shake > 0.001 then
			local cam = workspace.CurrentCamera
			if cam then
				cam.CFrame = cam.CFrame
					* CFrame.Angles(
						rng:NextNumber(-shake, shake) * 0.02,
						rng:NextNumber(-shake, shake) * 0.02,
						0
					)
			end
			shake *= math.max(0, 1 - dt * 3)
		end
		if vignette.BackgroundTransparency < 1 then
			vignette.BackgroundTransparency = math.min(1, vignette.BackgroundTransparency + dt * 0.8)
		end
	end)
end

function FX.play(kind: string)
	if kind == "rule_break" then
		play("Bass", 0.8, 0.6)
		flash(Color3.fromRGB(200, 20, 20), 0.55)
		shake = 1.2
	elseif kind == "whisper" or kind == "vanish" then
		play("Ghost", 0.5, kind == "vanish" and 0.8 or 1)
		flash(Color3.fromRGB(40, 0, 60), 0.3)
	elseif kind == "radio" then
		play("Ping", 0.6, 1)
	elseif kind == "radio_name" then
		play("Ping", 0.7, 0.5)
		flash(Color3.fromRGB(60, 20, 90), 0.25)
	elseif kind == "blackout" then
		play("Snap", 0.7, 0.7)
		shake = 0.6
	elseif kind == "stall" then
		play("Bass", 0.7, 0.4)
		shake = 0.8
	elseif kind == "evict" then
		play("Swoosh", 0.6, 0.9)
	elseif kind == "repeat" then
		play("Ping", 0.5, 0.4)
		flash(Color3.fromRGB(80, 40, 120), 0.3)
	elseif kind == "wrong_turn" then
		play("Swoosh", 0.5, 0.6)
		flash(Color3.fromRGB(20, 30, 50), 0.25)
		shake = 0.4
	elseif kind == "route0_enter" then
		play("Lightning", 0.7, 0.8)
		flash(Color3.fromRGB(180, 10, 10), 0.6)
		shake = 1
	elseif kind == "route0_exit" then
		play("Ping", 0.5, 1.4)
	elseif kind == "taken" then
		play("Lightning", 0.9, 0.5)
		flash(Color3.fromRGB(120, 0, 0), 0.8)
		shake = 2
	elseif kind == "shift_start" then
		play("Button", 0.6, 1)
	elseif kind == "souvenir" then
		play("Button", 0.5, 1.6)
	elseif kind == "door_open" or kind == "door_close" then
		play("Button", 0.35, 0.8)
	elseif kind == "turn_left" then
		WorldRenderer.sway(1)
		play("Swoosh", 0.3, 0.7)
	elseif kind == "turn_right" then
		WorldRenderer.sway(-1)
		play("Swoosh", 0.3, 0.7)
	end
end

return FX
