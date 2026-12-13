--[[
	Equipment
	One item per crew member per shift, chosen at the depot locker.
]]

local Equipment = {}

Equipment.List = {
	{
		id = "flashlight",
		name = "Flashlight",
		description = "Press F to light up the aisle. Useful when the fuse goes.",
	},
	{
		id = "toolkit",
		name = "Toolkit",
		description = "Repairs take half as long.",
	},
	{
		id = "charm",
		name = "Lucky Charm",
		description = "The crew's first broken rule tonight costs half the dread.",
	},
}

Equipment.ById = {}
for _, item in ipairs(Equipment.List) do
	Equipment.ById[item.id] = item
end

Equipment.DEFAULT = "flashlight"

return Equipment
