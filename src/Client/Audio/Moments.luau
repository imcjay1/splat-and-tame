--!strict
-- Pass 9: sounds for the moments no other module voiced, wired from the server remotes and the client bus so no
-- feature file needs to know about audio. Each line names its trigger; the keys are in Config.Sounds.
--   tame jingle by rarity   CinematicStarted (lands on the reveal phase; climbs one note per rarity rank, stings 4+)
--   egg hatch               TameResult source "Egg": cracks that climb now, then hatchReveal (Rare+) on the reveal
--   fuse success            Notify PetFused
--   coin pickup             Notify ChestFound (the coins magnet in after the chest bursts)
--   pet attack              PetShotFx from one of your own pets (3D, at the pet)
--   rebirth                 the rebirths count going up (StatePatch)
--   rare spawn              World VFX's RareSpawnSeen (first sight of a Rare+ wild creature; 3D, at the creature)
--   gate opening beats      World VFX's GateFxBeat: shatter, path, confetti
-- Roblox runtime; the rules are SoundLogic.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundService = require(script.Parent.SoundService)
local SoundLogic = require(script.Parent.SoundLogic)

local Moments = {}

local cfg: any = SoundService.config
local started = false
local lastEggAt = -math.huge

local function rankOf(config: any, rarity: any): number?
	local r = if type(rarity) == "string" then config.RarityById[rarity] else nil
	return if r then r.rank else nil
end

local function modelPos(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

function Moments.start()
	if started then
		return
	end
	started = true
	local shared = ReplicatedStorage:WaitForChild("Shared")
	local contracts = shared:WaitForChild("Contracts")
	local Net = require(contracts:WaitForChild("Net")) :: any
	local Events = require(contracts:WaitForChild("Events")) :: any
	local World = require(contracts:WaitForChild("World")) :: any
	local Config = require(shared:WaitForChild("Config")) :: any
	local me = Players.LocalPlayer

	-- tame jingle, on the cinematic's reveal (Pop, Card or Flash phase), so it plays with the card, not before it
	Events.client:on(Events.Names.CinematicStarted, function(p: any)
		if type(p) ~= "table" then
			return
		end
		local rank = rankOf(Config, p.rarity)
		if not rank then
			return
		end
		local at = SoundLogic.revealAt(p.phases, cfg.jingle.revealPhases)
		SoundService.jingle(rank, at)
		local egg = cfg.eggHatch
		if os.clock() - lastEggAt <= egg.window and rank >= egg.revealMinRank then
			SoundService.play(egg.revealKey, { delay = at })
		end
		lastEggAt = -math.huge
	end)

	-- egg hatch build-up: the server answers a pod or altar buy with the egg's TameResult
	Net.onEvent("TameResult", function(result: any)
		if type(result) == "table" and result.source == "Egg" then
			local rank = rankOf(Config, result.rarity) or 1
			lastEggAt = os.clock()
			SoundService.eggBuildUp(rank)
		end
	end)

	Net.onEvent("Notify", function(key: any, params: any)
		local p = if type(params) == "table" then params else {}
		if key == "PetFused" then
			SoundService.play("fuseSuccess")
		elseif key == "ChestFound" then
			-- the chest's own burst (chestOpen) plays first; the coins land on the player a moment later
			local coins = if type(p.coins) == "number" then p.coins else 0
			local n = math.clamp(3 + math.floor(math.log10(math.max(coins, 1))), 3, 8)
			for i = 1, n do
				SoundService.play("coinPickup", { delay = 0.55 + (i - 1) * 0.07 })
			end
		end
	end)

	-- your own pets' hits: an airy flick at the pet (other players' pets stay quiet: their owners hear them)
	Net.onEvent("PetShotFx", function(owner: any, fromPos: any)
		if owner == me.UserId and typeof(fromPos) == "Vector3" then
			SoundService.play("petAttack", { position = fromPos })
		end
	end)

	-- rebirth: the count going up (the Celebrations stack plays its stinger over the swell)
	task.spawn(function()
		local ui = script.Parent.Parent:WaitForChild("UI")
		local ClientState = require(ui:WaitForChild("ClientState")) :: any
		local state = ClientState.waitForReady()
		local last = if type(state) == "table" and type(state.rebirths) == "number" then state.rebirths else 0
		ClientState.onChanged("rebirths", function(v: any)
			if type(v) == "number" then
				if v > last then
					SoundService.play("rebirthSwell")
				end
				last = v
			end
		end)
	end)

	-- rare spawn: World VFX says when a Rare+ wild creature is first seen (RareSpawnSeen: flare, edge glint); the cue
	-- sits on that so sight and sound agree. Without that event, watch LiveCreature directly.
	local rs = cfg.rareSpawn
	local function rareCue(rank: number?, pos: Vector3?, dist: number?)
		if not rank or not pos then
			return
		end
		local d = dist
		if d == nil then
			local listener = SoundService.listenerPosition()
			if not listener then
				return
			end
			d = (pos - listener).Magnitude
		end
		local vol = SoundLogic.rareSpawnVolume(rs, rank, d :: number)
		if vol then
			SoundService.play(rs.key, { position = pos, volume = vol })
		end
	end
	if Events.Names.RareSpawnSeen then
		Events.client:on(Events.Names.RareSpawnSeen, function(p: any)
			if type(p) == "table" and typeof(p.position) == "Vector3" then
				rareCue(rankOf(Config, p.rarity), p.position, if type(p.distance) == "number" then p.distance else nil)
			end
		end)
	else
		local tag = World.Tags and World.Tags.LiveCreature or "LiveCreature"
		local rarityAttr = World.CreatureAttributes and World.CreatureAttributes.Rarity or "Rarity"
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst: Instance)
			-- attributes can land a frame after the tag on a fresh replica
			task.defer(function()
				rareCue(rankOf(Config, inst:GetAttribute(rarityAttr)), modelPos(inst), nil)
			end)
		end)
	end

	-- the gate-opening sequence: each VFX beat gets its sound (the fanfare plays from the unlock itself)
	if Events.Names.GateFxBeat then
		Events.client:on(Events.Names.GateFxBeat, function(p: any)
			local key = if type(p) == "table" and type(p.beat) == "string" then cfg.gateBeats[p.beat] else nil
			if key then
				SoundService.play(key)
			end
		end)
	end
end

return Moments
