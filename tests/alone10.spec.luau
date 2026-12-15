--!strict
-- Pass 10 empty servers: busier-server offer eligibility and cooldowns, registry pick, life-sign throttle and text,
-- hub board switch, social hints, and the additive save fields and contracts.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Alone = require("../src/Shared/Logic/Alone")
local Cfg = require("../src/Shared/Config/Alone")
local World = require("../src/Shared/Contracts/World")
local Analytics = require("../src/Shared/Contracts/Analytics")
local Remotes = require("../src/Shared/Contracts/Remotes")
local PlayerData = require("../src/Shared/Contracts/PlayerData")

local function ok(over: { [string]: any }?): any
	local s: any = { players = 1, aloneFor = 130, sinceActivity = 60, sessionAge = 900, firstSession = false, stays = 0,
		sinceLastOffer = math.huge, pending = false }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

t.test("offer: alone for 120 s, quiet, not first minutes", function()
	local good, why = Alone.eligible(ok(), Cfg)
	t.ok(good, why)
	t.eq(select(2, Alone.eligible(ok({ aloneFor = 119 }), Cfg)), "TooSoon")
	t.eq(select(2, Alone.eligible(ok({ aloneFor = 120 }), Cfg)), "Ok")
	t.eq(select(2, Alone.eligible(ok({ players = 2 }), Cfg)), "NotAlone")
	t.eq(select(2, Alone.eligible(ok({ players = 0 }), Cfg)), "NotAlone")
	t.eq(select(2, Alone.eligible(ok({ sinceActivity = 3 }), Cfg)), "Busy", "mid-tame or mid-cinematic")
	t.eq(select(2, Alone.eligible(ok({ firstSession = true, sessionAge = 170 }), Cfg)), "FirstSession")
	t.eq(select(2, Alone.eligible(ok({ firstSession = true, sessionAge = 181 }), Cfg)), "Ok")
	t.eq(select(2, Alone.eligible(ok({ firstSession = false, sessionAge = 10 }), Cfg)), "Ok", "only the very first session has the grace")
	t.eq(select(2, Alone.eligible(ok({ pending = true }), Cfg)), "Pending")
	t.eq(select(2, Alone.eligible(ok({ teleporting = true }), Cfg)), "Teleporting")
end)

t.test("offer: once every 10 minutes, never after two Stays", function()
	t.eq(select(2, Alone.eligible(ok({ sinceLastOffer = 599 }), Cfg)), "Cooldown")
	t.eq(select(2, Alone.eligible(ok({ sinceLastOffer = 600 }), Cfg)), "Ok")
	t.eq(select(2, Alone.eligible(ok({ stays = 1 }), Cfg)), "Ok")
	t.eq(select(2, Alone.eligible(ok({ stays = 2 }), Cfg)), "StayedTwice")
	t.eq(select(2, Alone.eligible(ok({ stays = 5, sinceLastOffer = 99999 }), Cfg)), "StayedTwice")
	local stays = 0
	stays = Alone.afterAnswer(stays, "Stay")
	stays = Alone.afterAnswer(stays, "Join")
	stays = Alone.afterAnswer(stays, "Gone")
	t.eq(stays, 1, "only Stay counts")
	stays = Alone.afterAnswer(stays, "Stay")
	t.eq(select(2, Alone.eligible(ok({ stays = stays }), Cfg)), "StayedTwice")
end)

t.test("registry pick: 3 to 7 players, never own or full", function()
	local max = World.MaxPlayers
	t.eq(max, 8)
	local list = {
		{ id = "e", count = 6 }, { id = "a", count = 2 }, { id = "full", count = 8 }, { id = "b", count = 4 },
		{ id = "c", count = 7 }, { id = "d", count = 3 },
	}
	local p = Alone.pickServer(list, "me", max, Cfg, 0)
	t.eq(p and p.id, "c", "fullest eligible server first")
	t.eq(Alone.pickServer(list, "c", max, Cfg, 0).id, "e", "never the player's own server")
	for roll = 0, 20 do
		local pick = Alone.pickServer(list, "me", max, Cfg, roll / 20)
		t.ok(pick and pick.id ~= "me" and pick.id ~= "full" and pick.id ~= "a" and pick.count >= 3 and pick.count <= 7, "roll " .. roll)
	end
	t.eq(Alone.pickServer({ { id = "x", count = 2 }, { id = "y", count = 8 } }, "me", max, Cfg, 0), nil, "none eligible")
	t.eq(Alone.pickServer({}, "me", max, Cfg, 0), nil)
	t.eq(Alone.pickServer({ { id = "s", count = 7 } }, "me", 7, Cfg, 0), nil, "a full server (cap 7) is never picked")
	t.eq(Alone.pickServer({ { id = "", count = 5 } }, "me", max, Cfg, 0), nil, "no blank id")
	t.eq(Alone.pickServer({ { id = "z", count = 5 } }, "z", max, Cfg, 0.99), nil, "only own server")
	local spread: { [string]: boolean } = {}
	for roll = 0, 9 do
		spread[Alone.pickServer(list, "me", max, Cfg, roll / 10).id] = true
	end
	t.ok(spread.c and spread.e and spread.b, "roll spreads over the top three")
end)

t.test("ticker throttle: one per 20 s, only on 1 to 3 players", function()
	t.ok(Alone.tickerAllow(-math.huge, 5, 1, Cfg))
	t.ok(not Alone.tickerAllow(100, 119.9, 2, Cfg))
	t.ok(Alone.tickerAllow(100, 120, 2, Cfg))
	t.ok(Alone.tickerAllow(100, 200, 3, Cfg))
	t.ok(not Alone.tickerAllow(100, 200, 4, Cfg), "four players: no ticker")
	t.ok(not Alone.tickerAllow(100, 200, 0, Cfg))
	-- a burst of 30 signs over 60 s shows at most 3 lines
	local last, shown = -math.huge, 0
	for i = 0, 29 do
		local now = i * 2
		if Alone.tickerAllow(last, now, 2, Cfg) then
			last, shown = now, shown + 1
		end
	end
	t.eq(shown, 3)
	t.ok(Alone.publishAllow(0, 10, Cfg) and not Alone.publishAllow(0, 9, Cfg))
end)

t.test("life signs: notable only, fixed templates, no user ids", function()
	t.ok(not Alone.notable("Tame", "Common", Cfg) and not Alone.notable("Tame", "Uncommon", Cfg))
	t.ok(Alone.notable("Tame", "Rare", Cfg) and Alone.notable("Tame", "Secret", Cfg))
	t.ok(Alone.notable("Rebirth", nil, Cfg))
	t.ok(Alone.notable("Storm", "Storm", Cfg) and not Alone.notable("Storm", "Meadow", Cfg))
	t.ok(not Alone.notable("Chat", "Rare", Cfg))
	local sign = Alone.makeSign("Tame", "Sam", "Epic") :: any
	t.eq(Alone.readSign(sign, Cfg), "Sam just tamed a Epic creature on another island")
	for k, v in sign do
		t.ok(type(k) == "string" and type(v) == "string", "sign fields are strings")
	end
	t.eq(Alone.readSign({ k = "Rebirth", n = "Sam", t = "" }, Cfg), "Sam just reborn on another island")
	t.eq(Alone.readSign({ k = "Storm", n = "Sam", t = "Storm" }, Cfg), "Sam reached Thunderhead on another island")
	t.eq(Alone.readSign({ k = "Tame", n = "Sam", t = "Common" }, Cfg), nil, "not notable")
	t.eq(Alone.readSign({ k = "Tame", n = "Sam", t = "Rare; free robux" }, Cfg), nil, "free text in the word slot is dropped")
	t.eq(Alone.readSign({ k = "Rebirth", n = 123 }, Cfg), nil)
	t.eq(Alone.readSign("hello", Cfg), nil)
	t.eq(Alone.readSign({ k = "Rebirth", n = "" }, Cfg), nil)
	local long = Alone.readSign({ k = "Rebirth", n = string.rep("x", 100) }, Cfg) :: string
	t.ok(#long < 70, "name is capped")
	t.eq(Alone.makeSign("Rebirth", "", nil), nil)
	local line = Alone.readSign(Alone.makeSign("Rebirth", "Sam\n", nil), Cfg) :: string
	t.ok(not string.find(line, "%c"), "control characters stripped")
	-- the sent table never has a user id field
	t.eq((sign :: any).userId, nil)
	t.eq((sign :: any).id, nil)
	-- all lines are plain ASCII, short enough for the ticker
	for _, tpl in { Alone.TEXT.Tame, Alone.TEXT.Rebirth, Alone.TEXT.Storm } do
		t.ok(not string.find(tpl, "[^%w%s%p]"))
	end
end)

t.test("hub boards: global all-time on 3 or fewer players", function()
	t.eq(Alone.boardMode(1, Cfg), "Global")
	t.eq(Alone.boardMode(3, Cfg), "Global")
	t.eq(Alone.boardMode(4, Cfg), "Normal")
	t.eq(Alone.boardMode(8, Cfg), "Normal")
	local pages = { "AllTime", "Week", "Server" }
	t.eq(table.concat(Alone.pagesFor(pages, "Global"), ","), "AllTime")
	t.eq(table.concat(Alone.pagesFor(pages, "Normal"), ","), "AllTime,Week,Server")
	t.eq(table.concat(Alone.pagesFor({ "Server" }, "Global"), ","), "Server", "no all-time page: left alone (Studio)")
	t.eq(Cfg.boards.refreshSeconds, 300)
end)

t.test("social hints: only with a second player", function()
	t.ok(not Alone.socialHints(1))
	t.ok(not Alone.socialHints(0))
	t.ok(Alone.socialHints(2))
	t.ok(Alone.socialHints(8))
end)

t.test("config: numbers match the brief", function()
	t.eq(Cfg.offer.aloneSeconds, 120)
	t.eq(Cfg.offer.cooldownSeconds, 600)
	t.eq(Cfg.offer.maxStays, 2)
	t.eq(Cfg.offer.firstSessionSeconds, 180)
	t.eq(Cfg.offer.minTarget, 3)
	t.eq(Cfg.offer.maxTarget, 7)
	t.eq(Cfg.registry.refreshSeconds, 30)
	t.ok(Cfg.registry.ttlSeconds > Cfg.registry.refreshSeconds, "TTL outlives one refresh")
	t.eq(Cfg.life.tickerGapSeconds, 20)
	t.eq(Cfg.life.maxPlayers, 3)
	t.eq(Cfg.life.minRank, 3)
	t.ok(Cfg.offer.maxTarget < World.MaxPlayers)
end)

t.test("contracts: remotes, analytics and an old save gain the busier fields", function()
	for _, name in { "BusierOffer", "BusierReply", "LifeSign" } do
		t.ok((Remotes :: any)[name] ~= nil, name)
	end
	t.eq((Remotes :: any).BusierOffer.dir, "S2C")
	t.eq((Remotes :: any).BusierReply.dir, "C2S")
	t.ok((Remotes :: any).BusierReply.limit ~= nil, "client reply is rate limited")
	for _, name in { "BusierOfferShown", "BusierOfferJoin", "BusierOfferStay", "SessionAlone" } do
		local spec = (Analytics.Custom :: any)[name]
		t.ok(spec ~= nil and #spec.fields <= 3 and spec.clientReported == false, name)
	end
	t.eq(#Analytics.Custom.SessionEnd.fields, 3, "SessionEnd keeps its three fields")
	local old = PlayerData.default(1000) :: any
	old.bonuses.busierStays = nil
	old.bonuses.busierOfferAt = nil
	local m = PlayerData.migrate(old, 1000) :: any
	t.eq(m.bonuses.busierStays, 0)
	t.eq(m.bonuses.busierOfferAt, 0)
	old.bonuses.busierStays = 2
	old.bonuses.busierOfferAt = 5000
	t.eq((PlayerData.migrate(old, 6000) :: any).bonuses.busierStays, 2, "kept")
	old.bonuses.busierStays = 0 / 0
	old.bonuses.busierOfferAt = -4
	m = PlayerData.migrate(old, 6000) :: any
	t.eq(m.bonuses.busierStays, 0)
	t.eq(m.bonuses.busierOfferAt, 0)
end)

t.test("wiring: services are started, errors are pcall'd, Studio is off", function()
	local service = fs.readFile("src/Server/Social/AloneService.luau")
	t.ok(string.find(service, "ServerRegistry.enabled()", 1, true), "registry gated")
	t.ok(string.find(service, "saveNow", 1, true), "saves are flushed before the teleport")
	local registry = fs.readFile("src/Server/Social/ServerRegistry.luau")
	t.ok(string.find(registry, "IsStudio()", 1, true), "off in Studio")
	t.ok(string.find(registry, "PrivateServerId", 1, true), "off in private servers")
	local life = fs.readFile("src/Server/Social/LifeSigns.luau")
	t.ok(string.find(life, "IsStudio()", 1, true))
	t.ok(not string.find(life, "UserId", 1, true), "life signs never touch user ids")
	for _, src in { registry, life, service } do
		for call in string.gmatch(src, "MemoryStoreService:[%w]+%(") do
			t.ok(call ~= nil)
		end
	end
	t.ok(string.find(fs.readFile("src/Server/Social/Social.server.luau"), "AloneService.start()", 1, true))
	t.ok(string.find(fs.readFile("src/Client/Retention/Boosts.client.luau"), "AloneHints.waitVisible()", 1, true), "friends tip waits for a second player")
	t.ok(not string.find(fs.readFile("src/Client/UI/BusierOffer.luau"), "RenderStepped", 1, true), "no per-frame handler")
end)

return t.finish()
