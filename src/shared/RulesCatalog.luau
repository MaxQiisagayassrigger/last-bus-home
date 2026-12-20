--[[
	RulesCatalog
	Every rule the night can hand you. The server picks three per shift (Night 1 is always the
	canonical trio from the pitch). Checks live in server/Modules/RuleEngine; this file holds the
	text, penalties and which consequence fires so the client can display everything.
]]

local RulesCatalog = {}

RulesCatalog.List = {
	{
		id = "no_red",
		text = "Never stop for passengers wearing red.",
		short = "No red passengers",
		dread = 22,
		consequence = "flicker_whisper",
		tip = "Red is red. A scarf counts. Keep rolling and let them watch you go.",
	},
	{
		id = "tunnel_lights",
		text = "Keep the lights off inside tunnels.",
		short = "Lights off in tunnels",
		dread = 18,
		consequence = "tunnel_extends",
		tip = "The switch is by the door. Someone should be standing next to it before every tunnel.",
	},
	{
		id = "radio_name",
		text = "If the radio says your name, don't answer.",
		short = "Don't answer your name",
		dread = 26,
		consequence = "caller_joins",
		tip = "Dispatch never uses names. If you hear one, nobody touches the radio.",
	},
	{
		id = "door_moving",
		text = "Never drive with the door open.",
		short = "Door shut while moving",
		dread = 16,
		consequence = "passenger_falls",
		tip = "Close it before the driver touches the throttle. Every time.",
	},
	{
		id = "never_dark",
		text = "Never let the bus go dark outside a tunnel.",
		short = "Never go dark outside",
		dread = 18,
		consequence = "phantom",
		tip = "Blown fuse? Fix it fast. Things board a dark bus without asking.",
	},
	{
		id = "marked_stops",
		text = "Do not stop anywhere except marked stops.",
		short = "Marked stops only",
		dread = 20,
		consequence = "stranger",
		tip = "A stall counts if you sit in it. The mechanic needs to be quick.",
	},
	{
		id = "shortcut_load",
		text = "Never take a shortcut with more than three passengers aboard.",
		short = "No shortcuts when full",
		dread = 24,
		consequence = "route0",
		tip = "Count heads before the fork. The shortcut knows how many you are carrying.",
	},
	{
		id = "ticketless",
		text = "Anyone without a valid ticket must be off before the next stop.",
		short = "No ticket, no ride",
		dread = 15,
		consequence = "ticketless_turns",
		tip = "Check tickets as soon as they sit down. Evict before the next shelter.",
	},
	{
		id = "door_between_stops",
		text = "Never open the door between stops.",
		short = "Door shut between stops",
		dread = 19,
		consequence = "phantom",
		tip = "The door is only for shelters. Opened anywhere else, it is an invitation.",
	},
}

RulesCatalog.ById = {}
for _, rule in ipairs(RulesCatalog.List) do
	RulesCatalog.ById[rule.id] = rule
end

RulesCatalog.CANONICAL = { "no_red", "tunnel_lights", "radio_name" }

-- Deterministically pick tonight's rules for a given night index and seed.
function RulesCatalog.pickForNight(night: number, rng: Random): { string }
	if night <= 1 then
		return table.clone(RulesCatalog.CANONICAL)
	end
	local pool = {}
	for _, rule in ipairs(RulesCatalog.List) do
		table.insert(pool, rule.id)
	end
	-- Fisher-Yates with the seeded RNG
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local picked = { pool[1], pool[2], pool[3] }
	-- Always keep at least one of the canonical three so the night feels like the same game.
	local hasCanonical = false
	for _, id in ipairs(picked) do
		if table.find(RulesCatalog.CANONICAL, id) then
			hasCanonical = true
		end
	end
	if not hasCanonical then
		picked[3] = RulesCatalog.CANONICAL[rng:NextInteger(1, #RulesCatalog.CANONICAL)]
	end
	return picked
end

return RulesCatalog
