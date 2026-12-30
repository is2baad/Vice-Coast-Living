-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL tenant talk: what a tenant writes to the owner. Plain everyday English, ASCII, at most TEXT characters, so that a
-- name in front still makes a message of 150. A text is chosen by a number, never by chance: the same message reads the
-- same after a reload, and the save only keeps its letter and its day.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Talk = {}

Talk.TEXT = 125

-- How a person writes: casual, formal, warm or blunt.
local MANNER = { student = "casual", artist = "casual", ["party-goer"] = "casual", ["young worker"] = "casual",
    executive = "formal", demanding = "formal", retired = "formal", entrepreneur = "formal",
    family = "warm", careless = "casual", connected = "warm" }
function Talk.manner(person)
    if (person.temper or 0) >= 72 then return "blunt" end
    local m = MANNER[person.profile] or "warm"
    return m == "warm" and person.household == 1 and "casual" or m      -- the warm ones say "we"
end

function Talk.money(n)
    local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    if out:sub(1, 1) == " " then out = out:sub(2) end
    return out .. " $"
end

-- WISHES ------------------------------------------------------------------------------------------------------------
-- The numbers are written in the save: add at the end, never move one.
-- kind ; to: the finish, the door or the kind of piece ; title ; what: in a sentence ; text: ways to ask.
Talk.WISHES = {
    { kind = "paint", to = "white", title = "White walls", what = "white walls", text = {
        "The walls make the place feel dark. Could we paint them white?", "I'd love plain white walls in here. Is that something we could do?",
        "Would you mind repainting in white? It would open the room up." } },
    { kind = "paint", to = "sage", title = "Green walls", what = "green walls", text = {
        "Could we paint the walls green? It would feel calmer.", "I keep thinking about green walls. Would you agree to that?",
        "A deep green on the walls would suit this place. What do you say?" } },
    { kind = "paint", to = "blue", title = "Teal walls", what = "teal walls", text = {
        "What about teal walls? It would bring some sea air in.", "Could the walls go teal? The room needs a little color.",
        "I'd like to live with teal walls. Can we repaint?" } },
    { kind = "paint", to = "terracotta", title = "Terracotta walls", what = "terracotta walls", text = {
        "What about terracotta walls? It would feel like a sunset.", "Could we paint the walls terracotta? The room needs some warmth.",
        "I'd love terracotta walls in here. Would you agree to that?" } },
    { kind = "paint", to = "sand", title = "Sand walls", what = "sand walls", text = {
        "Could the walls go a warm sand color?", "I'd like sand walls, like the beach outside. Can we repaint?",
        "A sand color on the walls would suit this place. What do you say?" } },
    { kind = "floor", to = "oak", title = "Oak floor", what = "an oak floor", text = {
        "The floor is cold in the morning. Could we have dark oak instead?", "A real oak floor would change everything here. Is it possible?",
        "Would you consider laying an oak floor?" } },
    { kind = "floor", to = "travertine", title = "Travertine floor", what = "a travertine floor", text = {
        "A travertine floor would stay cool all summer. Could we do it?", "Have you thought of travertine for the floor? It would look great.",
        "This floor has had its day. Would travertine be possible?" } },
    { kind = "floor", to = "marble", title = "Marble floor", what = "a marble floor", text = {
        "I think this home deserves a marble floor. Would you look into it?", "Could we replace the floor with pale marble?",
        "Pale marble on the floor would catch the light nicely. Interested?" } },
    { kind = "floor", to = "granite", title = "Granite floor", what = "a granite floor", text = {
        "Could we get a dark granite floor? It would be easier to keep clean.", "Dark granite on the floor would look sharp. Would you do it?",
        "The floor marks at every step. Granite would solve that." } },
    { kind = "floor", to = "concrete", title = "Concrete floor", what = "a concrete floor", text = {
        "I'd love a bare concrete floor, like a workshop. Possible?", "Could the floor be plain dark concrete? Simple and tough.",
        "How about a polished concrete floor? It is all I need." } },
    { kind = "light", to = "warm", title = "Warmer light", what = "warmer light", text = {
        "The light is a bit harsh at night. Could we have something warmer?", "Would you change the lights for warm ones? Evenings feel cold here.",
        "Could we get softer, warmer lamps in the ceiling?" } },
    { kind = "light", to = "neutral", title = "Neutral light", what = "neutral light", text = {
        "I can't see true colors with this light. Could we go neutral?", "Could you fit a cleaner, neutral light? It would help me a lot.",
        "A more even light would be welcome. Can we change the lamps?" } },
    { kind = "light", to = "modern", title = "Track lighting", what = "track lights", text = {
        "Could we put track lights up? The old lamps feel dated.", "I'd like strip lights on the ceiling. Would you go for it?",
        "Modern track lighting would lift the whole room. Can we?" } },
    { kind = "light", to = "luxury", title = "Hotel lighting", what = "hotel style lights", text = {
        "Could the lighting be a little more elegant, like in a good hotel?", "I receive guests here. Finer lights would make a difference.",
        "The lamps don't do this home justice. Could we choose better ones?" } },
    { kind = "light", to = "miami", title = "Bright daylight lamps", what = "brighter lights", text = {
        "It never feels bright enough in here. Could we get daylight lamps?", "Could we have big bright lights? I want it to feel like noon.",
        "More light, please! Could you put brighter lamps in?" } },
    { kind = "light", to = "cozy", title = "Cozy light", what = "cozy lights", text = {
        "Could we dim things down a bit? Small cozy lamps would be perfect.", "I'd love a softer, cozier light for the evenings.",
        "These lights wake me up at midnight. Could we go for cozy ones?" } },
    { kind = "light", to = "minimal", title = "Simple downlights", what = "simple downlights", text = {
        "Could we swap the lamps for simple downlights?", "The fittings hang too low for me. Would you fit downlights?",
        "Just small spots in the ceiling would be enough. Can we do that?" } },
    { kind = "doors", to = "white", title = "Inner doors", what = "inner doors", text = {
        "There is no door between the rooms. Could you fit some white ones?", "I'd like to close a door now and then. Could we have inner doors?",
        "We hear everything from room to room. Would you put doors in?" } },
    { kind = "doors", to = "modern", title = "Modern inner doors", what = "inner doors", text = {
        "The doorways are empty. Could we fit modern doors in them?", "Could you have inner doors fitted? Something modern would be ideal.",
        "A bit of privacy would be nice. Could we get real doors inside?" } },
    { kind = "doors", to = "oak", title = "Oak inner doors", what = "oak doors", text = {
        "Could we have oak doors between the rooms?", "The rooms need doors. Oak would look right, don't you think?",
        "Would you fit wooden doors inside? The open doorways bother me." } },
    { kind = "piece", to = "tv", title = "A television", what = "the television", text = {
        "There is no television here. Could you add one?", "Game nights without a TV are a bit sad. Could we get one?",
        "Would you put a television in the living room?" } },
    { kind = "piece", to = "bed", title = "A bed", what = "the bed", text = {
        "We are short of a bed. Could you bring one in?", "I'm sleeping badly here, we need a proper bed. Can you help?",
        "Could you add a bed to the home?" } },
    { kind = "piece", to = "sofa", title = "A sofa", what = "the sofa", text = {
        "There is nowhere to sit together. Could we have a sofa?", "Could you get a sofa for the living room?",
        "After work I just want to drop on a sofa. Could you add one?" } },
    { kind = "piece", to = "desk", title = "A desk", what = "the desk", text = {
        "I work from the kitchen counter. Could I get a desk?", "Could you add a desk? I bring a lot of work home.",
        "A small desk would really help me. Is that possible?" } },
    { kind = "piece", to = "storage", title = "More storage", what = "the storage", text = {
        "My things are still in boxes. Could you add some storage?", "There is never enough storage. Could we get one more unit?",
        "Would you add a cupboard or some shelves?" } },
    { kind = "piece", to = "fridge", title = "A fridge", what = "the fridge", text = {
        "There is no fridge, I live on takeout. Could you put one in?", "Could we get a fridge? Food doesn't last a day in this heat.",
        "A kitchen without a fridge is hard work. Could you add one?" } },
    { kind = "piece", to = "washer", title = "A washing machine", what = "the washing machine", text = {
        "The laundromat is far. Could we have a washing machine here?", "Would you add a washing machine? It would save my weekends.",
        "Could you put a washing machine in the home?" } },
}

-- After the wish. A higher rent is only hinted at.
local CLOSE = {
    casual = { "No stress if not!", "Let me know :)", "I could chip in on the rent.", "Would be awesome.", "Tell me what you think!" },
    formal = { "I am open to discussing the rent.", "I look forward to your answer.", "Please let me know.", "Kind regards.", "We can talk terms." },
    warm = { "Thank you for reading me!", "We could talk about the rent.", "It would mean a lot.", "Tell me when you can.", "Have a nice day!" },
    blunt = { "Yes or no?", "I'd pay a bit more for it.", "Don't leave me waiting.", "Let's get it done.", "Call me." },
}

-- EVERYTHING ELSE ---------------------------------------------------------------------------------------------------
-- {rent} an amount ; {what} the thing wished for ; {way} what would calm him ; {days} a number of days.
local SAY = {
    hello = {
        casual = { "Just moved in, the place looks great. Thanks!", "I'm in! Boxes everywhere, but I love it already.", "Keys work, all good. See you around!" },
        formal = { "I have settled in. Everything is in order so far.", "I have moved in, thank you for the smooth handover.", "The move went well. I will write if I need anything." },
        warm = { "We are home! Thank you for trusting us with it.", "All moved in. It already feels like ours, thank you.", "First night went well. Thank you for everything!" },
        blunt = { "I'm in. If something breaks, you'll hear from me.", "Moved in. Keep it running and we'll get along.", "Keys received. Let's keep things simple." },
    },
    remind = {
        casual = { "Hey, any news about {what}? I'm still waiting.", "Not to bug you, but did you see my message about {what}?", "Any chance we get {what}? Just checking!" },
        formal = { "I have had no answer about {what}. Could you reply?", "May I remind you of my request about {what}?", "I would appreciate a decision about {what}." },
        warm = { "I hope you are well. Did you think about {what}?", "Just checking in about {what}. A short answer is fine.", "We are still dreaming of {what}. Any news?" },
        blunt = { "I asked about {what}. An answer would be nice.", "Still nothing about {what}. Did you even read it?", "{what}: yes or no? It is not a hard question." },
    },
    gaveup = {
        casual = { "Okay, forget about {what}. Bit of a shame though.", "I'll take the silence as a no for {what}. Too bad." },
        formal = { "I will stop asking about {what}. I had expected better.", "Please consider my request about {what} withdrawn." },
        warm = { "Never mind about {what}. I would have liked an answer.", "I'll let {what} go. It did sadden me a little." },
        blunt = { "Forget {what}. I'll remember how that went.", "Drop it, I'm done asking about {what}." },
    },
    drop = {
        casual = { "We're not getting there. Let's leave {what} for now.", "Too many numbers for me. Forget {what}, okay?" },
        formal = { "We cannot agree on a figure. Let us leave {what} aside.", "Three offers are enough. I withdraw my request for {what}." },
        warm = { "I don't think we'll agree on this. Let's forget {what}.", "It's more than we can do. Never mind {what}." },
        blunt = { "Enough haggling. Forget {what}.", "No deal. I'm done talking about {what}." },
    },
    yes = {
        casual = { "I thought about it: {rent} works for me. Go for it!", "Okay, deal at {rent}. Can't wait!" },
        formal = { "After some thought, I accept {rent}, once the work is done.", "{rent} is acceptable. Please go ahead with the work." },
        warm = { "We did the math, {rent} is fine. Thank you!", "Yes for {rent}! We're looking forward to it." },
        blunt = { "Fine, {rent}. After the work, not before.", "{rent}, deal. Now get it done." },
    },
    counter = {
        casual = { "I ran the numbers. I can do {rent}, not more. Okay for you?", "That's a stretch for me. How about {rent}?", "Could we meet in the middle? {rent} is what I have." },
        formal = { "I considered your figure. My offer is {rent}.", "Your proposal is a little high. I suggest {rent}.", "I can commit to {rent}, no further." },
        warm = { "It's a bit much for us. Would {rent} be all right?", "We talked it over at home: we could manage {rent}.", "{rent} would still leave us enough for groceries. Deal?" },
        blunt = { "Too much. {rent} and we have a deal.", "I'm not paying that. {rent}, take it or leave it.", "{rent}. That is my number." },
    },
    toomuch = {
        casual = { "Whoa, {rent}? No way, sorry.", "{rent}?! I was asking for {what}, not a palace.", "For {rent} I could move downtown. No, sorry." },
        formal = { "{rent} is out of proportion for {what}.", "I cannot take {rent} seriously, I am afraid.", "{rent} is beyond what I had planned. I must decline." },
        warm = { "{rent} is really too much for us, I'm sorry.", "I can't say yes to {rent}. It wouldn't be fair to us.", "{rent} would eat up our whole month. We can't." },
        blunt = { "{rent}? Are you kidding me?", "{rent} for {what}. You must think I'm rich.", "No. {rent} is a joke." },
    },
    think = {
        casual = { "{rent}, hmm. Let me sleep on it.", "Give me a couple of days to check my account." },
        formal = { "I will consider {rent} and come back to you.", "Allow me a few days to study your proposal." },
        warm = { "Let me talk about {rent} at home, I'll tell you soon.", "Can I have a day or two to think it over?" },
        blunt = { "{rent}. I'll think about it.", "Not now. You'll get my answer in a few days." },
    },
    refused = {
        casual = { "Ah, too bad. I'll live with it.", "Okay, forget {what} then. Thanks for answering anyway.", "No worries, I had to ask." },
        formal = { "I take note of your refusal. Thank you for the reply.", "That is a pity, but it is your decision.", "Understood. I will manage without." },
        warm = { "I understand, it's your home after all.", "A shame, but thank you for being straight with me.", "Oh well. We will make do with what we have." },
        blunt = { "Fine. It was worth asking.", "A no is a no. Noted.", "Right. I'll remember I asked nicely." },
    },
    later = {
        casual = { "Sure, we can talk about it later.", "No rush, I'll wait a bit.", "Cool, ping me when you know." },
        formal = { "Very well, I will wait for your decision.", "Understood. Please do not forget it.", "Take your time, within reason." },
        warm = { "Of course, take the time you need.", "All right, we can wait a little longer.", "We'll be patient. Let us know when you can." },
        blunt = { "Later, then. I'll hold you to it.", "Okay. But not forever.", "How much later? Fine." },
    },
    done = {
        casual = { "It looks amazing! {rent} it is, starting now.", "Love {what}! The new rent is fair enough.", "Just got in and wow, {what}! {rent} from now on." },
        formal = { "The work is well done. I will pay {rent} from now on.", "I am satisfied with {what}. The new rent applies, as agreed.", "Everything is as agreed, {rent} included." },
        warm = { "It's lovely, thank you! We'll pay {rent} as promised.", "Everyone here loves {what}. Thank you so much!", "It feels like a new home. {rent}, as we said!" },
        blunt = { "Good job. {rent} from now on, as agreed.", "You kept your word, I keep mine: {rent}.", "Done right. You'll get your {rent}." },
    },
    gift = {
        casual = { "You did it and the rent stays the same? You're the best!", "Wow, for free? I owe you one!" },
        formal = { "And at the same rent. That is most generous, thank you.", "I did not expect such a gesture. I will not forget it." },
        warm = { "You did all this for us for free! Thank you, truly.", "What a kind gesture. We're so happy with {what}!" },
        blunt = { "Same rent? Didn't see that coming. Thanks.", "I'll say it once: that was decent of you." },
    },
    late = {
        casual = { "We said yes to {what} ages ago. Is it still happening?", "Any date for {what}? You did promise.", "So... {what}? I told all my friends about it." },
        formal = { "The work we agreed on is late. When will it be done?", "{what} should be finished by now. I expect a date.", "I must insist on {what}. We had an agreement." },
        warm = { "We were counting on {what} by now. Is everything okay?", "The promised date has passed. Could you tell us more?", "We keep waiting for {what}. Is there a problem?" },
        blunt = { "You promised {what}. The date is gone. Well?", "Late again. Do what you said you would do.", "Where is {what}? I don't like excuses." },
    },
    calloff = {
        casual = { "Okay, I give up on {what}. A promise is a promise, you know.", "So {what} isn't happening. Not cool." },
        formal = { "I consider our agreement on {what} void. I am disappointed.", "You did not keep your word about {what}." },
        warm = { "We won't wait for {what} any more. It hurts a bit.", "Let's cancel {what}. We really believed in it." },
        blunt = { "Deal's off. Your word isn't worth much.", "Forget {what}. I won't trust you twice." },
    },
    rentlate = {
        casual = { "The rent will be late, about {days} days. I'm not in a hurry, like you.", "Rent's coming in {days} days or so. You know why.", "Money's coming, just not now. Give it {days} days." },
        formal = { "I am holding the rent back for {days} days. You will receive it in full.", "Given the situation, expect the rent {days} days late.", "The rent will reach you in {days} days, not before." },
        warm = { "I'll pay the rent {days} days late this month. I'm too upset right now.", "The rent will come, but give me {days} days.", "Please don't count on the rent for another {days} days." },
        blunt = { "You make me wait, I make you wait. Rent in {days} days.", "Rent? In {days} days. Now you know how it feels.", "You'll get your rent in {days} days. Not one sooner." },
    },
    fixed = {
        casual = { "Fixed already? That was fast, thanks!", "All working again. You rock!", "Back to normal. You're quick, I like that!" },
        formal = { "The repair is done. Thank you for acting quickly.", "Prompt and well done. Much appreciated.", "Everything works again. Thank you for your care." },
        warm = { "It works again, thank you so much!", "Thank you for coming so fast, it's all good now.", "All is well again at home. You are very kind." },
        blunt = { "Fixed, and fast. Good.", "That's how it should be. Thanks.", "Didn't take you long. I noticed." },
    },
    fixedlate = {
        casual = { "It's fixed. Took a while, but thanks.", "Finally! I had almost gotten used to it.", "Took its time, but it works. Cheers." },
        formal = { "The repair is done, at last. Please be quicker next time.", "It works again, though the wait was long.", "The problem is solved. The delay was not pleasant." },
        warm = { "It's repaired now. It was a long wait for us, though.", "Thank you, it works. Next time a little sooner, please?", "At last! We had got used to living without it." },
        blunt = { "About time.", "Fixed. Shame I had to wait that long.", "Works again. No thanks to your speed." },
    },
    -- The ladder. Each warning says there is a way out.
    level1 = {
        casual = { "I'm fed up: {why}. Sort it out, or this won't stay friendly.", "Seriously, {why}. Call me so we can fix this." },
        formal = { "This is a formal complaint: {why}. I expect a solution.", "I am very dissatisfied: {why}. Let us settle it now." },
        warm = { "I never complain, but {why}. Can we please sort it out?", "I'm really upset: {why}. Please talk to me." },
        blunt = { "Listen, {why}. Fix this or we have a problem.", "Last polite message: {why}. Your move." },
    },
    warn2 = {
        casual = { "I'm done texting. Next time I'll wait for you outside. {way}", "We need to talk face to face, and I'm not calm. {way}" },
        formal = { "If nothing changes I will come and find you myself. {way}", "My patience is over. Expect me at your door. {way}" },
        warm = { "I'm so angry I could wait for you at the door. {way}", "I don't want to shout at you in the street. {way}" },
        blunt = { "I know your car. We'll have this out in person. {way}", "Next time I see you it won't be polite. {way}" },
    },
    warn3 = {
        casual = { "My friends know what you did. We're coming over soon. {way}", "Don't be surprised if things get broken. {way}" },
        formal = { "I will no longer look after your home, nor come alone. {way}", "I have told some friends. They are not patient. {way}" },
        warm = { "I'm past caring about this home, and I'm not alone. {way}", "My friends want a word with you. I won't stop them. {way}" },
        blunt = { "I'm bringing people. And your walls won't like it. {way}", "You'll pay for this place twice. We're coming. {way}" },
    },
    warn4 = {
        casual = { "Last message. After this, watch your back. {way}", "It's gone way too far. Look behind you. {way}" },
        formal = { "This is my last warning. You are not safe any more. {way}", "What comes next cannot be undone. {way}" },
        warm = { "I never thought I'd write this: stay away, or else. {way}", "You ruined me. I won't forgive it. Last chance. {way}" },
        blunt = { "You made an enemy in this town. Last chance. {way}", "Next time nobody will be talking. {way}" },
    },
    settled = {
        casual = { "Okay, we're good. Let's start over.", "Thanks for sorting it out. No hard feelings." },
        formal = { "I consider the matter closed.", "Thank you. Let us leave it behind us." },
        warm = { "I feel better now. Thank you for listening.", "Let's put it behind us. I'm glad we settled it." },
        blunt = { "Fine. We're even.", "It's settled. Don't start again." },
    },
    looking = {
        casual = { "Heads up: I'm looking at other places. Not really happy here.", "I might move out soon. Change my mind?" },
        formal = { "I am considering another home. We should talk before I decide.", "Things being as they are, I may give notice." },
        warm = { "We're thinking of leaving. I'd be sad, but it's hard here.", "I started looking elsewhere. Is there anything you can do?" },
        blunt = { "I'm looking for another place. Your turn to make an effort.", "One more bad month and I'm gone." },
    },
}

-- What each event is in the inbox. letter: written in the save, never changed. kind: talk, warn, thanks or wish.
Talk.EVENTS = {
    wish = { letter = "w", kind = "wish", sev = 1, label = "Request" },
    hello = { letter = "o", kind = "thanks", sev = 1, label = "Moved in" },
    remind = { letter = "r", kind = "talk", sev = 2, label = "Reminder" },
    gaveup = { letter = "g", kind = "talk", sev = 1, label = "Gave up asking" },
    drop = { letter = "x", kind = "talk", sev = 1, label = "No agreement" },
    yes = { letter = "y", kind = "talk", sev = 1, label = "Said yes" },
    counter = { letter = "c", kind = "talk", sev = 2, label = "Counter-offer" },
    toomuch = { letter = "m", kind = "talk", sev = 1, label = "Refused a rent" },
    think = { letter = "h", kind = "talk", sev = 1, label = "Thinking" },
    refused = { letter = "n", kind = "talk", sev = 1, label = "You refused" },
    later = { letter = "p", kind = "talk", sev = 1, label = "Postponed" },
    done = { letter = "d", kind = "thanks", sev = 1, label = "Works done" },
    gift = { letter = "f", kind = "thanks", sev = 1, label = "Works offered" },
    late = { letter = "l", kind = "warn", sev = 2, label = "Works late" },
    calloff = { letter = "k", kind = "talk", sev = 2, label = "Agreement lost" },
    rentlate = { letter = "e", kind = "warn", sev = 2, label = "Rent held back" },
    fixed = { letter = "t", kind = "thanks", sev = 1, label = "Quick repair" },
    fixedlate = { letter = "s", kind = "talk", sev = 1, label = "Slow repair" },
    level1 = { letter = "a", kind = "warn", sev = 2, label = "Complaint" },
    warn2 = { letter = "b", kind = "warn", sev = 3, label = "Threat" },
    warn3 = { letter = "i", kind = "warn", sev = 3, label = "Second threat" },
    warn4 = { letter = "j", kind = "warn", sev = 3, label = "Last warning" },
    settled = { letter = "v", kind = "thanks", sev = 1, label = "Settled" },
    looking = { letter = "q", kind = "warn", sev = 2, label = "May leave" },
}
Talk.BY_LETTER = {}
for name, e in pairs(Talk.EVENTS) do Talk.BY_LETTER[e.letter] = name end

-- Why he is angry: inside a sentence, and as a line of a page. The letter is written in the save.
Talk.WHY = {
    r = { "you let things break and stay broken", "Repairs were left waiting" },
    w = { "you never answer my requests", "Requests left without an answer" },
    n = { "you turn down whatever I ask", "Requests turned down" },
    p = { "you don't do what you promised", "Promised works were not done" },
    m = { "you only think about raising my rent", "Greedy rent offers" },
    u = { "I am bothered all the time here", "Too much trouble in the home" },
}

local WAY = { "Pay me back or fix it.", "Call me and make it right.", "Talk to me, or make an offer.", "You can still settle this." }

-- The text of an event. n: any whole number, the same one for the same message. a: { rent, what, why, days, cross }.
-- cross: angry when he wrote it, he is as short as the blunt ones.
function Talk.say(event, person, n, a)
    a = a or {}
    local list = SAY[event] and SAY[event][a.cross and "blunt" or Talk.manner(person)]
    if not list then return "" end
    local text = list[n % #list + 1]
    local with = { rent = Talk.money(a.rent), what = a.what or "the works", days = tostring(a.days or 3),
        why = (Talk.WHY[a.why or ""] or Talk.WHY.r)[1], way = WAY[math.floor(n / 7) % #WAY + 1] }
    text = text:gsub("{(%l+)}", with)
    return (text:gsub("^%l", string.upper))
end

function Talk.wish(o, person, n)
    local w = Talk.WISHES[o]
    if not w then return "" end
    local close = CLOSE[Talk.manner(person)]
    return w.text[n % #w.text + 1] .. " " .. close[math.floor(n / 5) % #close + 1]
end

-- For the tests: every text there is, filled with the longest words.
function Talk.all()
    local out = {}
    for name, by in pairs(SAY) do for manner, list in pairs(by) do for i in ipairs(list) do out[#out + 1] = { name, manner, i } end end end
    return out
end

-- What the player reads after an attempt to calm his tenant.
Talk.CALM = {
    settled = "It is settled. Your tenant calms down.", better = "Your tenant listened, and is a little calmer.",
    deaf = "Your tenant is too angry to listen to words.", paid = "The money is accepted. It is settled.",
    promise = "You have {days} days to keep your word.", rent = "The rent goes down. It is settled.", evict = "The lease is over.",
}
function Talk.calm(key, days) return (Talk.CALM[key]:gsub("{days}", tostring(days or ""))) end

return require("vcl_memory").page("vcl_tenant_talk", Talk)
