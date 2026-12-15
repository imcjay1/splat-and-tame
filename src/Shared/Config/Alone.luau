--!strict
-- Pass 10 "empty server" settings (src/Shared/Logic/Alone, src/Server/Social/AloneService, ServerRegistry, LifeSigns).
-- A player alone in a server should not leave because of it: offer a busier server, show life from other servers,
-- fill the hub boards with global tops, and hide social prompts that need a second player.

export type Alone = {
	offer: {
		aloneSeconds: number, -- the only player for this long before the offer may show
		cooldownSeconds: number, -- at most one offer per this many seconds (saved, so a server hop keeps it)
		maxStays: number, -- after this many Stay answers the offer never shows again
		idleSeconds: number, -- no shot or tame for this long (mid-tame / mid-cinematic guard)
		firstSessionSeconds: number, -- no offer in this long of the player's very first session
		minTarget: number, -- the busier server holds at least this many players ...
		maxTarget: number, -- ... and at most this many (Join never lands in a full server)
		answerSeconds: number, -- the card leaves by itself after this long (counts as no answer)
	},
	registry: {
		refreshSeconds: number, -- each server rewrites its own count this often
		ttlSeconds: number, -- an entry vanishes this long after the last refresh (a closed server drops out)
		readLimit: number, -- most entries read per lookup
		mapName: string,
	},
	life: {
		topic: string, -- MessagingService topic
		minRank: number, -- Rare and above (Rarities rank)
		publishGapSeconds: number, -- one server publishes at most one sign per this many seconds
		tickerGapSeconds: number, -- one ticker line per this many seconds on a receiving server
		maxPlayers: number, -- the ticker only shows when the server has this many players or fewer
		storm: string, -- the island id whose stage reaches are announced
		seconds: number, -- how long the ticker line stays up
	},
	boards: {
		globalMaxPlayers: number, -- at or below this many players the hub boards show the all-time global tops
		refreshSeconds: number,
	},
}

local Alone: Alone = {
	offer = {
		aloneSeconds = 120, cooldownSeconds = 600, maxStays = 2, idleSeconds = 12, firstSessionSeconds = 180,
		minTarget = 3, maxTarget = 7, answerSeconds = 20,
	},
	registry = { refreshSeconds = 30, ttlSeconds = 90, readLimit = 50, mapName = "SplatServers_v1" },
	life = { topic = "SplatLife_v1", minRank = 3, publishGapSeconds = 10, tickerGapSeconds = 20, maxPlayers = 3, storm = "Storm", seconds = 5 },
	boards = { globalMaxPlayers = 3, refreshSeconds = 300 },
}

return Alone
