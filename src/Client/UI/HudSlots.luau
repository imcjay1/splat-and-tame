--!strict
-- HUD slot API (pass 4, design section 10). One registration point for side buttons, so features that live in their
-- own folders (Skills, Pets v2, retention panels) add a button without editing Hud.luau. Roblox runtime; the order
-- rule is HudModel.sortSlots (Lune-tested).
--
--   local slot = HudSlots.register({
--       id = "skills", featureId = "StatTree", icon = "star", label = "Skills", order = 30,
--       onActivated = function() Panels.open("skills") end,
--       badge = function(): number? return pointsLeft() end, -- optional; polled twice a second, 0 or nil hides it
--   })
--   slot.setBadge(3)  -- manual badge (overrides `badge` until the next poll changes the value)
--   slot.pulse()      -- a pop and a few seconds of glow: "look here"
--   slot.destroy()
--
-- Slots (pass 7): main rail Quests, Pets, Skills, Index, Map, Shop; utility row Daily, Goals, Rebirth, Settings and the
-- touch Players tile (HudModel.slotOrder, slotGroup). A slot with a `featureId` is bound
-- with Locks.bind, so it shows the padlock and "Reach X to unlock" until the server's Unlock_<featureId> attribute
-- opens it. `id` is also the panel name the panel backdrop opens when the slot is tapped over another panel.
-- `register` works before the HUD exists: the button is made at once and seated when Hud attaches the side block.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Locks = require(script.Parent.Locks)
local R = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Retention4")) :: any
local HudModel = require(script.Parent.HudModel)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local HudSlots = {}

export type SlotSpec = {
	id: string,
	featureId: string?,
	icon: string,
	label: string,
	order: number?,
	variant: string?, -- UiKit fill key; default "button"
	onActivated: (() -> ())?,
	badge: (() -> number?)?,
	group: string?, -- pass 7: "main" (the rail) or "utility"; the known HUD ids ignore it (HudModel.slotGroup)
}

export type Slot = {
	button: GuiObject, -- the UiKit button face (Motion, Locks and badges target it)
	setBadge: (n: number?) -> (),
	pulse: (seconds: number?) -> (),
	destroy: () -> (),
}

type Entry = {
	id: string,
	order: number,
	seq: number,
	spec: SlotSpec,
	face: any,
	holder: any,
	badge: any,
	badgeN: number, -- shown
	wantN: number, -- asked for (setBadge or the badge function); hidden until the feature is announced
	lock: any,
	pulseLoop: any,
	handle: Slot,
}

local entries: { [string]: Entry } = {}
local seq = 0
local container: Instance? = nil
local listeners: { () -> () } = {}
local changePending = false
local pollStarted = false

-- Pass 11 W2 (FeatureGate): a slot whose feature is not unlocked is absent. It is left out of list() (so the rail
-- closes up around it) and its holder is hidden; when the feature opens the rail re-flows and the slot appears.
local function gated(id: string): boolean
	return not FeatureGateClient.hudVisible(id)
end

local gateHooked = false
local fireChanged: () -> ()
local function hookGate()
	if gateHooked then
		return
	end
	gateHooked = true
	FeatureGateClient.onChanged(function()
		for id, e in entries do
			e.holder.Visible = not gated(id)
		end
		fireChanged()
	end)
end

function fireChanged()
	-- coalesce a burst of registrations (Hud registers several at init) into one relayout
	if changePending then
		return
	end
	changePending = true
	task.defer(function()
		changePending = false
		for _, fn in listeners do
			task.spawn(fn)
		end
	end)
end

-- A slot's feature has had its unlock moment (QA B5: no red dot on a feature the player has not been told about).
local function announced(e: Entry): boolean
	local id = e.spec.featureId
	if not id then
		return true
	end
	return R.announced(Deps.Config.Unlocks, id, ClientState.get())
end

local function applyBadge(e: Entry, n: number?)
	e.wantN = math.max(0, math.floor(n or 0))
	local v = if announced(e) then e.wantN else 0
	if v == e.badgeN then
		return
	end
	e.badgeN = v
	if v == 0 then
		e.badge.show(false)
	else
		e.badge.set(v) -- always the count, a lone 1 included (QA ui7 round 2, N21 m2: Daily and Goals wore empty dots)
	end
end

local function startPoll()
	if pollStarted then
		return
	end
	pollStarted = true
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, e in entries do
				local fn = e.spec.badge
				if fn then
					local ok, n = pcall(fn)
					if ok then
						applyBadge(e, n)
					end
				elseif e.spec.featureId then
					applyBadge(e, e.wantN) -- re-check: the dot appears once the unlock moment has played
				end
			end
		end
	end)
end

-- Adds a side button. Registering an id twice replaces the old slot (hot reload, a feature re-registering).
function HudSlots.register(spec: SlotSpec): Slot
	assert(type(spec.id) == "string" and spec.id ~= "", "HudSlots.register needs an id")
	local old = entries[spec.id]
	if old then
		old.handle.destroy()
	end
	seq += 1
	-- pass 7: the design's order, group, colour and 3D icon win for the known HUD ids (other briefs register Skills
	-- and Goals with their own values)
	local order = (HudModel.slotOrder :: any)[spec.id] or spec.order or 100
	local group = HudModel.groupOf(spec.id, spec.group)
	local variant = if Theme7.feature[spec.id] then "feature:" .. spec.id elseif spec.id == "players" then "blue" else (spec.variant or "button")
	local iconKey = HudModel.slotIcon[spec.id] or spec.icon
	local face = Ui.button({
		Name = spec.id, label = if HudModel.captioned(group) then spec.label else "", variant = variant, icon = iconKey, layout = "stack",
		width = 60, height = 60, minSize = 44, radius = Theme7.component.hudButton.radius, elevation = 2,
		onClick = function()
			local fn = spec.onActivated
			if fn then
				fn()
			end
		end,
	}, nil)
	local holder = face.Parent
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Name = "Slot_" .. spec.id
	hookGate()
	holder.Visible = not gated(spec.id)
	-- spawn11: UiKit shows a button's holder whenever its face is shown, and Locks shows the face as soon as the
	-- server's rule opens (Index: the first tame), before FeatureGate's (the tutorial too). list() leaves a gated slot
	-- out of the layout, so it drew half off the left edge at the rail's corner. Only the gate may show a slot.
	holder:GetPropertyChangedSignal("Visible"):Connect(function()
		if holder.Visible and gated(spec.id) then
			holder.Visible = false
		end
	end)
	if container then
		holder.Parent = container
	end
	local e: Entry = {
		id = spec.id, order = order, seq = seq, spec = spec, face = face, holder = holder,
		badge = Ui.badge(face), badgeN = 0, wantN = 0, lock = nil, pulseLoop = nil, handle = nil :: any,
	}
	if spec.featureId then
		-- locked until the server's first Unlock_ push (or the retention resolver) says otherwise (review #5)
		e.lock = Locks.bind(face, spec.featureId, { name = spec.label, compact = true, defaultLocked = true, padlockPt = 24, variant = variant })
	end
	local handle: Slot = {
		button = face,
		setBadge = function(n: number?)
			applyBadge(e, n)
		end,
		pulse = function(seconds: number?)
			if e.pulseLoop then
				e.pulseLoop:cancel(false)
			end
			Motion.pop(face, { peak = 1.18 })
			local loop = Motion.breathe(face, { peak = 1.08, period = 0.6, glow = Theme7.accent.gold.base })
			e.pulseLoop = loop
			task.delay(seconds or 3.6, function()
				if e.pulseLoop == loop then
					loop:cancel(false)
					e.pulseLoop = nil
				end
			end)
		end,
		destroy = function()
			if entries[spec.id] ~= e then
				return
			end
			entries[spec.id] = nil
			if e.pulseLoop then
				e.pulseLoop:cancel(false)
			end
			if e.lock then
				e.lock.unbind()
			end
			Motion.cancelAll(face)
			holder:Destroy()
			fireChanged()
		end,
	}
	e.handle = handle
	entries[spec.id] = e
	if spec.badge or spec.featureId then
		startPoll()
	end
	fireChanged()
	return handle
end

-- Slots in display order: { id, order, button, holder, badge, featureId }.
function HudSlots.list(): { { id: string, order: number, button: any, holder: any, badge: any, featureId: string?, group: string } }
	local raw = {}
	for _, e in entries do
		if not gated(e.id) then
			table.insert(raw, e)
		end
	end
	local out = {}
	for _, e in HudModel.sortSlots(raw) do
		table.insert(out, { id = e.id, order = e.order, button = e.face, holder = e.holder, badge = e.badge, featureId = e.spec.featureId, group = HudModel.groupOf(e.id, e.spec.group) })
	end
	return out
end

function HudSlots.get(id: string): Slot?
	local e = entries[id]
	return if e then e.handle else nil
end

function HudSlots.count(): number
	local n = 0
	for _ in entries do
		n += 1
	end
	return n
end

-- What the More sheet draws for a slot (pass 10, v157): its caption, its icon and its colour.
function HudSlots.info(id: string): { label: string, icon: string?, variant: string, featureId: string? }?
	local e = entries[id]
	if not e then
		return nil
	end
	local variant = if Theme7.feature[id] then "feature:" .. id elseif id == "players" then "blue" else (e.spec.variant or "button")
	return { label = e.spec.label or id, icon = HudModel.slotIcon[id] or e.spec.icon, variant = variant, featureId = e.spec.featureId }
end

-- Runs a slot's action, as a tap on its HUD tile would (the More sheet's tiles). A locked slot does nothing here;
-- its lock look on the sheet says why.
function HudSlots.activate(id: string)
	local e = entries[id]
	if e and HudSlots.isOpen(id) and e.spec.onActivated then
		e.spec.onActivated()
	end
end

-- The badge count a slot shows right now (0 when none): the compact phone's "more" button sums its fan's.
function HudSlots.badgeCount(id: string): number
	local e = entries[id]
	return if e then e.badgeN else 0
end

-- Whether a slot can be tapped right now (registered and not behind a lock).
function HudSlots.isOpen(id: string): boolean
	local e = entries[id]
	if not e then
		return false
	end
	return e.spec.featureId == nil or not Locks.isLocked(e.spec.featureId)
end

-- Fires (deferred, coalesced) after slots are added or removed. Returns a disconnect.
function HudSlots.onChanged(fn: () -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local at = table.find(listeners, fn)
		if at then
			table.remove(listeners, at)
		end
	end
end

-- Hud only: where the slot holders live (the side button block). Seats every slot made before the HUD existed.
function HudSlots.attach(parent: Instance)
	container = parent
	for _, e in entries do
		e.holder.Parent = parent
	end
	fireChanged()
end

return HudSlots
