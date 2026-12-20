--[[
	Encounters
	The sixteen passengers a route can put at a shelter tonight, plus the phantom (who is never
	at a shelter; it simply appears in a seat). Everything the conductor can discover lives here so
	the client can render the passenger and the server can judge the crew's decisions.

	Fields
	  look        what you see from the door
	  rig         RigBuilder colours and props (skin / shirt / pants / hair / hat / hood / scarf /
	              vest / hardhat / collar / headphones / cone / glasses / luggage / faceless / scale)
	  wearsRed    true if any visible garment is red (rule "no_red")
	  ticket      text shown by "Check ticket"
	  ticketValid false = boarding them counts as ticketless
	  luggage     text shown by "Check luggage"
	  reflection  false = the mirror shows an empty seat
	  lines       what they say when asked (cycled)
	  human       the truth, revealed in the summary
	  admit       the correct decision at the door
	  fare        coins if admitted and human
	  tell        one-line explanation for the summary screen
	  souvenir    dropped if evicted/denied correctly (non-humans only)
	  onBoard     side effect if they ride: "route0" | "vanish" | "dread" | nil
	  route0Only  only ever appears inside Route 0
]]

local C = Color3.fromRGB

local Encounters = {}

Encounters.List = {
	{
		id = "nurse",
		look = "A woman in blue scrubs, eyes half closed. She smells like antiseptic and coffee.",
		rig = {
			skin = C(110, 75, 55),
			shirt = C(60, 110, 190),
			pants = C(50, 90, 160),
			hair = C(30, 20, 15),
			shoes = C(240, 240, 240),
			luggage = { kind = "tote", color = C(200, 190, 170) },
		},
		wearsRed = false,
		ticket = "NIGHT PASS · Route 12 · Valid tonight · A. OKAFOR",
		ticketValid = true,
		luggage = "A tote bag: lunchbox, paperback, a badge on a lanyard that says MERCY GENERAL.",
		reflection = true,
		lines = {
			"Long shift. Longer bus.",
			"Wake me before Mercy General, would you?",
			"Is it always this quiet after midnight?",
		},
		human = true,
		admit = true,
		fare = 6,
		tell = "Just a nurse going home. She snored.",
	},
	{
		id = "headphones",
		look = "A teenager in a grey hoodie with enormous headphones. Nods at nothing in particular.",
		rig = {
			skin = C(230, 195, 165),
			shirt = C(105, 105, 110),
			pants = C(40, 40, 45),
			hair = C(60, 40, 25),
			headphones = true,
		},
		wearsRed = false,
		ticket = "STUDENT PASS · Route 12 · Valid tonight · J. RAMOS",
		ticketValid = true,
		luggage = "No bag. A phone at 3% battery.",
		reflection = true,
		lines = { "...", "Huh? Oh. Yeah. Fine.", "Can you turn the lights down a bit?" },
		human = true,
		admit = true,
		fare = 4,
		tell = "A kid with headphones. He didn't hear a single thing that happened tonight.",
	},
	{
		id = "red_raincoat",
		look = "A man in a bright red raincoat on a dry night. He is smiling before he sees you.",
		rig = {
			skin = C(235, 220, 210),
			shirt = C(40, 30, 30),
			pants = C(40, 30, 30),
			hood = C(200, 30, 30),
			shoes = C(30, 30, 30),
		},
		wearsRed = true,
		ticket = "The ticket is red. There is nothing printed on it.",
		ticketValid = false,
		luggage = "Nothing. His hands never leave his pockets.",
		reflection = false,
		lines = { "You stopped.", "I like this bus.", "Which one of you is driving?" },
		human = false,
		admit = false,
		fare = 0,
		tell = "Wears red. Was never a passenger. Was never really waiting for a bus.",
		souvenir = { id = "red_ticket", name = "Red Ticket" },
		onBoard = "vanish",
	},
	{
		id = "briefcase",
		look = "A businessman in a rumpled suit holding a briefcase very tightly. The briefcase hums.",
		rig = {
			skin = C(215, 175, 145),
			shirt = C(45, 45, 60),
			pants = C(35, 35, 45),
			hair = C(40, 30, 25),
			luggage = { kind = "briefcase", color = C(70, 50, 35) },
		},
		wearsRed = false,
		ticket = "SINGLE · Route 12 · Destination: CENTRAL DEPOT · Tonight",
		ticketValid = true,
		luggage = "The briefcase is warm. Something inside ticks slightly out of time with the engine.",
		reflection = true,
		lines = {
			"I need to reach the depot before you do.",
			"Do not touch the case.",
			"Are we early? We should be early.",
		},
		human = false,
		admit = false,
		fare = 0,
		tell = "Passengers don't buy tickets to the depot. Nothing human wants to be there before the crew.",
		souvenir = { id = "humming_case", name = "Humming Briefcase" },
		onBoard = "dread",
	},
	{
		id = "birdcage",
		look = "An old woman with a birdcage under a cloth. The cage is silent.",
		rig = {
			skin = C(225, 200, 180),
			shirt = C(150, 120, 170),
			pants = C(60, 50, 70),
			hair = C(200, 200, 205),
			glasses = true,
			scale = 0.92,
			luggage = { kind = "cage", color = C(90, 80, 70) },
		},
		wearsRed = false,
		ticket = "SENIOR PASS · Route 12 · Valid: YESTERDAY · M. VÁSQUEZ",
		ticketValid = false,
		luggage = "Under the cloth, a small yellow bird is asleep. It breathes.",
		reflection = true,
		lines = {
			"He doesn't like the dark, so I keep him covered.",
			"Is my pass still good? They keep changing them.",
			"You are a kind driver.",
		},
		human = true,
		admit = true,
		fare = 3,
		tell = "Her pass expired at midnight. She's still just an old woman with a bird.",
	},
	{
		id = "yellow_girl",
		look = "A girl in a yellow raincoat with no shoes. She is looking directly at the driver.",
		rig = {
			skin = C(240, 235, 230),
			shirt = C(235, 200, 40),
			pants = C(235, 200, 40),
			hood = C(235, 200, 40),
			barefoot = true,
			faceless = true,
			scale = 0.75,
		},
		wearsRed = false,
		ticket = "A ticket with nothing printed on either side. It is damp.",
		ticketValid = false,
		luggage = "None. Her feet leave no wet prints.",
		reflection = false,
		lines = {
			"I'm going where the bus goes.",
			"You can't see me in the window. That's okay.",
			"Don't tell the others.",
		},
		human = false,
		admit = false,
		fare = 0,
		tell = "No shoes, no reflection, no ticket. Not a girl.",
		souvenir = { id = "yellow_raincoat", name = "Yellow Raincoat" },
		onBoard = "dread",
	},
	{
		id = "worker",
		look = "A construction worker in an orange vest, covered in dust, holding a thermos.",
		rig = {
			skin = C(160, 110, 80),
			shirt = C(90, 90, 100),
			pants = C(70, 60, 55),
			vest = C(240, 130, 30),
			hardhat = C(240, 200, 40),
			luggage = { kind = "thermos", color = C(120, 120, 130) },
		},
		wearsRed = false,
		ticket = "WORKER PASS · Route 12 · Valid tonight · D. KOWALSKI",
		ticketValid = true,
		luggage = "A hard hat and a thermos of terrible coffee.",
		reflection = true,
		lines = {
			"Fifth Street's closed past the overpass. Take the tunnel side at the fork.",
			"Long night for everyone.",
			"Don't stop for the red coat guy. Everyone knows that.",
		},
		human = true,
		admit = true,
		fare = 5,
		tell = "Knew the roads. Knew the rules. Fell asleep by the second tunnel.",
	},
	{
		id = "red_scarf",
		look = "A tidy older man in a brown coat and a long red scarf. He checks his watch, then checks it again.",
		rig = {
			skin = C(220, 190, 165),
			shirt = C(110, 80, 55),
			pants = C(60, 45, 35),
			hair = C(170, 170, 175),
			scarf = C(200, 30, 30),
		},
		wearsRed = true,
		ticket = "SINGLE · Route 12 · Valid tonight · (the name has been scratched out)",
		ticketValid = true,
		luggage = "A leather satchel. It is empty.",
		reflection = true,
		lines = {
			"Right on time.",
			"Cold night. Hence the scarf.",
			"You know the rule about red, I assume. Everyone does.",
		},
		human = false,
		admit = false,
		fare = 0,
		tell = "A scarf is red. The rule doesn't care how polite he is.",
		souvenir = { id = "red_scarf", name = "Red Scarf" },
		onBoard = "vanish",
	},
	{
		id = "lookalike",
		look = "A man in a bus company uniform identical to yours. His face is hard to focus on.",
		rig = {
			skin = C(210, 200, 200),
			shirt = C(40, 70, 120),
			pants = C(30, 45, 80),
			hat = C(40, 70, 120),
			faceless = true,
			luggage = { kind = "keys", color = C(200, 180, 90) },
		},
		wearsRed = false,
		ticket = "STAFF PASS · Route 12 · Name: %DRIVER%",
		ticketValid = true,
		luggage = "A ring of bus keys. They are your keys.",
		reflection = false,
		lines = {
			"Move over. I'm driving the rest of the way.",
			"You look tired, %DRIVER%.",
			"I'll take it from here.",
		},
		human = false,
		admit = false,
		fare = 0,
		tell = "The ticket had the driver's name on it. There is only one driver tonight.",
		souvenir = { id = "spare_keys", name = "Spare Keys (yours)" },
		onBoard = "dread",
	},
	{
		id = "priest",
		look = "A priest with a dripping umbrella. It has not rained in weeks.",
		rig = {
			skin = C(200, 160, 130),
			shirt = C(25, 25, 30),
			pants = C(25, 25, 30),
			hair = C(40, 30, 30),
			collar = C(240, 240, 240),
			luggage = { kind = "umbrella", color = C(20, 20, 20) },
		},
		wearsRed = false,
		ticket = "SINGLE · Route 12 · Valid tonight · FR. ADEYEMI",
		ticketValid = true,
		luggage = "A wet umbrella and a paper bag with two oranges.",
		reflection = true,
		lines = {
			"The sprinklers at St. Anne's come on at midnight. I never learn.",
			"Bless this bus, I suppose.",
			"Do you always drive with the lights like that?",
		},
		human = true,
		admit = true,
		fare = 5,
		tell = "The umbrella was from the church sprinklers. He was exactly what he looked like.",
	},
	{
		id = "bundle",
		look = "A woman holding a bundled blanket close to her chest. She rocks it gently.",
		rig = {
			skin = C(190, 140, 110),
			shirt = C(90, 140, 120),
			pants = C(50, 60, 60),
			hair = C(60, 40, 30),
			luggage = { kind = "bundle", color = C(240, 240, 235) },
		},
		wearsRed = false,
		ticket = "SINGLE · Route 12 · Valid tonight · S. LINDQVIST",
		ticketValid = true,
		luggage = "The blanket moves. A tiny hand. It's a baby, asleep at last.",
		reflection = true,
		lines = {
			"Please, quietly. She only just went down.",
			"The car wouldn't start. This was the only bus.",
			"Thank you. Really.",
		},
		human = true,
		admit = true,
		fare = 6,
		tell = "A mother and a sleeping baby. The scariest thing about her was the argument you had.",
	},
	{
		id = "student",
		look = "A drunk student wearing a traffic cone. He salutes the bus.",
		rig = { skin = C(235, 205, 180), shirt = C(60, 160, 90), pants = C(40, 50, 90), cone = true },
		wearsRed = false,
		ticket = "STUDENT PASS · Route 12 · Valid tonight · T. NGUYEN",
		ticketValid = true,
		luggage = "A traffic cone. Its origin is unclear.",
		reflection = true,
		lines = {
			"Is this the party bus?",
			"You're doing great, driver. Great job.",
			"I'm gonna sit down now.",
		},
		human = true,
		admit = true,
		fare = 4,
		tell = "A student who will not remember this bus. Lucky him.",
	},
	{
		id = "inspector",
		look = "A man in a grey company uniform with a clipboard. He asks to see YOUR ticket.",
		rig = {
			skin = C(225, 215, 205),
			shirt = C(120, 120, 125),
			pants = C(70, 70, 75),
			hat = C(90, 90, 95),
			luggage = { kind = "clipboard", color = C(200, 200, 205) },
		},
		wearsRed = false,
		ticket = "INSPECTOR · ALL ROUTES · ALL NIGHTS",
		ticketValid = false,
		luggage = "The clipboard lists tonight's crew by name. The last column is blank.",
		reflection = true,
		lines = {
			"Routine inspection. Nothing to worry about.",
			"Your rules board is out of date.",
			"I'll need everyone's names. For the form.",
		},
		human = false,
		admit = false,
		fare = 0,
		tell = "The company doesn't run inspections after midnight. Nobody does.",
		souvenir = { id = "clipboard", name = "Inspector's Clipboard" },
		onBoard = "dread",
	},
	{
		id = "suitcase",
		look = "An elderly man with a battered suitcase. He keeps checking the destination board that isn't there.",
		rig = {
			skin = C(210, 180, 150),
			shirt = C(140, 130, 110),
			pants = C(80, 70, 60),
			hat = C(90, 80, 70),
			scale = 0.95,
			luggage = { kind = "suitcase", color = C(120, 60, 40) },
		},
		wearsRed = false,
		ticket = "SINGLE · Route 12 · Valid tonight · H. BRANDT",
		ticketValid = true,
		luggage = "The suitcase tag reads HARBOUR STREET. He says he's going to the hospital.",
		reflection = true,
		lines = {
			"Harbour Street... no. No, the hospital. My wife.",
			"Is this the 12? It used to be the 12.",
			"Forgive me. It's late.",
		},
		human = true,
		admit = true,
		fare = 5,
		tell = "Forgetful, frightened, human. The contradiction was just grief.",
	},
	{
		id = "route0_child",
		look = "A small child, alone, holding a ticket up for you to read. Their face is turned away.",
		rig = {
			skin = C(230, 230, 235),
			shirt = C(200, 200, 210),
			pants = C(200, 200, 210),
			faceless = true,
			scale = 0.62,
		},
		wearsRed = false,
		ticket = "ROUTE 0 · NO DESTINATION · NO DATE",
		ticketValid = false,
		luggage = "None.",
		reflection = false,
		lines = { "You're on my route now.", "It isn't far.", "Don't count me." },
		human = false,
		admit = false,
		fare = 0,
		tell = "Route 0 is not on any map. The child was its ticket.",
		souvenir = { id = "route0_ticket", name = "Route 0 Ticket" },
		onBoard = "route0",
	},
	{
		id = "bride",
		look = "A woman in a white wedding dress holding a bouquet. The hem is wet, though the street is dry.",
		rig = {
			skin = C(232, 214, 196),
			shirt = C(240, 237, 228),
			pants = C(240, 237, 228),
			hood = C(240, 237, 228),
			shoes = C(240, 240, 240),
			luggage = { kind = "bundle", color = C(238, 230, 210) },
		},
		wearsRed = false,
		ticket = "SINGLE · Route 12 · Destination: ST. ANNE'S · Valid tonight · (no name)",
		ticketValid = true,
		luggage = "A bouquet of white roses in damp paper. Every flower is open. None of them smell of anything.",
		reflection = false,
		lines = {
			"He's waiting at the church. He's been waiting a while.",
			"Don't be late. Please don't be late.",
			"I've been standing here since the flowers were fresh.",
		},
		human = false,
		admit = false,
		fare = 0,
		tell = "Fifty years in a wedding dress at a shelter, waiting for a wedding that finished without her.",
		souvenir = { id = "bouquet", name = "Bouquet" },
		onBoard = "dread",
	},
}

-- The phantom is not a shelter encounter; it appears in a seat during the "phantom" event.
Encounters.Phantom = {
	id = "phantom",
	look = "Someone is sitting there. You did not let anyone on at the last stop.",
	rig = {
		skin = C(120, 120, 125),
		shirt = C(70, 70, 75),
		pants = C(70, 70, 75),
		shoes = C(70, 70, 75),
		faceless = true,
	},
	wearsRed = false,
	ticket = "There is no ticket. Their hand is empty and they hold it out anyway.",
	ticketValid = false,
	luggage = "Nothing.",
	reflection = false,
	lines = { "I've always been here.", "The count is wrong.", "Someone will get off soon." },
	human = false,
	admit = false,
	fare = 0,
	tell = "It boarded when nobody was looking. It always does.",
	souvenir = { id = "blank_ticket", name = "Blank Ticket" },
	onBoard = "vanish",
}

Encounters.ById = {}
for _, e in ipairs(Encounters.List) do
	Encounters.ById[e.id] = e
end
Encounters.ById[Encounters.Phantom.id] = Encounters.Phantom

-- Info safe to send to every client (no truth fields).
function Encounters.publicInfo(e)
	return {
		id = e.id,
		look = e.look,
		wearsRed = e.wearsRed,
		rig = e.rig,
	}
end

-- Substitute %DRIVER% etc. in encounter text.
function Encounters.format(text: string, vars: { [string]: string }): string
	local out = text
	for key, value in pairs(vars) do
		out = string.gsub(out, "%%" .. key .. "%%", value)
	end
	return out
end

return Encounters
