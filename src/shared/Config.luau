--[[
	Config
	Tunable numbers shared by server and client. The world is rendered on the client and moves
	*past* an anchored bus, so all geometry here is expressed in "bus space":
	  +Z is forward, the bus is centred on the origin, the road surface is y = 0.
]]

local Config = {}

-- World / route geometry ------------------------------------------------------------
Config.SEGMENT_LENGTH = 90 -- studs; segment k is centred on z = k * SEGMENT_LENGTH - distance
Config.ROAD_WIDTH = 28 -- kerb to kerb; the sidewalks are 8 wide beyond that
Config.RENDER_BEHIND = 1 -- segments kept behind the bus
Config.RENDER_AHEAD = 3 -- segments built ahead of the bus (the fog hides anything further)

-- Bus geometry ------------------------------------------------------------------------
-- BusBuilder derives every part from these, so the bus can be resized here alone.
-- Limits: the road is ROAD_WIDTH wide (tunnel walls just outside it), the depot opening is 26
-- wide and 14 tall, and the depot hall / route segment is SEGMENT_LENGTH long.
Config.BUS_LENGTH = 56
Config.BUS_WIDTH = 14
Config.BUS_HEIGHT = 10 -- underside of the roof, measured from the road
Config.BUS_FLOOR_Y = 2 -- top surface of the floor
Config.DOOR_Z = 21 -- front door centre along the bus (right-hand side)
Config.DOOR_WIDTH = 5 -- two folding leaves
Config.DOOR_X = Config.BUS_WIDTH / 2
Config.STOP_WINDOW = 8 -- how close the door has to be to a stop to count as "stopped there"
Config.BOARD_START = Vector3.new(15, 0, 0) -- where a waiting passenger stands (segment-local, on the kerb)

-- Driving -----------------------------------------------------------------------------
Config.MAX_SPEED = 32 -- studs / second
Config.ACCEL = 9
Config.BRAKE = 18
Config.COAST = 3
Config.STALL_DECEL = 10
Config.JUNCTION_CHOICE_LEAD = 40 -- studs before a junction segment when the choice opens
Config.JUNCTION_CHOICE_TAIL = 10 -- studs past centre when it closes

-- Shift timing ------------------------------------------------------------------------
Config.SHIFT_SECONDS = 720 -- real seconds from 00:00 to 06:00 (sunrise)
Config.SUMMARY_SECONDS = 45
Config.START_COUNTDOWN = 4

-- Boarding / passengers ---------------------------------------------------------------
Config.APPROACH_SECONDS = 2.2
Config.BOARD_TIMEOUT = 9 -- seconds the door may be open before a waiting passenger boards on their own
Config.INSPECT_RANGE = 12
Config.DECISION_TIMEOUT = 25 -- if the bus sits with the door closed this long, they walk away

-- Events / dread ----------------------------------------------------------------------
Config.EVENT_FIRST_DELAY = 55
Config.EVENT_INTERVAL_MIN = 65
Config.EVENT_INTERVAL_MAX = 110
Config.DREAD_DECAY_PER_SECOND = 0.12
Config.DREAD_REPEAT_ROAD = 40
Config.DREAD_ROUTE0 = 70
Config.DREAD_TAKEN = 100
Config.NONHUMAN_DREAD_PER_SECOND = 0.15
Config.PHANTOM_PATIENCE = 90 -- seconds a phantom rides before someone "gets off"

-- Repairs -----------------------------------------------------------------------------
Config.REPAIR_SECONDS = 4
Config.REPAIR_SECONDS_TOOLKIT = 2
Config.REPAIR_RANGE = 9
Config.NPC_REPAIR_DELAY = 9

-- Economy -----------------------------------------------------------------------------
Config.REP_COMPLETE = 10
Config.REP_CORRECT_DECISION = 2
Config.REP_WRONG_DENY = -3
Config.REP_HUMAN_EVICTED = -5
Config.REP_WRONG_DEPOT = -10
Config.REP_ANSWER_DISPATCH = 2

Config.ROLES = { "Driver", "Conductor", "Navigator", "Mechanic" }
Config.NPC_NAMES = { Conductor = "Dee", Navigator = "Marisol", Mechanic = "Wrench" }

Config.DATASTORE_NAME = "LastBusHome_v1"

-- Sounds ship with the Roblox client, so they need no asset upload. Missing ones fail silently.
Config.SOUNDS = {
	Ping = "rbxasset://sounds/electronicpingshort.wav",
	Ghost = "rbxasset://sounds/HalloweenGhost.wav",
	Lightning = "rbxasset://sounds/HalloweenLightning.wav",
	Snap = "rbxasset://sounds/snap.mp3",
	Swoosh = "rbxasset://sounds/swoosh.wav",
	Button = "rbxasset://sounds/button.wav",
	Bass = "rbxasset://sounds/bass.mp3",
	Ouch = "rbxasset://sounds/uuhhh.mp3",
}

return Config
