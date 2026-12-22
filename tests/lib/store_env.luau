--!strict
-- econ_env plus the Robux store (robux12): the Engine DataService builds, with Config.Store, the exclusive animals, the
-- luck tiers and StoreRules installed. A copy of the Config, so the econ tests keep the engine without a store.
local Env = require("./econ_env") :: any
local PlayerData = require("../../src/Shared/Contracts/PlayerData")

local Config = table.clone(Env.Config) :: any
Config.Store = table.clone(require("../../src/Shared/Config/Store") :: any)
Config.StoreAnimals = require("../../src/Shared/Config/StoreAnimals")
Config.LuckTiers = require("../../src/Shared/Config/LuckTiers")
Config.CreatureById = table.clone(Config.CreatureById)
for _, a in Config.StoreAnimals do
	Config.CreatureById[a.id] = a
end
local Logic = table.clone(Env.Logic) :: any
Logic.StorePod = require("../../src/Shared/Logic/StorePod")
Logic.StoreHaul = require("../../src/Shared/Logic/StoreHaul")

local S = {}
S.Config = Config
S.Logic = Logic
S.PlayerData = PlayerData
S.NOW = Env.NOW
S.E = Env.Engine.create({ Config = Config, Logic = Logic, PlayerData = PlayerData, QuestFlow = require("../../src/Server/Data/QuestFlow"),
	Pass4 = require("../../src/Server/Data/Pass4"), LuckTier = require("../../src/Server/Data/LuckTier"), StoreRules = require("../../src/Server/Data/StoreRules") })
S.ctxAt = Env.ctxAt
S.openStages = Env.openStages

function S.newSession(restricted: boolean?): any
	local s = Env.newSession()
	S.E.setStorePolicy(s, restricted == true)
	return s
end

-- Tames an ordinary creature into the pen through the store's engine.
function S.tame(s: any, ctx: any, id: string, extra: { [string]: any }?): any
	local c = Config.CreatureById[id]
	local input: { [string]: any } = { creatureId = id, rarity = c.rarity, finish = "None", islandId = c.island or "Meadow", source = "Tag", oddsOneIn = 2, luck = 1 }
	for k, v in extra or {} do
		input[k] = v
	end
	return S.E.grantTame(s, ctx, input)
end

local n = 0
function S.receipt(s: any, ctx: any, productId: string, opts: { [string]: any }?): any
	n += 1
	local o = opts or {}
	return S.E.storeGrant(s, ctx, productId, { purchaseId = o.purchaseId or ("p" .. n), robux = o.robux or 10, fixedOrder = o.fixedOrder == true })
end

function S.penHas(s: any, creatureId: string): any
	for _, o in s.data.pen do
		if o.creatureId == creatureId then
			return o
		end
	end
	return nil
end

-- Every notify of a key queued so far.
function S.notified(s: any, key: string): number
	local k = 0
	for _, m in s.queue.notifies do
		if m.key == key then
			k += 1
		end
	end
	return k
end

-- A StoreView view of this session, as CommerceService builds it.
function S.view(s: any, over: { [string]: any }?): any
	local live, st = S.E.storeLive(s), S.E.store(s)
	local v: any = {
		owned = live.owned, trial = live.trial, restricted = live.restricted, pulls = st.pod.pulls, day = st.day, tickets = st.tickets, now = S.NOW,
		offlineOffer = st.offlineOffer, dev = true, hasModel = function(): boolean
			return true
		end,
	}
	for k, x in over or {} do
		v[k] = x
	end
	return v
end

return S
