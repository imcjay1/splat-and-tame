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
-- Never blocks input (nothing Active), never centre-screen, so it is allowed during the tutorial (it is wordless
-- feedback, not a card: the tutorial hold covers centre-screen items only). Screen-level extras (flash, edge glow, shake)
-- stay screen-level. One frame handler, connected only while a popup is up; every popup destroys itself.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local CreatureIcon = require(script.Parent.CreatureIcon)
local FxScreen = require(script.Parent.FxScreen)
local Motion = require(script.Parent.Motion)
local PetPopupModel = require(script.Parent.PetPopupModel)
local StandIn = require(script.Parent.StandIn)
local Ui: any = require(script.Parent.UiKit)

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
	tier: string?, -- luck tier (Normal, Gold, Rainbow, Cosmic)
	colour: number?, -- rim colour for non-luck kinds (rarity colour)
	rank: number?, -- rarity rank (Common 1 .. Secret 7): rarer pets get a bigger moment
}

local RAINBOW = { 0xFF4D4D, 0xFFB23D, 0xFFE84D, 0x4DE07A, 0x4DB8FF, 0x9A6BFF, 0xFF5FD2 }
local UID_ATTRS = { "PetUid", "PenUid", World.CreatureAttributes.Uid }
local BUSY_WAIT = 12 -- seconds a popup waits for a cinematic or hatch on the same pet before it plays anyway

local queue = PetPopupModel.newQueue()
local busy: (uid: string?) -> boolean = function()
	return false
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

local inCinematic: () -> boolean = function()
	return false
end
-- True while a reveal has the camera: the popup is a little smaller so animal and popup both fit between the bars.
function PetPopup.setCinematicProbe(fn: () -> boolean)
	inCinematic = fn
end

type Track = { holder: Frame, part: BasePart, lift: number, last: Vector3, board: PetPopupModel.Board }
local tracks: { [Track]: boolean } = {}
local tracking: RBXScriptConnection? = nil

local function seat(t: Track)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if t.part.Parent then
		t.last = t.part.Position + Vector3.new(0, t.lift, 0)
	end
	local vp = cam.ViewportSize
	local v = cam:WorldToViewportPoint(t.last)
	local px = PetPopupModel.pxAt(t.board, math.max(v.Z, 0.1), vp.Y, cam.FieldOfView) * 1.5
	local x, y, side = PetPopupModel.seat(v.X, v.Y, v.Z > 0, px, vp.X, vp.Y, inCinematic())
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

type Anchor = { model: Instance, part: BasePart, top: number, fallback: boolean, held: string? }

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
	return { model = m, part = p, top = top, fallback = fallback, held = held }
end

local function gradient(parent: Instance, rot: number): UIGradient
	local pts = {}
	for k, hex in RAINBOW do
		table.insert(pts, ColorSequenceKeypoint.new((k - 1) / (#RAINBOW - 1), Ui.rgb(hex)))
	end
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(pts)
	g.Rotation = rot
	g.Parent = parent
	return g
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

local function iconInto(parent: GuiObject, spec: Spec)
	local ic = CreatureIcon.iconFor(Config.Icons, spec.creatureId, true)
	local img: any
	if ic then
		img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Image = ic.image
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = parent
	else
		local key = if spec.kind == "luck" or spec.kind == "jackpot" then "stat_luck" else "pets"
		img = Ui.icon(key, 48, 0xFFFFFF, parent)
	end
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(0.66, 0.66)
	img.ZIndex = 6
end

-- The sparkle burst: small diamonds thrown out from the badge, fading and shrinking (tweens, then destroyed).
local function sparkles(parent: GuiObject, n: number, colour: number, rainbow: boolean)
	if Motion.isReduced() then
		n = math.min(n, 6)
	end
	for k = 1, n do
		local a = (k / n) * math.pi * 2 + math.random() * 0.4
		local r = 0.55 + math.random() * 0.45
		local s = frame({
			Name = "Spark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = 45,
			Size = UDim2.fromScale(0.09, 0.09), ZIndex = 8,
			BackgroundColor3 = Ui.rgb(if rainbow then RAINBOW[(k % #RAINBOW) + 1] elseif k % 3 == 0 then 0xFFFFFF else colour),
		}, parent)
		local life = 0.45 + math.random() * 0.35
		Motion.tween(s, life, "decel", {
			Position = UDim2.fromScale(0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r), Size = UDim2.fromScale(0.02, 0.02),
			BackgroundTransparency = 1, Rotation = 45 + 180,
		})
		task.delay(life + 0.05, function()
			s:Destroy()
		end)
	end
end

-- Twelve rays from six bars in a CanvasGroup (so the group rotates as one); rainbow gets a cycling gradient.
local function rays(parent: GuiObject, colour: number, look: PetPopupModel.Look): CanvasGroup
	local g = Instance.new("CanvasGroup")
	g.Name = "Rays"
	g.BackgroundTransparency = 1
	g.AnchorPoint = Vector2.new(0.5, 0.5)
	g.Position = UDim2.fromScale(0.5, 0.5)
	g.Size = UDim2.fromScale(1.75, 1.75)
	g.GroupTransparency = 1
	g.ZIndex = 2
	g.Parent = parent
	for k = 0, 5 do
		frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 0.08),
			Rotation = k * 30, BackgroundColor3 = Ui.rgb(colour), BackgroundTransparency = 0.25, ZIndex = 2 }, g)
	end
	local soft = Instance.new("UIGradient")
	soft.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(1, 1) })
	if look.rainbow then
		local rg = gradient(g, 0)
		Motion.loop(rg, 1.6, "linear", { Rotation = 360 })
		soft:Destroy()
	else
		soft.Parent = g
	end
	Motion.tween(g, 0.3, "standard", { GroupTransparency = 0.15 })
	if not Motion.isReduced() then
		Motion.loop(g, look.raySeconds, "linear", { Rotation = 360 })
	end
	return g
end

local function starfield(parent: GuiObject, n: number)
	for k = 1, n do
		local s = frame({
			Name = "Star", AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 1, BackgroundColor3 = Ui.rgb(if k % 2 == 0 then 0xFFFFFF else 0xB9A8FF),
			Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 1.9, 0.5 + (math.random() - 0.5) * 1.6),
			Size = UDim2.fromScale(0.035 + math.random() * 0.03, 0.035 + math.random() * 0.03), BackgroundTransparency = 1, Rotation = 45,
		}, parent)
		Motion.tween(s, 0.3, "standard", { BackgroundTransparency = 0.1 }, k * 0.03)
		Motion.loop(s, 0.5 + math.random() * 0.6, "sine", { BackgroundTransparency = 0.8 }, true)
	end
end

local start: (key: string, spec: Spec) -> ()

local function finished(key: string)
	local nk, nxt = PetPopupModel.finish(queue, key)
	if nk and nxt then
		start(nk, nxt :: any)
	end
end

local function play(key: string, spec: Spec, anchor: Anchor)
	local c = Config.LuckTiers or Luck.DEFAULT_TIERS
	local tier = spec.tier or "Normal"
	local look = PetPopupModel.look(spec.kind, tier, spec.rank)
	local tierDef = Luck.tierOf(tier, c)
	local colour: number = if spec.kind == "luck" or spec.kind == "jackpot" then tierDef.colour else (spec.colour or 0xFFE84D)
	local cam = Workspace.CurrentCamera
	local viewH = if cam then cam.ViewportSize.Y else 720
	local board = PetPopupModel.billboard(viewH, if cam then cam.FieldOfView else 70, look)
	local reduced = Motion.isReduced()

	-- the box's bottom edge just clears the head and follows it (seat)
	local lift = anchor.top + 0.4
	local bb = frame({ Name = "PetPopup_" .. spec.kind, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1) }, host())
	local tr: Track = { holder = bb, part = anchor.part, lift = lift, last = anchor.part.Position + Vector3.new(0, lift, 0), board = board }
	track(tr)

	local root = frame({ Name = "Root", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) }, bb)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = root
	local badge = frame({ Name = "Badge", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.62, 0.62) }, root)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = badge
	if look.starfield then
		starfield(badge, math.max(look.stars, 6))
	end
	-- the soft glow disc behind (tier colour), then the white disc with the rim
	local glow = frame({ Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.35, 1.35),
		BackgroundColor3 = Ui.rgb(colour), BackgroundTransparency = 0.55, ZIndex = 3 }, badge)
	round(glow)
	local disc = frame({ Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.rgb(0x1B1D42), ZIndex = 5 }, badge)
	round(disc)
	local rim = Instance.new("UIStroke")
	rim.Thickness = look.rim
	rim.Color = Ui.rgb(colour)
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = disc
	iconInto(disc, spec)
	local mult = Instance.new("TextLabel")
	mult.Name = "Mult"
	mult.BackgroundTransparency = 1
	mult.AnchorPoint = Vector2.new(0.5, 0)
	mult.Position = UDim2.fromScale(0.5, 0.78)
	mult.Size = UDim2.fromScale(0.9, 0.2)
	mult.TextScaled = true
	mult.FontFace = Ui.fontFace("display")
	mult.TextColor3 = Ui.rgb(0xFFFFFF)
	mult.Text = ""
	mult.ZIndex = 9
	mult.Visible = false
	local ms = Instance.new("UIStroke")
	ms.Thickness = 3
	ms.Color = Ui.rgb(0x1B1D42)
	ms.Parent = mult
	mult.Parent = root

	-- wordless corner badge: a star for a pet new to the player, a sparkle for a shiny
	local corner = if spec.kind == "new" or spec.kind == "hatch" then "star" elseif spec.kind == "shiny" then "sparkle" else nil
	if corner then
		local holder = frame({ Name = "Corner", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.86, 0.14), Size = UDim2.fromScale(0.42, 0.42),
			BackgroundColor3 = Ui.rgb(0xFFC83D), ZIndex = 10 }, badge)
		round(holder)
		local cs = Instance.new("UIStroke")
		cs.Thickness = 2
		cs.Color = Ui.rgb(0x1B1D42)
		cs.Parent = holder
		local ic: any = Ui.icon(corner, 24, 0xFFFFFF, holder)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.Size = UDim2.fromScale(0.7, 0.7)
		ic.ZIndex = 11
		local cscale = Instance.new("UIScale")
		cscale.Scale = 0
		cscale.Parent = holder
		Motion.tween(cscale, 0.35, "back", { Scale = 1 }, 0.25)
		if not reduced then
			Motion.loop(holder, 1.4, "sine", { Rotation = 12 }, true)
		end
	end

	-- pop in with overshoot
	Motion.tween(scale, if reduced then 0.12 else 0.32, "back", { Scale = 1 })
	local glowPulse = Motion.loop(glow, 0.7, "sine", { BackgroundTransparency = 0.8, Size = UDim2.fromScale(1.5, 1.5) }, true)

	local alive = true
	local function cleanup()
		if not alive then
			return
		end
		alive = false
		pcall(function()
			glowPulse:cancel(false)
		end)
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

	local function land()
		if not alive then
			return
		end
		sound(look.landSound, 1)
		disc.BackgroundColor3 = Ui.rgb(if look.rainbow then 0xFFFFFF else colour)
		if look.rainbow then
			local g = gradient(rim, 0)
			Motion.loop(g, 1.2, "linear", { Rotation = 360 })
			gradient(disc, 45)
		end
		if look.rays then
			rays(badge, colour, look)
		end
		if not reduced then
			scale.Scale = 0.85
			Motion.tween(scale, 0.3, "back", { Scale = look.peak })
			task.delay(0.32, function()
				if alive then
					Motion.tween(scale, 0.25, "standard", { Scale = 1.1 })
				end
			end)
		end
		sparkles(badge, look.sparkles, colour, look.rainbow)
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
			mult.Visible = true
			mult.Text = "+1"
			Motion.pop(mult, { peak = 1.4 })
		end
		if look.punch and not reduced then
			Motion.punch(badge, 0.18)
		end
		-- the number: how much stronger the pet is, counting up
		if look.count and tierDef.power > 1 then
			mult.Visible = true
			local steps = PetPopupModel.countSteps(tierDef.power, 8)
			for k, v in steps do
				task.delay(0.05 * k, function()
					if alive then
						mult.Text = PetPopupModel.multText(v)
						if k == #steps then
							Motion.pop(mult, { peak = 1.3 })
						end
					end
				end)
			end
		end
		-- gentle bob while shown
		if not reduced then
			Motion.loop(badge, 0.9, "sine", { Position = UDim2.fromScale(0.5, 0.42 - 0.012 * look.bob) }, true)
		end
		task.delay(look.hold, leave)
	end

	if look.spin then
		local plan = Luck.spinPlan(tier, c)
		if #plan.ticks == 0 then
			land()
			return
		end
		local i = 0
		local function tick()
			i += 1
			if not alive then
				return
			end
			local t = Luck.tierOf(plan.ticks[i], c)
			disc.BackgroundColor3 = Ui.rgb(t.colour)
			rim.Color = Ui.rgb(t.colour)
			glow.BackgroundColor3 = Ui.rgb(t.colour)
			-- the tick climbs as the spin slows: the ear hears it getting closer
			sound("LuckSpin", 0.5 + 0.5 * i / #plan.ticks)
			if not reduced then
				Motion.punch(disc, 0.05)
			end
			if i < #plan.ticks then
				task.delay(plan.gaps[i], tick)
			else
				rim.Color = Ui.rgb(colour)
				glow.BackgroundColor3 = Ui.rgb(colour)
				land()
			end
		end
		task.delay(0.2, tick)
	else
		disc.BackgroundColor3 = Ui.rgb(colour)
		task.delay(0.15, land)
	end
end

start = function(key: string, spec: Spec)
	-- a cinematic or the hatch screen has this pet: wait (polled, not per frame) until it is done
	local waited = 0
	local function go()
		if busy(spec.uid) and waited < BUSY_WAIT then
			waited += 0.25
			task.delay(0.25, go)
			return
		end
		local anchor = resolve(spec.uid, spec.creatureId)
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
	go()
end

-- Show a popup above the pet. Returns "show", "queued" or "dropped" (PetPopupModel.push).
function PetPopup.show(spec: Spec): string
	if type(spec) ~= "table" or not table.find(PetPopupModel.KINDS, spec.kind) then
		return "dropped"
	end
	local key = spec.uid or "self"
	StandIn.link(spec.uid, spec.wildUid)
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
