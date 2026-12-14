--!strict
-- Every word of the pass 9 social screens: achievements, titles, the player card and their toasts. Pure data, so
-- Lune checks that every Config.Achievements entry has its words. UK English, no emojis.
-- (Title names are Config.Achievements.titles[].name: the server draws them on nameplates and hub boards.)

local SocialCopy = {}

SocialCopy.panel = {
	title = "Achievements",
	slot = "Awards",
	claimed = "{n} / {total} claimed",
	next = "Next up",
	nextNone = "Every achievement is done",
	claim = "Claim",
	done = "Done",
	titles = "Titles",
	unlocksTitle = "Title: {title}",
	empty = "Nothing here yet",
}

-- Tabs group the eight categories so the row fits a phone.
SocialCopy.tabs = {
	{ id = "All", label = "All", icon = "medal", categories = {} },
	{ id = "Hunt", label = "Hunt", icon = "tame", categories = { "Catching", "Combo" } },
	{ id = "Collect", label = "Collect", icon = "index", categories = { "Collection", "Pets", "Fusion" } },
	{ id = "Journey", label = "Journey", icon = "map", categories = { "Islands", "Rebirth" } },
	{ id = "Time", label = "Time", icon = "clock", categories = { "Playtime" } },
} :: { { id: string, label: string, icon: string, categories: { string } } }

SocialCopy.categories = {
	Catching = { name = "Catching", icon = "tame" },
	Collection = { name = "Collection", icon = "index" },
	Pets = { name = "Pets", icon = "pets" },
	Fusion = { name = "Fusion", icon = "fuse" },
	Islands = { name = "Islands", icon = "island" },
	Rebirth = { name = "Rebirth", icon = "rebirth" },
	Combo = { name = "Combo", icon = "lightning" },
	Playtime = { name = "Playtime", icon = "clock" },
} :: { [string]: { name: string, icon: string } }

SocialCopy.tiers = { Bronze = "Bronze", Silver = "Silver", Gold = "Gold" }

-- name: the achievement (24 characters or fewer). line: what to do (40 or fewer).
SocialCopy.achievements = {
	Tames10 = { name = "First Tames", line = "Tame 10 creatures" },
	Tames100 = { name = "Tamer", line = "Tame 100 creatures" },
	Tames500 = { name = "Seasoned Tamer", line = "Tame 500 creatures" },
	Tames2500 = { name = "Expert Tamer", line = "Tame 2,500 creatures" },
	Tames10000 = { name = "Master Tamer", line = "Tame 10,000 creatures" },
	Tames50000 = { name = "Tame Everything", line = "Tame 50,000 creatures" },
	Mythics1 = { name = "Mythic Find", line = "Tame a Mythic or better" },
	Mythics10 = { name = "Myth Hunter", line = "Tame 10 Mythic or better" },
	Mythics50 = { name = "Myth Legend", line = "Tame 50 Mythic or better" },
	Secrets1 = { name = "A Secret", line = "Tame a Secret creature" },
	Secrets5 = { name = "Secret Keeper", line = "Tame 5 Secret creatures" },
	Species5 = { name = "Starter Index", line = "Find 5 species" },
	Species15 = { name = "Growing Index", line = "Find 15 species" },
	Species30 = { name = "Big Index", line = "Find 30 species" },
	Species50 = { name = "Collector", line = "Find 50 species" },
	Species80 = { name = "Archivist", line = "Find 80 species" },
	Finishes1 = { name = "First Shiny", line = "Find a special finish" },
	Finishes10 = { name = "Shiny Shelf", line = "Find 10 special finishes" },
	Finishes30 = { name = "Shiny Hoard", line = "Find 30 special finishes" },
	Sets1 = { name = "Island Set", line = "Complete an island set" },
	Sets2 = { name = "Two Sets", line = "Complete 2 island sets" },
	Sets4 = { name = "Every Set", line = "Complete 4 island sets" },
	PetLevel10 = { name = "Trained Pet", line = "Raise a pet to level 10" },
	PetLevel25 = { name = "Strong Pet", line = "Raise a pet to level 25" },
	PetLevel40 = { name = "Mighty Pet", line = "Raise a pet to level 40" },
	Team1 = { name = "A Friend", line = "Take a pet with you" },
	Star1 = { name = "First Fusion", line = "Fuse a pet to 1 star" },
	Star3 = { name = "Three Stars", line = "Fuse a pet to 3 stars" },
	Star5 = { name = "Five Stars", line = "Fuse a pet to 5 stars" },
	StarPets5 = { name = "Fusion Fan", line = "Own 5 fused pets" },
	StarPets15 = { name = "Fusion Master", line = "Own 15 fused pets" },
	Stage5 = { name = "Explorer", line = "Reach stage 5" },
	Stage20 = { name = "Puffmeadow Summit", line = "Reach stage 20" },
	Stage40 = { name = "Sugar Shelf Summit", line = "Reach stage 40" },
	Stage60 = { name = "Glassreach Summit", line = "Reach stage 60" },
	Stage80 = { name = "Thunderhead Summit", line = "Reach stage 80" },
	Chests5 = { name = "Chest Finder", line = "Open 5 paint chests" },
	Chests20 = { name = "Chest Hunter", line = "Open 20 paint chests" },
	Chests50 = { name = "Chest Master", line = "Open 50 paint chests" },
	Alphas5 = { name = "Alpha Tamer", line = "Tame 5 Alphas" },
	Alphas20 = { name = "Alpha Master", line = "Tame 20 Alphas" },
	Rebirths1 = { name = "Reborn", line = "Rebirth once" },
	Rebirths3 = { name = "Thrice Reborn", line = "Rebirth 3 times" },
	Rebirths5 = { name = "Five Lives", line = "Rebirth 5 times" },
	Rebirths10 = { name = "Ascendant", line = "Rebirth 10 times" },
	Rebirths25 = { name = "Eternal", line = "Rebirth 25 times" },
	Combo10 = { name = "Combo Starter", line = "Reach a combo of 10" },
	Combo25 = { name = "Combo Streak", line = "Reach a combo of 25" },
	Combo50 = { name = "Combo Legend", line = "Reach a combo of 50" },
	Play30 = { name = "Settling In", line = "Play for 30 minutes" },
	Play120 = { name = "Regular", line = "Play for 2 hours" },
	Play600 = { name = "Dedicated", line = "Play for 10 hours" },
	Play1800 = { name = "Veteran", line = "Play for 30 hours" },
	Daily3 = { name = "Three Days", line = "Reach a 3 day streak" },
	Daily7 = { name = "A Full Week", line = "Reach a 7 day streak" },
	Daily14 = { name = "Two Weeks", line = "Reach a 14 day streak" },
	Daily30 = { name = "Devoted", line = "Reach a 30 day streak" },
	Level10 = { name = "Level 10", line = "Reach level 10" },
	Level25 = { name = "Level 25", line = "Reach level 25" },
	Level50 = { name = "Sky Legend", line = "Reach level 50" },
} :: { [string]: { name: string, line: string } }

SocialCopy.toasts = {
	done = "Achievement done: {name}",
	doneFirst = "Achievement done: {name}. Claim it in Awards",
	claimed = "{name} claimed",
	titleUnlocked = "New title: {title}",
	titleOn = "Title on: {title}",
	titleOff = "Title off",
}

SocialCopy.card = {
	title = "Player Card",
	prompt = { action = "View", object = "Player card" },
	noTitle = "No title yet",
	rebirths = "Rebirths",
	level = "Level",
	index = "Index",
	tames = "Tames",
	awards = "Awards",
	bestPets = "Best pets",
	noPets = "No pets yet",
	yourTitles = "Your titles",
	none = "None",
	noTitles = "Claim achievements to earn titles",
	loading = "Loading...",
	gone = "That player has left",
	petLevel = "Lv {level}",
}

SocialCopy.errors = {
	Invalid = "That did not work. Try again",
	MaxLevel = "Already claimed",
	Locked = "Not finished yet",
	NotReady = "Still loading. Try again",
	RateLimited = "Slow down a little",
	Busy = "One moment, try again",
}

function SocialCopy.render(template: string, params: { [string]: any }?): string
	if not params then
		return template
	end
	local out = string.gsub(template, "{(%w+)}", function(name: string): string?
		local v = (params :: any)[name]
		return if v == nil then nil else tostring(v)
	end)
	return out
end

return SocialCopy
