--!strict
-- Pass-4 in-world VFX library: one simple API for every gameplay effect. Client-only and cosmetic; every
-- particle goes through one budget (Config.Fx.budget: about 300 live on PC, 120 on phone, priority
-- cinematic > tame > reward > ambient), Low effects halves bursts and cuts the ambience, and instances are
-- pooled. Tuning lives in Shared/Config/Fx.luau.
--
-- From any client script:
--   local Fx = require(<Client>.Fx.Fx)
--   Fx.play("tame", { part = bubble, rarity = "Epic" })
--
-- Fx.play(name, opts) names:
--   tame          { pos?, part?, rarity, colour?, scale? }    splat, capture swirl, flight trail, pen landing
--   tameSplat     { pos, rarity, scale? }                     just the splat burst
--   petShot       { from, target, rarity? }                   same as Fx.petShot
--   petLevelUp    { model? | pos?, rarity? }
--   fuse          { pos?, rarity?, action? = Star|Shiny|Gold, onReveal? }
--   levelUp       { pos? }                                    pillar and ring burst at the player
--   nodeUnlock    { colour?, pos? }                           stat-tree node sparks at the player
--   stageGate     { stageId? | pos? }                         burst, ring, confetti
--   coins         { pos?, count? | coins? }                   coin burst that magnets to the player
--   chestOpen     { pos?, coins? }
--   offlineShower { coins }
--   unlockBeam    { target? | pos? }                          sky beam onto what unlocked, ring, sparkles
--   (pass 9)
--   coinFloat     { pos | part | model, coins, scale? }       a "+n" that rises and fades; grows with the value
--   incomeTick    { model | part | pos, coins? }              pen income tick: coin hop, sparkles, small "+n"
--   rareFlare     { model | pos, rarity }                     the rare spawn flare (beam up, ring, sparkles)
--   gateOpen      { barrier: BasePart, stageId }              the whole gate sequence (normally from World/Gates)
--   (aliases from the design doc: fuseBurst = fuse, levelUpBurst = levelUp, petAttack = petShot)
-- Also: Fx.petShot(fromPos, target, rarity), Fx.applyVariant(model, "Shiny" | "Gold" | "Aurora" | "Stormglass"),
-- Fx.clearVariant(model), Fx.petTrail(model, rarity), Fx.setStars(model, n), Fx.guideBeam(target) ->
-- { setTarget, destroy }, Fx.styleGuideBeam(beam), Fx.stats().
-- Vfx.play(name, target, opts) (src/Client/Vfx/Vfx.luau) is the same call with the target split out.
-- Most effects also start by themselves from server events (see Fx.start), so callers rarely need these.
-- Pass 9 also runs by itself: waterfall mist (FxWaterfalls), under-island clouds (FxClouds), rare spawn flares,
-- the RareSpawnSeen and GateFxBeat client events and the rare edge glint (FxRareSpawn), and the gate opening
-- (FxGate, from World/Gates.onBarrierOpening). Every count is per quality tier (FxQuality, Config.Fx.quality).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxKit = require(script.Parent.FxKit)
local FxRarity = require(script.Parent.FxRarity)
local FxTame = require(script.Parent.FxTame)
local FxAura = require(script.Parent.FxAura)
local FxPets = require(script.Parent.FxPets)
local FxRewards = require(script.Parent.FxRewards)
local FxAmbient = require(script.Parent.FxAmbient)
local FxCoinFloat = require(script.Parent.FxCoinFloat)
local FxRareSpawn = require(script.Parent.FxRareSpawn)
local FxGate = require(script.Parent.FxGate)
local FxWaterfalls = require(script.Parent.FxWaterfalls)
local FxClouds = require(script.Parent.FxClouds)

local Fx = {}

local handlers: { [string]: (any) -> () } = {
	tame = FxTame.play,
	tameSplat = function(o: any)
		if typeof(o.pos) == "Vector3" then
			FxTame.splat(o.pos, o.rarity, o.scale)
		end
	end,
	petShot = function(o: any)
		if typeof(o.from) == "Vector3" then
			FxPets.petShot(o.from, o.target, o.rarity, o)
		end
	end,
	petLevelUp = FxPets.levelUp,
	fuse = FxPets.fuse,
	levelUp = FxRewards.levelUp,
	nodeUnlock = FxRewards.nodeUnlock,
	stageGate = FxRewards.stageGate,
	coins = FxRewards.coins,
	chestOpen = FxRewards.chestOpen,
	chestFound = FxRewards.chestFound,
	offlineShower = FxRewards.offlineShower,
	unlockBeam = FxRewards.unlockBeam,
	coinFloat = function(o: any)
		FxCoinFloat.float(o.pos or o.part or o.model, o.coins, o.scale)
	end,
	incomeTick = FxCoinFloat.incomeTick,
	rareFlare = FxRareSpawn.flare,
	gateOpen = function(o: any)
		if typeof(o.barrier) == "Instance" and o.barrier:IsA("BasePart") and type(o.stageId) == "string" then
			FxGate.onBarrierOpening(o.barrier, o.stageId, 1)
		end
	end,
	-- names used in docs/pass4_design.md (row vfx4)
	fuseBurst = FxPets.fuse,
	levelUpBurst = FxRewards.levelUp,
	petAttack = function(o: any)
		if typeof(o.from) == "Vector3" then
			FxPets.petShot(o.from, o.target, o.rarity, o)
		end
	end,
}

-- Plays a named effect. Unknown names and bad options never throw: effects are cosmetic.
function Fx.play(name: string, opts: any?)
	local h = handlers[name]
	if not h then
		warn("Fx.play: unknown effect " .. tostring(name))
		return
	end
	local ok, err = pcall(h, opts or {})
	if not ok then
		warn("Fx." .. name .. " failed: " .. tostring(err))
	end
end

function Fx.has(name: string): boolean
	return handlers[name] ~= nil
end

function Fx.petShot(fromPos: Vector3, target: any, rarity: string?)
	local ok, err = pcall(FxPets.petShot, fromPos, target, rarity, nil)
	if not ok then
		warn("Fx.petShot failed: " .. tostring(err))
	end
end

-- "Shiny" | "Gold" (or the finish ids WetPaint | Prism). Returns a function that removes the look.
function Fx.applyVariant(model: Model, variant: string): () -> ()
	local ok, res = pcall(FxAura.applyVariant, model, variant)
	return if ok then res else function() end
end

function Fx.clearVariant(model: Model)
	pcall(FxAura.clearVariant, model)
end

function Fx.petTrail(model: Model, rarity: string?): () -> ()
	local ok, res = pcall(FxPets.petTrail, model, rarity)
	return if ok then res else function() end
end

function Fx.setStars(model: Model, count: number)
	pcall(FxPets.setStars, model, count)
end

-- The onboarding guide beam: from the player's feet to target, with a pulsing end ring.
function Fx.guideBeam(target: any): any
	local ok, res = pcall(FxRewards.guideBeam, target)
	if ok then
		return res
	end
	warn("Fx.guideBeam failed: " .. tostring(res))
	return { setTarget = function(_t: any) end, destroy = function() end }
end

-- The guide-beam material on a Beam someone else owns.
function Fx.styleGuideBeam(beam: Beam)
	pcall(FxRewards.styleGuideBeam, beam)
end

-- Vfx.play(name, target, opts): target goes where each effect expects it (pos for a Vector3, model or part
-- for an Instance; petShot keeps it as its target), so callers never need to know the field name.
function Fx.playAt(name: string, target: any, opts: any?)
	local o = table.clone(opts or {})
	if target ~= nil then
		if name == "petShot" or name == "petAttack" or name == "unlockBeam" then
			o.target = o.target or target
		elseif typeof(target) == "Vector3" then
			o.pos = o.pos or target
		elseif typeof(target) == "Instance" then
			if target:IsA("Player") then
				local r = FxKit.root(target)
				o.pos = o.pos or (if r then r.Position else nil)
			elseif target:IsA("Model") then
				o.model = o.model or target
				local c = FxKit.centrePart(target)
				o.pos = o.pos or (if c then c.Position else nil)
			elseif target:IsA("BasePart") then
				o.part = o.part or target
				o.pos = o.pos or target.Position
			end
		end
	end
	Fx.play(name, o)
end

-- Live particles, cap and pool use, for DevChecks.
function Fx.stats(): { [string]: number }
	local s = FxKit.stats()
	s.falls = FxWaterfalls.count()
	s.floats = FxCoinFloat.count()
	return s
end

-- The effect tier this device draws at ("phone" | "tablet" | "desktop"), after the graphics-quality step-down.
function Fx.tier(): string
	return FxKit.form()
end

---------------------------------------------------------------- server hooks
local started = false

local function remoteExists(name: string): boolean
	local ok, Remotes = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Remotes")) :: any
	end)
	return ok and type(Remotes) == "table" and Remotes[name] ~= nil
end

local function onNotify(Net: any)
	local Players = game:GetService("Players")
	local me = Players.LocalPlayer
	Net.onEvent("Notify", function(key: any, params: any)
		local p = if type(params) == "table" then params else {}
		if key == "StageUnlocked" then
			-- the barrier's own sequence (FxGate) is the gate moment; the older burst only stands in when no
			-- barrier opened here (gate streamed out)
			if type(p.stageId) == "string" then
				FxGate.noteUnlocked(p.stageId, function(stageId: string)
					Fx.play("stageGate", { stageId = stageId })
				end)
			end
		elseif key == "ChestFound" then
			Fx.play("chestFound", { stageId = p.stageId, coins = p.coins })
		elseif key == "PetLevelUp" or key == "PetUpgraded" then
			local slot = if type(p.uid) == "string" then FxRarity.slotOfUid(me:GetAttribute("EquippedPets"), p.uid) else nil
			Fx.play("petLevelUp", { model = FxPets.findPet(me.UserId, slot) })
		elseif key == "PetFused" then
			local rarity: string? = nil
			if type(p.uid) == "string" then
				for _, e in FxRarity.parseEquipped(me:GetAttribute("EquippedPets")) do
					if e.uid == p.uid then
						rarity = e.rarity
					end
				end
			end
			Fx.play("fuse", { action = p.action, rarity = rarity })
		end
	end)
end

-- Wires the automatic triggers: tame bubbles, TameResult, PetShotFx, Notify keys (StageUnlocked,
-- ChestFound, PetLevelUp, PetUpgraded, PetFused), the offline claim (StatePatch), and the pass-4 LevelUp and TreeState
-- remotes when they exist. Called once by Fx.client.luau.
function Fx.start()
	if started then
		return
	end
	started = true
	local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Net")) :: any

	task.spawn(function()
		while true do
			pcall(FxKit.refreshAll)
			task.wait(0.5)
		end
	end)
	task.spawn(FxTame.start)
	task.spawn(FxAura.start)
	task.spawn(FxPets.start)
	task.spawn(FxAmbient.start)
	task.spawn(FxWaterfalls.start)
	task.spawn(FxClouds.start)
	task.spawn(FxRareSpawn.start)
	task.spawn(FxGate.start)

	Net.onEvent("TameResult", FxTame.noteResult)
	onNotify(Net)
	-- Offline coin shower: only when the welcome-back earnings are actually collected (offline.pendingCoins
	-- falls from above 0 to 0 in a StatePatch), never on join.
	local lastPending: number? = nil
	Net.onEvent("StatePatch", function(patches: any)
		if type(patches) ~= "table" then
			return
		end
		for _, pt in patches do
			local path = if type(pt) == "table" then pt.path else nil
			if type(path) == "table" and path[1] == "offline" then
				local v: any = nil
				if path[2] == "pendingCoins" then
					v = pt.value
				elseif path[2] == nil and type(pt.value) == "table" then
					v = pt.value.pendingCoins
				end
				if type(v) == "number" then
					if lastPending and lastPending > 0 and v <= 0 then
						Fx.play("offlineShower", { coins = lastPending })
					end
					lastPending = v
				end
			end
		end
	end)
	if remoteExists("LevelUp") then
		Net.onEvent("LevelUp", function()
			Fx.play("levelUp")
		end)
	end
	if remoteExists("FeatureUnlocked") then
		Net.onEvent("FeatureUnlocked", function(featureId: any)
			if type(featureId) == "string" then
				Fx.play("unlockBeam", { target = FxRewards.unlockTarget(featureId) })
			end
		end)
	end
	if remoteExists("TreeState") then
		local lastPoints: number? = nil
		Net.onEvent("TreeState", function(_stats: any, pointsLeft: any)
			if type(pointsLeft) == "number" then
				if lastPoints and pointsLeft < lastPoints then
					Fx.play("nodeUnlock")
				end
				lastPoints = pointsLeft
			end
		end)
	end
	if FxKit.cfg.pet.listenPetShotFx then
		task.spawn(function()
			local ok, Net = pcall(function()
				return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Net")) :: any
			end)
			if not ok then
				return
			end
			Net.onEvent("PetShotFx", function(owner: any, fromPos: any, uid: any, drops: any)
				if type(owner) == "number" and typeof(fromPos) == "Vector3" and type(uid) == "string" then
					pcall(FxPets.onPetShotFx, owner, fromPos, uid, if type(drops) == "number" then drops else 0)
				end
			end)
		end)
	end
end

return Fx
