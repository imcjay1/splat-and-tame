--!strict
-- Locked features (pass 4): one reusable presentation. A padlock overlay with "Reach X to unlock", a shake when a
-- locked thing is tapped, and an unlock celebration (shine sweep, bounce, chime) when it opens. Roblox runtime; the
-- rules are in LockModel (Lune-tested). API for builders: docs/ui_motion_api.md.
--
--   Locks.bind(button, "PetFusion", { name = "Fusion" })   -- the button now shows and enforces the lock
--   Locks.guard("PetFusion", function() ... end)            -- wrap any action that is not a bound button
--
-- Where the state comes from, first match wins:
--   1. the player attribute Unlock_<featureId> set by the server (LockModel.parse: true, false, 5, "Level:5", ...);
--   2. Locks.set(featureId, locked, requirement) from client code that already knows;
--   3. the resolver from Locks.setResolver, called with (featureId, ClientState);
--   4. opts.defaultLocked. With none given the feature is LOCKED: the server pushes an attribute for every feature,
--      so a missing one means "not pushed yet". Pass defaultLocked = false for a client-only feature with no schedule.
-- The lock is presentation only: the server still refuses the action behind it.

local Players = game:GetService("Players")

local Announce = require(script.Parent.UnlockAnnounce)
local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local LockModel = require(script.Parent.LockModel)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Theme7 = require(script.Parent.Theme7) :: any
local Toasts = require(script.Parent.Toasts)
local Ui: any = require(script.Parent.UiKit)

local Locks = {}

export type Requirement = LockModel.Requirement
export type BindOpts = {
	name: string?, -- display name for the "<name> unlocked" toast
	defaultLocked: boolean?,
	compact: boolean?, -- padlock only, no label (small buttons)
	variant: string?, -- the fill to restore on unlock when the face did not record one (ui8 HUD PC 1)
	padlockPt: number?, -- the padlock's size on SCREEN (pt), whatever the UI scale: HUD tiles ask for the book's 24 to 28
	onLockedTap: (() -> ())?,
	keepPadlock: boolean?, -- pass 11: show the padlock instead of hiding the button (default: locked = absent)
}
export type Binding = { unbind: () -> (), isLocked: () -> boolean }

local model = LockModel.new()
local player = Players.LocalPlayer
local manual: { [string]: { locked: boolean, req: Requirement? } } = {}
local defaults: { [string]: boolean } = {}
local names: { [string]: string } = {}
local resolver: ((string, any) -> (boolean?, Requirement?))? = nil
local listeners: { [string]: { (boolean) -> () } } = {}
type Bound = { button: GuiObject, opts: BindOpts, overlay: GuiObject?, icon: GuiObject?, conn: RBXScriptConnection?, hidden: boolean? }
local bound: { [string]: { Bound } } = {}
local started = false

local function reqName(kind: string, value: any): string?
	if kind == "Stage" and type(value) == "string" then
		local st = Deps.stages.byId[value]
		return if st then st.displayName else nil
	elseif kind == "Island" and type(value) == "string" then
		local isl = Deps.Config.IslandById[value]
		return if isl then isl.displayName else nil
	end
	return nil
end

-- Reads the state fresh every time (LockModel.resolve): the Unlock_<featureId> attribute, Locks.set, the resolver,
-- then the default. Nothing has to be bound first, and a feature the server has not pushed yet is locked.
local function current(featureId: string): (boolean, Requirement?, boolean)
	local resolved: { locked: boolean, req: Requirement? }? = nil
	if resolver then
		local ok, l, r = pcall(resolver, featureId, ClientState.get())
		if ok and type(l) == "boolean" then
			resolved = { locked = l, req = r }
		end
	end
	return LockModel.resolve(player:GetAttribute(LockModel.attributeName(featureId)), manual[featureId], resolved, defaults[featureId])
end

-- "Reach Level 5 to unlock" for a feature, or "Locked".
function Locks.text(featureId: string): string
	local _, req = current(featureId)
	return LockModel.text(req, Copy.locks, reqName)
end

-- The fill a locked face goes back to: what it recorded, else the caller's, else its feature's colour.
local FEATURE_ALIAS: { [string]: string } = { travelmap = "map", dailygift = "daily", stattree = "skills" }
function Locks.restoreVariant(featureId: string, given: string?): string?
	if given and given ~= "" then
		return given
	end
	local id = string.lower(featureId)
	id = FEATURE_ALIAS[id] or id
	return if Theme7.feature[id] then "feature:" .. id else nil
end

function Locks.isLocked(featureId: string): boolean
	return (current(featureId))
end

local function removeOverlay(b: Bound, celebrate: boolean)
	local overlay = b.overlay
	-- pass 11 W2: a button hidden while locked comes back (FeatureGate: locked means absent)
	if b.hidden then
		b.hidden = false
		if b.button.Parent then
			b.button.Visible = true
		end
	end
	-- the colour floods back: the face returns to the variant it had, and its art to full strength
	if overlay and b.button.Parent then
		-- LockModel.restoreVariant: the saved colour, else the one Ui.lockTile saved, the caller's, or the one the
		-- face was built with. Polish 8 item 1: the saved value used to be "" and nothing came back.
		local was = LockModel.restoreVariant({
			overlay:GetAttribute("WasVariant"), b.button:GetAttribute("WasVariant"), (b.opts :: any).variant,
			b.button:GetAttribute("Variant"), b.button:GetAttribute("BuiltVariant"),
		})
		if was then
			Ui.setVariant(b.button, was, if celebrate then 0.3 else nil)
			b.button:SetAttribute("WasVariant", nil)
			-- Ui.lockTile's own dressing goes with the lock
			for _, name in { "LockedIcon", "Padlock" } do
				local d = b.button:FindFirstChild(name)
				if d and d ~= b.icon and name == "Padlock" then
					d:Destroy()
				end
			end
		end
		for _, d in b.button:GetDescendants() do
			local muted = if d:IsA("ImageLabel") then d:GetAttribute("LockMuted") else nil
			if type(muted) == "number" then
				(d :: ImageLabel).ImageTransparency = muted
				d:SetAttribute("LockMuted", nil)
			end
		end
	end
	b.overlay, b.icon = nil, nil
	if b.conn then
		b.conn:Disconnect()
		b.conn = nil
	end
	if not overlay then
		return
	end
	if not celebrate or not overlay.Parent then
		Motion.cancelAll(overlay)
		overlay:Destroy()
		return
	end
	-- the padlock lets go: the scrim fades, the icon pops away, then the button shines and bounces
	overlay.Active = false
	Motion.tween(overlay, 0.25, "exit", { BackgroundTransparency = 1 })
	for _, d in overlay:GetDescendants() do
		if d:IsA("GuiObject") then
			Motion.fade(d, 1, 0.22)
		end
	end
	local icon = overlay:FindFirstChild("Padlock")
	if icon and icon:IsA("GuiObject") then
		Motion.tween(Motion.scaleOf(icon), 0.22, "exit", { Scale = 1.6 })
	end
	task.delay(0.3, function()
		overlay:Destroy()
	end)
	local button = b.button
	if Motion.effects().shine then
		Motion.shine(button, { once = true })
	end
	Motion.spring(Motion.scaleOf(button), "Scale", 1, "bouncy", 3.2)
	if button.AbsoluteSize.X > 0 then
		Motion.confetti(button.AbsolutePosition + button.AbsoluteSize / 2, LockModel.config.confetti,
			{ Theme.colours.coin, Theme.colours.good, Theme.colours.white }, { spread = 120 })
	end
end

-- Pass 7 locked bubble (mock ui7_mock_locked_*): a white card beside the tapped button with the feature's name, the
-- requirement and a bar toward it. One at a time; it goes after a few seconds or on the next tap anywhere. Returns
-- false when the button is not on screen (the caller toasts instead).
local bubble: GuiObject? = nil
local function showBubble(featureId: string, b: Bound): boolean
	local button = b.button
	local sg = button:FindFirstAncestorOfClass("ScreenGui")
	if not sg or button.AbsoluteSize.X < 4 then
		return false
	end
	if bubble then
		bubble:Destroy()
		bubble = nil
	end
	local scale = Ui.scale()
	local w, h = math.floor(300 * scale), math.floor(92 * scale)
	local pos, size = button.AbsolutePosition, button.AbsoluteSize
	local gs = sg.AbsoluteSize
	-- right of the button when there is room, else left of it; vertically centred on it and kept on screen
	local x = pos.X + size.X + 10 * scale
	if x + w > gs.X - 8 then
		x = pos.X - w - 10 * scale
	end
	local y = math.clamp(pos.Y + size.Y / 2 - h / 2, 8, math.max(8, gs.Y - h - 8))
	local holder, face = Ui.surface({
		Name = "LockBubble", Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, y), radius = Theme7.radius.card,
		elevation = 2, fill = "card", stroke = Theme7.outline.normal, ZIndex = 40,
	}, sg)
	bubble = holder
	local pad = math.floor(10 * scale)
	local ic = Ui.icon("lock", math.floor(40 * scale), nil, face)
	ic.Position = UDim2.fromOffset(pad, pad)
	ic.ZIndex = 41
	local tx = pad * 2 + math.floor(40 * scale)
	local name = b.opts.name or names[featureId] or featureId
	Ui.text({ Name = "Title", text = name, type = "heading", ink = true, align = Enum.TextXAlignment.Left, size = math.floor(20 * scale),
		Size = UDim2.new(1, -tx - pad, 0, math.floor(24 * scale)), Position = UDim2.fromOffset(tx, pad - 2), fit = true, ZIndex = 41 }, face)
	Ui.text({ Name = "Need", text = Locks.text(featureId), type = "label", ink = "soft", align = Enum.TextXAlignment.Left, size = math.floor(15 * scale),
		Size = UDim2.new(1, -tx - pad, 0, math.floor(20 * scale)), Position = UDim2.fromOffset(tx, pad + math.floor(22 * scale)), fit = true, ZIndex = 41 }, face)
	-- progress toward the requirement, when it is a count
	local _, req = current(featureId)
	local s = ClientState.get()
	local have = {
		level = if s then (s.level or 1) else 1,
		tames = if s and s.stats then (s.stats.tames or 0) else 0,
		rebirths = if s then (s.rebirths or 0) else 0,
		stage = if s then (s.highestStage or 1) else 1,
	}
	local cur, need = LockModel.progress(req, have, function(id: string): number?
		local st = Deps.stages.byId[id]
		return if st then st.order else nil
	end)
	if cur and need then
		local bar = Ui.progress(face, { height = math.floor(20 * scale), variant = "violet", stripes = true, ratio = cur / need })
		bar.frame.Position = UDim2.new(0, pad, 1, -pad - math.floor(20 * scale))
		bar.frame.Size = UDim2.new(1, -pad * 2, 0, math.floor(20 * scale))
		bar.frame.ZIndex = 41
		Ui.text({ Name = "Count", text = tostring(cur) .. " / " .. tostring(need), type = "label", ink = true, size = math.floor(13 * scale),
			Size = UDim2.fromScale(1, 1), ZIndex = 43 }, bar.frame)
	end
	holder.Active = false
	Motion.popIn(holder, { spring = "bouncy" })
	task.delay(3.2, function()
		if bubble == holder then
			bubble = nil
			Motion.tween(holder, 0.18, "exit", { Size = UDim2.fromOffset(w * 0.9, h * 0.9) }):onDone(function()
				holder:Destroy()
			end)
		end
	end)
	return true
end

local function onLockedTap(featureId: string, b: Bound)
	local verdict = LockModel.tap(model, featureId, os.clock())
	if b.icon then
		Motion.shake(b.icon, { amplitude = LockModel.config.shakeAmplitude, flash = false })
	end
	Motion.squash(b.button, 0.05)
	Audio.play("denied", 0.5)
	if not showBubble(featureId, b) and verdict.toast then
		Toasts.showText("Lock:" .. featureId, Locks.text(featureId), "info", 2.4)
	end
	if b.opts.onLockedTap then
		task.spawn(b.opts.onLockedTap)
	end
end

-- QA ui7 B4 and M1: the lock used to be a dark scrim with a large padlock in the middle, which covered the button's
-- label ("Fu[lock]", "Le[lock]up") and left a locked HUD tile in a darkened feature colour. Brand book: a locked
-- thing is GREY with its icon muted and a small padlock on the CORNER. So the overlay is now a clear tap-catcher;
-- a UiKit face is switched to the grey variant (and back on unlock), its icons are muted, and the padlock sits on
-- the top-right corner at 18 to 24 px, clear of any label. A big tile (not compact) also gets its requirement in
-- a strip along the bottom.
local function buildOverlay(featureId: string, b: Bound)
	if b.overlay or not b.button.Parent then
		return
	end
	local button = b.button
	-- a face that lays out its children would lay out the overlay too: cover it from its holder instead
	local host: Instance = if Ui.hasLayout(button) and button.Parent then button.Parent else button
	local kitFace = button:GetAttribute("UiFace") == true and button:FindFirstChild("FaceGradient") ~= nil
	local overlay = Ui.make("TextButton", {
		Name = "LockOverlay", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Active = true,
		BackgroundColor3 = Ui.rgb(Theme7.accent.grey.base), BackgroundTransparency = if kitFace then 1 else 0.35,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 60,
	}, host)
	local corner = button:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = overlay
	end
	if kitFace then
		-- the colour to restore: what the face recorded (Polish 8 item 1, LockModel.restoreVariant), else the caller's
		-- or the feature's own colour
		local was = LockModel.restoreVariant({ button:GetAttribute("Variant"), button:GetAttribute("WasVariant"), button:GetAttribute("BuiltVariant") })
			or Locks.restoreVariant(featureId, b.opts.variant)
		overlay:SetAttribute("WasVariant", was or "")
		Ui.setVariant(button, "grey")
		-- ui8 HUD PC 6: a locked tile keeps a hint of its feature, its block edge in the feature's colour, so a row of
		-- locked tiles is not a row of identical grey squares
		local fillKey = was
		local holder = button.Parent
		local shadow = if holder then holder:FindFirstChild("Shadow") else nil
		if type(fillKey) == "string" and fillKey ~= "" and shadow and shadow:IsA("Frame") then
			local ok, f = pcall(Ui.resolveFill, fillKey)
			if ok and f then
				shadow.BackgroundColor3 = Ui.rgb(f.shadow)
			end
		end
	end
	-- mute the button's own art while it is locked
	for _, d in button:GetDescendants() do
		if d:IsA("ImageLabel") and d.Name == "Icon" and d:GetAttribute("LockMuted") == nil then
			d:SetAttribute("LockMuted", d.ImageTransparency)
			d.ImageTransparency = math.max(d.ImageTransparency, 0.5)
		end
	end
	local size = button.AbsoluteSize
	local scale = math.max(Ui.scale(), 0.01)
	local h = if size.Y > 0 then size.Y / scale else 56
	local withLabel = b.opts.compact ~= true and h >= 76
	-- a tile gets the brand book's 24 to 28 px padlock; a small button or tab (compact) the 18 to 24 px one
	local iconSize = if b.opts.compact == true then math.clamp(math.floor(h * 0.34), 18, 24) else Ui.padlockSize(h)
	if b.opts.padlockPt then
		iconSize = math.ceil(b.opts.padlockPt / scale) -- QA ui7c m2: phone HUD padlocks measured 16 pt
	end
	local icon = Ui.icon("lock", iconSize, Theme7.colours.white, overlay)
	icon.Name = "Padlock"
	icon.AnchorPoint = Vector2.new(1, 0)
	icon.Position = UDim2.new(1, 4, 0, -4) -- on the corner, a little outside it
	icon:SetAttribute("RestPosition", icon.Position)
	icon.ZIndex = 61
	if withLabel then
		local strip = Ui.make("Frame", {
			Name = "LockStrip", BackgroundColor3 = Ui.rgb(Theme7.colours.plate), BackgroundTransparency = 0.15, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Size = UDim2.new(1, -8, 0, math.max(20, math.floor(h * 0.26))), ZIndex = 61, Active = false,
		}, overlay)
		Ui.corner(strip, Theme7.radius.chip)
		local label = Ui.text({
			Name = "LockText", text = Locks.text(featureId), type = "micro", colour = Theme7.colours.white, scaled = true,
			Size = UDim2.new(1, -8, 1, -2), Position = UDim2.fromOffset(4, 1), ZIndex = 62,
		}, strip)
		label.Active = false
	end
	b.overlay, b.icon = overlay, icon
	-- pass 11 W2 (Cameron, 21 Dec): "Any UI that the player has not unlocked should not be visible at all". Locked is
	-- absent, not greyed or padlocked; a caller that really wants the padlock asks for keepPadlock.
	if b.opts.keepPadlock ~= true and button.Visible then
		b.hidden = true
		button.Visible = false
	end
	b.conn = overlay.Activated:Connect(function()
		onLockedTap(featureId, b)
	end)
	-- the padlock drops in with a bounce, so a re-lock (a rebirth) is noticed too
	Motion.popIn(icon, { from = 0.5 })
end

local function refreshLabel(featureId: string, b: Bound)
	local overlay = b.overlay
	local label = if overlay then overlay:FindFirstChild("LockText", true) else nil
	if label and label:IsA("TextLabel") then
		label.Text = Locks.text(featureId)
	end
end

local function evaluate(featureId: string)
	local locked, req, explicit = current(featureId)
	local verdict = LockModel.set(model, featureId, locked, req, os.clock(), explicit)
	local list = bound[featureId] or {}
	if verdict == "none" then
		for _, b in list do
			if locked then
				buildOverlay(featureId, b) -- a button bound after the state was known
				refreshLabel(featureId, b)
			end
		end
		return
	end
	if verdict == "lock" then
		for _, b in list do
			buildOverlay(featureId, b)
		end
	elseif verdict == "celebrate" then
		-- one chime and one toast per feature, however many buttons show it; unlocks landing together take turns
		task.delay(LockModel.celebrateDelay(model, os.clock()), function()
			if Locks.isLocked(featureId) then
				return
			end
			for _, b in list do
				removeOverlay(b, true)
			end
			-- QA ui7 B2: a gate card that carries this unlock as a beat already says it: no second chime or toast
			local okSB, SB = pcall(require, script.Parent.StageBanner)
			if okSB and type(SB) == "table" and (SB :: any).covers and (SB :: any).covers(featureId) then
				return
			end
			-- One announcement per unlock for the whole session (QA ui7c M4, ui7d M2), always named. A feature with its
			-- own card (an unlock card or an onboarding intro) is announced by that card, never by a toast. Anything
			-- else goes through Announce: the toast waits a moment for a card or beat and plays only if none came.
			local name = names[featureId]
			local UC: any = nil
			local client = script.Parent.Parent
			local ob = client:FindFirstChild("Onboarding")
			local ucMod = ob and ob:FindFirstChild("UnlockCards")
			if ucMod then
				local okUC, mod = pcall(require, ucMod)
				if okUC and type(mod) == "table" then
					UC = mod
				end
			end
			if UC and type(UC.hasAnnouncer) == "function" and UC.hasAnnouncer(featureId) then
				return
			end
			if not name and UC and type(UC.nameOf) == "function" then
				name = UC.nameOf(featureId)
			end
			Announce.weak(featureId, "toast", function()
				if okSB and type(SB) == "table" and (SB :: any).covers and (SB :: any).covers(featureId) then
					return
				end
				Audio.play(LockModel.config.sound, 0.8)
				if name then
					Toasts.showText("Unlocked:" .. featureId, LockModel.unlockedLine(Copy.locks.unlocked, name), "good", 3)
				end
			end)
		end)
	else
		for _, b in list do
			removeOverlay(b, false)
		end
	end
	for _, fn in listeners[featureId] or {} do
		task.spawn(fn, locked :: boolean)
	end
end

local function start()
	if started then
		return
	end
	started = true
	local prefix = LockModel.config.attributePrefix
	player.AttributeChanged:Connect(function(attr: string)
		if string.sub(attr, 1, #prefix) == prefix then
			evaluate(string.sub(attr, #prefix + 1))
		end
	end)
	-- the resolver reads ClientState, which has no "anything changed" signal: re-check once a second (a few lookups)
	task.spawn(function()
		while true do
			task.wait(1)
			if resolver then
				Locks.refresh()
			end
		end
	end)
end

-- Shows and enforces the lock on a button (a UiKit button face, or any GuiObject). Taps on a locked button never
-- reach it. Call once per button; the overlay goes when the feature opens or the button is destroyed.
function Locks.bind(button: GuiObject, featureId: string, opts: BindOpts?): Binding
	start()
	local o: BindOpts = opts or {}
	if o.defaultLocked ~= nil then
		defaults[featureId] = o.defaultLocked
	end
	if o.name then
		names[featureId] = o.name
	end
	local b: Bound = { button = button, opts = o }
	local list = bound[featureId]
	if not list then
		list = {}
		bound[featureId] = list
	end
	table.insert(list, b)
	local function unbind()
		local at = table.find(list, b)
		if at then
			table.remove(list, at)
		end
		removeOverlay(b, false)
	end
	button.Destroying:Connect(unbind)
	evaluate(featureId)
	return { unbind = unbind, isLocked = function(): boolean
		return Locks.isLocked(featureId)
	end }
end

-- Client code that already knows (from ClientState) sets the state itself. req: { kind = "Level", value = 5 } or
-- { kind = "Text", label = "the Candy island" }. The server attribute, when present, still wins.
function Locks.set(featureId: string, locked: boolean, req: Requirement?)
	start()
	manual[featureId] = { locked = locked, req = req }
	evaluate(featureId)
end

-- One function for the whole unlock schedule: (featureId, state) -> locked?, requirement?. Return nil for "not mine".
function Locks.setResolver(fn: (string, any) -> (boolean?, Requirement?))
	start()
	resolver = fn
	Locks.refresh()
end

function Locks.refresh()
	local ids: { [string]: boolean } = {}
	for id in bound do
		ids[id] = true
	end
	for id in manual do
		ids[id] = true
	end
	for id in model.entries do
		ids[id] = true
	end
	for id in ids do
		evaluate(id)
	end
end

-- Wraps an action: runs it when the feature is open; when locked, shakes its buttons and says what unlocks it.
function Locks.guard<T...>(featureId: string, fn: (T...) -> ()): (T...) -> ()
	return function(...: T...)
		if not Locks.isLocked(featureId) then
			fn(...)
			return
		end
		local list = bound[featureId] or {}
		if #list == 0 then
			if LockModel.tap(model, featureId, os.clock()).toast then
				Audio.play("denied", 0.5)
				Toasts.showText("Lock:" .. featureId, Locks.text(featureId), "info", 2.4)
			end
			return
		end
		onLockedTap(featureId, list[1])
	end
end

function Locks.onChanged(featureId: string, fn: (boolean) -> ()): () -> ()
	local list = listeners[featureId]
	if not list then
		list = {}
		listeners[featureId] = list
	end
	table.insert(list, fn)
	return function()
		local at = table.find(list, fn)
		if at then
			table.remove(list, at)
		end
	end
end

return Locks
