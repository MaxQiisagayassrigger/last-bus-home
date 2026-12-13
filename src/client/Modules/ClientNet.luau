--[[
	ClientNet
	Thin wrapper over the remotes and the replicated State folder.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientNet = {}

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local stateFolder = ReplicatedStorage:WaitForChild("State")

function ClientNet.remote(name: string): RemoteEvent
	return remotesFolder:WaitForChild(name, 10) :: RemoteEvent
end

function ClientNet.on(name: string, handler: (...any) -> ())
	ClientNet.remote(name).OnClientEvent:Connect(function(...)
		local ok, err = pcall(handler, ...)
		if not ok then
			warn(string.format("[ClientNet] %s handler failed: %s", name, tostring(err)))
		end
	end)
end

function ClientNet.fire(name: string, ...)
	ClientNet.remote(name):FireServer(...)
end

function ClientNet.get(key: string): any
	return stateFolder:GetAttribute(key)
end

function ClientNet.onState(key: string, handler: (any) -> ())
	stateFolder:GetAttributeChangedSignal(key):Connect(function()
		handler(stateFolder:GetAttribute(key))
	end)
	handler(stateFolder:GetAttribute(key))
end

return ClientNet
