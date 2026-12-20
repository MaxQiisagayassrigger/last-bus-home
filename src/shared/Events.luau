--[[
	Events
	The supernatural events. Logic lives in server/Modules/EventManager;
	this file is the catalogue the client uses for names, log lines and souvenirs.
]]

local Events = {}

Events.List = {
	{
		id = "radio_call",
		name = "The Radio",
		description = "Dispatch calls. Usually it's dispatch.",
		souvenir = { id = "radio_log", name = "Radio Log Page" },
	},
	{
		id = "blackout",
		name = "Blackout",
		description = "The fuse goes. The interior lights die and won't come back until someone fixes the box.",
		souvenir = { id = "burnt_fuse", name = "Burnt Fuse" },
	},
	{
		id = "engine_stall",
		name = "Engine Stall",
		description = "The engine cuts out. You are now stopped somewhere that is not a stop.",
		souvenir = { id = "spark_plug", name = "Blackened Spark Plug" },
	},
	{
		id = "phantom",
		name = "Extra Passenger",
		description = "Someone is sitting in a seat nobody filled.",
		souvenir = { id = "blank_ticket", name = "Blank Ticket" },
	},
	{
		id = "route0",
		name = "Route 0",
		description = "The road ahead is not on the map.",
		souvenir = { id = "route0_transfer", name = "Route 0 Transfer" },
	},
	{
		id = "wrong_turn",
		name = "Wrong Turn",
		description = "The wheel turns itself onto a street that isn't on any map. It bends back eventually.",
		souvenir = { id = "wrong_street_map", name = "Map of a Street That Isn't There" },
	},
}

Events.ById = {}
for _, e in ipairs(Events.List) do
	Events.ById[e.id] = e
end

-- Every souvenir that can exist, for the trophy shelf and the summary screen.
Events.Souvenirs = {
	radio_log = { name = "Radio Log Page", color = Color3.fromRGB(230, 225, 200) },
	burnt_fuse = { name = "Burnt Fuse", color = Color3.fromRGB(60, 50, 45) },
	spark_plug = { name = "Blackened Spark Plug", color = Color3.fromRGB(90, 90, 95) },
	blank_ticket = { name = "Blank Ticket", color = Color3.fromRGB(240, 240, 240) },
	route0_transfer = { name = "Route 0 Transfer", color = Color3.fromRGB(150, 30, 30) },
	wrong_street_map = { name = "Map of a Street That Isn't There", color = Color3.fromRGB(80, 85, 70) },
	red_ticket = { name = "Red Ticket", color = Color3.fromRGB(200, 30, 30) },
	humming_case = { name = "Humming Briefcase", color = Color3.fromRGB(70, 50, 35) },
	yellow_raincoat = { name = "Yellow Raincoat", color = Color3.fromRGB(235, 200, 40) },
	red_scarf = { name = "Red Scarf", color = Color3.fromRGB(190, 40, 40) },
	spare_keys = { name = "Spare Keys (yours)", color = Color3.fromRGB(200, 180, 90) },
	clipboard = { name = "Inspector's Clipboard", color = Color3.fromRGB(200, 200, 205) },
	route0_ticket = { name = "Route 0 Ticket", color = Color3.fromRGB(210, 210, 220) },
	first_sunrise = { name = "First Sunrise", color = Color3.fromRGB(255, 190, 90) },
	wrong_depot = { name = "Photo of the Other Depot", color = Color3.fromRGB(40, 40, 50) },
}

return Events
