--!strict
-- Pass 11 luck tiers (W3) for one player's save. PURE like Engine: Engine.create installs these onto E.
--   E.tierLuck(s, ctx)                 the luck the tier roll uses (and the odds panel shows)
--   E.rollLuckTier(s, ctx, input)      called by E.grantTame; { tier, luck, forced } or nil (assist tames)
--   E.luckState(s, ctx)                what the odds panel needs (LuckState remote)
--   E.buyLuckStand(s, ctx)             one Luck stand level for coins
--   E.setTierLuckSource(s, name, v)    any other system's additive tier luck (W4 tree nodes can also feed the
--                                      "TierLuck" tree stat, read here directly)
-- Saved: data.luck = { stand, jackpot, upgrades } (additive PlayerData, no version bump).

type Dict = { [string]: any }

local LuckTier = {}

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- data.luck may be missing on a save loaded before pass 11 by a code path that skipped fillMissing (tests).
function LuckTier.state(d: Dict): Dict
	local l = d.luck
	if type(l) ~= "table" then
		l = { stand = 0, jackpot = false, upgrades = 0 }
		d.luck = l
	end
	if not finite(l.stand) then
		l.stand = 0
	end
	if type(l.jackpot) ~= "boolean" then
		l.jackpot = false
	end
	if not finite(l.upgrades) then
		l.upgrades = 0
	end
	return l
end

-- host: { Config, Logic, touch, spend, tree }
function LuckTier.install(E: Dict, host: Dict)
	local Config, L = host.Config, host.Logic
	local touch, spend, tree = host.touch, host.spend, host.tree
	local cfg = Config.LuckTiers
	local Luck = L.Luck

	function E.setTierLuckSource(s: Dict, name: string, amount: number)
		s.tierLuckSources = s.tierLuckSources or {}
		s.tierLuckSources[name] = if finite(amount) and amount > 0 and amount < 10 then amount else nil
	end

	function E.tierLuck(s: Dict, ctx: Dict): number
		-- pass 11 QA1: DevHooks "luck <mult>" (Studio only, session only, never saved) pins the tier luck
		if finite(s.devTierLuck) and s.devTierLuck > 0 then
			return s.devTierLuck
		end
		local st = LuckTier.state(s.data)
		local add = { Luck.standBonus(cfg.stand, st.stand), tree(s, "TierLuck") }
		for _, v in s.tierLuckSources or {} do
			table.insert(add, v)
		end
		return Luck.tierLuck(E.luck(s, ctx), add, cfg)
	end

	function E.rollLuckTier(s: Dict, ctx: Dict, input: Dict): Dict?
		if input.assist == true then
			return nil -- a Team Tame helper's copy never rolls; the finisher gets the spin
		end
		local st = LuckTier.state(s.data)
		local luck = E.tierLuck(s, ctx)
		-- robux12 Lucky Splat (Server/Data/StoreRules.takeLuckySplat): one banked splat lifts the aura luck of this tag and
		-- sets the least it can land. The caps in Config.LuckTiers still hold.
		local splat: Dict? = if E.takeLuckySplat ~= nil then E.takeLuckySplat(s, input) else nil
		if splat ~= nil then
			luck = math.min(cfg.luckCap, luck * splat.luck)
		end
		local rng = ctx.tierRng or ctx.rng
		local tier = Luck.roll(luck, rng, cfg)
		local forced = false
		if splat ~= nil then
			tier = Luck.better(tier, splat.floor, cfg)
		end
		if type(input.forceTier) == "string" then
			tier, forced = Luck.better(tier, Luck.forceTier(input.forceTier, cfg), cfg), true
		end
		-- pass 11 QA1: DevHooks "forcetier <tier>" (Studio only, session only): every tame lands exactly that tier
		if type(s.devForceTier) == "string" then
			tier = Luck.forceTier(s.devForceTier, cfg) -- not "forced": that flag is the jackpot beat only
		end
		-- First-session jackpot: the account's jackpot.atTame-th tame (stats.tames counts the ones before this).
		local jp = cfg.jackpot
		if jp ~= nil and jp.atTame > 0 and not st.jackpot and s.data.stats.tames + 1 >= jp.atTame then
			st.jackpot = true
			tier, forced = Luck.better(tier, Luck.forceTier(jp.tier, cfg), cfg), true
			touch(s, "luck")
		end
		if tier ~= "Normal" then
			st.upgrades += 1
			touch(s, "luck")
		end
		return { tier = tier, luck = luck, forced = forced }
	end

	function E.luckState(s: Dict, ctx: Dict): Dict
		local st = LuckTier.state(s.data)
		local luck = E.tierLuck(s, ctx)
		return {
			luck = luck,
			chances = Luck.tierChances(luck, cfg),
			stand = st.stand,
			standMax = cfg.stand.maxLevel,
			standCost = Luck.standCost(cfg.stand, st.stand) or 0,
			standPer = cfg.stand.perLevel,
			boostUntil = s.data.boosts.luckUntil,
			upgrades = st.upgrades,
		}
	end

	function E.buyLuckStand(s: Dict, ctx: Dict): Dict
		local st = LuckTier.state(s.data)
		local cost = Luck.standCost(cfg.stand, st.stand)
		if cost == nil then
			return { ok = false, code = "MaxLevel" }
		end
		if s.data.coins < cost then
			return { ok = false, code = "NotEnoughCoins" }
		end
		spend(s, cost, "Upgrade")
		st.stand += 1
		touch(s, "luck")
		return { ok = true, code = "Ok", data = { level = st.stand, spent = cost, coins = s.data.coins } }
	end
end

return LuckTier
