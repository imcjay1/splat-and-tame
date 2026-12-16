--!strict
-- Paint bars over creatures (creatures/big1, replaces the pass 4 paint ring; the module keeps its name and API so
-- every caller stays). Cameron could not see how much paint he had put on a creature. Now:
--   * a bar above every creature near you (the nearest Config.Combat.feedback.maxRings within BAR_RANGE, plus the
--     aimed one and any hit in the last ringShowSeconds), as wide as the creature's hit volume, never under
--     MIN_PX, filling in the painter's colour; big creatures get a thicker bar;
--   * a boss bar pinned top-centre (BossBarModel) while you fight an Alpha or a big creature: name and percent,
--     placed under the coin plate and stage banner (HudRects), clear of the HUD;
--   * the camera inside a huge model: its parts go LocalTransparencyModifier 0.6 so you can see.
-- Progressive coverage on the body itself is CreatureHit's paint fill (the Highlight fill rises with Paint).
-- One RenderStepped handler (perf_budget): the per-frame work is the fill easing of a handful of bars; picking,
-- the boss bar's placement and the camera check run on a 0.25 s clock.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any
local HitVolume = require(Shared:WaitForChild("Logic"):WaitForChild("HitVolume")) :: any
local BossBarModel = require(script.Parent.BossBarModel)
local CombatCopy = require(script.Parent.CombatCopy) :: any
local FxSettings = require(script.Parent.FxSettings)

local Client = script.Parent.Parent
local UI = Client:WaitForChild("UI")
local Blocks7 = require(UI:WaitForChild("Blocks7")) :: any
local Theme7 = require(UI:WaitForChild("Theme7")) :: any

local HealthRing = {}

local A = World.CreatureAttributes
local FB = Combat.feedback
local T = Theme7
local EMPTY = Color3.fromRGB(25, 22, 40)
local BAR_RANGE = 90 -- studs: creatures this close get a bar even before you shoot them
local MIN_PX = 46 -- a far bar never shrinks below this
local SLOW_EVERY = 0.25
local CAM_FADE = 0.6
local CAM_PAD = 1.5 -- studs round the hit volume that count as "inside"

type Bar = {
	gui: BillboardGui,
	fill: Frame,
	model: Model?,
	shown: number,
}

local bars: { [Model]: Bar } = {}
local pool: { Bar } = {}
local lastHit: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local nearSet: { [Model]: boolean } = {}
local aimed: Model? = nil
local colourOf: (Model) -> Color3 = function()
	return Color3.new(1, 1, 1)
end
local started = false
local slowAt = 0
local faded: { [Model]: { BasePart } } = {}

local bossGui: ScreenGui? = nil
local boss: { plate: Frame, fill: Frame, name: TextLabel, pct: TextLabel, model: Model?, shown: number }? = nil

local function volume(model: Model): (Vector3?, number, Vector3)
	local c, size = model:GetAttribute(A.HitCentre), model:GetAttribute(A.HitSize)
	if typeof(c) ~= "Vector3" or typeof(size) ~= "Vector3" then
		return nil, 0, Vector3.zero
	end
	local pv = model:GetPivot()
	local _, yaw = pv:ToEulerAnglesYXZ()
	return pv:PointToWorldSpace(c), yaw, size * 0.5
end

local function paintOf(model: Model): number
	local p = model:GetAttribute(A.Paint)
	return if type(p) == "number" then p else 0
end

local function make(): Bar
	local gui = Instance.new("BillboardGui")
	gui.Name = "PaintBar"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.MaxDistance = 220
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.BackgroundColor3 = EMPTY
	back.BackgroundTransparency = 0.2
	back.BorderSizePixel = 0
	back.Size = UDim2.fromScale(1, 1)
	back.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 2
	stroke.Parent = back
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = back
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(1, 0)
	fc.Parent = fill
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return { gui = gui, fill = fill, model = nil, shown = 0 }
end

local function wanted(model: Model, now: number): boolean
	if not model.Parent or model:GetAttribute("Revealed") == true or paintOf(model) >= 1 then
		return false
	end
	if model == aimed or nearSet[model] then
		return true
	end
	local t = lastHit[model]
	return t ~= nil and now - t < FB.ringShowSeconds
end

local function count(): number
	local n = 0
	for _ in bars do
		n += 1
	end
	return n
end

local function attach(model: Model, force: boolean?): Bar?
	local b = bars[model]
	if b then
		return b
	end
	local root = model.PrimaryPart
	if not root or (not force and count() >= FB.maxRings + 2) then
		return nil
	end
	b = table.remove(pool) or make()
	local bar = b :: Bar
	bar.model = model
	bar.shown = paintOf(model)
	-- sized to the creature: as wide as its hit volume (a stud is a BillboardGui scale unit), never under MIN_PX
	local vc, _, half = volume(model)
	local width = if vc then math.clamp(half.X * 1.6, 2.5, 16) else 3
	local big = if vc then math.clamp((HitVolume.radius(half.X, half.Z) - 3) / 6, 0, 1) else 0
	bar.gui.Size = UDim2.new(width, MIN_PX, 0, math.floor(10 + 6 * big))
	local top = if vc then vc.Y + half.Y + 1 else root.Position.Y + 4
	bar.gui.StudsOffsetWorldSpace = Vector3.new(0, top - root.Position.Y, 0)
	bar.gui.Adornee = root
	bar.gui.Enabled = true
	bars[model] = bar
	return bar
end

local function detach(model: Model)
	local b = bars[model]
	if not b then
		return
	end
	bars[model] = nil
	b.gui.Enabled = false
	b.gui.Adornee = nil
	b.model = nil
	table.insert(pool, b)
end

function HealthRing.setColourResolver(fn: (Model) -> Color3)
	colourOf = fn
end

function HealthRing.setAimed(model: Model?)
	aimed = model
end

-- A hit landed on this creature: keep its bar up for a while.
function HealthRing.bump(model: Model)
	lastHit[model] = os.clock()
	attach(model, true)
end

---------------------------------------------------------------- boss bar
local function buildBoss()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local g = Instance.new("ScreenGui")
	g.Name = "SplatBossBar"
	g.ResetOnSpawn = false
	g.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- the HUD's own space, so HudRects line up
	g.DisplayOrder = 4
	g.Enabled = false
	g.Parent = pg
	bossGui = g
	local form = FxSettings.form()
	local plate, face = Blocks7.block(g, {
		ramp = "pink", radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip,
		Size = UDim2.fromOffset(300, 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 64),
		ZIndex = 4, Name = "BossBar",
	})
	local name = Blocks7.text(face, {
		text = "", token = "micro", form = form, colour = T.colours.white, onColour = true, fit = true,
		align = Enum.TextXAlignment.Left, Size = UDim2.new(0.62, -10, 0, 18), Position = UDim2.fromOffset(10, 3), ZIndex = 5,
	})
	local pct = Blocks7.text(face, {
		text = "", token = "micro", form = form, colour = T.colours.white, onColour = true, fit = true,
		align = Enum.TextXAlignment.Right, Size = UDim2.new(0.38, -10, 0, 18), Position = UDim2.new(0.62, 0, 0, 3), ZIndex = 5,
	})
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.BackgroundColor3 = EMPTY
	track.BackgroundTransparency = 0.15
	track.BorderSizePixel = 0
	track.Position = UDim2.new(0, 10, 1, -16)
	track.Size = UDim2.new(1, -20, 0, 10)
	track.ZIndex = 5
	track.Parent = face
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(1, 0)
	tc.Parent = track
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.ZIndex = 6
	fill.Parent = track
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(1, 0)
	fc.Parent = fill
	boss = { plate = plate, fill = fill, name = name, pct = pct, model = nil, shown = 0 }
end

local hudRects: any = nil
local function hudBlocks(): { BossBarModel.Rect }
	if hudRects == nil then
		local folder = Client:FindFirstChild("Onboarding")
		local mod = folder and folder:FindFirstChild("HudRects")
		hudRects = false
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok then
				hudRects = m
			end
		end
	end
	local out: { BossBarModel.Rect } = {}
	if hudRects then
		local ok, list = pcall(hudRects.list)
		if ok and type(list) == "table" then
			for _, r in list do
				if not (r :: any).centre then
					table.insert(out, r)
				end
			end
		end
		-- the coin plate and stage banner are not buttons: take them from the HUD layout, mapped to screen px
		local uiFolder = Client:FindFirstChild("UI")
		local hudMod = uiFolder and uiFolder:FindFirstChild("Hud")
		if hudMod and hudMod:IsA("ModuleScript") then
			local okH, Hud = pcall(require, hudMod)
			local layout = if okH and type(Hud) == "table" and type((Hud :: any).rects) == "function" then (Hud :: any).rects() else nil
			for _, r in BossBarModel.plateBlocks(layout) do
				local ok2, mapped = pcall(hudRects.fromHud, r)
				if ok2 and mapped then
					table.insert(out, mapped)
				end
			end
		end
	end
	return out
end

local function nameOf(model: Model): string
	local id = model:GetAttribute(A.CreatureId)
	local def = type(id) == "string" and Config.CreatureById and Config.CreatureById[id]
	local n = if def then def.displayName else (if type(id) == "string" then id else "")
	if model:GetAttribute(A.Alpha) == true then
		return (string.gsub(CombatCopy.bossAlpha, "{creature}", n))
	end
	return n
end

local function slowBoss(now: number, camPos: Vector3)
	local cands: { BossBarModel.Cand } = {}
	for model in bars do
		local vc, _, half = volume(model)
		if vc then
			local t = lastHit[model]
			table.insert(cands, {
				key = model, alpha = model:GetAttribute(A.Alpha) == true, radius = HitVolume.radius(half.X, half.Z),
				paint = paintOf(model), lastHitAge = if t then now - t else nil, aimed = model == aimed,
				dist = (vc - camPos).Magnitude,
			})
		end
	end
	local pick = BossBarModel.pick(cands)
	if not pick then
		if bossGui then
			bossGui.Enabled = false
		end
		if boss then
			boss.model = nil
		end
		return
	end
	if not boss then
		buildBoss()
	end
	local b = boss :: any
	local g = bossGui :: ScreenGui
	local model = pick.key :: Model
	if b.model ~= model then
		b.model = model
		b.shown = paintOf(model)
		b.name.Text = nameOf(model)
	end
	local sw, sh = g.AbsoluteSize.X, g.AbsoluteSize.Y
	local w = BossBarModel.width(sw)
	b.plate.Size = UDim2.fromOffset(w, 46)
	b.plate.Position = UDim2.fromOffset(sw / 2, BossBarModel.top(hudBlocks(), sw, w, sh))
	g.Enabled = true
end

---------------------------------------------------------------- camera inside a huge model
local function setFade(model: Model, on: boolean)
	if on then
		if faded[model] then
			return
		end
		local parts = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = CAM_FADE
				table.insert(parts, d)
			end
		end
		faded[model] = parts
	else
		local parts = faded[model]
		if parts then
			for _, p in parts do
				if p.Parent then
					p.LocalTransparencyModifier = 0
				end
			end
			faded[model] = nil
		end
	end
end

local function slowCamera(camPos: Vector3)
	local inside: { [Model]: boolean } = {}
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		local model = inst :: Model
		local vc, yaw, half = volume(model)
		if vc and (vc - camPos).Magnitude < half.Magnitude + CAM_PAD then
			if HitVolume.contains(camPos.X, camPos.Y, camPos.Z, vc.X, vc.Y, vc.Z, yaw, half.X + CAM_PAD, half.Y + CAM_PAD, half.Z + CAM_PAD) then
				inside[model] = true
				setFade(model, true)
			end
		end
	end
	for model in faded do
		if not inside[model] then
			setFade(model, false)
		end
	end
end

---------------------------------------------------------------- picking the near bars
local function slowNear(camPos: Vector3)
	table.clear(nearSet)
	local list: { { m: Model, d: number } } = {}
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		local model = inst :: Model
		local root = model.PrimaryPart
		if root and model:GetAttribute("Revealed") ~= true and paintOf(model) < 1 then
			local d = (root.Position - camPos).Magnitude
			if d <= BAR_RANGE then
				table.insert(list, { m = model, d = d })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local cap = if FxSettings.low() then math.max(2, FB.maxRings // 2) else FB.maxRings
	for i = 1, math.min(cap, #list) do
		nearSet[list[i].m] = true
	end
end

local function step(dt: number)
	local now = os.clock()
	if now >= slowAt then
		slowAt = now + SLOW_EVERY
		local cam = Workspace.CurrentCamera
		if cam then
			local camPos = cam.CFrame.Position
			slowNear(camPos)
			slowCamera(camPos)
			for model in nearSet do
				attach(model)
			end
			if aimed and wanted(aimed, now) then
				attach(aimed, true)
			end
			for model in bars do
				if not wanted(model, now) then
					detach(model)
				end
			end
			slowBoss(now, camPos)
		end
	end
	local k = math.min(1, dt * 14)
	for model, b in bars do
		local target = paintOf(model)
		if math.abs(target - b.shown) > 0.001 then
			b.shown += (target - b.shown) * k
		end
		b.fill.Size = UDim2.fromScale(math.clamp(b.shown, 0, 1), 1)
		b.fill.BackgroundColor3 = colourOf(model)
	end
	local bb = boss
	if bb and bb.model and bossGui and bossGui.Enabled then
		local target = paintOf(bb.model)
		bb.shown += (target - bb.shown) * k
		bb.fill.Size = UDim2.fromScale(math.clamp(bb.shown, 0, 1), 1)
		bb.fill.BackgroundColor3 = colourOf(bb.model)
		bb.pct.Text = (string.gsub(CombatCopy.bossPercent, "{n}", tostring(BossBarModel.percent(target))))
	end
end

function HealthRing.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
end

return HealthRing
