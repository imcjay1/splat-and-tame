--!strict
-- robux12: what may be shown, prompted and popped up, and when (StoreView, OfferLogic, PassLogic, ServerBoostLogic), the
-- shop's own view-model and words, and the config that ties them together.
local t = require("./lib/t")
local fs = require("@lune/fs")
local S = require("./lib/store_env") :: any
local StoreView = require("../src/Shared/Logic/StoreView") :: any
local OfferLogic = require("../src/Server/Commerce/OfferLogic") :: any
local PassLogic = require("../src/Server/Commerce/PassLogic") :: any
local Boost = require("../src/Server/Commerce/ServerBoostLogic") :: any
local StoreModel = require("../src/Client/UI/Store/StoreModel") :: any
local StoreCopy = require("../src/Client/UI/Store/StoreCopy") :: any
local Theme7 = require("../src/Client/UI/Theme7") :: any
local Schema = require("../src/Shared/Config/Schema") :: any
local E, Config = S.E, S.Config
local Pod = S.Logic.StorePod
local Store = Config.Store
StoreModel.use(StoreCopy)

-- Config with every item on Roblox (id 1 up) and, for the switch tests, its own Store.
local function live(over: { [string]: any }?): any
	local c = table.clone(Config)
	c.Store = table.clone(Store)
	for k, v in over or {} do
		c.Store[k] = v
	end
	c.ProductById = {}
	for i, p in Config.Products do
		local q = table.clone(p)
		q.robloxId = i
		c.ProductById[p.id] = q
	end
	return c
end
local LIVE = live()
-- Config as it was before the robux12 items were made on Roblox: every new id at 0.
local FIRST = { DoubleCoins = true, AutoTag = true, BiggerPen = true, VIP = true, PetSlots = true, LuckyLure = true, LuckBoost30 = true }
local BEFORE = table.clone(Config)
BEFORE.ProductById = {}
for _, p in Config.Products do
	local q = table.clone(p)
	q.robloxId = if FIRST[p.id] then p.robloxId else 0
	BEFORE.ProductById[p.id] = q
end
local function view(over: { [string]: any }?): any
	local v = S.view(S.newSession(false), { dev = false })
	for k, x in over or {} do
		v[k] = x
	end
	return v
end
local function state(id: string, over: { [string]: any }?, cfg: any?): string
	return StoreView.state(cfg or LIVE, Pod, view(over), id)
end
local function ids(sections: { any }): string
	local out = {}
	for _, s in sections do
		for _, r in s.rows do
			table.insert(out, r.id .. (if r.variant then ":" .. r.variant else "") .. "=" .. r.state)
		end
	end
	return table.concat(out, " ")
end

------------------------------------------------------------------------ what is shown
t.test("with every new id at 0 the shop still opens: today's passes and boost, and nothing else", function()
	local cfg = table.clone(BEFORE)
	local list = StoreView.sections(cfg, Pod, view())
	local seen: { [string]: boolean } = {}
	for _, s in list do
		for _, r in s.rows do
			seen[r.id] = true
			t.ok(cfg.ProductById[r.id].robloxId > 0, r.id .. " has no id yet")
		end
	end
	for _, id in { "DoubleCoins", "AutoTag", "BiggerPen", "VIP", "PetSlots", "LuckBoost30" } do
		t.ok(seen[id], id)
	end
	t.eq(StoreView.hero(cfg, Pod, view(), false), nil, "no big card without something to put on it")
	local none = table.clone(Config)
	none.ProductById = {}
	for _, p in Config.Products do
		local q = table.clone(p)
		q.robloxId = 0
		none.ProductById[p.id] = q
	end
	t.eq(#StoreView.sections(none, Pod, view()), 0, "all at 0: an empty shelf, not an error")
	t.eq(#StoreModel.page("desktop", 1200, 600, {}, false, 44).items, 0)
end)

t.test("ids at 0 or missing: no 0 price, no empty card, no dead button anywhere the store shows", function()
	local owned = { DoubleCoins = true, VIP = true }
	local missing = table.clone(BEFORE) -- a product that is not in the table at all
	missing.ProductById = table.clone(BEFORE.ProductById)
	missing.ProductById.Rollodillo, missing.ProductById.MasterpiecePod = nil, nil
	for name, cfg in { now = BEFORE, missing = missing } do
		for _, restricted in { false, true } do
			local v = view({ owned = owned, restricted = restricted })
			local rows = StoreModel.shelf(StoreView.sections(cfg, Pod, v), StoreView.paintbox(Store, owned, {}))
			local cards = 0
			for _, s in rows do
				t.ok(#s.rows > 0, name .. ": a section title over nothing: " .. s.id)
				t.ok(StoreCopy.sections[s.id] ~= nil, s.id)
				for _, r in s.rows do
					cards += 1
					t.ok(cfg.ProductById[r.id] ~= nil and cfg.ProductById[r.id].robloxId > 0, name .. ": " .. r.id)
					local w = StoreModel.words(cfg, r.id, r.variant, StoreModel.params(cfg, r.id))
					t.ok(w.name ~= "" and w.short ~= "" and #w.lines > 0, r.id .. " is an empty card")
					for _, price in { false, 0, 149 } do
						local c = StoreModel.control(r, if price == false then nil else price :: any, Store.random[r.id] == true)
						t.ok(c.text ~= "" and c.text ~= "0", r.id .. " says " .. c.text)
						t.ok(price == 149 or c.kind ~= "buy" and c.kind ~= "page", r.id .. " can be bought without a price")
					end
				end
			end
			t.eq(cards, if restricted then 5 else 6, "five passes, and Luck Boost 30 for those who may see it")
			t.eq(StoreView.hero(cfg, Pod, v, false), nil, "no big card")
			-- the doors outside the shop
			for _, id in { "Rollodillo", "Sledgehog", "MasterpiecePod", "GateTicketMeadow", "GateTicketStorm", "OfflineDouble", "Gift_VIP", "FullPaintbox" } do
				t.eq(StoreView.state(cfg, Pod, v, id), "hidden", name .. ": " .. id)
			end
			t.eq(#StoreModel.exclusives(cfg, function(id: string): string
				return StoreView.state(cfg, Pod, v, id)
			end, {}), 0, "no Index row")
			for moment, list in Store.offers.moments do
				for _, id in list do
					local s = StoreView.state(cfg, Pod, v, id)
					t.ok(s == "hidden" or cfg.ProductById[id].robloxId > 0, moment .. " offers " .. id)
				end
			end
		end
	end
	-- a price Roblox will not give: the button says why, and is never a number
	for why, text in { failed = StoreCopy.ui.retry, off = StoreCopy.ui.offSale } do
		local c = StoreModel.control({ id = "VIP", state = "buy" }, nil, false, why)
		t.eq(c.kind, "loading"); t.eq(c.text, text)
	end
end)

t.test("the hub podiums sell real items, and take their colliders with them", function()
	local src = fs.readFile("tools/studio/world/MachinesBuild.luau")
	local list = string.match(src, "M.STORE_ITEMS = {([^}]*)}") or ""
	local n = 0
	for id in string.gmatch(list, '"(%w+)"') do
		n += 1
		t.ok(Config.ProductById[id] ~= nil and Config.ProductById[id].retired ~= true, id)
	end
	t.eq(n, 3)
	local Gate = require("../src/Shared/Logic/FeatureGate") :: any
	t.eq(Gate.prompts.StorePodium, "Shop", "a prompt id that is not listed never shows")
	local a = string.find(src, "for i, x in { 0, -M.STORE_SIDE", 1, true) :: number
	local body = string.sub(src, a, string.find(src, "return \"podium and 3 store podiums\"", a, true) :: number)
	t.eq(string.find(body, "collider(h", 1, true), nil, "a wall outside the podium's Model stays when the podium is hidden")
	t.ok(string.find(body, "collider(m", 1, true) ~= nil)
	local Egg = require("../src/Client/World/Eggs/EggSpec") :: any
	t.ok(Egg.PODS[Store.pod.modelKey] ~= nil, "the pod is hidden for ever unless modelKey is a real egg template")
	t.ok(table.find(Store.modelFolders, "EggTemplates") ~= nil)
end)

t.test("the gate button: price first on it, never on the coin card, inside the thumbs' band", function()
	t.eq(StoreModel.gateText(nil), nil)
	t.eq(StoreModel.gateText({ label = "Open this gate", saved = false }), nil, "no price, no button")
	t.eq(StoreModel.gateText({ label = "Open this gate", saved = false, price = 0 }), nil)
	t.eq(StoreModel.gateText({ label = "Open this gate", saved = false, price = 29 }), "29  Open this gate")
	t.eq(StoreModel.gateText({ label = "Use your saved ticket", saved = true }), "Use your saved ticket")
	local PM = require("../src/Client/UI/PromptModel") :: any
	for _, c in {
		{ viewW = 844, viewH = 390, form = "phone", compact = true, xpTop = 352, stickRight = 250, jumpLeft = 600, margin = 8, scale = 1 },
		{ viewW = 1024, viewH = 768, form = "tablet", compact = false, xpTop = 720, stickRight = 0, jumpLeft = 1024, margin = 8, scale = 1 },
		{ viewW = 1600, viewH = 900, form = "desktop", compact = false, xpTop = 850, stickRight = 0, jumpLeft = 1600, margin = 8, scale = 1 },
	} do
		for _, card in { PM.gateCard(c).card, PM.card(c, true, false).card } do
			local r = StoreModel.gateButton(card, c, 44)
			t.ok(r.h >= 48 and r.w >= 160, c.form)
			t.ok(r.x + r.w <= card.x or r.x >= card.x + card.w or r.y + r.h <= card.y or r.y >= card.y + card.h, c.form .. ": covers the card")
			t.ok(r.x >= 0 and r.y >= 0 and r.x + r.w <= c.viewW and r.y + r.h <= c.xpTop, c.form .. ": on screen")
			if c.compact then
				t.ok(r.x >= c.stickRight and r.x + r.w <= c.jumpLeft, "between the thumbs")
			end
		end
	end
end)

t.test("an item without its model stays hidden", function()
	local no = { hasModel = function(): boolean
		return false
	end }
	for _, id in { "StarterSplash", "Rollodillo", "Sledgehog", "MasterpiecePod", "MasterpieceSet", "Gift_Rollodillo" } do
		if id ~= "Gift_Rollodillo" then
			t.eq(state(id, no), "hidden", id)
		end
		t.eq(state(id), "buy", id)
	end
	t.eq(state("BiggerPen", no), "buy", "a pass needs no model")
end)

t.test("coins off: nothing about buying coins shows anywhere", function()
	t.eq(Store.coinsForSale, false)
	for id in Store.coinItems do
		t.eq(state(id, { offlineOffer = 500 }), "hidden", id)
	end
	local on = live({ coinsForSale = true })
	t.eq(state("CoinHaulM", nil, on), "buy")
	t.eq(state("OfflineDouble", { offlineOffer = 500 }, on), "buy")
	t.eq(state("OfflineDouble", { offlineOffer = 0 }, on), "hidden", "nothing to double")
end)

t.test("a player who may not buy random items sees no chance-based boosts, and the pod in its fixed order", function()
	for id in Store.hiddenWhenRestricted do
		t.eq(state(id, { restricted = true, offlineOffer = 5 }, live({ coinsForSale = true })), "hidden", id)
	end
	t.eq(state("MasterpiecePod", { restricted = true }), "buy")
	t.eq(state("CoinRush15", { restricted = true }), "buy")
	for id in Store.hiddenWhenRestricted do
		t.ok(Store.random[id] or Store.coinItems[id], id)
	end
end)

t.test("the season ends on server time, for the pass and its gift; owners keep seeing it", function()
	local ends = Store.seasonEnds.Sledgehog
	for _, id in { "Sledgehog", "Gift_Sledgehog" } do
		t.eq(state(id, { now = ends - 1 }), "buy", id)
		t.eq(state(id, { now = ends }), "hidden", id)
	end
	t.eq(state("Sledgehog", { now = ends + 99, owned = { Sledgehog = true } }), "owned")
	local s, ctx = S.newSession(false), S.ctxAt(ends + 99, 1)
	t.eq(S.receipt(s, ctx, "Gift_Sledgehog").code, "Ok", "a receipt already paid is honoured after the end")
end)

t.test("a trial is shown as a trial, still with its price, never as owned", function()
	t.eq(state("DoubleCoins", { trial = { DoubleCoins = true } }), "trial")
	local c = StoreModel.control({ id = "DoubleCoins", state = "trial" }, 149, false)
	t.eq(c.kind, "buy"); t.eq(c.text, "149")
end)

t.test("the daily stop is one number, and passes and gifts are never stopped", function()
	local day = { utc = math.floor(S.NOW / 86400), robux = Store.dailyRobuxStop - 10, counts = {} }
	t.eq(state("LuckySplat1", { day = day }), "stopped")
	t.eq(state("VIP", { day = day }), "buy")
	t.eq(state("Gift_VIP", { day = day }), "buy")
	t.eq(state("LuckySplat1", { day = { utc = day.utc - 1, robux = 1e6, counts = {} } }), "buy", "yesterday does not count")
	t.eq(state("LuckySplat1", { day = day }, live({ dailyRobuxStop = 0 })), "buy", "0 turns it off")
end)

t.test("one gate ticket per island", function()
	t.eq(StoreView.ticketFor(LIVE, "Meadow_05"), "GateTicketMeadow")
	t.eq(StoreView.ticketFor(LIVE, "Storm_20"), "GateTicketStorm")
	t.eq(StoreView.ticketFor(LIVE, "Nowhere"), nil)
	t.eq(state("GateTicketMeadow"), "buy")
	t.eq(state("GateTicketMeadow", { tickets = { GateTicketMeadow = 1 } }), "hidden")
	t.eq(state("GateTicketCandy", { tickets = { GateTicketMeadow = 1 } }), "buy")
end)

t.test("the pod's round: a finished set, then Gold as its own separate card, never the big one", function()
	local set = { "Astrotter", "Blendle", "Swatchtail" }
	local s = ids(StoreView.sections(LIVE, Pod, view({ pulls = set })))
	t.ok(string.find(s, "MasterpiecePod:Gold=buy", 1, true) ~= nil, s)
	t.ok(string.find(s, "MasterpiecePod:Set=done", 1, true) ~= nil, s)
	t.eq(state("MasterpieceSet", { pulls = set }), "hidden")
	t.eq(state("MasterpieceSet", { pulls = { "Blendle" } }), "hidden", "the Set never sells an animal twice")
	local owned = { StarterSplash = true, Sledgehog = true, Rollodillo = true }
	t.eq(StoreView.hero(LIVE, Pod, view({ owned = owned }), false), "MasterpiecePod")
	t.eq(StoreView.hero(LIVE, Pod, view({ owned = owned, pulls = set }), false), nil)
	local all = { "Blendle", "Swatchtail", "Astrotter", "Blendle", "Swatchtail", "Astrotter" }
	t.eq(state("MasterpiecePod", { pulls = all }), "done")
end)

t.test("what the pod still needs is said for this round only, with no total to spend", function()
	local function line(pulls: { string }): string?
		return StoreModel.podLine(Pod.status(Store.pod, pulls))
	end
	t.eq(line({}), "3 pods complete this set. No repeats.")
	t.eq(line({ "Blendle" }), "2 pods complete this set. No repeats.")
	t.ok(string.find(line({ "Blendle", "Astrotter" }) :: string, "1 pod", 1, true) ~= nil)
	t.ok(string.find(line({ "Blendle", "Astrotter", "Swatchtail" }) :: string, "Gold", 1, true) ~= nil)
	t.eq(string.find(fs.readFile("src/Client/UI/Store/StoreCopy.luau"), "447", 1, true), nil)
end)

------------------------------------------------------------------------ The Full Paintbox
t.test("The Full Paintbox saves against what THIS player lacks, or does not show", function()
	local prices = { BiggerPen = 99, DoubleCoins = 149, AutoTag = 199, PetSlots = 199, VIP = 299, FullPaintbox = 749 }
	local b = StoreView.paintbox(Store, {}, prices)
	t.eq(b.separately, 945); t.eq(b.saves, 196); t.ok(b.show); t.eq(#b.already, 0)
	b = StoreView.paintbox(Store, { BiggerPen = true }, prices)
	t.eq(b.saves, 97); t.ok(b.show); t.eq(b.already[1], "BiggerPen")
	b = StoreView.paintbox(Store, { VIP = true }, prices)
	t.eq(b.show, false, "646 of missing passes for 749 saves nothing")
	b = StoreView.paintbox(Store, {}, { FullPaintbox = 749 })
	t.eq(b.saves, nil); t.eq(b.show, false, "no claim before the prices are known")
	local rows = StoreView.sections(LIVE, Pod, view())
	t.eq(string.find(ids(StoreModel.shelf(rows, { show = false })), "FullPaintbox", 1, true), nil)
	t.ok(string.find(ids(StoreModel.shelf(rows, { show = true })), "FullPaintbox", 1, true) ~= nil)
end)

------------------------------------------------------------------------ pop-ups
local O = Store.offers
local function saved(over: { [string]: any }?): any
	local v: any = { day = 0, shown = 0, lastAt = 0, items = {}, seen = { PenFull = true } }
	for k, x in over or {} do
		v[k] = x
	end
	return v
end
local PLAYER = { playMinutes = 30, sessions = 5, tutorialDone = true }
local function yes(): boolean
	return true
end

t.test("no pop-up in the tutorial, before 8 minutes, before a full pen, or just after joining", function()
	local s = OfferLogic.newSession(0)
	t.eq(OfferLogic.blocked(O, s, saved(), { playMinutes = 30, sessions = 1, tutorialDone = false }, 1e9, 500), "Tutorial")
	t.eq(OfferLogic.blocked(O, s, saved(), { playMinutes = 7.9, sessions = 1, tutorialDone = true }, 1e9, 500), "Minutes")
	t.eq(OfferLogic.blocked(O, s, saved({ seen = {} }), PLAYER, 1e9, 500), "PenFull", "GateStuck too: no exception")
	t.eq(OfferLogic.blocked(O, s, saved(), PLAYER, 1e9, 30), "JustJoined")
	t.eq(OfferLogic.blocked(O, s, saved(), PLAYER, 1e9, 61), nil)
	t.eq(O.minMinutesPlayed, 8)
end)

t.test("pop-ups: 1 in the first session, 2 later, 3 a day, 12 minutes apart", function()
	local now = 2e9
	local s, sv = OfferLogic.newSession(0), saved()
	local first = { playMinutes = 30, sessions = 1, tutorialDone = true }
	t.eq(OfferLogic.try(O, s, sv, first, "PenFull", now, 100, yes), "StarterSplash")
	t.eq(OfferLogic.blocked(O, s, sv, first, now + 4000, 4100), "SessionMax")
	t.eq(OfferLogic.blocked(O, s, sv, PLAYER, now + 700, 800), "Gap")
	t.eq(OfferLogic.try(O, s, sv, PLAYER, "PenFull", now + 720, 820, yes), "StarterSplash")
	t.eq(OfferLogic.blocked(O, s, sv, PLAYER, now + 2000, 2100), "SessionMax")
	local s2 = OfferLogic.newSession(3000)
	t.ok(OfferLogic.try(O, s2, sv, PLAYER, "PenFull", now + 3000, 3100, yes) ~= nil)
	t.eq(OfferLogic.blocked(O, OfferLogic.newSession(9000), sv, PLAYER, now + 9000, 9100), "DayMax")
	t.eq(OfferLogic.blocked(O, OfferLogic.newSession(9000), sv, PLAYER, now + 90000, 9100), nil, "a new day")
end)

t.test("No thanks rests an item 3 days, then 14, then for good", function()
	local sv = saved()
	local now = 2e9
	OfferLogic.noThanks(O, sv, "VIP", now)
	t.ok(OfferLogic.resting(O, sv, "VIP", now + 3 * 86400 - 1))
	t.ok(not OfferLogic.resting(O, sv, "VIP", now + 3 * 86400))
	OfferLogic.noThanks(O, sv, "VIP", now)
	t.ok(OfferLogic.resting(O, sv, "VIP", now + 13 * 86400))
	OfferLogic.noThanks(O, sv, "VIP", now)
	t.ok(OfferLogic.resting(O, sv, "VIP", now + 1e8), "never again")
	t.eq(OfferLogic.pick(O, sv, "VipSession", now, yes), nil)
end)

t.test("quiet after a purchase and after a cancelled one; nothing unbuyable is offered", function()
	local s = OfferLogic.newSession(0)
	OfferLogic.purchased(s, 100)
	t.eq(OfferLogic.blocked(O, s, saved(), PLAYER, 1e9, 1200), "Purchased")
	t.eq(OfferLogic.blocked(O, s, saved(), PLAYER, 1e9, 1301), nil)
	OfferLogic.cancelled(s)
	t.eq(OfferLogic.blocked(O, s, saved(), PLAYER, 1e9, 9999), "Quiet")
	local sv = saved()
	t.eq(OfferLogic.try(O, OfferLogic.newSession(0), sv, PLAYER, "PenFull", 2e9, 100, function(): boolean
		return false
	end), nil)
	t.eq(sv.shown, 0, "a pop-up that did not show is not counted")
end)

t.test("the season notice only near a real end date, once", function()
	local ends = Store.seasonEnds.Sledgehog
	t.eq(OfferLogic.seasonDue(O, saved(), ends, ends - 8 * 86400), false)
	t.eq(OfferLogic.seasonDue(O, saved(), ends, ends - 6 * 86400), true)
	t.eq(OfferLogic.seasonDue(O, saved(), ends, ends + 1), false)
	t.eq(OfferLogic.seasonDue(O, saved({ seen = { SeasonEnding = true } }), ends, ends - 100), false)
end)

------------------------------------------------------------------------ passes and server boosts
t.test("a trial start is never read as a sale", function()
	t.eq(PassLogic.afterPrompt(PassLogic.read({ Owned = false, Active = true }, nil), false), "Trial")
	t.eq(PassLogic.afterPrompt(PassLogic.read({ Owned = true, Active = true }, nil), false), "Sale")
	t.eq(PassLogic.afterPrompt(PassLogic.read({ Owned = true, Active = true }, nil), true), "Known")
	t.eq(PassLogic.afterPrompt(PassLogic.read(nil, true), false), "Wait", "the old call cannot tell them apart")
	t.eq(PassLogic.afterPrompt(nil, false), "Wait")
	t.eq(PassLogic.read(nil, nil), nil, "no answer keeps what we knew")
end)

t.test("server boosts: an hour at most, free time never eats bought time, the rest goes back", function()
	local b = Boost.new()
	Boost.add(b, 1000, 15, 1, "Ari")
	t.eq(Boost.remaining(b, 1000), 900); t.eq(Boost.room(b, 1000, 60), 45)
	Boost.add(b, 1000, 45, 2, "Bo")
	t.eq(Boost.room(b, 1000, 60), 0); t.eq(Boost.buyer(b), "Bo")
	local back = Boost.unused(b, 1000 + 20 * 60)
	t.eq(back[2], 40); t.eq(back[1], nil, "Ari's time has run")
	local free = Boost.new()
	Boost.add(free, 1000, 15, 1, "Ari", 1600)
	t.eq(free.endsAt, 1600 + 900, "starts after the free one")
	Boost.overlap(b, 1000, 1300)
	t.eq(Boost.remaining(b, 1000), 3600 + 300)
end)

------------------------------------------------------------------------ the shop on screen
t.test("prices: live or loading, never the dashboard number, never hidden", function()
	t.eq(StoreModel.control({ id = "VIP", state = "buy" }, nil, false).kind, "loading")
	t.eq(StoreModel.control({ id = "LuckySplat1", state = "buy" }, 15, true).kind, "page", "odds first")
	t.eq(StoreModel.control({ id = "LuckySplat1", state = "buy" }, 15, true).text, "15", "with its price on the button")
	for _, f in { "StorePage", "ItemPage", "StoreParts", "Thanks", "StoreModel", "Podiums", "GateOffer", "StoreState" } do
		t.eq(string.find(fs.readFile("src/Client/UI/Store/" .. f .. ".luau"), "priceRobux", 1, true), nil, f)
	end
	t.eq(string.find(fs.readFile("src/Client/UI/Offers.luau"), "priceRobux", 1, true), nil, "Offers")
end)

t.test("the page: nothing overlaps, prices are 48 px or more, a phone on its side scrolls across", function()
	for _, c in { { "phone", 720, 236, "X" }, { "phone", 560, 214, "X" }, { "phone", 340, 560, "Y" }, { "tablet", 900, 560, "Y" }, { "desktop", 1280, 600, "Y" } } do
		local P = StoreModel.page(c[1], c[2], c[3], { 5, 6, 6 }, true, 44)
		local where = c[1] .. " " .. c[2] .. "x" .. c[3]
		t.eq(P.axis, c[4], where)
		t.ok(P.btnH >= 48, where)
		for i, a in P.items do
			t.ok(a.x >= 0 and a.y >= 0 and (if P.axis == "X" then a.x + a.w <= P.canvas and a.y + a.h <= c[3] else a.x + a.w <= c[2] and a.y + a.h <= P.canvas), where .. " item " .. i .. " inside")
			for j = i + 1, #P.items do
				local b = P.items[j]
				local apart = a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
				t.ok(apart, where .. ": " .. a.kind .. i .. " over " .. b.kind .. j)
			end
		end
		local k = StoreModel.card(P.cardW, P.cardH, P.btnH)
		t.ok(k.artH >= 40 and k.nameY >= k.artH and k.nameY + k.nameH <= k.btnY and k.btnY + P.btnH <= P.cardH, where .. " card")
	end
end)

t.test("every item has words, art and a tile; card lines fit a phone; no placeholder is left open", function()
	for _, p in Config.Products do
		if p.retired ~= true then
			local a = StoreModel.ART[p.id]
			t.ok(a ~= nil and Theme7.accent[a.tile] ~= nil, "art " .. p.id)
			t.eq(StoreModel.art(p.id, function()
				return false
			end), a.fallback, p.id)
		end
	end
	for _, s in Store.sections do
		for _, id in s.items do
			local w = StoreModel.words(Config, id, nil, StoreModel.params(Config, id, function()
				return 1234
			end))
			t.ok(w.short ~= "" and #w.short <= 25, id .. ": " .. w.short)
			for _, line in w.lines do
				t.eq(string.find(line, "[{}]"), nil, id .. ": " .. line)
				t.eq(string.find(line, "  ", 1, true), nil, id .. " has an empty number: " .. line)
			end
		end
	end
	t.eq(StoreCopy.fill("{n} {n|pod|pods}", { n = 1 }), "1 pod")
	t.eq(StoreCopy.fill("{n} {n|pod|pods}", { n = 2 }), "2 pods")
end)

t.test("plain words: no hype, no hurry, no invented popularity, no pressure", function()
	local all: { string } = {}
	local function walk(v: any)
		if type(v) == "string" then
			table.insert(all, v)
		elseif type(v) == "table" then
			for _, x in v do
				walk(x)
			end
		end
	end
	walk(StoreCopy)
	for _, s in all do
		local low = string.lower(s)
		for _, bad in { "hurry", "last chance", "limited", "popular", "best value", "only today", "don't miss", "miss out", "bot ", "% off", "was ", "free money", "everyone is buying", "please" } do
			t.eq(string.find(low, bad, 1, true), nil, s)
		end
		t.eq(string.find(s, "[\128-\255]"), nil, "plain letters only: " .. s)
	end
	local offers = fs.readFile("src/Client/UI/Offers.luau")
	t.eq(string.find(offers, "Timer", 1, true), nil, "no countdown on a pop-up")
end)

t.test("only the server prompts, and only Commerce sets ProcessReceipt", function()
	for _, f in { "src/Client/UI/Offers.luau", "src/Client/UI/Panels/Shop.luau", "src/Client/UI/Panels/Offline.luau", "src/Client/UI/Store/StoreState.luau", "src/Client/UI/Store/ItemPage.luau", "src/Client/UI/Store/Podiums.luau" } do
		local src = fs.readFile(f)
		t.eq(string.find(src, "PromptProductPurchase", 1, true), nil, f)
		t.eq(string.find(src, "PromptGamePassPurchase", 1, true), nil, f)
	end
	t.ok(string.find(fs.readFile("src/Server/Commerce/CommerceService.luau"), "MarketplaceService.ProcessReceipt = ", 1, true) ~= nil)
end)

------------------------------------------------------------------------ config
t.test("the store config is valid, and the checks catch mistakes", function()
	local function errors(store: any, animals: any): number
		local n = 0
		Schema.validateStore(store, animals, Config.Products, Config.Creatures, function(fmt: string, ...)
			n += 1
			if store == Store then
				print(string.format(fmt, ...))
			end
		end)
		return n
	end
	t.eq(errors(Store, Config.StoreAnimals), 0)
	local bad = table.clone(Store)
	bad.grants = table.clone(Store.grants)
	bad.grants.MasterpiecePod = nil
	t.ok(errors(bad, Config.StoreAnimals) > 0, "a product nobody delivers")
	local lucky = table.clone(Config.StoreAnimals)
	lucky[1] = table.clone(lucky[1])
	lucky[1].petTrait = "Luck"
	t.ok(errors(Store, lucky) > 0, "a bought luck pet")
end)

t.test("products12.json is in step with Config.Products", function()
	local src = fs.readFile("tools/store/products12.json")
	for _, p in Config.Products do
		local at = string.find(src, '"id": "' .. p.id .. '"', 1, true)
		t.ok(at ~= nil, p.id)
		local stop = string.find(src, "}", at :: number, true)
		local item = string.sub(src, at :: number, stop :: number)
		t.ok(string.find(item, '"kind": "' .. p.kind .. '"', 1, true) ~= nil, p.id .. " kind")
		t.ok(string.find(item, '"robloxId": ' .. string.format("%d", p.robloxId) .. ",", 1, true) ~= nil, p.id .. " id")
		if p.retired ~= true then
			t.ok(string.find(item, '"priceRobux": ' .. string.format("%d", p.priceRobux) .. ",", 1, true) ~= nil, p.id .. " price")
			t.ok(string.find(item, '"name": "' .. p.displayName .. '"', 1, true) ~= nil, p.id .. " name")
			t.ok(string.find(item, '"iconKey": "' .. StoreModel.ART[p.id].key .. '"', 1, true) ~= nil, p.id .. " icon")
		end
		if string.sub(p.id, 1, 5) == "Gift_" then
			t.ok(string.find(item, '"managedPricing": false', 1, true) ~= nil, p.id .. " managed pricing off")
		end
	end
end)

local _ = E
return t.finish()
