--!strict
-- Server announcement banners (RareTame, SkyTakeover, PaintStorm) and any one-off banner text.
-- Banners about the local player's own Secret wait until their cinematic has finished so the sky tint
-- never spoils the reveal. Roblox runtime; wording comes from AnnounceModel + Copy.
-- Own ScreenGui (DisplayOrder 26, above the panels at 20) so a banner never hides under a panel scrim.
-- Look (spec 5.4): 80 px high, e3, tier gradient, 64 px icon overhanging the left edge, white heading text.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local AnnounceModel = require(script.Parent.AnnounceModel)
local ClientState = require(script.Parent.ClientState)
local TutorialHold = require(script.Parent.TutorialHold)
local Copy = require(script.Parent.Copy)
local CreatureIcon = require(script.Parent.CreatureIcon)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local FxScreen = require(script.Parent.FxScreen)
local Motion = require(script.Parent.Motion)
local Sky = require(script.Parent.Sky)
local Theme = require(script.Parent.Theme)
local TierStyle = require(script.Parent.TierStyle)
local Ui = require(script.Parent.UiKit)

local Banners = {}

local Config = Deps.Config
local localPlayer = Players.LocalPlayer

local FeedPlace = require(script.Parent.FeedPlace)
local BANNER_H = FeedPlace.HEIGHT -- live2: a compact pill (was 80, covered the bottom-right buttons)
local XP_CLEAR = FeedPlace.XP_CLEAR
local gui: ScreenGui
local uiScale: UIScale
local rootFrame: Frame
local holder: Frame
local face: CanvasGroup
local faceGradient: UIGradient? = nil
local faceStroke: UIStroke
local shadow: Frame
local icon: ImageLabel
local iconGlow: Frame
local label: TextLabel
local current: { priority: number, until_: number }? = nil
local shineHandle: any = nil
local hideToken = 0
local bottomMargin = 12
local lastFlockAt = -10
type Pending = { text: string, colour: number, seconds: number, priority: number, sky: any?, waitForCinematic: boolean, creatureId: string?, style: string, rarity: string? }
local pending: { Pending } = {}
local isCinematicBusy: () -> boolean = function()
	return false
end

function Banners.setCinematicProbe(fn: () -> boolean)
	isCinematicBusy = fn
end

local function lowEffects(): boolean
	local s = ClientState.get()
	return s ~= nil and s.settings ~= nil and s.settings.lowEffects == true
end

-- Paint the banner for a style. Gradients go on the FillBg frame under the text (Ui.setCanvasGradient), never on the
-- CanvasGroup, which would tint the label too. Rarity banners use a rich tier face with a bright tier rim (white text reads on it),
-- Secret adds the aurora rim, the flock uses the gold flock gradient with ink text, everything else its accent colour.
local function skin(b: Pending)
	if not faceStroke or not face then
		return -- not built yet: the text still shows, unskinned, rather than the banner being lost to an error
	end
	local oldStroke = faceStroke:FindFirstChild("RimGradient")
	if oldStroke then
		Motion.cancelAll(oldStroke)
		oldStroke:Destroy()
	end
	faceStroke.Color = Ui.rgb(Theme.colours.ink)
	local textColour = Theme.colours.white -- never a tier `base`: Secret's is near black
	local strokeText = TierStyle.bannerStroke(b.style) > 0
	if b.style == "flock" then
		Ui.setCanvasGradient(face, Theme.grad.flock.top, Theme.grad.flock.bottom, 90)
		textColour, strokeText = Theme.colours.inkText, false
		faceStroke.Color = Ui.rgb(Theme.grad.flock.shadow)
		shadow.BackgroundColor3 = Ui.rgb(Theme.grad.flock.shadow)
	elseif (b.style == "rarity" or b.style == "secret") and b.rarity and (Theme.rarity :: any)[b.rarity] then
		local faceTop, faceBottom = TierStyle.bannerFace((Theme.rarity :: any)[b.rarity])
		Ui.setCanvasGradient(face, faceTop, faceBottom, 90)
		faceStroke.Color = Color3.new(1, 1, 1)
		local rim = Ui.gradientFor(faceStroke, "rarity:" .. b.rarity) -- Mythic spins, Secret sweeps the aurora
		rim.Name = "RimGradient"
		shadow.BackgroundColor3 = Ui.rgb(Theme.colours.shadow)
	else
		local flat = b.colour
		local top, bottom = TierStyle.infoFace(flat)
		Ui.setCanvasGradient(face, top, bottom, 90)
		faceStroke.Color = Ui.rgb(Theme.darken(flat, 0.4))
		shadow.BackgroundColor3 = Ui.rgb(Theme.colours.shadow)
	end
	label.TextColor3 = Ui.rgb(textColour)
	local st = label:FindFirstChildOfClass("UIStroke")
	if st then
		st.Enabled = strokeText
		st.Thickness = math.max(1, TierStyle.bannerStroke(b.style))
	end
	iconGlow.BackgroundColor3 = Ui.rgb(if b.rarity then Theme.rarityText(b.rarity) else b.colour)
end

local function restPosition(): UDim2
	return UDim2.new(0.5, 0, 1, -bottomMargin)
end

local function display(b: Pending)
	hideToken += 1
	Motion.cancelAll(holder)
	if shineHandle then
		shineHandle:cancel(false)
		shineHandle = nil
	end
	skin(b)
	label.Text = b.text
	-- creature icon on the left; with no icon (unknown id) the text keeps its normal position
	local icon_ = CreatureIcon.iconFor(Config.Icons, b.creatureId, true)
	icon.Visible = icon_ ~= nil
	iconGlow.Visible = icon_ ~= nil
	if icon_ then
		icon.Image = icon_.image
	end
	label.Position = UDim2.fromOffset(if icon_ then 54 else 18, 3)
	label.Size = UDim2.new(1, if icon_ then -66 else -34, 1, -6)
	holder.Visible = true
	face.GroupTransparency = 0
	holder.Position = UDim2.new(0.5, 0, 1, BANNER_H + 40)
	Motion.tween(holder, 0.36, "back", { Position = restPosition() })
	if icon_ then
		Motion.pop(icon, { delay = 0.1, peak = 1.25 })
	end
	if b.style == "flock" then
		shineHandle = Motion.shine(face, { period = 1.2 })
		if os.clock() - lastFlockAt > 5 then
			lastFlockAt = os.clock()
			-- gold edge glow pulsing for 3 s, then off; 30 gold confetti from the chip area
			if not lowEffects() then
				FxScreen.fadeEdge(Theme.grad.flock.top, 0.45, 0.3)
				for i = 1, 3 do
					task.delay(i - 0.5, function()
						FxScreen.fadeEdge(Theme.grad.flock.top, if i % 2 == 1 then 0.7 else 0.45, 0.5)
					end)
				end
				task.delay(3, function()
					FxScreen.fadeEdge(Theme.grad.flock.top, 0, 0.5)
				end)
			end
			local abs = gui.AbsoluteSize
			Motion.confetti(Vector2.new(abs.X * 0.82, abs.Y * 0.08), 30, { Theme.grad.flock.top, 0xFFFFFF, Theme.grad.gold.bottom })
		end
	elseif (b.style == "rarity" or b.style == "secret") and b.rarity and b.rarity ~= "Common" then
		task.delay(0.3, function()
			if shineHandle == nil then
				shineHandle = Motion.shine(face, { once = true })
			end
		end)
	end
	current = { priority = b.priority, until_ = os.clock() + b.seconds }
	Audio.play("bannerRare", 0.8)
	if b.sky then
		Sky.pulse(b.sky.palette, b.sky.duration, lowEffects())
	end
end

local function hide()
	hideToken += 1
	local token = hideToken
	if shineHandle then
		shineHandle:cancel(false)
		shineHandle = nil
	end
	current = nil
	Motion.tween(holder, 0.22, "exit", { Position = UDim2.new(0.5, 0, 1, BANNER_H + 40) }):onDone(function()
		if token == hideToken and current == nil then
			holder.Visible = false
		end
	end)
end

-- Anything shown here is queued by priority; a higher priority replaces the one showing.
-- A second call with the same text within 2 s is dropped (UI.client and an announcement may both ask for the flock).
-- Where a flock announcement goes: UI wiring hands this the toast stack (Banners cannot require Toasts: Toasts
-- loads Celebrations, which loads this). nil = the old banner.
local flockToast: ((text: string, seconds: number) -> ())? = nil
function Banners.setFlockToast(fn: ((text: string, seconds: number) -> ())?)
	flockToast = fn
end

function Banners.showText(text: string, colour: number, seconds: number, priority: number?, sky: any?, waitForCinematic: boolean?, creatureId: string?, style: string?, rarity: string?)
	for _, p in pending do
		if p.text == text then
			return
		end
	end
	local st = style or (if text == Copy.hud.flockBanner then "flock" else "info")
	if st == "flock" and flockToast then
		-- Polish 8 item 2: one toast style. The Golden Flock is an ordinary toast now (the ink plate, the flock
		-- icon), so it waits while a panel is open like every other toast instead of drawing over it.
		flockToast(text, seconds)
		return
	end
	table.insert(pending, { text = text, colour = colour, seconds = seconds, priority = priority or 1, sky = sky, waitForCinematic = waitForCinematic == true, creatureId = creatureId, style = st, rarity = rarity })
	table.sort(pending, function(a, b)
		return a.priority > b.priority
	end)
end

function Banners.announce(kind: string, data: any)
	if type(data) == "table" then
		data.now = ClientState.serverNow()
	end
	local ctx: AnnounceModel.Ctx = {
		selfUserId = localPlayer.UserId,
		copy = Copy,
		format = Format,
		creatureName = function(id: string): string?
			local c = Config.CreatureById[id]
			return if c then c.displayName else nil
		end,
		rarityName = function(id: string): string?
			local r = Config.RarityById[id]
			return if r then r.displayName else nil
		end,
		-- the readable tier colour, not Config's base: Secret's base is near black and vanished on the banner
		rarityColour = function(id: string): number?
			return if Config.RarityById[id] then Theme.rarityText(id) else nil
		end,
		finishName = function(id: string): string?
			local f = Config.FinishById[id]
			return if f then f.displayName else nil
		end,
		nameFor = function(userId: number): string?
			local p = Players:GetPlayerByUserId(userId)
			return if p then p.DisplayName else nil
		end,
	}
	local b = AnnounceModel.build(kind, data, ctx)
	if b then
		local own = type(data) == "table" and data.userId == localPlayer.UserId
		Banners.showText(b.text, b.colour, b.seconds, b.priority, b.sky, own and b.sky ~= nil, b.creatureId, b.style, b.rarity)
	end
end

function Banners.applyLayout(info: any)
	uiScale.Scale = info.scale
	rootFrame.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	bottomMargin = info.margin.bottom + 4 + XP_CLEAR
	holder.Size = UDim2.fromOffset(math.min(FeedPlace.MAX_W, info.viewW - info.margin.left - info.margin.right - 16), BANNER_H)
	if current then
		holder.Position = restPosition()
	end
end

function Banners.init(_root: Instance)
	gui = Ui.make("ScreenGui", {
		Name = "SplatBanner", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 26, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, localPlayer:WaitForChild("PlayerGui"))
	rootFrame = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, gui)
	uiScale = Ui.make("UIScale", { Scale = 1 }, rootFrame)
	local h, f = Ui.surface({
		Name = "Banner", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, BANNER_H + 40), Size = UDim2.fromOffset(520, BANNER_H),
		radius = Theme.radius.large, elevation = 3, fill = "panel", canvas = true, ZIndex = 8,
	}, rootFrame)
	holder, face = h, f :: CanvasGroup
	holder.Visible = false
	shadow = holder:FindFirstChild("Shadow") :: Frame
	-- QA ui7 round 2, N13: since the Paintbox kit the face carries no stroke of its own (the one ink outline is on
	-- the block frame, "Shadow", in the holder), so this was nil and skin() threw: those banners never showed.
	-- Take the outline from wherever the kit put it, and make one if there is none, so skin() always has a stroke.
	local block = h:FindFirstChild("Shadow")
	local found = face:FindFirstChildOfClass("UIStroke") or (if block then block:FindFirstChildOfClass("UIStroke") else nil)
	if not found then
		found = Ui.stroke(if block and block:IsA("GuiObject") then block else face, 3, Theme.colours.ink)
	end
	faceStroke = found :: UIStroke
	-- icon overhangs the left edge by 12 px, with a soft glow behind it
	iconGlow = Ui.frame({ Name = "IconGlow", Size = UDim2.fromOffset(56, 56), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = Ui.rgb(0xFFFFFF), BackgroundTransparency = 0.78, ZIndex = 9, Visible = false, Active = false }, holder)
	Ui.pill(iconGlow)
	icon = Ui.make("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(44, 44), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 28, 0.5, 0), ScaleType = Enum.ScaleType.Fit, Visible = false, ZIndex = 10 }, holder)
	label = Ui.text({ text = "", type = "heading", wrapped = true, scaled = true, Size = UDim2.new(1, -40, 1, -6), Position = UDim2.fromOffset(22, 3), ZIndex = 11, align = Enum.TextXAlignment.Left }, face)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if current and now >= current.until_ then
			hide()
		end
		if TutorialHold.active() then
			return -- pass 11 QA1: banners wait in `pending` until the wordless tutorial is over
		end
		local top = pending[1]
		if top and (current == nil or top.priority > current.priority) then
			if top.waitForCinematic and isCinematicBusy() then
				-- look for the first banner that may show now
				local idx
				for i, b in pending do
					if not b.waitForCinematic then
						idx = i
						break
					end
				end
				if idx and (current == nil or pending[idx].priority > current.priority) then
					display(table.remove(pending, idx) :: any)
				end
			else
				display(table.remove(pending, 1) :: any)
			end
		end
	end)
end

return Banners
