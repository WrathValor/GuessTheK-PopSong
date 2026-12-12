--| AgencyCards
-- The weekly choice cards (design doc "Choice cards"; board 128s). Engine/AgencyWeek deals 0–2
-- after each NEXT WEEK (AgencyConstants CARD_*), each about one idol; the player picks an option
-- and the server rolls it. New cards are new entries here. Key is saved (Agency.Pending, the
-- idols' last cards), never rename one.
--   Type      Life / Drama / Opportunity / Industry (the card's header and colour)
--   Bad       a bad card: dealt more when the roster is worn out, at most once every CARD_GAP
--             weeks per idol
--   Needs     { Room = key } the agency owns that room, { Group = true } it has debuted a group
--             (Drama cards all wait for a debut: design doc "What unlocks when")
--   Scripted  never dealt at random: AgencyConstants.SCRIPTED deals it on its week, and the goal
--             chain deals one as a reward (Library/AgencyGoals Card)
--   Tag       the header's chip;  Title, Text: {n} = the idol, {g} = the group (or the agency)
--   Options   2–3 of { Label, Sub, Cost = { Budget? } (shown and paid up front), Price (its chip),
--             Risk = chance of the Bad result (0 = always Good), Lean = the idol bar that makes it
--             safer ("Health" / "Happy": risk × (1.5 − bar / 100)), Good / Bad = { Stamp, Text,
--             Effects } }
--   Effects   on the idol: Health, Happy, Pop, Out (weeks out), Points = { Stat, n }; on the
--             agency: Hype, Rep, Morale, Fans, Budget; AllHappy (everyone's Happiness)
-- AgencyCards.ByKey[key], AgencyCards.List

local function card(t)
	return t
end

local LIST = {
	-- [[ Life ]]
	card({
		Key = "Ankle", Type = "Life", Bad = true, Tag = "INJURY",
		Title = "{n} landed badly in practice.",
		Text = "They're limping and trying to hide it. Pushing on could make it much worse.",
		Options = {
			{ Label = "PHYSIO", Sub = "Out for 1 week. Safe.", Cost = { Budget = 500 }, Price = "500",
				Good = { Stamp = "RESTING", Text = "{n} saw the physio. Back next week.", Effects = { Out = 1, Health = 10 } } },
			{ Label = "SIT OUT THE CHOREO", Sub = "Keeps promoting, a little less popular.", Price = "free",
				Good = { Stamp = "CAREFUL", Text = "{n} sat out the choreo and kept smiling for the cameras.", Effects = { Pop = -3, Health = -5 } } },
			{ Label = "PERFORM ANYWAY", Sub = "30%: it gets worse, out 4 weeks.", Price = "risky", Risk = 0.3, Lean = "Health",
				Good = { Stamp = "TOUGH IT OUT", Text = "{n} pushed through. Fans noticed the grit.", Effects = { Health = -10, Pop = 3 } },
				Bad = { Stamp = "OUT 4 WEEKS", Text = "{n} performed anyway and it got worse.", Effects = { Out = 4, Health = -20, Morale = -6, Fans = 120 } } },
		},
	}),
	card({
		Key = "Flu", Type = "Life", Bad = true, Tag = "SICK",
		Title = "{n} caught the flu.",
		Text = "Half the dorm is coughing. A few days in bed would fix it.",
		Options = {
			{ Label = "SEND THEM HOME", Sub = "Out 1 week, comes back fresh.", Price = "free",
				Good = { Stamp = "RESTING", Text = "{n} rested at home and came back fresh.", Effects = { Out = 1, Health = 15, Happy = 5 } } },
			{ Label = "MEDICINE AND KEEP GOING", Sub = "25%: everyone catches it.", Cost = { Budget = 200 }, Price = "200", Risk = 0.25, Lean = "Health",
				Good = { Stamp = "BOUNCED BACK", Text = "The medicine worked. {n} didn't miss a day.", Effects = { Health = -5 } },
				Bad = { Stamp = "IT SPREAD", Text = "The flu went round the whole agency.", Effects = { Health = -15, Morale = -8 } } },
		},
	}),
	card({
		Key = "Burnout", Type = "Life", Bad = true, Tag = "BURNOUT",
		Title = "{n} hasn't smiled in days.",
		Text = "They've been working nonstop and it shows. Staff think they need a break.",
		Options = {
			{ Label = "A WEEK OFF", Sub = "Out 1 week, big Happiness boost.", Price = "free",
				Good = { Stamp = "RECHARGED", Text = "{n} took a week off and came back glowing.", Effects = { Out = 1, Happy = 25, Health = 10 } } },
			{ Label = "TALK IT THROUGH", Sub = "40%: it doesn't help.", Price = "free", Risk = 0.4, Lean = "Happy",
				Good = { Stamp = "HEARD", Text = "A long talk helped. {n} feels listened to.", Effects = { Happy = 12 } },
				Bad = { Stamp = "STILL DOWN", Text = "{n} nodded along but nothing changed.", Effects = { Happy = -8, Morale = -4 } } },
		},
	}),
	card({
		Key = "Insomnia", Type = "Life", Bad = true, Tag = "TIRED",
		Title = "{n} can't sleep before big days.",
		Text = "They've been up until 4 am scrolling comments.",
		Options = {
			{ Label = "PHONE CURFEW", Sub = "Better sleep, a little grumpy.", Price = "free",
				Good = { Stamp = "SLEEPING", Text = "No phones after midnight. {n} sleeps again.", Effects = { Health = 10, Happy = -5 } } },
			{ Label = "LET IT BE", Sub = "Nothing changes.", Price = "free",
				Good = { Stamp = "TIRED", Text = "{n} keeps going on very little sleep.", Effects = { Health = -8 } } },
		},
	}),
	card({
		Key = "Birthday", Type = "Life", Tag = "BIRTHDAY",
		Title = "It's {n}'s birthday!",
		Text = "Fans have bought subway ads and the members are planning a surprise.",
		Options = {
			{ Label = "THROW A PARTY", Sub = "Everyone's happier.", Cost = { Budget = 300 }, Price = "300",
				Good = { Stamp = "HAPPY BIRTHDAY", Text = "Cake, balloons and a lot of crying. Best day ever.", Effects = { Happy = 15, AllHappy = 5 } } },
			{ Label = "BIRTHDAY LIVE", Sub = "A fan livestream.", Price = "free",
				Good = { Stamp = "LIVE", Text = "{n}'s birthday live trended for hours.", Effects = { Pop = 5, Fans = 200, Happy = 5 } } },
		},
	}),
	card({
		Key = "Family", Type = "Life", Tag = "FAMILY",
		Title = "{n}'s family is visiting Seoul.",
		Text = "It's been months since they last saw them.",
		Options = {
			{ Label = "GIVE THEM THE DAY", Sub = "Out this week, very happy.", Price = "free",
				Good = { Stamp = "HOME TIME", Text = "{n} spent the day with their family.", Effects = { Out = 1, Happy = 20 } } },
			{ Label = "VISIT THE AGENCY", Sub = "They watch practice.", Price = "free",
				Good = { Stamp = "PROUD PARENTS", Text = "{n}'s parents watched practice and cried.", Effects = { Happy = 10, Morale = 3 } } },
		},
	}),
	card({
		Key = "DayOff", Type = "Life", Tag = "DAY OFF", Scripted = true,
		Title = "{n} asks for a day off.",
		Text = "They've been in the practice room every day since they moved in. A friend from school is in town.",
		Options = {
			{ Label = "SAY YES", Sub = "Out this week, much happier.", Price = "free",
				Good = { Stamp = "DAY OFF", Text = "{n} took the day off and came back smiling.", Effects = { Out = 1, Happy = 15, Health = 10 } } },
			{ Label = "ASK THEM TO STAY", Sub = "Keeps training, a little less happy.", Price = "free",
				Good = { Stamp = "BACK TO WORK", Text = "{n} stayed and trained, a bit quieter than usual.", Effects = { Happy = -6, Points = { "Weakest", 3 } } } },
		},
	}),
	card({
		Key = "Skill", Type = "Life", Tag = "GROWTH",
		Title = "{n} has been practising on their own.",
		Text = "They stay after everyone leaves to work on their weakest stat.",
		Options = {
			{ Label = "ENCOURAGE IT", Sub = "+8 XP, a little tired.", Price = "free",
				Good = { Stamp = "LEVELLING UP", Text = "{n}'s extra practice paid off.", Effects = { Points = { "Weakest", 8 }, Health = -4 } } },
			{ Label = "SEND THEM HOME", Sub = "Rest comes first.", Price = "free",
				Good = { Stamp = "RESTED", Text = "You told {n} to rest. They listened, mostly.", Effects = { Health = 5 } } },
		},
	}),

	-- [[ Drama ]]
	card({
		Key = "Raise", Type = "Drama", Bad = true, Tag = "MONEY",
		Title = "{n} wants a raise.",
		Text = "They say they're doing more than anyone and it's time it showed.",
		Options = {
			{ Label = "GIVE IT", Sub = "Happy, costs the budget.", Cost = { Budget = 800 }, Price = "800",
				Good = { Stamp = "RAISE", Text = "{n} got their raise.", Effects = { Happy = 20 } } },
			{ Label = "AFTER THE COMEBACK", Sub = "A promise, for now.", Price = "free",
				Good = { Stamp = "LATER", Text = "{n} asked for a raise. You said \"after the comeback\".", Effects = { Happy = -8 } } },
			{ Label = "NO", Sub = "35%: they tell the members.", Price = "risky", Risk = 0.35, Lean = "Happy",
				Good = { Stamp = "SETTLED", Text = "{n} took the no better than expected.", Effects = { Happy = -12 } },
				Bad = { Stamp = "UPSET", Text = "{n} told everyone. The dorm is tense.", Effects = { Happy = -20, Morale = -10 } } },
		},
	}),
	card({
		Key = "Dating", Type = "Drama", Bad = true, Tag = "RUMOUR",
		Title = "A dating rumour about {n}.",
		Text = "Blurry photos are going round online. Reporters are calling.",
		Options = {
			{ Label = "DENY IT", Sub = "40%: more photos come out.", Price = "risky", Risk = 0.4,
				Good = { Stamp = "BLOWN OVER", Text = "The denial worked. It blew over.", Effects = { Rep = -2 } },
				Bad = { Stamp = "SCANDAL", Text = "More photos came out. It's a full scandal now.", Effects = { Rep = -12, Pop = -8, Fans = -400, Happy = -10 } } },
			{ Label = "\"NO COMMENT\"", Sub = "It lingers a bit.", Price = "free",
				Good = { Stamp = "QUIET", Text = "You said nothing. It faded slowly.", Effects = { Rep = -4, Pop = -2 } } },
			{ Label = "PR TEAM", Sub = "Handled properly.", Cost = { Budget = 1500 }, Price = "1,500",
				Good = { Stamp = "HANDLED", Text = "The PR team buried it.", Effects = { Rep = 1 } } },
		},
	}),
	card({
		Key = "Fight", Type = "Drama", Bad = true, Tag = "TENSION", Needs = { Group = true },
		Title = "{n} had a fight with a member.",
		Text = "It started over who stands where in the choreo. Now nobody's talking.",
		Options = {
			{ Label = "SIT THEM DOWN", Sub = "30%: it gets worse.", Price = "free", Risk = 0.3, Lean = "Happy",
				Good = { Stamp = "MADE UP", Text = "They talked it out. Hugs all round.", Effects = { Happy = 5, Morale = 5 } },
				Bad = { Stamp = "WORSE", Text = "The talk turned into a shouting match.", Effects = { Happy = -12, Morale = -10 } } },
			{ Label = "TEAM DINNER", Sub = "Barbecue fixes most things.", Cost = { Budget = 600 }, Price = "600",
				Good = { Stamp = "FULL AND FRIENDS", Text = "A long barbecue dinner fixed it.", Effects = { AllHappy = 6, Morale = 6 } } },
		},
	}),
	card({
		Key = "DormMess", Type = "Drama", Bad = true, Tag = "DORM",
		Title = "{n} is unhappy with the dorm.",
		Text = "The heating is broken and five people share one bathroom.",
		Options = {
			{ Label = "FIX THE HEATING", Sub = "Everyone's warmer.", Cost = { Budget = 700 }, Price = "700",
				Good = { Stamp = "WARM AGAIN", Text = "The heating's fixed. The dorm's happier.", Effects = { AllHappy = 6 } } },
			{ Label = "\"WE ALL STARTED HERE\"", Sub = "Free, they're not convinced.", Price = "free",
				Good = { Stamp = "GRUMBLING", Text = "{n} rolled their eyes and went to bed in a coat.", Effects = { Happy = -10 } } },
		},
	}),
	card({
		Key = "Solo", Type = "Drama", Bad = true, Tag = "AMBITION",
		Title = "{n} wants to go solo.",
		Text = "They've been offered a solo deal by another agency.",
		Options = {
			{ Label = "PROMISE A SOLO LATER", Sub = "They stay, happier.", Price = "free",
				Good = { Stamp = "STAYING", Text = "You promised {n} a solo single someday.", Effects = { Happy = 10 } } },
			{ Label = "POINT TO THE CONTRACT", Sub = "30%: they sulk for weeks.", Price = "risky", Risk = 0.3, Lean = "Happy",
				Good = { Stamp = "STAYING", Text = "{n} reread the contract and stayed put.", Effects = { Happy = -6 } },
				Bad = { Stamp = "SULKING", Text = "{n} stopped speaking to the staff.", Effects = { Happy = -20, Morale = -8 } } },
		},
	}),
	card({
		Key = "Late", Type = "Drama", Bad = true, Tag = "DISCIPLINE",
		Title = "{n} keeps turning up late.",
		Text = "Third time this week. The others are getting annoyed.",
		Options = {
			{ Label = "WARN THEM", Sub = "Fixes it, a bit upset.", Price = "free",
				Good = { Stamp = "ON TIME", Text = "{n} got a warning and set three alarms.", Effects = { Happy = -6, Morale = 3 } } },
			{ Label = "LET IT GO", Sub = "The others notice.", Price = "free",
				Good = { Stamp = "LET IT SLIDE", Text = "You let it slide. The others noticed.", Effects = { Morale = -6 } } },
		},
	}),
	card({
		Key = "Leak", Type = "Drama", Bad = true, Tag = "LEAK",
		Title = "{n} leaked a teaser by accident.",
		Text = "They posted a selfie with the new album in the background.",
		Options = {
			{ Label = "LEAN INTO IT", Sub = "50%: fans love it.", Price = "risky", Risk = 0.5,
				Good = { Stamp = "VIRAL", Text = "Fans loved the \"accidental\" spoiler.", Effects = { Hype = 8, Pop = 4 } },
				Bad = { Stamp = "MESSY", Text = "It looked unprofessional. People mocked it.", Effects = { Rep = -6, Happy = -6 } } },
			{ Label = "DELETE IT", Sub = "Safe, a little hype lost.", Price = "free",
				Good = { Stamp = "DELETED", Text = "Deleted in 2 minutes. Only a few saw it.", Effects = { Hype = 2 } } },
		},
	}),

	-- [[ Opportunity ]]
	card({
		Key = "Variety", Type = "Opportunity", Tag = "VARIETY", Needs = { Room = "Variety" },
		Title = "A variety show wants {n}.",
		Text = "A weekend show needs a guest who can be funny on camera.",
		Options = {
			{ Label = "SAY YES", Sub = "Big Popularity, a long shoot.", Price = "free", Risk = 0.15, Lean = "Health",
				Good = { Stamp = "ON TV", Text = "{n} was hilarious. Clips are everywhere.", Effects = { Pop = 10, Fans = 800, Hype = 5, Health = -8 } },
				Bad = { Stamp = "AWKWARD", Text = "{n} froze on camera. The edit was kind, mostly.", Effects = { Pop = -2, Happy = -8, Health = -8 } } },
			{ Label = "TURN IT DOWN", Sub = "Rest instead.", Price = "free",
				Good = { Stamp = "PASSED", Text = "You passed on the show.", Effects = { Health = 4 } } },
		},
	}),
	card({
		Key = "AdDeal", Type = "Opportunity", Tag = "AD DEAL", Needs = { Room = "Photo" },
		Title = "A skincare brand wants {n} for an ad.",
		Text = "Good money, but the shoot runs over two days.",
		Options = {
			{ Label = "TAKE THE DEAL", Sub = "+Budget, +Popularity.", Price = "free",
				Good = { Stamp = "SIGNED", Text = "{n} is the new face of a skincare brand.", Effects = { Budget = 1500, Pop = 6, Health = -6 } } },
			{ Label = "ASK FOR MORE", Sub = "40%: they walk away.", Price = "risky", Risk = 0.4,
				Good = { Stamp = "BIG DEAL", Text = "They paid double for {n}.", Effects = { Budget = 3000, Pop = 6, Health = -6 } },
				Bad = { Stamp = "THEY WALKED", Text = "The brand picked someone else.", Effects = { Happy = -5 } } },
		},
	}),
	card({
		Key = "Magazine", Type = "Opportunity", Tag = "COVER", Needs = { Room = "Photo" },
		Title = "A magazine wants {n} on the cover.",
		Text = "It's a fashion monthly. Visual matters.",
		Options = {
			{ Label = "DO THE SHOOT", Sub = "+Popularity, +Fans.", Price = "free",
				Good = { Stamp = "COVER GIRL", Text = "{n}'s cover sold out in a day.", Effects = { Pop = 8, Fans = 500, Hype = 3 } } },
			{ Label = "SEND THE GROUP", Sub = "Everyone shares it.", Price = "free",
				Good = { Stamp = "GROUP COVER", Text = "A group cover. Nice, but quieter.", Effects = { Fans = 300, AllHappy = 4 } } },
		},
	}),
	card({
		Key = "DebutStage", Type = "Opportunity", Tag = "DEBUT", Scripted = true,
		Title = "{g}'s debut stage is tonight!",
		Text = "The showcase sold out and a music show wants them on its rookie corner. {n} is the centre.",
		Options = {
			{ Label = "GO ALL OUT", Sub = "Big stage, big Hype. Tiring.", Price = "free",
				Good = { Stamp = "DEBUT STAGE", Text = "{g}'s debut stage was electric. The fancams are everywhere.", Effects = { Hype = 12, Fans = 150, Pop = 3, Health = -8, AllHappy = 5 } } },
			{ Label = "FAN SHOWCASE", Sub = "A smaller, warmer stage. Good for Rep.", Price = "free",
				Good = { Stamp = "FIRST CROWD", Text = "{g} met a small first crowd. Everyone cried, in a good way.", Effects = { Rep = 6, Fans = 100, AllHappy = 10 } } },
		},
	}),
	card({
		Key = "OST", Type = "Opportunity", Tag = "OST",
		Title = "A drama wants {n} to sing its OST.",
		Text = "It's a small drama, but OSTs can blow up.",
		Options = {
			{ Label = "RECORD IT", Sub = "50%: the drama's a hit.", Price = "free", Risk = 0.5,
				Good = { Stamp = "HIT OST", Text = "The drama took off and so did {n}'s OST.", Effects = { Pop = 10, Fans = 1200, Budget = 600 } },
				Bad = { Stamp = "QUIET RELEASE", Text = "The drama flopped. The OST was lovely though.", Effects = { Budget = 300, Pop = 2 } } },
			{ Label = "PASS", Sub = "Nothing changes.", Price = "free",
				Good = { Stamp = "PASSED", Text = "You passed on the OST.", Effects = {} } },
		},
	}),
	card({
		Key = "Collab", Type = "Opportunity", Tag = "COLLAB",
		Title = "A famous producer wants to collab with {n}.",
		Text = "It would put them in front of a whole new audience.",
		Options = {
			{ Label = "GO FOR IT", Sub = "+Fans, a busy week.", Price = "free",
				Good = { Stamp = "COLLAB", Text = "{n}'s collab dropped to great reviews.", Effects = { Fans = 900, Pop = 7, Health = -6 } } },
			{ Label = "NOT NOW", Sub = "Focus on the group.", Price = "free",
				Good = { Stamp = "FOCUSED", Text = "You kept {n} focused on the group.", Effects = { Morale = 3 } } },
		},
	}),
	card({
		Key = "Fancam", Type = "Opportunity", Tag = "VIRAL",
		Title = "A fancam of {n} went viral.",
		Text = "5M views overnight. Everyone wants to know who {n} is.",
		Options = {
			{ Label = "PUSH IT", Sub = "+Hype, +Popularity, tiring.", Price = "free",
				Good = { Stamp = "TRENDING", Text = "You pushed {n}'s fancam everywhere.", Effects = { Hype = 10, Pop = 8, Fans = 700, Health = -10 } } },
			{ Label = "LET IT GROW", Sub = "A smaller boost, no cost.", Price = "free",
				Good = { Stamp = "GROWING", Text = "The fancam kept spreading on its own.", Effects = { Hype = 4, Pop = 4, Fans = 300 } } },
		},
	}),
	card({
		Key = "RadioDJ", Type = "Opportunity", Tag = "RADIO",
		Title = "A radio station wants {n} as a guest DJ.",
		Text = "One night, live, with call-ins from fans.",
		Options = {
			{ Label = "SAY YES", Sub = "30%: a slip on air.", Price = "free", Risk = 0.3, Lean = "Happy",
				Good = { Stamp = "ON AIR", Text = "{n} was a natural on the radio.", Effects = { Pop = 6, Fans = 400, Budget = 200 } },
				Bad = { Stamp = "SLIP-UP", Text = "{n} said something awkward on air. It's a meme now.", Effects = { Pop = 2, Rep = -3, Happy = -6 } } },
			{ Label = "NO THANKS", Sub = "Nothing changes.", Price = "free",
				Good = { Stamp = "PASSED", Text = "You passed on the radio spot.", Effects = {} } },
		},
	}),

	-- [[ Industry ]]
	card({
		Key = "Rival", Type = "Industry", Bad = true, Tag = "RIVAL",
		Title = "A big agency's group is dropping this week.",
		Text = "Every eye will be on the rival. {g} could get lost in the noise.",
		Options = {
			{ Label = "PROMO PUSH", Sub = "Hold your ground.", Cost = { Budget = 800 }, Price = "800",
				Good = { Stamp = "HELD ON", Text = "Your push kept {g} in the conversation.", Effects = { Hype = 4 } } },
			{ Label = "LAY LOW", Sub = "Hype drops.", Price = "free",
				Good = { Stamp = "QUIET WEEK", Text = "You let the rival have their week.", Effects = { Hype = -8 } } },
		},
	}),
	card({
		Key = "Chart", Type = "Industry", Bad = true, Tag = "RUMOUR",
		Title = "People say {g} buys streams.",
		Text = "It isn't true, but the rumour is spreading fast.",
		Options = {
			{ Label = "PUBLIC STATEMENT", Sub = "30%: it backfires.", Price = "risky", Risk = 0.3,
				Good = { Stamp = "CLEARED", Text = "Your statement cleared it up.", Effects = { Rep = 4 } },
				Bad = { Stamp = "BACKFIRED", Text = "The statement looked defensive.", Effects = { Rep = -10, Hype = -4 } } },
			{ Label = "IGNORE IT", Sub = "It fades, slowly.", Price = "free",
				Good = { Stamp = "FADED", Text = "It faded, but some people still believe it.", Effects = { Rep = -5 } } },
		},
	}),
	card({
		Key = "Trend", Type = "Industry", Tag = "TREND",
		Title = "{n}'s style is suddenly a trend.",
		Text = "Fans are copying their look from last week's stage.",
		Options = {
			{ Label = "MERCH DROP", Sub = "+Budget.", Price = "free",
				Good = { Stamp = "SOLD OUT", Text = "{n}'s merch sold out in an hour.", Effects = { Budget = 1000, Pop = 4 } } },
			{ Label = "SNS CHALLENGE", Sub = "+Hype, +Fans.", Price = "free",
				Good = { Stamp = "CHALLENGE", Text = "The challenge took over SNS.", Effects = { Hype = 8, Fans = 500 } } },
		},
	}),
	card({
		Key = "Award", Type = "Industry", Tag = "NOMINATED", Needs = { Group = true },
		Title = "{g} got nominated for Rookie of the Month.",
		Text = "Fans can vote all week.",
		Options = {
			{ Label = "VOTE CAMPAIGN", Sub = "50%: you win.", Cost = { Budget = 500 }, Price = "500", Risk = 0.5,
				Good = { Stamp = "WINNER", Text = "{g} won Rookie of the Month!", Effects = { Hype = 10, Rep = 6, Fans = 1000, AllHappy = 8 } },
				Bad = { Stamp = "RUNNER-UP", Text = "{g} came second. So close.", Effects = { Hype = 3, Fans = 300 } } },
			{ Label = "LET FANS DECIDE", Sub = "25%: you win anyway.", Price = "free", Risk = 0.75,
				Good = { Stamp = "WINNER", Text = "The fans did it on their own!", Effects = { Hype = 10, Rep = 6, Fans = 1000, AllHappy = 8 } },
				Bad = { Stamp = "NOT THIS TIME", Text = "{g} didn't win this time.", Effects = { Hype = 1 } } },
		},
	}),
}

local BY_KEY = {}
for _, c in LIST do
	BY_KEY[c.Key] = c
end

return {
	List = LIST,
	ByKey = BY_KEY,
}
