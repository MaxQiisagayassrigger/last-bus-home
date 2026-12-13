--[[
	Liveries
	Cosmetic bus paint schemes. Purely visual; unlocked with reputation.
]]

local C = Color3.fromRGB

local Liveries = {}

Liveries.List = {
	{ id = "night_blue", name = "Night Blue", body = C(38, 62, 110), trim = C(215, 220, 230), unlockRep = 0 },
	{ id = "cream", name = "Depot Cream", body = C(220, 205, 165), trim = C(90, 50, 40), unlockRep = 0 },
	{ id = "forest", name = "Forest Line", body = C(35, 80, 55), trim = C(230, 200, 90), unlockRep = 15 },
	{ id = "midnight", name = "Midnight", body = C(22, 22, 28), trim = C(120, 220, 255), unlockRep = 35 },
	{ id = "route0", name = "Route 0", body = C(60, 12, 12), trim = C(200, 30, 30), unlockRep = 60 },
}

Liveries.ById = {}
for _, l in ipairs(Liveries.List) do
	Liveries.ById[l.id] = l
end

Liveries.DEFAULT = "night_blue"

return Liveries
