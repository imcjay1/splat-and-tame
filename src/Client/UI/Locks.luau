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

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local LockModel = require(script.Parent.LockModel)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Ui: any = require(script.Parent.UiKit)

local Locks = {}

export type Requirement = LockModel.Requirement
export type BindOpts = {
	name: string?, -- display name for the "<name> unlocked" toast
	defaultLocked: boolean?,
	compact: boolean?, -- padlock only, no label (small buttons)
	onLockedTap: (() -> ())?,
}
export type Binding = { unbind: () -> (), isLocked: () -> boolean }

local model = LockModel.new()
local player = Players.LocalPlayer
local manual: { [string]: { locked: boolean, req: Requirement? } } = {}
local defaults: { [string]: boolean } = {}
local names: { [string]: string } = {}
local resolver: ((string, any) -> (boolean?, Requirement?))? = nil
local listeners: { [string]: { (boolean) -> () } } = {}
type Bound = { button: GuiObject, opts: BindOpts, overlay: GuiObject?, icon: GuiObject?, conn: RBXScriptConnection? }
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

function Locks.isLocked(featureId: string): boolean
	return (current(featureId))
end

local function removeOverlay(b: Bound, celebrate: boolean)
	local overlay = b.overlay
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

local function onLockedTap(featureId: string, b: Bound)
	local verdict = LockModel.tap(model, featureId, os.clock())
	if b.icon then
		Motion.shake(b.icon, { amplitude = LockModel.config.shakeAmplitude, flash = false })
	end
	Motion.squash(b.button, 0.05)
	Audio.play("denied", 0.5)
	if verdict.toast then
		Toasts.showText("Lock:" .. featureId, Locks.text(featureId), "info", 2.4)
	end
	if b.opts.onLockedTap then
		task.spawn(b.opts.onLockedTap)
	end
end

local function buildOverlay(featureId: string, b: Bound)
	if b.overlay or not b.button.Parent then
		return
	end
	local button = b.button
	-- a face that lays out its children would lay out the overlay too: cover it from its holder instead
	local host: Instance = if Ui.hasLayout(button) and button.Parent then button.Parent else button
	local overlay = Ui.make("TextButton", {
		Name = "LockOverlay", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Active = true,
		BackgroundColor3 = Ui.rgb(Theme.colours.scrim), BackgroundTransparency = 0.38,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 60,
	}, host)
	local corner = button:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = overlay
	end
	local size = button.AbsoluteSize
	local scale = math.max(Ui.scale(), 0.01)
	local h = if size.Y > 0 then size.Y / scale else 56
	local withLabel = b.opts.compact ~= true and h >= 76
	local iconSize = math.clamp(math.floor(h * (if withLabel then 0.34 else 0.5)), 18, 44)
	local icon = Ui.icon("lock", iconSize, Theme.colours.white, overlay)
	icon.Name = "Padlock"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, if withLabel then 0.36 else 0.5)
	icon:SetAttribute("RestPosition", icon.Position)
	icon.ZIndex = 61
	if withLabel then
		local label = Ui.text({
			Name = "LockText", text = Locks.text(featureId), type = "micro", colour = Theme.colours.white, wrapped = true, scaled = true,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.76), Size = UDim2.new(1, -10, 0.4, 0), ZIndex = 61,
		}, overlay)
		label.Active = false
	end
	b.overlay, b.icon = overlay, icon
	b.conn = overlay.Activated:Connect(function()
		onLockedTap(featureId, b)
	end)
	-- the padlock drops in with a bounce, so a re-lock (a rebirth) is noticed too
	Motion.popIn(icon, { from = 0.5 })
end

local function refreshLabel(featureId: string, b: Bound)
	local overlay = b.overlay
	local label = if overlay then overlay:FindFirstChild("LockText") else nil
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
			Audio.play(LockModel.config.sound, 0.8)
			local name = names[featureId]
			Toasts.showText("Unlocked:" .. featureId, if name then Copy.render(Copy.locks.unlocked, { feature = name }) else Copy.locks.unlockedPlain, "good", 3)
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
