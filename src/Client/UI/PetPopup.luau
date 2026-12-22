--!strict
-- Pass 11 pet popups (ui/petpop11). The one world-anchored popup for anything about a single animal: the luck spin
-- and its landing (Gold, Rainbow, Cosmic), the first-session jackpot, a shiny, a new pet caught and an egg hatch.
-- It follows the animal on its own screen layer (live11, see host()), its size from PetPopupModel.billboard, sitting just
-- above the animal's head, so the reward reads as THIS pet's: pop in with overshoot, a tier-coloured rim glow,
-- rotating rays behind the icon (rainbow gradient cycling for Rainbow, a starfield for Cosmic), a sparkle burst on
-- landing, the multiplier counting up (x1.5 / x2.5 / x4), a gentle bob while shown, then it shrinks into the pet or
-- flies to the HUD Pets button (new pets). Wordless: icons and numbers only.
-- Rules (PetPopupModel): one visible per pet (the rest wait, best first), at most 3 world popups at once. It plays at
-- the tame itself: the anchor is the reveal's stand-in, the following pet, else the caught creature kept on screen as a
-- client stand-in (StandIn: the server takes the real one away), a pen copy, its last spot or beside the player (a hatch);
-- the player's character only when no model can be found. Only the hatch screen (it covers the world) makes it wait.
-- 21 Dec: a first catch is told by the unlock moment itself (Cinematics), so "new" and "shiny" step aside for an animal
-- that is having one, and every other popup waits while it plays and while a Legendary or better has the screen; it
-- then plays on the same animal, which stays standing for it. A popup never opens before its picture has loaded.
-- Never blocks input (nothing Active), never centre-screen, so it is allowed during the tutorial (it is wordless
-- feedback, not a card: the tutorial hold covers centre-screen items only). Screen-level extras (flash, edge glow, shake)
-- stay screen-level. One frame handler, connected only while a popup is up; every popup destroys itself.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local CinematicState = require(script.Parent.CinematicState)
local CreatureIcon = require(script.Parent.CreatureIcon)
local FxScreen = require(script.Parent.FxScreen)
local Perform = require(script.Parent.CinematicPerform)
local Motion = require(script.Parent.Motion)
local PetPopupModel = require(script.Parent.PetPopupModel)
local StandIn = require(script.Parent.StandIn)
local TierArt = require(script.Parent.TierArt)
local Ui: any = require(script.Parent.UiKit)

local Pets = script.Parent.Parent:WaitForChild("Pets")
local PetDress = require(Pets:WaitForChild("PetDress")) :: any
local TierFx = require(Pets:WaitForChild("TierFx")) :: any
local RareSetFx = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("RareSetFx"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Luck = require(Shared:WaitForChild("Logic"):WaitForChild("Luck")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local PetPopup = {}

export type Spec = {
	kind: string, -- one of PetPopupModel.KINDS
	uid: string?, -- the creature / pet uid (the anchor); nil = the player's character
	wildUid: string?, -- the uid of the wild creature that was caught (TameResult.wildUid)
	creatureId: string?, -- for the pet icon
	finish: string?, -- finish id: a Shiny or Gold catch shows its own body on the animal
	tier: string?, -- luck tier (Normal, Gold, Rainbow, Cosmic)
	colour: number?, -- rim colour for non-luck kinds (rarity colour)
	rank: number?, -- rarity rank (Common 1 .. Secret 7): rarer pets get a bigger moment
}

local RAINBOW = { 0xFF4D4D, 0xFFB23D, 0xFFE84D, 0x4DE07A, 0x4DB8FF, 0x9A6BFF, 0xFF5FD2 }
local UID_ATTRS = { "PetUid", "PenUid", World.CreatureAttributes.Uid }
local TIER_STEP: { [string]: number } = { Gold = 1, Rainbow = 2, Cosmic = 3 } -- rungs of the climb
local MOMENT_WAIT = 40 -- seconds a popup waits for unlock moments (a queue of long ones) before it plays anyway
local PICTURE_WAIT = 0.7 -- seconds it waits for its icon to load
local BUSY_WAIT = 12 -- seconds a popup waits for a cinematic or hatch on the same pet before it plays anyway

local queue = PetPopupModel.newQueue()
local busy: (uid: string?) -> boolean = function()
	return false
end
-- The unlock panel is open: it is a centre card, so a popup waits for it rather than drawing over it (and the panel
-- waits for a popup, PetPopup.active). Both leave by themselves within seconds, so neither can hold the other for good.
local panelOpen: () -> boolean = function()
	return false
end
function PetPopup.setPanelProbe(fn: () -> boolean)
	panelOpen = fn
end
function PetPopup.active(): boolean
	return queue.count > 0
end

local petsButton: () -> GuiObject? = function()
	return nil
end
local gui: ScreenGui? = nil

-- A cinematic or the hatch screen owns this pet right now: the popup waits for it (UI.client wires this).
function PetPopup.setBusyProbe(fn: (uid: string?) -> boolean)
	busy = fn
end

-- Where a new pet flies to (the HUD Pets button; hidden until unlocked, so nil early on: it shrinks into the pet).
function PetPopup.setPetsButton(fn: () -> GuiObject?)
	petsButton = fn
end

local function sound(key: string, volume: number?)
	if key == "" then
		return
	end
	local keys = Config.Sounds and Config.Sounds.keys
	if type(keys) == "table" and keys[key] ~= nil then
		pcall(Audio.play, key, volume)
	end
end

-- live11: a ScreenGui that follows the animal, not a BillboardGui. Seen in Studio: the old AlwaysOnTop billboard was
-- created, sized and enabled above the creature and never once appeared in a Studio capture (AlwaysOnTop billboards are
-- drawn in a pass the capture leaves out; the same board with AlwaysOnTop off appeared at once), and off, scenery hides
-- it. On its own layer it is over the world, the HUD and the letterbox, and it is clamped to the screen.
local function host(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "SplatPetPopups"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 44 -- over SplatFx (40: letterbox, flash), under the cinematic's Skip (45)
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = g
	return g
end

-- onb1: where the HUD's top row ends (screen px, 0 = none showing): popups stay under it (UI.client wires this).
local topClear: () -> number = function()
	return 0
end
function PetPopup.setTopClearProbe(fn: () -> number)
	topClear = fn
end

local inCinematic: () -> boolean = function()
	return false
end
-- True while a reveal has the camera: the popup is a little smaller so animal and popup both fit between the bars.
function PetPopup.setCinematicProbe(fn: () -> boolean)
	inCinematic = fn
end

-- still: a point that does not move, for a stand-in (its head bobs and hops; a popup that followed it would shake)
type Track = { holder: Frame, part: BasePart, still: Vector3?, lift: number, last: Vector3, board: PetPopupModel.Board }
local tracks: { [Track]: boolean } = {}
local tracking: RBXScriptConnection? = nil

local function seat(t: Track)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if t.still then
		t.last = t.still + Vector3.new(0, t.lift, 0)
	elseif t.part.Parent then
		t.last = t.part.Position + Vector3.new(0, t.lift, 0)
	end
	local vp = cam.ViewportSize
	local v = cam:WorldToViewportPoint(t.last)
	local px = PetPopupModel.pxAt(t.board, math.max(v.Z, 0.1), vp.Y, cam.FieldOfView) * 1.5
	local x, y, side = PetPopupModel.seat(v.X, v.Y, v.Z > 0, px, vp.X, vp.Y, inCinematic(), if inCinematic() then 0 else topClear())
	t.holder.Position = UDim2.fromOffset(x, y)
	t.holder.Size = UDim2.fromOffset(side, side)
end

local function track(t: Track)
	tracks[t] = true
	seat(t)
	if not tracking then
		-- connected only while a popup is up (tests/perf_budget)
		tracking = RunService.RenderStepped:Connect(function()
			for k in tracks do
				seat(k)
			end
		end)
	end
end

local function untrack(t: Track)
	tracks[t] = nil
	if next(tracks) == nil and tracking then
		tracking:Disconnect()
		tracking = nil
	end
end

local function uidOf(m: Instance): string?
	for _, a in UID_ATTRS do
		local v = m:GetAttribute(a)
		if type(v) == "string" and v ~= "" then
			return v
		end
	end
	return nil
end

local function rootPart(m: Instance): BasePart?
	if m:IsA("BasePart") then
		return m
	end
	if m:IsA("Model") then
		local hum = m:FindFirstChild("Head")
		if hum and hum:IsA("BasePart") then
			return hum
		end
		return m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

type Anchor = { model: Instance, part: BasePart, still: Vector3?, top: number, fallback: boolean, held: string? }

local lastSeen: (uid: string) -> (Vector3?, Vector3?) = function()
	return nil, nil
end

-- Where a creature was last seen (Cinematics keeps the aim target's spot): the popup puts a clone of it back there.
function PetPopup.setLastSeen(fn: (uid: string) -> (Vector3?, Vector3?))
	lastSeen = fn
end

local function screenCheck(pos: Vector3): (number, boolean)
	local cam = Workspace.CurrentCamera
	if not cam then
		return math.huge, false
	end
	local v, vis = cam:WorldToViewportPoint(pos)
	return (cam.CFrame.Position - pos).Magnitude, vis and v.Z > 0
end

-- What the popup sits on: the shared stand-in when the reveal already has one up, a pet of ours on screen, the caught
-- creature (as a stand-in: the server is taking the real one away), its last spot, a spot beside the player, and only
-- with no art at all the player's character. Picked by PetPopupModel.pickAnchor.
local function resolve(uid: string?, creatureId: string?): Anchor?
	local models: { Instance } = {}
	local spots: { [number]: Vector3 } = {}
	local cands: { PetPopupModel.Cand } = {}
	local function add(m: Instance, kind: string)
		local p = rootPart(m)
		if p then
			local d, on = screenCheck(p.Position)
			table.insert(models, m)
			table.insert(cands, { kind = kind, dist = d, onScreen = on })
		end
	end
	local function addSpot(pos: Vector3, kind: string)
		local d, on = screenCheck(pos)
		table.insert(models, Workspace)
		table.insert(cands, { kind = kind, dist = d, onScreen = on })
		spots[#cands] = pos
	end
	local hasArt = StandIn.template(creatureId) ~= nil
	if uid then
		local up = StandIn.get(uid)
		if up then
			add(up, "stage")
		end
		local real = StandIn.findReal(uid)
		if real then
			add(real, "live")
		end
		local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
		if pens then
			for _, m in pens:GetDescendants() do
				if m:IsA("Model") and uidOf(m) == uid then
					local follow = m.Parent ~= nil and m.Parent.Name == "LocalPets"
					add(m, if follow then "follow" else "pen")
				end
			end
		end
		local pos = lastSeen(uid)
		if pos and hasArt then
			addSpot(pos, "snap")
		end
	end
	local ch = Players.LocalPlayer.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	if hasArt and hrp and hrp:IsA("BasePart") then
		addSpot(hrp.Position + hrp.CFrame.RightVector * 5 + hrp.CFrame.LookVector * 6, "beside")
	end
	if ch then
		add(ch, "character")
	end
	local i, fallback = PetPopupModel.pickAnchor(cands)
	if not i then
		return nil
	end
	local kind = cands[i].kind
	local m = models[i]
	local held: string? = nil
	if kind == "stage" or kind == "live" or kind == "snap" or kind == "beside" then
		local key = uid or "popup"
		local s = StandIn.hold(key, creatureId, spots[i], kind == "beside")
		if s then
			held = key
			m = s
		elseif ch then
			m = ch
			fallback = true
		else
			return nil
		end
	end
	local p = rootPart(m) :: BasePart
	local top = 2.5
	if m:IsA("Model") then
		local cf, size = m:GetBoundingBox()
		top = (cf.Position.Y + size.Y / 2) - p.Position.Y
	end
	local actor = StandIn.actor(held)
	if actor then
		-- its own floor point and size: the pose changes every frame
		return { model = m, part = p, still = actor.base.Position, top = actor.size.Y * 1.12 + Perform.altitude(actor.move, actor.size.Y), fallback = fallback, held = held }
	end
	return { model = m, part = p, top = top, fallback = fallback, held = held }
end

local function frame(props: { [string]: any }, parent: Instance): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Active = false
	for k, v in props do
		(f :: any)[k] = v
	end
	f.Parent = parent
	return f
end

local function round(f: GuiObject)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
end

-- The pet, big enough to break out over the medal's rim, with a soft shadow of itself so it stands off the face.
local function iconInto(parent: GuiObject, spec: Spec): any
	local ic = CreatureIcon.iconFor(Config.Icons, spec.creatureId, true)
	local function make(z: number, off: number): any
		local img: any
		if ic then
			img = Instance.new("ImageLabel")
			img.BackgroundTransparency = 1
			img.Image = ic.image
			img.ScaleType = Enum.ScaleType.Fit
			img.Parent = parent
		else
			img = Ui.icon(if spec.kind == "luck" or spec.kind == "jackpot" then "stat_luck" else "pets", 48, 0xFFFFFF, parent)
		end
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.47 + off)
		img.Size = UDim2.fromScale(0.98, 0.98)
		img.ZIndex = z
		return img
	end
	if ic then
		local shade = make(6, 0.05)
		shade.ImageColor3 = Ui.rgb(0x1B1D42)
		shade.ImageTransparency = 0.65
	end
	return make(7, 0)
end

-- The burst: four-point sparkles of mixed sizes thrown out from behind the medal, spinning and shrinking.
local function sparkles(parent: GuiObject, n: number, colour: number, rainbow: boolean)
	if Motion.isReduced() then
		n = math.min(n, 6)
	elseif Motion.isLowEffects() then
		n = math.min(n, 12)
	end
	n = math.min(n, 26) -- two tweens each; the rest of the UI shares the same motion budget
	for k = 1, n do
		local a = (k / n) * math.pi * 2 + math.random() * 0.5
		local r = 0.75 + math.random() * 0.75
		local size = 0.14 + math.random() * 0.2
		local tint = if rainbow then RAINBOW[(k % #RAINBOW) + 1] elseif k % 3 == 0 then 0xFFFFFF else colour
		local s = TierArt.image("sparkle_4pt", parent, size, tint, 9)
		if not s then
			return
		end
		s.Position = UDim2.fromScale(0.5 + math.cos(a) * 0.35, 0.5 + math.sin(a) * 0.35)
		local life = 0.6 + math.random() * 0.5
		Motion.tween(s, life, "decel", { Position = UDim2.fromScale(0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r), Rotation = math.random(-180, 180) })
		Motion.tween(s, life * 0.5, "exit", { Size = UDim2.fromScale(0, 0) }, life * 0.5)
		task.delay(life + 0.1, function()
			s:Destroy()
		end)
	end
end

-- A ring that opens out from the medal: every step up sends one.
local function shockwave(parent: GuiObject, colour: number, reach: number)
	local ring = TierArt.image("glow_ring", parent, 0.8, colour, 3, 0)
	if ring then
		Motion.tween(ring, 0.55, "decel", { Size = UDim2.fromScale(reach, reach), ImageTransparency = 1 })
		task.delay(0.6, function()
			ring:Destroy()
		end)
	end
end

local start: (key: string, spec: Spec) -> ()

local function finished(key: string)
	local nk, nxt = PetPopupModel.finish(queue, key)
	if nk and nxt then
		start(nk, nxt :: any)
	end
end

-- look12 (Cameron: "these pop ups need to look much better by 100x ... the animation as luck increases"): a medal, not a
-- circle. Two sheets of light turn against each other behind it, the face is the tier's own metal, rainbow or night sky
-- (TierArt, the same art as the inventory card), the pet breaks out over the rim, and a ribbon under it carries the
-- coin and the multiplier. A lucky tame CLIMBS: Gold lands, then Rainbow, then Cosmic, one beat each, and the real
-- animal below turns into each tier as it lands (PetDress, TierFx), so the luck is seen going up on the pet itself.
local STEP = 0.62 -- seconds per rung of the climb

local function play(key: string, spec: Spec, anchor: Anchor)
	local c = Config.LuckTiers or Luck.DEFAULT_TIERS
	local tier = spec.tier or "Normal"
	local look = PetPopupModel.look(spec.kind, tier, spec.rank)
	local lucky = spec.kind == "luck" or spec.kind == "jackpot"
	local tierDef = Luck.tierOf(tier, c)
	local colour: number = if lucky then tierDef.colour else (spec.colour or 0xFFE84D)
	local cam = Workspace.CurrentCamera
	local viewH = if cam then cam.ViewportSize.Y else 720
	local board = PetPopupModel.billboard(viewH, if cam then cam.FieldOfView else 70, look)
	local reduced = Motion.isReduced()

	-- the box's bottom edge just clears the head and follows it (seat)
	local lift = anchor.top + 0.4
	local bb = frame({ Name = "PetPopup_" .. spec.kind, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1) }, host())
	local tr: Track = { holder = bb, part = anchor.part, still = anchor.still, lift = lift, last = (anchor.still or anchor.part.Position) + Vector3.new(0, lift, 0), board = board }
	track(tr)

	local root = frame({ Name = "Root", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) }, bb)
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = root
	local badge = frame({ Name = "Badge", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.6, 0.6) }, root)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = badge

	-- light behind: a soft bloom and two counter-turning sheets of rays (hidden until something lands)
	local bloom = TierArt.image("glow_soft", badge, 2.3, colour, 1, 0.35)
	local raysBack = TierArt.image("rays_12", badge, 2.9, colour, 1, 1)
	local raysFront = TierArt.image("rays_12", badge, 2.1, 0xFFFFFF, 2, 1)
	if raysFront then
		raysFront.Rotation = 15
	end
	if not reduced then
		if raysBack then
			Motion.loop(raysBack, look.raySeconds * 3, "linear", { Rotation = 360 })
		end
		if raysFront then
			Motion.loop(raysFront, look.raySeconds * 4, "linear", { Rotation = -345 })
		end
	end

	-- the medal: ink edge, coloured rim, white line, face, gloss
	local function ringOf(name: string, size: number, hex: number, z: number): Frame
		local f = frame({ Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(size, size),
			BackgroundColor3 = Ui.rgb(hex), ZIndex = z }, badge)
		round(f)
		return f
	end
	ringOf("Edge", 1.12, 0x1B1D42, 4)
	local rim = ringOf("Rim", 1.05, 0xFFFFFF, 4)
	ringOf("Line", 0.86, 0xFFFFFF, 5)
	local disc = ringOf("Disc", 0.8, 0xFFFFFF, 5)
	local gloss = ringOf("Gloss", 0.7, 0xFFFFFF, 6)
	gloss.Position = UDim2.fromScale(0.5, 0.4)
	gloss.Size = UDim2.fromScale(0.62, 0.44)
	local gl = Instance.new("UIGradient")
	gl.Rotation = 90
	gl.Transparency = NumberSequence.new(0.45, 1)
	gl.Parent = gloss
	local pet = iconInto(badge, spec)
	local picture = pet

	-- paint the medal: a tier's art, or a rarity colour lit from above
	local function paint(t: string?, hex: number)
		for _, g in { disc, rim } do
			for _, ch in g:GetChildren() do
				if ch:IsA("UIGradient") or ch:IsA("ImageLabel") then
					ch:Destroy()
				end
			end
		end
		local art = if t then TierArt.look[t] else nil
		local base = Ui.rgb(hex)
		local h, s, v = base:ToHSV()
		if art then
			TierArt.gradient(disc, art.face, 60, if art.moves and t == "Rainbow" then 5 else nil)
			TierArt.gradient(rim, art.rim, 45, 2.2)
			if t == "Cosmic" then
				TierArt.stars(disc, 11, 5)
			end
		else
			local g = Instance.new("UIGradient")
			g.Rotation = 80
			g.Color = ColorSequence.new(Color3.fromHSV(h, s * 0.45, 1), Color3.fromHSV(h, math.min(1, s * 1.1), v * 0.85))
			g.Parent = disc
			local g2 = Instance.new("UIGradient")
			g2.Rotation = 80
			g2.Color = ColorSequence.new(base:Lerp(Color3.new(1, 1, 1), 0.45), Color3.fromHSV(h, math.min(1, s * 1.1), v * 0.7))
			g2.Parent = rim
		end
		local glow = if art then art.glow else hex
		if bloom then
			bloom.ImageColor3 = Ui.rgb(glow)
		end
		if raysBack then
			raysBack.ImageColor3 = if t == "Rainbow" then Color3.new(1, 1, 1) else Ui.rgb(glow)
			local old = raysBack:FindFirstChildOfClass("UIGradient")
			if old then
				old:Destroy()
			end
			if t == "Rainbow" and art then
				TierArt.gradient(raysBack, art.face, 0, nil)
			end
		end
	end

	-- the ribbon under the medal: a coin and "x2.5", or "+1"
	local ribbon = frame({ Name = "Ribbon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.79), Size = UDim2.fromScale(0.62, 0.2),
		BackgroundColor3 = Ui.rgb(0x1B1D42), ZIndex = 10, Visible = false }, root)
	round(ribbon)
	local rs = Instance.new("UIStroke")
	rs.Thickness = 3
	rs.Color = Color3.new(1, 1, 1)
	rs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rs.Parent = ribbon
	local rsTint: UIGradient? = nil
	local mult = Instance.new("TextLabel")
	mult.Name = "Mult"
	mult.BackgroundTransparency = 1
	mult.AnchorPoint = Vector2.new(0.5, 0.5)
	mult.Position = UDim2.fromScale(0.5, 0.52)
	mult.Size = UDim2.fromScale(0.86, 0.86)
	mult.TextScaled = true
	mult.FontFace = Ui.fontFace("hero")
	mult.TextColor3 = Color3.new(1, 1, 1)
	mult.Text = ""
	mult.ZIndex = 11
	mult.Parent = ribbon
	local textTint = Instance.new("UIGradient")
	textTint.Rotation = 90
	textTint.Parent = mult
	if lucky then
		local coin = Ui.coin(20, ribbon)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.SizeConstraint = Enum.SizeConstraint.RelativeYY
		coin.Size = UDim2.fromScale(1.25, 1.25)
		coin.Position = UDim2.fromScale(0.1, 0.5)
		coin.ZIndex = 12
		mult.Position = UDim2.fromScale(0.58, 0.52)
		mult.Size = UDim2.fromScale(0.68, 0.86)
	end

	-- the ladder: three stars under the ribbon, lit one by one as each tier lands, so a child sees how far the luck went
	-- and that there is more to find
	local gems: { GuiObject } = {}
	if lucky then
		for i = 1, #TierArt.order do
			local g: any = Ui.icon("star", 24, 0xFFFFFF, root)
			g.Name = "Rung" .. i
			g.AnchorPoint = Vector2.new(0.5, 0.5)
			g.SizeConstraint = Enum.SizeConstraint.RelativeYY
			g.Size = UDim2.fromScale(0.16, 0.16)
			g.Position = UDim2.fromScale(0.5 + (i - 2) * 0.17, if i == 2 then 0.98 else 0.96)
			g.ZIndex = 10
			if g:IsA("ImageLabel") then
				g.ImageColor3 = Ui.rgb(0x1B1D42)
				g.ImageTransparency = 0.45
			end
			table.insert(gems, g)
		end
	end

	-- a gold star tag for a pet new to the player, a sparkle for a shiny
	local corner = if spec.kind == "new" or spec.kind == "hatch" then "star" elseif spec.kind == "shiny" then "sparkle" else nil
	if corner then
		local holder = frame({ Name = "Corner", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.94, 0.1), Size = UDim2.fromScale(0.4, 0.4),
			BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 10, Rotation = -10 }, badge)
		round(holder)
		TierArt.gradient(holder, TierArt.look.Gold.face, 70, nil)
		local cs = Instance.new("UIStroke")
		cs.Thickness = 3
		cs.Color = Color3.new(1, 1, 1)
		cs.Parent = holder
		local ic: any = Ui.icon(corner, 24, 0xFFFFFF, holder)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.Size = UDim2.fromScale(0.8, 0.8)
		ic.ZIndex = 11
		local cscale = Instance.new("UIScale")
		cscale.Scale = 0
		cscale.Parent = holder
		Motion.tween(cscale, 0.35, "back", { Scale = 1 }, 0.35)
		if not reduced then
			Motion.loop(holder, 0.8, "sine", { Rotation = 12 }, true)
		end
	end

	-- pop in with overshoot, once the picture is there
	scale.Scale = 0
	local asked = os.clock()
	while picture:IsA("ImageLabel") and not picture.IsLoaded and os.clock() - asked < PICTURE_WAIT do
		task.wait()
	end
	if not bb.Parent then
		return
	end
	scale.Scale = 0.2
	Motion.tween(scale, if reduced then 0.12 else 0.32, "back", { Scale = 1 })
	if bloom and not reduced then
		Motion.loop(bloom, 0.8, "sine", { Size = UDim2.fromScale(2.7, 2.7) }, true)
	end

	local alive = true
	local function cleanup()
		if not alive then
			return
		end
		alive = false
		untrack(tr)
		bb:Destroy()
		if anchor.held then
			StandIn.drop(anchor.held)
		end
		finished(key)
	end
	-- safety net: whatever happens, the popup is gone and its slot freed
	task.delay(look.hold + 8, cleanup)

	local function leave()
		if not alive then
			return
		end
		local target = if look.flyTo == "pets" and not anchor.fallback then petsButton() else nil
		if target and target.Visible and not reduced then
			local at = tr.last
			pcall(Motion.flyFromWorld, at, target, "pets", 1, { size = 56 })
			task.delay(0.55, function()
				if target.Parent then
					Motion.pop(target, { peak = 1.2 })
				end
			end)
			Motion.tween(scale, 0.18, "backIn", { Scale = 0 })
			task.delay(0.2, cleanup)
		else
			-- shrink and drop into the pet
			Motion.tween(scale, 0.35, "backIn", { Scale = 0 })
			tr.lift = anchor.top * 0.5
			task.delay(0.38, cleanup)
		end
	end

	-- one white blink of the medal's face, a kick of scale, a ring and sparkles: what "it landed" looks like
	local function hit(size: number, hex: number, n: number, rainbow: boolean)
		local white = ringOf("Blink", 1.05, 0xFFFFFF, 8)
		Motion.tween(white, 0.35, "standard", { BackgroundTransparency = 1 })
		task.delay(0.4, function()
			white:Destroy()
		end)
		shockwave(badge, hex, 2.6 + 0.4 * size)
		sparkles(badge, n, hex, rainbow)
		if not reduced then
			scale.Scale = 0.72
			Motion.tween(scale, 0.38, "back", { Scale = 1 + 0.06 * size })
			Motion.punch(pet, 0.2)
		end
	end

	-- the real animal takes the tier (only our own stand-in: a pen copy or follower is dressed from its save)
	local function upgradeModel(t: string)
		local m = anchor.model
		if anchor.held and m:IsA("Model") and spec.creatureId then
			m:SetAttribute("LuckTier", t)
			pcall(PetDress.still, m, spec.creatureId, "Meadow", spec.finish, 0)
			TierFx.set(m, t)
			TierFx.burst(m, t)
		end
	end

	local function rung(i: number)
		local t = TierArt.order[i]
		local art = TierArt.look[t]
		local def = Luck.tierOf(t, c)
		paint(t, def.colour)
		upgradeModel(t)
		ribbon.Visible = true
		if rsTint then
			rsTint:Destroy()
		end
		rsTint = TierArt.gradient(rs, art.rim, 0, 2)
		textTint.Color = TierArt.sequence(art.text)
		textTint.Rotation = if t == "Rainbow" then 0 else 90
		local from = if i > 1 then Luck.tierOf(TierArt.order[i - 1], c).power else 1
		for k, v in PetPopupModel.countSteps(def.power, 6) do
			task.delay(0.04 * k, function()
				if alive then
					mult.Text = PetPopupModel.multText(math.max(from, v))
				end
			end)
		end
		Motion.pop(ribbon, { peak = 1.25 })
		local g: any = gems[i]
		if g then
			if g:IsA("ImageLabel") then
				g.ImageColor3 = Color3.new(1, 1, 1)
				g.ImageTransparency = 0
			end
			Motion.pop(g, { peak = 1.8 })
		end
		if raysBack then
			Motion.tween(raysBack, 0.3, "standard", { ImageTransparency = 0.45 - 0.12 * i, Size = UDim2.fromScale(2.6 + 0.35 * i, 2.6 + 0.35 * i) })
		end
		if raysFront then
			Motion.tween(raysFront, 0.3, "standard", { ImageTransparency = 0.75 - 0.1 * i })
		end
	end

	-- the wind-up before a rung: the medal shivers and draws in
	local function charge(seconds: number)
		if reduced then
			return
		end
		Motion.tween(scale, seconds, "exit", { Scale = 0.82 })
		for k = 1, 6 do
			task.delay(seconds * k / 6, function()
				if alive then
					badge.Rotation = if k == 6 then 0 elseif k % 2 == 0 then 5 else -5
				end
			end)
		end
	end

	local function land()
		if not alive then
			return
		end
		sound(look.landSound, 1)
		if lucky and tier ~= "Normal" then
			rung(TIER_STEP[tier] or 1)
		else
			paint(nil, colour)
			local m = anchor.model
			if anchor.held and m:IsA("Model") and spec.creatureId and spec.finish and spec.finish ~= "None" then
				pcall(PetDress.still, m, spec.creatureId, "Meadow", spec.finish, 0)
			end
			if look.rays then
				if raysBack then
					Motion.tween(raysBack, 0.3, "standard", { ImageTransparency = 0.25 })
				end
				if raysFront then
					Motion.tween(raysFront, 0.3, "standard", { ImageTransparency = 0.6 })
				end
			end
		end
		hit(if lucky then (TIER_STEP[tier] or 1) else 0.5, if lucky then (TierArt.look[tier] or TierArt.look.Gold).glow else colour, look.sparkles, look.rainbow)
		if look.screenFlash > 0 then
			Motion.flash(colour, look.screenFlash, 0.6)
			FxScreen.fadeEdge(colour, math.min(0.9, look.screenFlash + 0.35), 0.25)
			task.delay(look.hold, function()
				FxScreen.fadeEdge(colour, 0, 0.6)
			end)
		end
		if look.shake and not reduced then
			Motion.shake(root, { amplitude = if tier == "Cosmic" or spec.kind == "jackpot" then 10 else 6 })
		end
		if spec.kind == "caught" then
			-- the short version of its unlock: a pop of its own paint where it stands
			local at = anchor.still
			if at and spec.creatureId then
				pcall(RareSetFx.pop, spec.creatureId, at, anchor.top, spec.rank or 1)
			end
			ribbon.Visible = true
			ribbon.Size = UDim2.fromScale(0.42, 0.22)
			rs.Color = Ui.rgb(colour)
			mult.Text = "+1"
			Motion.pop(ribbon, { peak = 1.4 })
		end
		-- gentle float while shown
		if not reduced then
			Motion.loop(badge, 0.9, "sine", { Position = UDim2.fromScale(0.5, 0.42 - 0.006 * look.bob) }, true)
			Motion.loop(pet, 0.7, "sine", { Rotation = 5 }, true)
		end
		task.delay(look.hold, leave)
	end

	if look.spin then
		local top = TIER_STEP[tier] or 1
		paint(nil, 0xB9C0D6) -- plain silver: where every pet starts
		local function climb(i: number)
			if not alive then
				return
			end
			charge(STEP * 0.8)
			sound("LuckSpin", 0.5 + 0.17 * i) -- each rung winds up louder
			task.delay(STEP * 0.8, function()
				if not alive then
					return
				end
				if i >= top then
					land()
					return
				end
				rung(i)
				hit(i, TierArt.look[TierArt.order[i]].glow, 6 + 4 * i, false)
				sound("LuckLand_Gold", 0.5 + 0.15 * i)
				task.delay(STEP * 0.75, climb, i + 1)
			end)
		end
		task.delay(0.25, climb, 1)
	else
		paint(nil, colour)
		task.delay(0.15, land)
	end
end

start = function(key: string, spec: Spec)
	-- one frame first: this tame's unlock moment may only be about to be queued (listener order)
	task.wait()
	local uid = spec.uid
	if uid and (spec.kind == "new" or spec.kind == "shiny") and CinematicState.covers(uid) then
		finished(key) -- the moment says it, bigger
		return
	end
	local t0 = os.clock()
	local kept = false
	if uid and CinematicState.covers(uid) then
		-- this very animal is on: hold on to it, so it is still standing there when its moment ends
		CinematicState.wait(uid, true)
		kept = StandIn.hold(uid, spec.creatureId, nil, false) ~= nil
		while CinematicState.covers(uid) and os.clock() - t0 < MOMENT_WAIT do
			task.wait(0.1)
		end
		CinematicState.wait(uid, false)
	end
	if (spec.kind == "luck" or spec.kind == "jackpot") and CinematicState.tierShown(uid) then
		if kept and uid then
			StandIn.drop(uid)
		end
		finished(key) -- its reveal already turned it Gold, Rainbow or Cosmic
		return
	end
	-- a Legendary or better has the screen, or the hatch does: wait (polled, not per frame) until it is done
	while CinematicState.stage() and os.clock() - t0 < MOMENT_WAIT do
		task.wait(0.2)
	end
	local t1 = os.clock()
	if panelOpen() and spec.kind == "caught" then
		if kept and uid then
			StandIn.drop(uid)
		end
		finished(key) -- a repeat catch is only worth showing now
		return
	end
	while (busy(uid) or panelOpen()) and os.clock() - t1 < BUSY_WAIT do
		task.wait(0.25)
	end
	local anchor = resolve(uid, spec.creatureId)
	if kept and uid then
		StandIn.drop(uid) -- resolve has its own hold now
	end
	if not anchor then
		finished(key)
		return
	end
	local ok, err = pcall(play, key, spec, anchor)
	if not ok then
		warn("PetPopup: " .. tostring(err))
		finished(key)
	end
end

-- Show a popup above the pet. Returns "show", "queued" or "dropped" (PetPopupModel.push).
function PetPopup.show(spec: Spec): string
	if type(spec) ~= "table" or not table.find(PetPopupModel.KINDS, spec.kind) then
		return "dropped"
	end
	local key = spec.uid or "self"
	StandIn.link(spec.uid, spec.wildUid)
	local icon = CreatureIcon.iconFor(Config.Icons, spec.creatureId, true)
	if icon then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, { icon.image }) -- asked for now, needed in a moment
		end)
	end
	if spec.uid and not PetPopupModel.firstTime(queue, key, spec.kind) then
		return "dropped"
	end
	local r = PetPopupModel.push(queue, key, spec :: any)
	if r == "show" then
		task.spawn(start, key, spec)
	end
	return r
end

return PetPopup
