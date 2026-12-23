--!strict
-- Config.Combat (pass 4): shape, sane ranges, and agreement with the contracts it leans on.
local t = require("./lib/t")
local Combat = require("../src/Shared/Config/Combat")
local Rarities = require("../src/Shared/Config/Rarities")
local Islands = require("../src/Shared/Config/Islands")
local Upgrades = require("../src/Shared/Config/Upgrades")
local Sounds = require("./lib/sounds") -- pass 9: UI.Sounds is built from Config.Sounds
local Remotes = require("../src/Shared/Contracts/Remotes")

local TIER_FIELDS = { "alertSeconds", "strafeSpeedMul", "dodgeChance", "dodgeCooldown", "reaction", "dashSpeed", "dashSeconds",
	"burstAtPaint", "burstSpeedMul", "burstSeconds", "fleeSpeedMul", "fleeMin" }

t.test("combat config: every rarity has an hp multiplier and an evasion tier", function()
	for _, r in Rarities do
		local m = Combat.hp.hpMultiplier[r.id]
		t.ok(type(m) == "number" and m >= 1, r.id .. " hp multiplier")
		local tier = Combat.evasion.byRarity[r.id]
		t.ok(type(tier) == "number" and tier >= 0 and tier <= Combat.evasion.maxTier, r.id .. " tier")
	end
end)

t.test("combat config: no ordinary creature is a one-shot any more", function()
	for _, r in Rarities do
		t.ok(r.hitsToTame * Combat.hp.hpMultiplier[r.id] >= 3 - 1e-9, r.id .. " needs at least 3 hits at level 1")
	end
	t.ok(Combat.hp.firstTameHits >= 1 and Combat.hp.firstTameHits <= 3, "the first tame stays quick")
end)

t.test("combat config: rarer is never easier (hp and evasion climb with rank)", function()
	local prevHp, prevTier = 0, 0
	for _, r in Rarities do
		local hp = r.hitsToTame * Combat.hp.hpMultiplier[r.id]
		t.ok(hp >= prevHp - 1e-9, r.id .. " hp")
		t.ok(Combat.evasion.byRarity[r.id] >= prevTier, r.id .. " tier")
		prevHp, prevTier = hp, Combat.evasion.byRarity[r.id]
	end
end)

t.test("combat config: every island has an evasion bonus and a flock radius, rising with island order", function()
	local prevB, prevR = -1, -1
	for _, isl in Islands do
		if isl.maxAlive == 0 then
			continue -- Home has no wild creatures
		end
		local b, r = Combat.evasion.islandBonus[isl.id], Combat.evasion.flockAlertRadius[isl.id]
		t.ok(type(b) == "number" and b >= prevB, isl.id .. " bonus")
		t.ok(type(r) == "number" and r >= prevR, isl.id .. " flock radius")
		prevB, prevR = b, r
	end
end)

t.test("combat config: tiers 0..maxTier are complete and fair", function()
	for n = 0, Combat.evasion.maxTier do
		local tier = Combat.evasion.tiers[n]
		t.ok(tier ~= nil, "tier " .. n)
		for _, f in TIER_FIELDS do
			t.ok(type(tier[f]) == "number" and tier[f] >= 0, "tier " .. n .. " " .. f)
		end
		t.ok(tier.dodgeChance <= 0.5, "never dodges more than half the shots")
		t.ok(tier.dodgeChance == 0 or tier.dodgeCooldown >= 1, "dodges have a cooldown")
		t.ok(tier.burstAtPaint < 1, "a burst can trigger before the tame")
		t.ok(type(tier.strafeSwitch) == "table" and tier.strafeSwitch[1] <= tier.strafeSwitch[2], "strafe switch range")
	end
	t.eq(Combat.evasion.tiers[0].dodgeChance, 0, "Calm never dodges")
end)

t.test("combat config: aim assist per device", function()
	for _, k in { "Touch", "Gamepad", "Mouse" } do
		local a = Combat.aim[k]
		t.ok(a.radiusFrac > 0 and a.radiusFrac < 0.3 and a.minRadiusPx > 0, k .. " radius")
		t.ok(a.magnet >= 0 and a.magnet <= 1, k .. " magnet")
		t.ok(a.stickiness >= 1, k .. " stickiness")
	end
	t.ok(Combat.aim.Touch.radiusFrac >= Combat.aim.Mouse.radiusFrac, "touch is the most forgiving")
	t.ok(Combat.aim.crosshairY > 0.25 and Combat.aim.crosshairY <= 0.5, "crosshair near the centre")
end)

t.test("combat config: validation matches the FireShot contract and the fire rate fits its rate limit", function()
	t.eq(Combat.validation.coneDeg, 6)
	t.eq(Combat.validation.maxOriginOffset, 12)
	t.ok(Combat.blaster.caps.fireRate <= Remotes.FireShot.limit.perSecond, "cap under the remote limit")
	local fr: any = nil
	for _, u in Upgrades do
		if u.id == "FireRate" then
			fr = u
		end
	end
	t.ok(fr.base + fr.perLevel * (fr.maxLevel - 1) <= Combat.blaster.caps.fireRate, "max FireRate upgrade within the cap")
	t.ok(Combat.validation.maxRewindSeconds > 0 and Combat.validation.maxRewindSeconds <= 0.5, "bounded rewind")
	t.ok(#Combat.validation.losProbes >= 1)
end)

t.test("combat config: every sound cue is a real asset in UI.Sounds", function()
	for name, cue in Combat.sounds do
		local id = Sounds.ids[cue.key]
		t.ok(type(id) == "string" and id ~= "", name .. " -> " .. cue.key)
		t.ok(cue.pitch > 0.3 and cue.pitch < 3, name .. " pitch")
	end
	-- shoot, hit, crit and tame are four distinct cues (asset or pitch differs)
	local seen = {}
	for _, n in { "shoot", "hit", "crit", "tame" } do
		local c = Combat.sounds[n]
		local sig = c.key .. "@" .. c.pitch
		t.ok(not seen[sig], n .. " is distinct")
		seen[sig] = true
	end
end)

t.test("combat config: crits and pets are bounded", function()
	t.ok(Combat.blaster.baseCritChance > 0 and Combat.blaster.baseCritChance <= Combat.blaster.caps.critChance)
	t.ok(Combat.blaster.critMultiplier >= 1)
	t.ok(Combat.pets.maxDamageFraction > 0 and Combat.pets.maxDamageFraction <= 0.5)
	t.ok(Combat.pets.minIntervalPerOwner >= 0.15, "pets attack slower than the blaster")
	t.ok(Combat.blaster.projectileSpeed >= 100, "globs are quick enough to feel responsive")
end)

return t.finish()
