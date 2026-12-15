--!strict
-- Session retention on the client (pass 9; design review docs/retention9.md 3.2 and 3.3): the one Gift entry is
-- the Daily Gift tile (no new HUD tile: the phone fan stays as it was), which gains a countdown ring to the next
-- playtime gift (UI.client adds a waiting spin to its one red dot, Panels/Daily shows the gift tabs); toasts when
-- a playtime gift pays itself; the server event banner and toasts; the event line
-- in the stage strip's chip ("Lucky Hour 4:12", "Golden Flock in 2:10"); and the come-back toast on join. Only
-- draws: the server times the gifts, rolls the wheel and runs the events. Roblox runtime; the maths is
-- Logic/Sessions9 (Lune-tested). Started by Retention.client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Banners = require(UI:WaitForChild("Banners"))
local ClientState = require(UI:WaitForChild("ClientState"))
local Copy = require(UI:WaitForChild("Copy"))
local Deps = require(UI:WaitForChild("Deps"))
local Format = require(UI:WaitForChild("Format"))
local Hud = require(UI:WaitForChild("Hud")) :: any
local HudSlots = require(UI:WaitForChild("HudSlots"))
local StageStrip = require(UI:WaitForChild("StageStrip")) :: any
local Theme7 = require(UI:WaitForChild("Theme7"))
local Toasts = require(UI:WaitForChild("Toasts"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local S = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Sessions9")) :: any
local RC = require(script.Parent:WaitForChild("RetentionCopy"))
local GiftsPanel = require(script.Parent:WaitForChild("GiftsPanel"))

local Sessions = {}

local Net = Deps.Net
local Cfg = Deps.Config.Sessions
local SC = RC.sessions
local EV = Cfg.events

local RING_DOTS = 12

-- the server event as last told (ServerEvent)
local event = { id = "", endsAt = 0, nextId = "", nextAt = 0, source = "None" }
local seenEvent: { [string]: boolean } = {} -- "<id>@<endsAt>": its start was announced
local lastPulse: string? = nil
local introShown = false
local comeBackShown = false

local function defOf(id: string): any
	for _, d in EV.defs do
		if d.id == id then
			return d
		end
	end
	return nil
end

local function eventName(id: string): string
	return (SC.events.names :: any)[id] or id
end

local function report(feature: string)
	Net.send("ClientEvent", "SessionIntroShown", "1|" .. feature)
end

------------------------------------------------------------------------ the Gift tile's ring
local ring: { Frame } = {}
local ringLit = -1
local SLOT_ID = "daily"

local function slot(): any
	return HudSlots.get(SLOT_ID)
end

-- Pulses the Gift tile, unless it is still locked (the gifts pay all the same).
local function pulse(seconds: number)
	local sl = slot()
	if sl and HudSlots.isOpen(SLOT_ID) then
		sl.pulse(seconds)
	end
end

-- Twelve dots round the tile: lit ones show how close the next playtime gift is. Hidden once the ladder is done,
-- and while the tile is locked.
local function buildRing(): boolean
	local sl = slot()
	if not sl then
		return false
	end
	local face = sl.button
	for i = 1, RING_DOTS do
		local a = math.rad((i - 0.5) * 360 / RING_DOTS)
		local dot = Ui.make("Frame", {
			Name = "RingDot" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.09, 0.09),
			Position = UDim2.fromScale(0.5 + 0.42 * math.sin(a), 0.5 - 0.42 * math.cos(a)),
			BackgroundColor3 = Ui.rgb(Theme7.colours.paperWell), BackgroundTransparency = 0.35, ZIndex = 12, Visible = false,
		}, face)
		Ui.corner(dot, 99)
		ring[i] = dot
	end
	return true
end

local function refreshRing()
	if #ring == 0 then
		return
	end
	local startedAt, claimed, known = GiftsPanel.giftsState()
	local now = ClientState.serverNow()
	local _, nextUp = S.giftSummary(Cfg, startedAt, now, claimed)
	local lit = -1 -- hidden
	if known and nextUp and HudSlots.isOpen(SLOT_ID) then
		lit = math.floor(S.ringFraction(Cfg, startedAt, now, nextUp) * RING_DOTS + 1e-9)
	end
	if lit == ringLit then
		return
	end
	ringLit = lit
	for i, dot in ring do
		dot.Visible = lit >= 0
		local on = i <= lit
		dot.BackgroundColor3 = Ui.rgb(if on then Theme7.accent.gold.base else Theme7.colours.paperWell)
		dot.BackgroundTransparency = if on then 0 else 0.35
	end
end

------------------------------------------------------------------------ playtime gifts
local function onGifts(startedAt: any, claimed: any, granted: any)
	if type(startedAt) ~= "number" or type(claimed) ~= "table" then
		return
	end
	local map: { [string]: boolean } = {}
	for k, v in claimed do
		if type(k) == "string" and v == true then
			map[k] = true
		end
	end
	GiftsPanel.setGifts(startedAt, map)
	ringLit = -2 -- redraw
	refreshRing()
	GiftsPanel.render()
	if type(granted) ~= "table" or type(granted.id) ~= "string" then
		return
	end
	local what = GiftsPanel.what(granted)
	if what ~= "" then
		Toasts.showText("playtimeGift", Copy.render(SC.giftToast, { what = what }), "good", 4)
	end
	if type(granted.coins) == "number" and granted.coins > 0 then
		Hud.coinBurst(8)
	end
	pulse(3)
	-- the first-time intro: one toast with the first gift once the Gift tile is open, until the player has spun once
	local s = ClientState.get()
	local spun = s and type(s.spin) == "table" and (s.spin.total or 0) > 0
	if not introShown and not spun and HudSlots.isOpen(SLOT_ID) then
		introShown = true
		task.delay(4.5, function()
			Toasts.showText("sessionsIntro", SC.intro, "info", 7)
			report("Gifts")
		end)
	end
end

------------------------------------------------------------------------ server events
local function onEvent(id: any, endsAt: any, nextId: any, nextAt: any, source: any)
	if type(id) ~= "string" or type(endsAt) ~= "number" then
		return
	end
	local was = event.id
	event.id, event.endsAt = id, endsAt
	event.nextId = if type(nextId) == "string" then nextId else ""
	event.nextAt = if type(nextAt) == "number" then nextAt else 0
	event.source = if type(source) == "string" then source else "None"
	local now = ClientState.serverNow()
	if id ~= "" and endsAt > now then
		local key = id .. "@" .. tostring(endsAt)
		if not seenEvent[key] then
			seenEvent[key] = true
			local d = defOf(id)
			local colour = if d then (Theme7.accent[d.colour] or Theme7.accent.gold).base else Theme7.accent.gold.base
			local startedAgo = if d then now - (endsAt - d.minutes * 60) else math.huge
			-- the banner only at the start (a player joining mid-event just gets the toast)
			if startedAgo < 15 then
				Banners.showText(Copy.render(SC.events.banner, { name = eventName(id) }), colour, EV.bannerSeconds, 2)
			end
			if d then
				local does = (SC.events.does :: any)[id] or ""
				Toasts.showText("serverEvent", Copy.render(SC.events.started, { name = eventName(id), does = does, minutes = d.minutes }), "info", 6)
			end
		end
	elseif was ~= "" and id == "" then
		Toasts.showText("serverEventEnd", Copy.render(SC.events.ended, { name = eventName(was) }), "info", 3)
	end
end

-- The next event for the come-back line: this server's next event, or the next global one.
GiftsPanel.setNextEvent(function(): (string?, number?)
	if event.nextId ~= "" and event.nextAt > ClientState.serverNow() then
		return event.nextId, event.nextAt
	end
	local g = S.nextGlobal(Cfg, ClientState.serverNow())
	if g then
		return g.id, g.startsAt
	end
	return nil, nil
end)

-- The stage strip's event line, once a second.
local function refreshChip()
	local now = ClientState.serverNow()
	local phase, _, nextFlockAt = Hud.flockInfo()
	-- the flock's warning and the flock itself already own the chip; before that it is one more "next event"
	local flockAt = if phase == "Idle" and type(nextFlockAt) == "number" and nextFlockAt > 0 then nextFlockAt else nil
	local v = S.chipView(now, event.id, event.endsAt, event.nextId, event.nextAt, flockAt, EV.soonSeconds)
	if v.mode == "None" or not v.id then
		StageStrip.setEvent(nil)
		lastPulse = nil
		return
	end
	local name = eventName(v.id)
	local template = if v.mode == "Active" then SC.events.active else SC.events.soon
	local text = Copy.render(template, { name = name, time = Format.clock(v.seconds) })
	local d = defOf(v.id)
	local icon = if v.id == "GoldenFlock" then "flock" elseif d then d.icon else "clock"
	local variant = if v.id == "GoldenFlock" then "orange" elseif d then d.colour else "teal"
	StageStrip.setEvent(text, icon, variant)
	local key = S.chipPulseKey(v, EV.soonSeconds)
	if key and key ~= lastPulse then
		lastPulse = key
		StageStrip.pulseEvent(4)
	end
end

------------------------------------------------------------------------ come back
-- On join: if the free spin is waiting, say so once (the welcome back card and toasts come first).
local function comeBack()
	if comeBackShown then
		return
	end
	comeBackShown = true
	task.delay(10, function()
		if GiftsPanel.spinReady() and HudSlots.isOpen(SLOT_ID) then
			Toasts.showText("comeBack", SC.comeBack.spinReady, "info", 6)
			pulse(4)
		end
	end)
end

------------------------------------------------------------------------ start
function Sessions.start()
	Net.onEvent("GiftsState", onGifts)
	Net.onEvent("ServerEvent", onEvent)
	GiftsPanel.startTimers()
	task.spawn(function()
		ClientState.waitForReady()
		comeBack()
		local ringBuilt = false
		while true do
			local ok, err = pcall(function()
				-- the HUD makes the Daily Gift tile; it may come after this script starts
				if not ringBuilt then
					ringBuilt = buildRing()
				end
				refreshRing()
				refreshChip()
			end)
			if not ok then
				warn("Sessions: " .. tostring(err))
			end
			task.wait(1)
		end
	end)
end

return Sessions
