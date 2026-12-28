-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL incident types: what can go wrong in a home that is let, what it takes to put it right, and how the tenant says it.
-- Plain data for vcl_incidents. The texts are our own: plain ASCII, at most 150 characters, several wordings each.
--
-- needs: what must be in the home for this to happen, and where the work is done: a kind of vcl_fixtures, or "paint"
--   (walls of ours that take paint), "window", "inner_door" ; nil: any home, anywhere in it.
-- indicator: what it wears in vcl_upkeep. sev: 1 minor, 2 serious, 3 urgent. diy: the materials ; pro: a contractor, both
-- in dollars for an average home (the rent plays no part). anim, seconds: the work by hand. indoor: false when it is done at the
-- front door or outside. chance: how often it is drawn next to the others. care: more likely with a careless tenant.
-- retired: read from older saves, never drawn again.
-- "leak", "faucet", "power", "furniture", "ac", "door" and "upkeep" are the names older saves know: never rename them.

local Types = {}

local function add(t) Types[#Types + 1] = t end

-- PLUMBING ----------------------------------------------------------------------------------------------------
add{ key = "leak", title = "Water leak", trade = "plumbing", needs = "basin", indicator = "plumbing", sev = 3, diy = 60, pro = 320,
    anim = "crouch", seconds = 14, indoor = true, chance = 0.7, worker = "plumber", room = "Bathroom, under the sink", texts = {
    "There's a water leak in the bathroom. Could you send someone to fix it?",
    "Water is coming out from under the bathroom sink. I put a bucket there but it fills up fast.",
    "The pipe under the bathroom sink is leaking and the floor is wet. Can you do something today?",
    "I just stepped in a puddle in the bathroom. It comes from the pipe under the sink." } }
add{ key = "faucet", title = "Broken faucet", trade = "plumbing", needs = "sink", indicator = "plumbing", sev = 1, diy = 35, pro = 180,
    anim = "hands", seconds = 10, indoor = true, chance = 1.2, worker = "plumber", room = "Kitchen", texts = {
    "The kitchen faucet is broken. It keeps dripping all night.",
    "Hi! The kitchen faucet won't close all the way. Drip, drip, drip. It's driving me nuts.",
    "The faucet in the kitchen is leaking a little. No rush, but it's a waste of water.",
    "Whatever I do, the kitchen faucet keeps running. I think the seal is gone." } }
add{ key = "tap", title = "Dripping faucet", trade = "plumbing", needs = "basin", indicator = "plumbing", sev = 1, diy = 35, pro = 180,
    anim = "hands", seconds = 9, indoor = true, chance = 0.9, worker = "plumber", room = "Bathroom", texts = {
    "The faucet in the bathroom drips day and night. Could you have a look?",
    "Small thing: the bathroom faucet won't stop dripping. I can hear it from my bed.",
    "The bathroom faucet is loose and it drips. I'd rather tell you before it gets worse." } }
add{ key = "clog", title = "Blocked sink", trade = "plumbing", needs = "sink", indicator = "plumbing", sev = 1, diy = 25, pro = 150,
    anim = "tool", seconds = 12, indoor = true, chance = 1, worker = "plumber", room = "Kitchen", texts = {
    "The kitchen sink is blocked. The water just sits there.",
    "I can't do the dishes, the sink won't drain. I tried hot water, no luck.",
    "The sink in the kitchen is clogged and it's starting to smell. Can you help?" } }
add{ key = "wc", title = "Blocked toilet", trade = "plumbing", needs = "toilet", indicator = "plumbing", sev = 2, diy = 30, pro = 190,
    anim = "tool", seconds = 12, indoor = true, chance = 0.9, worker = "plumber", room = "Bathroom", texts = {
    "This is embarrassing, but the toilet is blocked and the plunger does nothing.",
    "The toilet won't flush properly any more. The water comes right up. Please hurry.",
    "There's a problem with the toilet. It's clogged and I can't use it any more." } }
add{ key = "shower", title = "Shower problem", trade = "plumbing", needs = "shower", indicator = "plumbing", sev = 1, diy = 45, pro = 220,
    anim = "hands", seconds = 11, indoor = true, chance = 0.9, worker = "plumber", room = "Bathroom", texts = {
    "The shower only gives a thin trickle of water now. Could someone take a look?",
    "The shower goes from freezing to boiling with nothing in between. Something is wrong with it.",
    "The shower leaks all around when I use it. The bathroom floor is soaked every morning." } }
add{ key = "drain", title = "Slow bathtub drain", trade = "plumbing", needs = "bath", indicator = "plumbing", sev = 1, diy = 30, pro = 160,
    anim = "crouch", seconds = 11, indoor = true, chance = 0.6, worker = "plumber", room = "Bathroom", texts = {
    "The bathtub takes an hour to empty. I think the drain is clogged.",
    "The water won't go down in the tub any more. Can you have the drain cleaned?",
    "The bathtub drain makes strange noises and hardly works. Could you check it?" } }
add{ key = "damp", title = "Water damage", trade = "plumbing", needs = "paint", indicator = "finishes", sev = 2, diy = 110, pro = 520,
    anim = "paint", seconds = 18, indoor = true, chance = 0.5, worker = "contractor", room = "One of the walls", texts = {
    "There's a damp stain on the wall and it gets bigger every day.",
    "The paint is bubbling on one wall. It feels wet when I touch it.",
    "I moved some furniture and found a big damp patch on the wall. You should see this." } }

-- POWER -------------------------------------------------------------------------------------------------------
add{ key = "bulb", title = "Dead light bulb", trade = "power", indicator = "power", sev = 1, diy = 10, pro = 70,
    anim = "hands", seconds = 6, indoor = true, chance = 0.8, worker = "electrician", room = "Anywhere inside", texts = {
    "One of the lights is out and I can't get the new bulb in. Could you help?",
    "The light went out with a pop last night. I'm living by candlelight here.",
    "A light keeps flickering and now it's dead. I think it's more than the bulb." } }
add{ key = "lamp", title = "Broken lamp", trade = "power", needs = "lamp", indicator = "power", sev = 1, diy = 25, pro = 90,
    anim = "hands", seconds = 8, indoor = true, chance = 0.7, worker = "electrician", room = "At the lamp", texts = {
    "The lamp doesn't work any more. I changed the bulb and it's still dead.",
    "The lamp buzzes and gets very hot. I unplugged it to be safe.",
    "The switch of the lamp came off in my hand. Sorry about that!" } }
add{ key = "power", title = "Electrical fault", trade = "power", indicator = "power", sev = 3, diy = 80, pro = 350,
    anim = "tool", seconds = 15, indoor = true, chance = 0.6, worker = "electrician", room = "Anywhere inside", texts = {
    "Half of the sockets are dead and the breaker keeps tripping. Please send an electrician.",
    "The power is out here, and only here. The neighbors have light. What do I do?",
    "No electricity since this morning. Everything in the fridge will spoil. Please hurry!",
    "The power cuts out every time I turn something on. I can't live like this." } }
add{ key = "fuse", title = "Fuse box fault", trade = "power", indicator = "power", sev = 2, diy = 70, pro = 310,
    anim = "tool", seconds = 14, indoor = true, chance = 0.6, worker = "electrician", room = "Near the entrance", texts = {
    "The fuse box is humming, and it smells a bit like something burning.",
    "I have to reset the fuse box twice a day. That can't be normal.",
    "One of the fuses won't stay on. The lights keep going out in one room." } }
add{ key = "socket", title = "Damaged socket", trade = "power", indicator = "power", sev = 2, diy = 20, pro = 120,
    anim = "crouch", seconds = 9, indoor = true, chance = 0.8, worker = "electrician", room = "Anywhere inside", texts = {
    "A socket came out of the wall with the plug. I can see the wires.",
    "I saw a spark when I plugged in my phone. I'm not touching that socket again.",
    "One of the wall sockets is black around the edges. Is that dangerous?" } }

-- APPLIANCES --------------------------------------------------------------------------------------------------
add{ key = "fridge", title = "Fridge breakdown", trade = "appliances", needs = "fridge", indicator = "furniture", sev = 2, diy = 70, pro = 290,
    anim = "crouch", seconds = 14, indoor = true, chance = 0.9, worker = "repairman", room = "Kitchen, at the fridge", texts = {
    "The fridge stopped cooling. I had to throw out a week of groceries.",
    "The fridge is warm inside and makes a horrible noise. Can you get it fixed?",
    "There's water under the fridge and the milk went bad. I think it's dying." } }
add{ key = "tv", title = "TV breakdown", trade = "appliances", needs = "tv", indicator = "furniture", sev = 1, diy = 40, pro = 160,
    anim = "hands", seconds = 10, indoor = true, chance = 0.7, worker = "repairman", room = "At the TV", texts = {
    "The TV won't turn on any more. The game is on this weekend, please help!",
    "There's sound on the TV but no picture. I tried everything I know.",
    "The TV turns itself off after five minutes. Could someone check it?" } }
add{ key = "ac", title = "Air conditioning failure", trade = "appliances", needs = "ac", indicator = "furniture", sev = 2, diy = 75, pro = 340,
    anim = "hands", seconds = 13, indoor = true, chance = 1, worker = "repairman", room = "At the AC unit", texts = {
    "The air conditioning stopped working. It is getting really hot in here.",
    "The AC only blows warm air. In this heat, that's no joke.",
    "The AC is dripping on the floor and doesn't cool anything. Can you have it checked?" } }
add{ key = "washer", title = "Washing machine fault", trade = "appliances", needs = "washer", indicator = "furniture", sev = 2, diy = 55, pro = 240,
    anim = "crouch", seconds = 14, indoor = true, chance = 1, worker = "repairman", room = "At the washing machine", texts = {
    "The washing machine stopped halfway, full of water. My clothes are stuck in there.",
    "The washing machine jumps around like crazy and leaks. I'm afraid to use it.",
    "The washing machine won't start. I've been doing my laundry in the sink." } }
add{ key = "dishes", title = "Dishwasher fault", trade = "appliances", needs = "dishwasher", indicator = "furniture", sev = 1, diy = 50, pro = 220,
    anim = "crouch", seconds = 13, indoor = true, chance = 0.7, worker = "repairman", room = "Kitchen, at the dishwasher", texts = {
    "The dishwasher leaves water at the bottom and the plates come out dirty.",
    "The dishwasher beeps at me and does nothing else. Can it be repaired?",
    "The dishwasher leaks on the kitchen floor. I stopped using it." } }
add{ key = "cooker", title = "Stove fault", trade = "appliances", needs = "stove", indicator = "furniture", sev = 2, diy = 60, pro = 260,
    anim = "tool", seconds = 13, indoor = true, chance = 0.8, worker = "repairman", room = "Kitchen, at the stove", texts = {
    "Two burners on the stove don't work any more. Cooking is getting complicated.",
    "The stove takes forever to heat up, then it cuts out. I've been living on takeout.",
    "The stove clicks but never lights. Could you have someone look at it?" } }
add{ key = "oven", title = "Oven fault", trade = "appliances", needs = "oven", indicator = "furniture", sev = 1, diy = 55, pro = 230,
    anim = "tool", seconds = 12, indoor = true, chance = 0.5, worker = "repairman", room = "Kitchen, at the oven", texts = {
    "The oven doesn't heat any more. My pizza was still frozen after an hour.",
    "The oven door won't close, so all the heat gets out.",
    "The oven burns everything on one side and leaves the other raw. It needs a repair." } }

-- STRUCTURE ---------------------------------------------------------------------------------------------------
add{ key = "door", title = "Damaged door", trade = "structure", indicator = "security", sev = 2, diy = 45, pro = 230,
    anim = "tool", seconds = 13, indoor = false, chance = 0.7, worker = "locksmith", room = "Front door", texts = {
    "The front door does not close properly any more. I don't feel safe.",
    "The front door sticks so badly that I have to kick it open.",
    "One hinge of the front door is coming loose. It scrapes the floor every time." } }
add{ key = "inner", title = "Stuck inner door", trade = "structure", needs = "inner_door", indicator = "finishes", sev = 1, diy = 30, pro = 140,
    anim = "tool", seconds = 10, indoor = true, chance = 0.8, worker = "carpenter", room = "At an inner door", texts = {
    "One of the inside doors won't close any more. No privacy at all in here!",
    "The handle of an inside door came off. I got locked in for ten minutes.",
    "One of the inside doors squeaks and rubs on the floor. Could you fix it?" } }
add{ key = "lock", title = "Broken lock", trade = "structure", indicator = "security", sev = 3, diy = 65, pro = 260,
    anim = "tool", seconds = 12, indoor = false, chance = 0.5, worker = "locksmith", room = "Front door", texts = {
    "The lock on the front door is broken. I can't leave the place open like this!",
    "My key turns and turns, but the front door won't lock. Please come quickly.",
    "Somebody messed with the lock last night. It doesn't work any more and I'm scared." } }
add{ key = "window", title = "Broken window", trade = "structure", needs = "window", indicator = "security", sev = 2, diy = 110, pro = 420,
    anim = "tool", seconds = 15, indoor = true, chance = 0.6, worker = "glazier", room = "At a window", texts = {
    "There's a crack right across one of the windows. It could break any time.",
    "The window won't close any more. The rain gets in and so do the mosquitoes.",
    "A window broke during the night. I taped it up, but it won't hold for long." } }
add{ key = "wall", title = "Damaged wall", trade = "structure", needs = "paint", indicator = "finishes", sev = 1, diy = 40, pro = 230,
    anim = "paint", seconds = 14, indoor = true, chance = 0.8, worker = "painter", room = "One of the walls", texts = {
    "A shelf came down and left two big holes in the wall. Sorry!",
    "There's a long crack in the wall. It wasn't there when I moved in.",
    "I knocked a hole in the wall moving some furniture. Could you have it filled?" } }
add{ key = "paint", title = "Faded paint", trade = "structure", needs = "paint", indicator = "finishes", sev = 1, diy = 60, pro = 320,
    anim = "paint", seconds = 18, indoor = true, chance = 0.7, worker = "painter", room = "One of the walls", texts = {
    "The paint is peeling on one of the walls. It could really use a fresh coat.",
    "One wall has turned yellow. It makes the whole place look sad.",
    "The paint comes off on my clothes when I touch the wall. Can you redo that part?" } }
add{ key = "floor", title = "Damaged floor", trade = "structure", indicator = "finishes", sev = 1, diy = 75, pro = 360,
    anim = "crouch", seconds = 16, indoor = true, chance = 0.6, worker = "carpenter", room = "Anywhere inside", texts = {
    "Part of the floor is coming up. I tripped on it twice already.",
    "There's a soft spot in the floor. It moves when I walk on it.",
    "Something heavy fell and cracked the floor. I'd like it fixed before someone gets hurt." } }
add{ key = "bed", title = "Broken bed", trade = "structure", needs = "bed", indicator = "furniture", sev = 1, diy = 45, pro = 190,
    anim = "crouch", seconds = 12, indoor = true, chance = 0.6, worker = "carpenter", room = "Bedroom, at the bed", texts = {
    "The bed gave way last night. I'm sleeping on a slope now.",
    "Two slats of the bed snapped. My back is killing me.",
    "The bed frame is cracked and it creaks at every move. Can it be repaired?" } }
add{ key = "sofa", title = "Damaged sofa", trade = "structure", needs = "sofa", indicator = "furniture", sev = 1, diy = 50, pro = 210,
    anim = "hands", seconds = 12, indoor = true, chance = 0.6, worker = "carpenter", room = "At the sofa", texts = {
    "One leg of the sofa broke. It rocks like a boat.",
    "The sofa has a big tear and the stuffing is coming out.",
    "A spring popped out of the sofa. Nobody dares to sit there any more." } }
add{ key = "chair", title = "Broken chair", trade = "structure", needs = "chair", indicator = "furniture", sev = 1, diy = 20, pro = 90,
    anim = "hands", seconds = 8, indoor = true, chance = 0.6, worker = "carpenter", room = "At the chair", texts = {
    "A chair broke under a friend of mine. He's fine, the chair isn't.",
    "One of the chairs wobbles so much that I'm afraid to sit on it.",
    "The back of a chair came off. Some glue and screws should do it." } }
add{ key = "table", title = "Wobbly table", trade = "structure", needs = "table", indicator = "furniture", sev = 1, diy = 25, pro = 100,
    anim = "crouch", seconds = 9, indoor = true, chance = 0.5, worker = "carpenter", room = "At the table", texts = {
    "The table wobbles badly. I've already spilled two coffees.",
    "One leg of the table is coming off. Could you fix it before it falls?",
    "The table is cracked and it leans to one side. Everything slides off." } }
add{ key = "closet", title = "Broken storage unit", trade = "structure", needs = "storage", indicator = "furniture", sev = 1, diy = 30, pro = 130,
    anim = "tool", seconds = 10, indoor = true, chance = 0.6, worker = "carpenter", room = "At the storage unit", texts = {
    "One of the storage units is falling apart. My things are all over the floor.",
    "A shelf collapsed with everything on it. Can you have it fixed?",
    "The storage unit leans forward and I'm afraid it will tip over." } }

-- NUISANCE ----------------------------------------------------------------------------------------------------
add{ key = "noise", title = "Noisy neighbor", trade = "nuisance", indicator = "security", sev = 1, diy = 0, pro = 90,
    anim = "talk", seconds = 10, indoor = false, chance = 0.6, worker = "mediator", room = "At the front door", texts = {
    "The neighbor plays loud music until three in the morning. Could you talk to them?",
    "I can't sleep. The neighbor shouts at the TV all night. Maybe they will listen to you.",
    "The neighbor has been drilling every evening this week. Please, say something." } }
add{ key = "trash", title = "Garbage piling up", trade = "nuisance", indicator = "clean", sev = 1, diy = 15, pro = 110,
    anim = "clean", seconds = 14, indoor = true, chance = 0.7, care = true, worker = "cleaner", room = "Beside the bags, inside", texts = {
    "The garbage has been piling up in here and it smells. I could use a hand.",
    "I got behind with the trash, and now there are ants. Can you help me out?",
    "It's a real mess in here, bags everywhere. I'm sorry, I had a bad month." } }
add{ key = "party", title = "Party damage", trade = "nuisance", indicator = "clean", sev = 2, diy = 50, pro = 270,
    anim = "clean", seconds = 18, indoor = true, chance = 0.4, care = true, worker = "cleaner", room = "Anywhere inside", texts = {
    "I had a few friends over and it got out of hand. The place needs a serious cleaning.",
    "So... the party was bigger than planned. There are stains everywhere. Sorry!",
    "You may hear about last night. I'd rather tell you first: the place is a wreck." } }
add{ key = "complain", title = "Neighbor complaint", trade = "nuisance", indicator = "security", sev = 1, diy = 0, pro = 95,
    anim = "talk", seconds = 10, indoor = false, chance = 0.4, care = true, worker = "mediator", room = "At the front door", texts = {
    "The neighbors complained about me again. Could you calm things down with them?",
    "Someone left an angry note on my door about the noise. Can you sort this out?",
    "The people next door say they will call the police on me. It was only music!" } }
add{ key = "guest", title = "Undeclared occupant", trade = "nuisance", indicator = "security", sev = 2, diy = 0, pro = 120,
    anim = "talk", seconds = 12, indoor = true, chance = 0.3, care = true, worker = "mediator", room = "Anywhere inside", texts = {
    "I should have told you: my cousin has been living here for a while. Can we talk?",
    "A friend is staying with me until he finds a place. It's been a month. Is that a problem?",
    "There's one more person living here than on the lease. I'd rather settle it with you." } }

-- FROM OLDER SAVES --------------------------------------------------------------------------------------------
add{ key = "furniture", title = "Damaged furniture", trade = "structure", indicator = "furniture", sev = 1, diy = 40, pro = 180,
    anim = "hands", seconds = 12, indoor = true, chance = 0, retired = true, worker = "carpenter", room = "Anywhere inside", texts = {
    "A piece of furniture gave way. It needs to be repaired or replaced." } }
add{ key = "upkeep", title = "Maintenance request", trade = "structure", indicator = "clean", sev = 1, diy = 25, pro = 120,
    anim = "clean", seconds = 12, indoor = true, chance = 0, retired = true, worker = "cleaner", room = "Anywhere inside", texts = {
    "Could someone come by for some routine maintenance when you have a moment?" } }

return Types
