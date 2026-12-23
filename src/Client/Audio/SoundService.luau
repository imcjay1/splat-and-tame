--!strict
-- The one place every sound plays from (pass 9). Any client script:
--
--   local SoundService = require(<Client>.Audio.SoundService)
--   SoundService.play("coinPickup")                                  -- config volume, variation, combo, cooldown
--   SoundService.play("rareSpawn", { position = part.Position })     -- positional (3D) at a point
--   SoundService.play("hatchCrack", { volume = 0.5, pitch = 1.2, delay = 0.3 })
--   local bed = SoundService.loop("bedMeadow", 0.35)                 -- handle: stop(fade?), setVolume(v, fade?), isPlaying()
--   SoundService.duck(2)                                             -- hold the music down for a centre moment
--
-- or, without a require, fire the bus event Events.Names.PlaySound with { key, volume?, pitch?, position? }.
-- Keys, groups, volumes, cooldowns and variation live in Shared/Config/Sounds.luau (keys listed in docs/audio9.md).
-- UI.Audio and Blaster.Sfx are thin wrappers over this module, so the old calls go through the same pool, limits
-- and groups. Pure rules: SoundLogic (and UI.AudioMix / UI.SoundLimit for ducking, fades and the rate limits).
--
-- Groups: four SoundGroups (Music, SFX, UI, Ambient) under SoundService, set from Settings by applySettings: the
-- music switch silences Music, the sound-effects switch silences SFX, UI and Ambient, and each has a volume level
-- (PlayerData pass 9 settings.volMusic / volSfx / volUi / volAmbient).
-- Pool: finished one-shots go back to a per-key pool (up to POOL_PER_KEY idle), so busy keys do not create and
-- destroy a Sound per play. Positional plays reuse Attachments on one anchored, invisible part.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RbxSound = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SoundLogic = require(script.Parent.SoundLogic)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
local AudioMix = require(uiFolder:WaitForChild("AudioMix"))
local SoundLimit = require(uiFolder:WaitForChild("SoundLimit"))
local shared = ReplicatedStorage:WaitForChild("Shared")
local cfg: any = require(shared:WaitForChild("Config"):WaitForChild("Sounds"))

local SoundService = {}

SoundService.config = cfg

export type PlayOpts = {
	volume: number?, -- defaults to the key's config volume (then 1)
	pitch: number?, -- multiplies the key's pitch and variation
	pitchVar: number?, -- variation for a key that has none in config (Blaster.Sfx's old argument)
	position: Vector3?, -- play in 3D at this point
	parent: Instance?, -- play in 3D on this part or attachment (not pooled; dies with it)
	minGap: number?, -- extra least gap in seconds for this call (the pen tick uses 2)
	delay: number?, -- seconds before it plays
}

export type Loop = {
	stop: (fadeTime: number?) -> (),
	setVolume: (volume: number, fadeTime: number?) -> (),
	isPlaying: () -> boolean,
}

local POOL_PER_KEY = 6
local ROLL_MIN, ROLL_MAX = 12, 140 -- positional one-shots (as Blaster.Sfx had them)

local limiter = SoundLimit.new(cfg.mix.perSecond)
local active = SoundLimit.newActive()
local cooldowns = SoundLogic.newCooldowns()
local combo = SoundLogic.newCombo()
local rng = Random.new()
local duck = AudioMix.newDuck(cfg.mix.duckAttack, cfg.mix.duckRelease)
local groups: { [string]: SoundGroup } = {}
local groupLevel: { [string]: number } = { Music = 1, SFX = 1, UI = 1, Ambient = 1 }
local pools: { [string]: { Sound } } = {}
local attachPool: { Attachment } = {}
local anchor: BasePart? = nil
local started = false
local warned: { [string]: boolean } = {}
local playedListeners: { (string, Sound) -> () } = {}

type LoopState = { key: string, group: string, sound: Sound, fade: AudioMix.Fade, vol: AudioMix.Fade, trim: number, stopping: boolean, dead: boolean }
local loops: { [LoopState]: boolean } = {}

local NO_LOOP: Loop = {
	stop = function() end,
	setVolume = function() end,
	isPlaying = function()
		return false
	end,
}

------------------------------------------------------------------------ groups
function SoundService.group(name: string): SoundGroup
	local g = groups[name]
	if g and g.Parent then
		return g
	end
	local instName = cfg.groupInstance[name] or cfg.groupInstance.SFX
	local found = RbxSound:FindFirstChild(instName)
	if found and found:IsA("SoundGroup") then
		g = found
	else
		local new = Instance.new("SoundGroup")
		new.Name = instName
		new.Parent = RbxSound
		g = new
	end
	groups[name] = g :: SoundGroup
	return g :: SoundGroup
end

local function groupOf(e: any): string
	local g = e.group
	return if type(g) == "string" and cfg.groupInstance[g] then g else "SFX"
end

------------------------------------------------------------------------ pool
local function getAnchor(): BasePart
	if anchor and anchor.Parent then
		return anchor
	end
	local p = Instance.new("Part")
	p.Name = "SplatAudioAnchor"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.CFrame = CFrame.new()
	p.Parent = Workspace
	anchor = p
	return p
end

local poolFolder: Folder? = nil
local function idleFolder(): Folder
	if poolFolder and poolFolder.Parent then
		return poolFolder
	end
	local f = Instance.new("Folder")
	f.Name = "SplatSoundPool"
	f.Parent = RbxSound
	poolFolder = f
	return f
end

-- Live one-shots -> their finish function. Ended and Destroying are connected once per Sound (not per play), so a
-- pooled Sound never collects connections.
local live: { [Sound]: (destroyed: boolean?) -> () } = {}

local function newSound(name: string): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.Ended:Connect(function()
		local f = live[s]
		if f then
			f()
		end
	end)
	s.Destroying:Connect(function()
		local f = live[s]
		if f then
			f(true)
		end
	end)
	return s
end

local function takeSound(key: string): Sound
	local list = pools[key]
	while list and #list > 0 do
		local s = table.remove(list) :: Sound
		if s.Parent then
			return s
		end
	end
	return newSound(key)
end

local function giveBack(key: string, s: Sound)
	local parent = s.Parent
	if parent and parent:IsA("Attachment") and parent.Parent == anchor then
		table.insert(attachPool, parent)
	end
	local list = pools[key]
	if not list then
		list = {}
		pools[key] = list
	end
	if #list >= POOL_PER_KEY then
		s:Destroy()
		return
	end
	s:Stop()
	s.Parent = idleFolder()
	table.insert(list, s)
end

local function takeAttachment(pos: Vector3): Attachment
	local a = table.remove(attachPool)
	if not a or not a.Parent then
		local new = Instance.new("Attachment")
		new.Name = "SfxAt"
		new.Parent = getAnchor()
		a = new
	end
	(a :: Attachment).WorldPosition = pos
	return a :: Attachment
end

------------------------------------------------------------------------ loops and ducking
local function stepLoops(now: number)
	for l in loops do
		if l.dead then
			loops[l] = nil
		else
			l.sound.Volume = AudioMix.fadeLevel(l.vol, now) * l.trim * AudioMix.fadeLevel(l.fade, now)
			if l.stopping and AudioMix.fadeDone(l.fade, now) then
				l.dead = true
				loops[l] = nil
				l.sound:Destroy()
			end
		end
	end
end

local function ensure()
	if started then
		return
	end
	started = true
	for _, name in cfg.groups do
		SoundService.group(name)
	end
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		AudioMix.duckStep(duck, now, dt)
		stepLoops(now)
	end)
	-- Cinematics hold the music down for their whole length; the release is smoothed by the duck itself. Other roles
	-- can play a key through the bus without requiring this module (Events.Names.PlaySound).
	task.spawn(function()
		local ok, Events = pcall(function()
			return require(shared:WaitForChild("Contracts"):WaitForChild("Events")) :: any
		end)
		if not ok or type(Events) ~= "table" then
			return
		end
		local names = Events.Names
		Events.client:on(names.CinematicStarted, function()
			SoundService.holdDuck("cinematic", math.huge)
		end)
		Events.client:on(names.CinematicEnded, function()
			-- a short tail so the last cue's decay is not met by music jumping back in
			SoundService.holdDuck("cinematic", os.clock() + 0.4)
		end)
		if names.PlaySound then
			Events.client:on(names.PlaySound, function(p: any)
				if type(p) == "table" and type(p.key) == "string" then
					SoundService.play(p.key, {
						volume = if type(p.volume) == "number" then p.volume else nil,
						pitch = if type(p.pitch) == "number" then p.pitch else nil,
						position = if typeof(p.position) == "Vector3" then p.position else nil,
					})
				end
			end)
		end
	end)
end

-- Hold the music down until `untilT` (os.clock time; math.huge until released by a later hold).
function SoundService.holdDuck(token: string, untilT: number, depth: number?)
	ensure()
	if groupLevel.SFX > 0 then
		AudioMix.duckHold(duck, token, untilT, depth or cfg.mix.duckDepth)
	end
end

-- Push the music down for `seconds` (a centre moment); it eases back afterwards. Overlapping holds do not stack.
function SoundService.duck(seconds: number, depth: number?)
	SoundService.holdDuck("manual", os.clock() + seconds, depth)
end

-- Music multiplier now: 1 normally, about 0.6 while ducked (Music reads it every frame).
function SoundService.duckLevel(): number
	return duck.level
end

------------------------------------------------------------------------ settings
-- Nothing is heard until the loading screen lifts (Intro/IntroSignal's player attribute): one-shots are dropped, not saved
-- up, and the groups come up over HUSH_FADE. With no loading screen in the place it lets go after a few seconds.
local HUSH_FADE = 0.8
local hush = 0 -- 0 silent .. 1 as set
local hushed = true
local function putVolumes()
	for _, name in cfg.groups do
		SoundService.group(name).Volume = (groupLevel[name] or 1) * hush
	end
end
local function watchHush()
	local me = game:GetService("Players").LocalPlayer
	local ATTR = "SplatIntroState"
	local function release()
		if not hushed then
			return
		end
		hushed = false
		task.spawn(function()
			local t0 = os.clock()
			while hush < 1 do
				hush = math.min(1, (os.clock() - t0) / HUSH_FADE)
				putVolumes()
				task.wait()
			end
		end)
	end
	local function check()
		local s = me:GetAttribute(ATTR)
		if s == "revealing" or s == "done" then
			release()
		end
	end
	me:GetAttributeChangedSignal(ATTR):Connect(check)
	check()
	task.delay(4, function()
		if me:GetAttribute(ATTR) == nil then
			release()
		end
	end)
end

-- Apply the saved settings (on/off switches and pass 9 volume levels) to the four groups.
function SoundService.applySettings(settings: { [string]: any }?)
	ensure()
	for _, name in cfg.groups do
		local v = SoundLogic.groupVolume(cfg, settings, name)
		groupLevel[name] = v
	end
	putVolumes()
	-- silent groups' loops stop streaming; they resume where they were
	for l in loops do
		if groupLevel[l.group] > 0 then
			if not l.sound.Playing and not l.dead then
				l.sound:Resume()
			end
		else
			l.sound:Pause()
		end
	end
	if groupLevel.SFX <= 0 then
		duck.holds = {}
	end
end

-- 0..1 level a group plays at now.
function SoundService.level(group: string): number
	return groupLevel[group] or 1
end

------------------------------------------------------------------------ play
function SoundService.isKey(key: string): boolean
	return SoundLogic.isKey(cfg.keys, key)
end

-- Every declared key (for tools and other roles).
function SoundService.keys(): { string }
	local out = {}
	for k in cfg.keys do
		table.insert(out, k)
	end
	table.sort(out)
	return out
end

-- Called with (key, sound) after every play; returns a disconnect function. For debugging and analytics hooks.
function SoundService.onPlayed(fn: (string, Sound) -> ()): () -> ()
	table.insert(playedListeners, fn)
	return function()
		local i = table.find(playedListeners, fn)
		if i then
			table.remove(playedListeners, i)
		end
	end
end

function SoundService.comboReset(key: string)
	combo[key] = nil
end

local function playNow(key: string, opts: PlayOpts?): Sound?
	ensure()
	if hushed then
		return nil -- behind the loading screen
	end
	local o: PlayOpts = opts or {}
	local playKey, e = SoundLogic.resolveKey(cfg.keys, key)
	if not playKey or not e then
		if not SoundLogic.isKey(cfg.keys, key) and not warned[key] and RunService:IsStudio() then
			warned[key] = true
			warn("[SoundService] unknown sound key: " .. tostring(key))
		end
		return nil
	end
	local groupName = groupOf(e)
	if groupLevel[groupName] <= 0 then
		return nil -- muted: no instance, no streaming
	end
	local now = os.clock()
	-- the requested key's cooldown counts, so a fallback key does not inherit another key's spacing
	local entry = cfg.keys[key]
	if not SoundLogic.cooldownOk(cooldowns, key, now, entry.cooldown) then
		return nil
	end
	if not SoundLimit.allow(limiter, key, now, o.minGap) then
		return nil
	end
	if not SoundLimit.acquire(active, playKey, now, e.maxActive or cfg.mix.perSecond) then
		return nil
	end
	local step = 0
	if e.comboStep then
		step = SoundLogic.comboStep(combo, key, now, e.comboWindow or 0.5)
	end
	local resolved: any = e
	if o.pitchVar and not e.pitchVar then
		resolved = table.clone(e) :: any
		resolved.pitchVar = o.pitchVar
	end
	local speed, volMul = SoundLogic.resolve(resolved, rng:NextNumber(), rng:NextNumber(), step, o.pitch)
	local s = if o.parent then newSound(playKey) else takeSound(playKey)
	s.SoundId = e.id
	s.Looped = false
	s.Volume = math.clamp((o.volume or entry.volume or e.volume or 1) * volMul, 0, 3)
	s.PlaybackSpeed = speed
	s.SoundGroup = SoundService.group(groupName)
	s.TimePosition = 0
	if o.parent or o.position then
		s.RollOffMinDistance = ROLL_MIN
		s.RollOffMaxDistance = ROLL_MAX
	end
	if o.parent then
		s.Parent = o.parent
	elseif o.position then
		s.Parent = takeAttachment(o.position)
	else
		s.Parent = RbxSound
	end
	local function finish(destroyed: boolean?)
		if live[s] == nil then
			return
		end
		live[s] = nil
		SoundLimit.release(active, playKey)
		if destroyed then
			return
		end
		if o.parent then
			s:Destroy()
		elseif s.Parent then
			giveBack(playKey, s)
		end
	end
	live[s] = finish
	-- a sound that fails to load never fires Ended: give its slot back after a generous wait
	local token = finish
	task.delay(math.max(4, (if s.TimeLength > 0 then s.TimeLength / math.max(speed, 0.1) else 0) + 1), function()
		if live[s] == token and not s.IsPlaying then
			finish()
		end
	end)
	if e.duck then
		SoundService.holdDuck("key:" .. playKey, now + e.duck)
	end
	s:Play()
	for _, fn in playedListeners do
		task.spawn(fn, key, s)
	end
	return s
end

-- Plays a one-shot. Returns the Sound (or nil: unknown key, no asset, muted, cooling down, or at its cap). With
-- opts.delay the play is scheduled and nil is returned.
function SoundService.play(key: string, opts: PlayOpts?): Sound?
	if opts and opts.delay and opts.delay > 0 then
		local o = table.clone(opts)
		o.delay = nil
		task.delay(opts.delay, playNow, key, o)
		return nil
	end
	return playNow(key, opts)
end

-- A switch flipped: the same click, brighter for on, lower for off.
function SoundService.toggle(on: boolean)
	SoundService.play("uiToggle", { pitch = if on then 1.12 else 0.9 })
end

-- Plays a list of notes ({ t, key, pitch, volume }) starting `at` seconds from now.
function SoundService.sequence(notes: { SoundLogic.Note }, at: number?, volumeMul: number?)
	for _, n in notes do
		SoundService.play(n.key, { pitch = n.pitch, volume = n.volume * (volumeMul or 1), delay = (at or 0) + n.t })
	end
end

-- The rarity jingle (Config.Sounds.jingle) starting `at` seconds from now.
function SoundService.jingle(rank: number, at: number?)
	SoundService.sequence(SoundLogic.jingle(cfg.jingle, rank), at)
end

------------------------------------------------------------------------ loops
-- A looping bed. Fades in over `fadeIn` (default Config.Sounds.mix.loopFadeIn), pauses while its group is muted.
-- Always returns a handle; with no asset it does nothing. opts.parent makes it positional on that part, with
-- opts.rollOffMin / rollOffMax studs; opts.speed overrides the key's pitch.
export type LoopOpts = { parent: Instance?, speed: number?, rollOffMin: number?, rollOffMax: number? }
function SoundService.loop(key: string, volume: number?, fadeIn: number?, opts: LoopOpts?): Loop
	local o: LoopOpts = opts or {}
	local parent, speed = o.parent, o.speed
	local playKey, e = SoundLogic.resolveKey(cfg.keys, key)
	if not playKey or not e then
		return NO_LOOP
	end
	ensure()
	local groupName = groupOf(e)
	local now = os.clock()
	local s = Instance.new("Sound")
	s.Name = "Loop_" .. playKey
	s.SoundId = e.id
	s.Looped = true
	s.Volume = 0
	s.PlaybackSpeed = speed or e.pitch or 1
	s.SoundGroup = SoundService.group(groupName)
	if o.rollOffMin then
		s.RollOffMinDistance = o.rollOffMin
	end
	if o.rollOffMax then
		s.RollOffMaxDistance = o.rollOffMax
	end
	s.Parent = parent or RbxSound
	local state: LoopState = {
		key = playKey,
		group = groupName,
		sound = s,
		fade = AudioMix.newFade(0),
		vol = AudioMix.newFade(math.max(volume or 1, 0)),
		trim = e.trim or 1,
		stopping = false,
		dead = false,
	}
	AudioMix.fadeTo(state.fade, 1, fadeIn or cfg.mix.loopFadeIn, now)
	loops[state] = true
	if groupLevel[groupName] > 0 then
		s:Play()
	end
	s.Destroying:Once(function()
		state.dead = true
	end)
	return {
		stop = function(fadeTime: number?)
			if state.stopping or state.dead then
				return
			end
			state.stopping = true
			AudioMix.fadeTo(state.fade, 0, fadeTime or cfg.mix.loopFadeOut, os.clock())
		end,
		setVolume = function(v: number, fadeTime: number?)
			if state.dead then
				return
			end
			AudioMix.fadeTo(state.vol, math.max(v, 0), fadeTime or 0.5, os.clock())
		end,
		isPlaying = function()
			return not state.stopping and not state.dead
		end,
	}
end

-- The local player's character root position, for distance checks (nil while respawning).
function SoundService.listenerPosition(): Vector3?
	local cam = Workspace.CurrentCamera
	local char = Players.LocalPlayer and Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return if cam then cam.CFrame.Position else nil
end

watchHush()
putVolumes()

return SoundService
