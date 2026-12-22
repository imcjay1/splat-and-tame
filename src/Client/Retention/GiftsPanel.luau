--!strict
-- The gift tabs (pass 9, design review docs/retention9.md 3.2): the one Gift entry is the Daily Gift tile, and its
-- panel gains two tabs after the daily gift. Spin: the daily wheel (free only, the chances always shown). Playtime:
-- the gift ladder (each gift pays itself when it comes due, so the rows only show what came and what is next). The
-- come-back line closes both. The server rolls the wheel and pays; the client only turns it to the slice it was
-- told. Panels/Daily calls renderTab. Roblox runtime; the maths is Logic/Sessions9 (Lune-tested).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local ClientState = require(UI:WaitForChild("ClientState"))
local Copy = require(UI:WaitForChild("Copy"))
local Deps = require(UI:WaitForChild("Deps"))
local Format = require(UI:WaitForChild("Format"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))
local Kit = require(UI:WaitForChild("Panels"):WaitForChild("Kit")) :: any
local Kit7 = require(UI:WaitForChild("Kit7")) :: any
local PanelModels = require(UI:WaitForChild("PanelModels")) :: any

local S = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Sessions9")) :: any
local EconBudget = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("EconBudget")) :: any
local RC = require(script.Parent.RetentionCopy)

local GiftsPanel = {}

local LIST_TOP = 4 -- Panels' list top padding (Panels/init LIST_PAD.top)
local FADE_H = 40 -- Panels' bottom fade over a list that scrolls (Panels/init)

local Cfg = Deps.Config.Sessions
local SC = RC.sessions
local P = Theme7.colours

-- Session gift state from the server's GiftsState (the Sessions client sets it).
local gifts = { startedAt = 0, claimed = {} :: { [string]: boolean }, known = false }
-- The next server event, for the come-back line: () -> (id, startsAt) or nil.
local nextEventFn: (() -> (string?, number?))? = nil

local rotNow = 0 -- the wheel's rotation, kept across renders so a re-render never jumps it
local spinningNow = false
local liveLabels: { { label: TextLabel, fn: () -> string } } = {} -- timers re-written each second while open

------------------------------------------------------------------------ shared helpers
local function num(_: string, v: any): string
	if type(v) == "number" then
		return Format.coins(v)
	end
	return tostring(v)
end

-- What a paid reward was, in words ("120 coins and an extra spin").
function GiftsPanel.what(given: any): string
	local parts: { string } = {}
	if type(given.coins) == "number" and given.coins > 0 then
		table.insert(parts, Copy.render(SC.what.coins, { coins = given.coins }, num))
	end
	if type(given.luckMinutes) == "number" and given.luckMinutes > 0 then
		table.insert(parts, Copy.render(SC.what.luck, { minutes = given.luckMinutes }))
	end
	if type(given.points) == "number" and given.points > 0 then
		table.insert(parts, Copy.render(SC.what.point, { n = given.points }))
	end
	if type(given.pod) == "string" then
		table.insert(parts, (SC.what.pod :: any)[given.pod] or SC.what.podOther)
	end
	if type(given.spins) == "number" and given.spins > 0 then
		table.insert(parts, Copy.render(SC.what.spins, { n = given.spins }))
	end
	if #parts == 0 then
		return ""
	end
	local out = parts[1]
	for i = 2, #parts do
		out = Copy.render(SC.what["and"], { a = out, b = parts[i] })
	end
	return out
end

-- A config reward as it would pay now (coins from the next gate, like the server's bundle).
-- display9: what a gift or slice pays, worked out with the server's own functions (Sessions9.gateCoins, the
-- bundle, EconBudget.sessionShare), so what a row shows is what the player gets.
function GiftsPanel.preview(reward: any, state: any): any
	local highest = if state then state.highestStage or 1 else 1
	local banked = if state and type(state.spin) == "table" then state.spin.extra or 0 else 0
	return S.preview(reward, Deps.stages.byOrder, #Deps.Config.Stages, highest, EconBudget.sessionShare(Deps.Config.EconBudget, highest),
		Cfg.spin.maxExtra - banked)
end

local function rewardWhat(reward: any): string
	return GiftsPanel.what(GiftsPanel.preview(reward, ClientState.get()))
end

function GiftsPanel.setGifts(startedAt: number, claimed: { [string]: boolean })
	gifts.startedAt, gifts.claimed, gifts.known = startedAt, claimed, true
end

function GiftsPanel.giftsState(): (number, { [string]: boolean }, boolean)
	return gifts.startedAt, gifts.claimed, gifts.known
end

function GiftsPanel.setNextEvent(fn: () -> (string?, number?))
	nextEventFn = fn
end

local function spinState(): any
	local s = ClientState.get()
	return if s and type(s.spin) == "table" then s.spin else { lastFreeDay = 0, extra = 0, total = 0 }
end

-- Whether a spin can be used now (the HUD red dot).
function GiftsPanel.spinReady(): boolean
	local ok = S.spinAvailable(spinState(), ClientState.serverNow())
	return ok
end

-- The come-back line: what is ready next time (the free spin, the next event, the gifts starting again).
function GiftsPanel.comeBackLine(): string
	local now = ClientState.serverNow()
	local cb = S.comeBack(Cfg, spinState(), now)
	local line: string
	if cb.spinIn <= 0 then
		line = SC.comeBack.spinReady
	else
		line = Copy.render(SC.comeBack.spinLater, { time = Format.away(cb.spinIn) })
	end
	local id, at = nil, nil
	if nextEventFn then
		id, at = (nextEventFn :: any)()
	end
	if id and at and at > now then
		local name = (SC.events.names :: any)[id] or id
		line ..= "\n" .. Copy.render(SC.comeBack.event, { name = name, time = Format.away(at - now) })
	end
	return line
end

local function live(label: TextLabel, fn: () -> string)
	label.Text = fn()
	table.insert(liveLabels, { label = label, fn = fn })
end

------------------------------------------------------------------------ the wheel
-- The wheel, `d` px, in `row` at `pos` (top-left, or top-centre with anchor).
local function wheel(row: Frame, d: number, pos: UDim2, anchor: Vector2): (Frame, { GuiObject })
	local segs = Cfg.spin.segments
	local n = #segs
	local disc = Ui.make("Frame", {
		Name = "Wheel", AnchorPoint = anchor, Position = pos, Size = UDim2.fromOffset(d, d),
		BackgroundColor3 = Ui.rgb(Theme7.accent.violet.top), ZIndex = 3,
	}, row)
	Ui.corner(disc, d)
	Ui.stroke(disc, 4, P.ink)
	local spinner = Ui.make("Frame", {
		Name = "Spinner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), Rotation = rotNow % 360, ZIndex = 4,
	}, disc)
	local tileD = math.floor(d * 0.21)
	local r = (d / 2 - tileD / 2 - 8) / d
	local tiles: { GuiObject } = {}
	for i, seg in segs do
		local a = math.rad((i - 0.5) * 360 / n)
		local ramp = Theme7.accent[seg.colour] or Theme7.accent.gold
		local tile = Ui.make("Frame", {
			Name = "Slice_" .. seg.id, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + r * math.sin(a), 0.5 - r * math.cos(a)), Size = UDim2.fromOffset(tileD, tileD),
			BackgroundColor3 = Ui.rgb(ramp.base), ZIndex = 5,
		}, spinner)
		Ui.corner(tile, tileD)
		Ui.stroke(tile, 3, P.ink)
		local icon = Kit.icon(tile, seg.icon, math.floor(tileD * 0.66))
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.ZIndex = 6
		tiles[i] = tile
	end
	-- the hub and the pointer stay still while the spinner turns under them
	local hubD = math.floor(d * 0.26)
	local hub = Ui.make("Frame", {
		Name = "Hub", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(hubD, hubD),
		BackgroundColor3 = Ui.rgb(P.paper), ZIndex = 7,
	}, disc)
	Ui.corner(hub, hubD)
	Ui.stroke(hub, 3, P.ink)
	local hubIcon = Kit.icon(hub, "chest", math.floor(hubD * 0.7))
	hubIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	hubIcon.Position = UDim2.fromScale(0.5, 0.5)
	hubIcon.ZIndex = 8
	local pointer = Kit.icon(disc, "arrow_right", math.floor(d * 0.16))
	pointer.Name = "Pointer"
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Position = UDim2.new(0.5, 0, 0, 2)
	pointer.Rotation = 90 -- the arrow points down at the top slice
	pointer.ZIndex = 9
	return spinner, tiles
end

local function spinTab(content: Instance, api: any): { GuiObject }
	local items: { GuiObject } = {}
	local segs = Cfg.spin.segments
	local n = #segs
	-- the wheel, its status line and the Spin button all show without scrolling (PanelModels.spinLayout; QA pass 9
	-- m6): beside the wheel on a wide list, under it on a narrow one; the chances follow below
	local minTouch = api.minTouch or 56
	local btnW = math.min(260, api.contentW or 260)
	local lay = PanelModels.spinLayout(api.contentW or 300, api.contentH or 340, minTouch, btnW, LIST_TOP, Kit7.bleed("row").top,
		Kit7.space("card"), FADE_H)
	local row = Kit.row(content, lay.rowH, 1)
	table.insert(items, row)
	local side = lay.mode == "side"
	local spinner, tiles
	if side then
		-- the arrow stands 8 % of the wheel above its rim: the wheel gives it that much, or it sits on the tabs
		local up = math.floor(lay.d * 0.08)
		spinner, tiles = wheel(row, lay.d - up, UDim2.fromOffset(lay.status.x - PanelModels.SPIN.sideGap - lay.d + math.floor(up / 2), up), Vector2.zero)
	else
		spinner, tiles = wheel(row, lay.d, UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0))
	end
	local rowTop = LIST_TOP + Kit7.bleed("row").top -- the row's content top, in list coordinates

	local st = spinState()
	local ready, kind = S.spinAvailable(st, api.serverNow())
	local status: Frame
	if side then
		status = Ui.make("Frame", { Name = "Status", BackgroundTransparency = 1, Size = UDim2.fromOffset(lay.status.w, lay.status.h),
			Position = UDim2.fromOffset(lay.status.x, lay.status.y - rowTop) }, row)
	else
		status = Kit.row(content, PanelModels.SPIN.statusH, 2)
	end
	local statusLabel = Kit.fit(status, "", Kit.type("bodyL"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
	live(statusLabel, function(): string
		local s = spinState()
		local ok, k = S.spinAvailable(s, ClientState.serverNow())
		if ok and k == "Free" then
			return SC.spinFree
		elseif ok then
			return Copy.render(SC.spinExtra, { n = s.extra })
		end
		return Copy.render(SC.spinNext, { time = Format.clock(S.nextFreeIn(s, ClientState.serverNow())) })
	end)
	if not side then
		table.insert(items, status)
	end

	local btnRow: Frame
	if side then
		btnRow = Ui.make("Frame", { Name = "SpinAction", BackgroundTransparency = 1, Size = UDim2.fromOffset(lay.colW, lay.button.h),
			Position = UDim2.fromOffset(lay.status.x, lay.button.y - rowTop) }, row)
	else
		btnRow = Kit.row(content, minTouch, 3)
	end
	local function onSpin()
		if spinningNow then
			return
		end
		spinningNow = true
		-- the spin state patch would re-render the panel and reset the wheel mid-turn
		api.pauseRender(7)
		local res = api.net.invoke("SpinWheel")
		if not res or not res.ok or type(res.data) ~= "table" then
			spinningNow = false
			api.toasts.showCode(if res then res.code else "Invalid")
			api.resumeRender()
			return
		end
		local data = res.data
		local seg = math.clamp(tonumber(data.segment) or 1, 1, n)
		local target = S.landingRotation(rotNow, seg, n, 5)
		local lastSeg = S.segmentAt(spinner.Rotation, n)
		local conn = spinner:GetPropertyChangedSignal("Rotation"):Connect(function()
			local now = S.segmentAt(spinner.Rotation, n)
			if now ~= lastSeg then
				lastSeg = now
				api.audio.play("spinTick", 0.35, 0.03) -- a tick per slice, slowing with the wheel (pass 9 audio: its own key)
			end
		end)
		statusLabel.Text = SC.spinning
		-- finish once: when the turn ends, or after it should have (the panel may close and cancel the tween)
		local finished = false
		local function finish()
			if finished then
				return
			end
			finished = true
			conn:Disconnect()
			rotNow = target % 360
			if spinner.Parent then
				spinner.Rotation = rotNow
			end
			spinningNow = false
			local tile = tiles[seg]
			local shown = tile ~= nil and tile.Parent ~= nil
			if shown then
				Motion.pop(tile, { peak = 1.3 })
				Motion.confetti(Kit.centre(tile), 24, { Theme7.accent.gold.top, Theme7.accent.violet.top, P.white })
			end
			api.audio.play("spinWin", 0.8) -- pass 9 audio: the wheel's win (Config.Sounds)
			local what = GiftsPanel.what(data)
			if what ~= "" then
				api.toasts.showText("spinWon", Copy.render(SC.won, { what = what }), "good", 4)
			end
			if type(data.coins) == "number" and data.coins > 0 then
				local coinsAt = api.coinsTarget()
				if shown and coinsAt then
					Motion.flyTo(Kit.centre(tile), coinsAt, "coin", 10, {})
				else
					api.coinBurst(10)
				end
			end
			task.delay(1.2, function()
				api.resumeRender()
			end)
		end
		Motion.tween(spinner, 4.2, "decel", { Rotation = target }):onDone(finish)
		task.delay(4.6, finish)
	end
	Kit.action(btnRow, api, SC.spin, ready and not spinningNow, onSpin, {
		variant = "green", width = btnW, breathe = ready and kind ~= nil,
		Position = UDim2.fromScale(0.5, 0), AnchorPoint = Vector2.new(0.5, 0),
	})
	if not side then
		table.insert(items, btnRow)
	end

	-- the chances, always on show (kid-safe: every slice wins something)
	table.insert(items, Kit.section(content, SC.chances, 4))
	local odds = S.oddsPercent(segs)
	for i, seg in segs do
		local r = Kit.row(content, 30, 4 + i)
		local icon = Kit.icon(r, seg.icon, 26)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 4, 0.5, 0)
		-- the slice's name and what it pays now (coins: the amount the server will pay at this stage)
		local label = (SC.segments :: any)[seg.id] or seg.id
		local paid = GiftsPanel.preview(seg.reward, api.state())
		if paid.coins then
			label = Copy.render(SC.sliceCoins, { name = label, coins = Format.coins(paid.coins) })
		end
		Kit.fit(r, label, Kit.type("body"), P.ink, Enum.TextXAlignment.Left,
			UDim2.new(0.7, -40, 1, 0), UDim2.fromOffset(38, 0))
		Kit.fit(r, Copy.render(SC.chanceRow, { pct = odds[i] }), Kit.type("label"), P.inkSoft, Enum.TextXAlignment.Right,
			UDim2.new(0.3, -4, 1, 0), UDim2.fromScale(0.7, 0))
		table.insert(items, r)
	end
	return items
end

------------------------------------------------------------------------ the playtime ladder
local function playtimeTab(content: Instance, api: any): { GuiObject }
	local items: { GuiObject } = {}
	local startedAt, claimed = gifts.startedAt, gifts.claimed
	local head = Kit.row(content, 30, 1)
	local headLabel = Kit.fit(head, "", Kit.type("bodyL"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
	live(headLabel, function(): string
		local _, nextUp = S.giftSummary(Cfg, startedAt, ClientState.serverNow(), claimed)
		if not nextUp then
			return SC.giftsDone
		end
		return Copy.render(SC.giftsNext, { time = Format.clock(nextUp.remaining) })
	end)
	table.insert(items, head)
	local rowH = math.max(api.minTouch or 56, 52)
	for i, g in Cfg.gifts do
		local card = Kit.card(content, rowH, "card", 1 + i)
		local icon = Kit.icon(card, g.icon, math.floor(rowH * 0.62))
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 10, 0.5, 0)
		icon.ZIndex = 5
		local at = Kit.fit(card, Copy.render(SC.giftAt, { minute = g.minute }), Kit.type("label"), P.inkSoft, Enum.TextXAlignment.Left,
			UDim2.new(0, 64, 1, 0), UDim2.fromOffset(rowH * 0.62 + 18, 0))
		at.ZIndex = 5
		local what = Kit.fit(card, rewardWhat(g.reward), Kit.type("body"), P.ink, Enum.TextXAlignment.Left,
			UDim2.new(0.62, -(rowH * 0.62 + 90), 1, 0), UDim2.fromOffset(rowH * 0.62 + 86, 0))
		what.ZIndex = 5
		local state = Kit.fit(card, "", Kit.type("label"), P.inkSoft, Enum.TextXAlignment.Right,
			UDim2.new(0.38, -12, 1, 0), UDim2.fromScale(0.62, 0))
		state.ZIndex = 5
		live(state, function(): string
			if claimed[g.id] then
				return SC.giftGot
			end
			local readyAt = startedAt + g.minute * 60
			return Copy.render(SC.giftIn, { time = Format.clock(readyAt - ClientState.serverNow()) })
		end)
		if claimed[g.id] then
			state.TextColor3 = Ui.rgb(Theme7.accent.green.onLight)
		end
		table.insert(items, Kit.holder(card))
	end
	return items
end

------------------------------------------------------------------------ the tabs in the Daily Gift panel
-- Design review 3.2: "the one Gift HUD entry". The existing Daily Gift tile is that entry, so its panel (Panels/Daily,
-- panel name "daily") gains these two tabs after its own and keeps its one red dot (UI.client adds a waiting spin).
GiftsPanel.PANEL = "daily"
GiftsPanel.tabs = { { label = SC.tabs[1], icon = "chest" }, { label = SC.tabs[2], icon = "clock" } }

-- Renders gift tab `tab` (1 Spin, 2 Playtime) into the Daily panel's list, with the come-back line under it.
function GiftsPanel.renderTab(tab: number, content: Instance, api: any)
	liveLabels = {}
	local items = if tab == 1 then spinTab(content, api) else playtimeTab(content, api)
	local cb = Kit.row(content, 52, 40)
	local cbl = Kit.label(cb, "", Kit.type("body"), P.inkSoft, Enum.TextXAlignment.Center, true)
	live(cbl, GiftsPanel.comeBackLine)
	table.insert(items, cb)
	Kit.enter(items, api)
end

local panels: any = nil
local function host(): any
	if panels then
		return panels
	end
	local ok, Pn = pcall(require, UI:WaitForChild("Panels"))
	if ok and type(Pn) == "table" and (Pn :: any).open then
		panels = Pn
	end
	return panels
end

-- The timers tick while a gift tab is open (text only; nothing re-renders). Started once by the Sessions client.
function GiftsPanel.startTimers()
	task.spawn(function()
		while true do
			task.wait(1)
			local Pn = host()
			if Pn and Pn.current() == GiftsPanel.PANEL and not spinningNow then
				for _, l in liveLabels do
					if l.label.Parent then
						local okT, text = pcall(l.fn)
						if okT and l.label.Text ~= text then
							l.label.Text = text
						end
					end
				end
			end
		end
	end)
end

-- The Daily panel's tab index of gift tab `tab` (its own Daily tab is first).
local function panelTab(tab: number): number
	return tab + 1
end

-- Opens the Daily Gift panel on a gift tab: Spin when a spin is waiting, else Playtime (or the gift tab asked for).
function GiftsPanel.open(tabIndex: number?)
	local Pn = host()
	if not Pn then
		return
	end
	local tab = panelTab(tabIndex or (if GiftsPanel.spinReady() then 1 else 2))
	if Pn.current() == GiftsPanel.PANEL then
		if Pn.setTab then
			Pn.setTab(tab)
		end
		return
	end
	Pn.open(GiftsPanel.PANEL, { tab = tab })
end

function GiftsPanel.isOpen(): boolean
	local Pn = host()
	return Pn ~= nil and Pn.current() == GiftsPanel.PANEL
end

-- Re-render after new gift state (the ladder's paid marks).
function GiftsPanel.render()
	local Pn = host()
	if GiftsPanel.isOpen() and not spinningNow and Pn.refresh then
		Pn.refresh()
	end
end

return GiftsPanel
