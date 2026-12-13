--!strict
-- The combat pipeline's public face (pass 4). Every source of damage on a wild creature goes through
-- one server path: the blaster (CreatureService.onFireShot), Auto Tag, and later equipped pets.
--
-- Public API (to add to Contracts/Services.CombatService by the orchestrator):
--   CombatService.applyDamage(source: Player, creature: Model | string, amount: number, kind: string?, opts: table?)
--       -> { ok: boolean, code: string, drops: number?, paint: number?, tamed: boolean? }
--     source: the player who gets the credit (and the tame). creature: the live creature Model or its Uid.
--     amount: damage in hp units (a level-1 blaster shot is 1). kind: "pet" (default) | "blaster" | "other".
--     opts.fromPos (Vector3, where the attack came from: drives knockback, the burst direction and the pet
--     shot FX), opts.crit (boolean, the caller already rolled a crit), opts.canDodge (boolean, default false).
--     codes: "Ok" | "Tamed" | "NoCreature" | "NotAllowed" | "TooFar" | "RateLimited" | "Invalid" | "NotReady".
--     Pet hits are capped (Combat.pets.maxDamageFraction of the bar per hit), rate-limited per owner
--     (Combat.pets.minIntervalPerOwner) and range-checked (Combat.pets.range from the owner's character).
--   CombatService.getStats(player) -> { damage, fireRate, range, critChance, critMultiplier }
--     The blaster's live stats: upgrades + Reach pet buff + every registered provider, clamped to caps.
--   CombatService.registerStatProvider(name: string, fn: (player) -> { [stat]: { flat: number?, percent: number? } }?)
--     Hook for the stat tree, pets and blaster skins. Re-registering a name replaces it; fn errors count as nothing.
--     Per-target keys (pass 4b): tamePower, alphaDamage, splash, fleeSlow, paintHold, dodgeDown, each
--     { flat?, percent? } whose flat + percent (fractions) add over providers; caps in Combat.blaster.targetCaps.
--     getStats(player).target holds the totals.
--   CombatService.onDamaged(fn: (info) -> ()) -> disconnect
--     info = { player, uid, creatureId, rarity, kind, damage, crit, paint, tamed }. For quests, pet XP, analytics.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any
local DataService = require(
	ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService")
) :: any
local CombatMath = require(script.Parent.CombatMath)

local CombatService = {}

type Provider = (Player) -> any
local providers: { [string]: Provider } = {}
local providerOrder: { string } = {}
local listeners: { (any) -> () } = {}
local impl: ((Player, any, number, string, any) -> any)? = nil

function CombatService.registerStatProvider(name: string, fn: Provider)
	if type(name) ~= "string" or type(fn) ~= "function" then
		return
	end
	if not providers[name] then
		table.insert(providerOrder, name)
	end
	providers[name] = fn
end

local function reachBuff(player: Player): number
	local f = (DataService :: any).getPetBuffs
	if type(f) ~= "function" then
		return 0
	end
	local ok, buffs = pcall(f, player)
	return if ok and type(buffs) == "table" and type(buffs.Reach) == "number" then buffs.Reach else 0
end

function CombatService.getStats(player: Player): CombatMath.Stats
	local caps = Config.Pets and Config.Pets.caps
	local reach = reachBuff(player)
	local r = if reach ~= reach then 0 else math.clamp(reach, 0, if caps and caps.Reach then caps.Reach else 0.3)
	local base: CombatMath.Stats = {
		damage = DataService.getUpgradeValue(player, "PaintStrength"),
		fireRate = DataService.getUpgradeValue(player, "FireRate"),
		range = DataService.getUpgradeValue(player, "BlasterRange") * (1 + r),
		critChance = Combat.blaster.baseCritChance,
		critMultiplier = Combat.blaster.critMultiplier,
	}
	local mods = {}
	for _, name in providerOrder do
		local ok, m = pcall(providers[name], player)
		if ok and type(m) == "table" then
			table.insert(mods, m)
		end
	end
	local stats = CombatMath.combineStats(base, mods, Combat.blaster.caps)
	stats.target = CombatMath.combineTargetStats(mods, Combat.blaster.targetCaps)
	return stats
end

-- CreatureService installs the real implementation at start (it owns the live creature list).
function CombatService._bind(fn: (Player, any, number, string, any) -> any)
	impl = fn
end

function CombatService.applyDamage(source: Player, creature: any, amount: number, kind: string?, opts: any?): any
	if typeof(source) ~= "Instance" or not source:IsA("Player") or not source.Parent then
		return { ok = false, code = "Invalid" }
	end
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return { ok = false, code = "Invalid" }
	end
	local f = impl
	if not f then
		return { ok = false, code = "NotReady" }
	end
	local ok, res = pcall(f, source, creature, amount, kind or "pet", if type(opts) == "table" then opts else {})
	if not ok then
		warn("CombatService.applyDamage failed: " .. tostring(res))
		return { ok = false, code = "Invalid" }
	end
	return res
end

function CombatService.onDamaged(fn: (any) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

function CombatService._emitDamaged(info: any)
	for _, fn in listeners do
		task.spawn(function()
			local ok, err = pcall(fn, info)
			if not ok then
				warn("CombatService listener failed: " .. tostring(err))
			end
		end)
	end
end

return CombatService
