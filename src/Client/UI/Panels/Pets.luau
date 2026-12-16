--!strict
-- Pets panel: ONE page, no tabs, in the large window (owner request, 14 and 15 Dec 2026: "integrated all into one
-- single page", "UI should take up more of the screen"). Layout is PetsUi/PageLayout (pure, Lune-tested: nothing
-- closer than 8 pt):
--   PC and tablet: the team strip across the top, then three columns that never scroll: the grid (Sort and Show
--          above it; tiles with level, stars, the Shiny/Gold mark and an action badge; the last tile is "Get more
--          pets", which opens Shop > Eggs), the selected pet's DetailCard (render, name, level, rarity, power, XP,
--          Equip, Level up, Release) and the Upgrade card (UpgradeSection: Fuse as a three-step ladder with its
--          progress button and the Substitutes switch).
--   phones: the strip (44 pt slots) and ONE filter button (Sort / Show menu) head the grid column; the detail column
--          is a compact card with the render, Equip / Level up /
--          Release in one row and the ladder strip all on its first screen.
-- Rules and prices come from Shared/Logic/Design4 through PetsModel and FuseModel; the server (EquipPet, UpgradePet,
-- FusePet, ReleaseCreature) decides. Refusals are said in the panel (Panels.notice). Roblox runtime.

local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local PenRest = require(script.Parent.Parent.PenRest)
local PetView = require(script.Parent.Parent.PetView)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetsUi = script.Parent.Parent.PetsUi
local PetsCopy = require(PetsUi.PetsCopy)
local PetsModel = require(PetsUi.PetsModel)
local FuseModel = require(PetsUi.FuseModel)
local PetsDeps = require(PetsUi.PetsDeps)
local PetCard = require(PetsUi.PetCard)
local DetailCard = require(PetsUi.DetailCard)
local UpgradeSection = require(PetsUi.UpgradeSection)
local PageLayout = require(PetsUi.PageLayout)
local PetsNet = require(PetsUi.PetsNet)
local PetsHud = require(PetsUi.PetsHud)
local Forge = require(PetsUi.Forge)
local NewPets = require(PetsUi.NewPets)
local HatchCopy = require(script.Parent.Parent.HatchCopy)
local ClientEvents = require(script.Parent.Parent.ClientEvents)

local T7 = require(script.Parent.Parent.Theme7)

local INK, INK_SOFT = T7.colours.ink, T7.colours.inkSoft
local petsCfg = Deps.Config.Pets
local session = PetsDeps.session
local TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }
local slotTiles: { GuiObject } = {}
local focusUpgrade = false -- the Fusion Forge opens the page scrolled to the Upgrade card

local function at(r: PageLayout.Rect): (UDim2, UDim2)
	return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

-- A refusal said in the panel (Panels.notice); a toast only when no panel is up. Panels is this module's parent,
-- required lazily (it is still loading when this module loads).
local function notice(api: any, text: string, tone: string?)
	local ok, P = pcall(function(): any
		return require(script.Parent :: any)
	end)
	if ok and P and P.notice and P.notice(text, tone or "bad") then
		return
	end
	api.toasts.showText("Pets", text, tone or "bad", 2)
end

------------------------------------------------------------------------ the pass offer
-- The Pet Slots pass is offered on the strip's locked slot, never during the onboarding flow (design 7; QA pass 4,
-- B1), and only once every open slot is in use, when more slots would actually help.
local function onboardingActive(): boolean
	local client = script.Parent.Parent.Parent -- Client/UI/Panels -> Client
	local folder = client and client:FindFirstChild("Onboarding")
	local mod = folder and folder:FindFirstChild("OnboardingState")
	if not (mod and mod:IsA("ModuleScript")) then
		return false
	end
	local ok, active = pcall(function(): boolean
		return (require(mod) :: any).isActive() == true
	end)
	return not ok or active -- unreadable onboarding state: stay on the safe side and hide the offer
end

local function passOffer(api: any, slots: { PetView.Slot }): boolean
	local product = api.config.ProductById[petsCfg.passProductId]
	local state = api.state()
	if not product or (state.passes or {})[product.id] then
		return false
	end
	local open = PetView.openSlots(slots)
	local equipped = #((state.pets and state.pets.equipped) or {})
	return open > 0 and not (equipped < open) and not onboardingActive()
end

------------------------------------------------------------------------ team strip
-- The slots the strip shows: every open slot, then one locked slot (the pass slot when the offer is up, else the
-- next one a stage opens).
local function shownSlots(api: any, slots: { PetView.Slot }): { PetView.Slot }
	local out: { PetView.Slot } = {}
	local offer = passOffer(api, slots)
	local nextLocked: PetView.Slot? = nil
	for _, s in slots do
		if s.status ~= "locked" then
			table.insert(out, s)
		elseif nextLocked == nil or (offer and s.unlock == "pass" and nextLocked.unlock ~= "pass") then
			nextLocked = s
		end
	end
	if nextLocked then
		table.insert(out, nextLocked)
	end
	return out
end

local function slotCell(parent: Instance, api: any, slot: PetView.Slot, r: PageLayout.Rect, byUid: { [string]: PetsModel.Card }): GuiObject
	local holder = Ui.make("Frame", { Name = "Slot" .. slot.index, BackgroundTransparency = 1, Position = UDim2.fromOffset(r.x, r.y), Size = UDim2.fromOffset(r.w, r.h), ZIndex = 5 }, parent)
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, holder)
	local card = if slot.uid then byUid[slot.uid] else nil
	if card then
		PetCard.block(holder, api, { creatureId = card.creatureId, rarity = card.rarity, name = "", look = card.look, lookIcon = true, selected = card.uid == session.selected, z = 5 })
		Motion.press(hit, { face = holder })
		hit.Activated:Connect(function()
			api.audio.play("uiClick", 0.5)
			session.selected = card.uid
			api.refresh()
		end)
	elseif slot.status == "empty" then
		-- an empty slot: a dashed well with a plus
		local well = Ui.make("Frame", { Name = "Empty", BackgroundColor3 = Ui.rgb(T7.colours.paperWell), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, holder)
		Ui.corner(well, T7.component.slot.radius)
		local st = Ui.stroke(well, T7.component.slot.outline, INK_SOFT)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pcall(function()
			(st :: any).DashPattern = { 6, 5 } -- a dashed outline where the engine has it; solid otherwise
		end)
		local plus = Ui.icon("plus", math.floor(r.w * 0.45), nil, well)
		plus.AnchorPoint = Vector2.new(0.5, 0.5)
		plus.Position = UDim2.fromScale(0.5, 0.5)
		plus.ZIndex = 6
		hit.Activated:Connect(function()
			notice(api, PetsCopy.ui7.slotHint, "info")
		end)
	else
		local pass = slot.unlock == "pass"
		local _, tile = Blocks7.block(holder, { ramp = "grey", radius = T7.component.slot.radius, outline = T7.outline.normal, edge = 3, bevel = false,
			Size = UDim2.fromScale(1, 1), ZIndex = 5, Name = "Locked" })
		local lock = Blocks7.icon(if pass then "shop_petslots" else "lock", math.floor(r.w * 0.55), tile)
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.5)
		lock.ZIndex = 6
		hit.Activated:Connect(function()
			if pass then
				api.open("shop", { tab = 1 })
			elseif slot.stage then
				notice(api, PetsCopy.render(PetsCopy.ui7.slotLocked, { stage = slot.stage.displayName }), "info")
			end
		end)
	end
	return holder
end

-- compact: the mode alone ("Power", "All")
local function sortChip(parent: Instance, api: any, r: PageLayout.Rect, isSort: boolean, compact: boolean?): GuiObject
	local mode = if isSort then (PetsCopy.sort :: any)[session.sort] or session.sort else (PetsCopy.filter :: any)[session.filter] or session.filter
	local text = if compact then mode elseif isSort then PetsCopy.render(PetsCopy.sort.label, { mode = mode }) else PetsCopy.render(PetsCopy.filter.label, { mode = mode })
	local holder = Blocks7.button(parent, {
		variant = "quiet", text = text, token = "label", form = api.form, Name = if isSort then "Sort" else "Show",
		Size = UDim2.fromOffset(r.w, r.h), Position = UDim2.fromOffset(r.x, r.y), ZIndex = 6, audio = api.audio,
		onClick = function()
			if isSort then
				session.sort = PetsModel.cycle(PetsModel.SORTS, session.sort)
			else
				session.filter = PetsModel.cycle(PetsModel.FILTERS, session.filter)
			end
			api.refresh()
		end,
	})
	return holder
end

local function teamStrip(parent: Instance, api: any, P: PageLayout.Page, shown: { PetView.Slot }, cards: { PetsModel.Card }, depsNow: PetsModel.Deps): GuiObject
	local S = P.strip
	local holder, face = Blocks7.block(parent, { ramp = "paper", radius = T7.radius.card, outline = T7.outline.normal, edge = T7.edge.card, bevel = false,
		Size = UDim2.fromOffset(S.rect.w, S.rect.h), ZIndex = 3, Name = "Team" })
	local byUid: { [string]: PetsModel.Card } = {}
	for _, c in cards do
		byUid[c.uid] = c
	end
	local used, open = 0, 0
	for _, s in shown do
		if s.status == "equipped" then
			used += 1
		end
		if s.status ~= "locked" then
			open += 1
		end
	end
	-- "Team" and "2 of 3 out", ink on paper (phones give this room to the Equip best crown)
	if S.label.w > 0 then
		local lp, ls = at(S.label)
		local labels = Ui.make("Frame", { Name = "Label", BackgroundTransparency = 1, Position = lp, Size = ls, ZIndex = 5 }, face)
		Blocks7.text(labels, { text = PetsCopy.ui7.teamTitle, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0.55, 0), ZIndex = 6, fit = true })
		Blocks7.text(labels, { text = PetsCopy.render(PetsCopy.ui7.teamOut, { n = used, max = open }), token = "label", form = api.form, colour = T7.accent.pink.onLight,
			align = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0.45, 0), Position = UDim2.fromScale(0, 0.55), ZIndex = 6, fit = true })
	end
	-- pass 9: Equip best. Green when it would change the team, quiet when the best pets are already out.
	local differs = PetsModel.bestDiffers(cards, open)
	local bp0, bs0 = at(S.best)
	local compactBest = S.label.w <= 0
	Blocks7.button(face, {
		variant = if differs then "primary" else "quiet", text = if compactBest then "" else HatchCopy.equipBest, icon = "crown", token = "label", form = api.form,
		Name = "EquipBest", Size = bs0, Position = bp0, ZIndex = 6, audio = api.audio,
		onClick = function()
			if not differs then
				notice(api, HatchCopy.equipBestSame, "info")
				Deps.Net.send("ClientEvent", "EquipBestUsed", ClientEvents.equipBestUsed(false, "strip"))
				return
			end
			local res = PetsNet.equipBest(api)
			Deps.Net.send("ClientEvent", "EquipBestUsed", ClientEvents.equipBestUsed(res ~= nil and res.ok == true, "strip"))
			if res and res.ok then
				notice(api, HatchCopy.equipBestDone, "good")
			end
		end,
	})
	table.clear(slotTiles)
	for i, s in shown do
		local r = S.slots[i]
		if r then
			table.insert(slotTiles, slotCell(face, api, s, r, byUid))
		end
	end
	-- the team's biggest boost, in green, at the right (dropped on a portrait phone, where the slots need the room)
	if S.boost.w > 0 then
		local team = PetsModel.team(cards, depsNow)
		local best, bestTrait = 0, nil :: string?
		for _, t in TRAITS do
			local v = team.boosts[t] or 0
			if v > best then
				best, bestTrait = v, t
			end
		end
		local bp, bs = at(S.boost)
		local box = Ui.make("Frame", { Name = "Boost", BackgroundTransparency = 1, Position = bp, Size = bs, ZIndex = 5 }, face)
		Blocks7.text(box, { text = PetsCopy.ui7.teamBoost, token = "label", form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Right,
			Size = UDim2.new(1, 0, 0.45, 0), ZIndex = 6, fit = true })
		local v = Blocks7.text(box, { text = if bestTrait then "+" .. PetsModel.percent(best) .. " " .. string.lower(PetCard.traitName(bestTrait)) else PetsCopy.ui7.teamBoostNone,
			token = "heading", form = api.form, colour = T7.accent.green.onLight, align = Enum.TextXAlignment.Right,
			Size = UDim2.new(1, 0, 0.55, 0), Position = UDim2.fromScale(1, 0.45), ZIndex = 6, fit = true })
		v.AnchorPoint = Vector2.new(1, 0.5)
		v.Position = UDim2.new(1, 0, 0.72, 0)
	end
	return holder
end

-- First empty slot (or the first slot): where an equipped pet flies.
local function slotTarget(): GuiObject?
	for _, t in slotTiles do
		if t.Parent and t:FindFirstChild("Empty") then
			return t
		end
	end
	return slotTiles[1]
end

------------------------------------------------------------------------ the filter button (landscape phones)
-- One option chip in the menu: blue when it is the current one (blue is selection).
local function optionChip(parent: Instance, api: any, text: string, on: boolean, x: number, y: number, w: number, h: number, pick: () -> ())
	Blocks7.button(parent, {
		variant = if on then "secondary" else "quiet", text = text, token = "label", form = api.form, Name = "Option_" .. text,
		Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, y), ZIndex = 24, audio = api.audio, onClick = pick,
	})
end

-- The small Sort / Show menu: a paper card over a light scrim in the panel overlay; a tap on an option sets it and
-- closes the menu, a tap outside closes it.
local function openFilterMenu(api: any)
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	local dim = Instance.new("TextButton")
	dim.Name = "FilterDim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Ui.rgb(T7.colours.scrim)
	dim.BackgroundTransparency = 0.6
	dim.ZIndex = 20
	dim.Parent = overlay
	dim.Activated:Connect(function()
		api.clearOverlay()
	end)
	local pad, gap, chipH, cols = 16, 14, 40, 3
	local W = math.min(380, (api.windowW or 400) - 32)
	local cw = math.floor((W - pad * 2 - gap * (cols - 1)) / cols)
	local function rowsOf(n: number): number
		return math.ceil(n / cols)
	end
	local headH = 24
	local sortH = rowsOf(#PetsModel.SORTS) * (chipH + gap) - gap
	local showH = rowsOf(#PetsModel.FILTERS) * (chipH + gap) - gap
	local H = pad + headH + 8 + sortH + 16 + headH + 8 + showH + pad
	local _, card = Blocks7.block(dim, { ramp = "paper", radius = T7.radius.card, outline = T7.outline.normal, edge = T7.edge.card, bevel = false,
		className = "TextButton", Size = UDim2.fromOffset(W, H + T7.edge.card), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 22, Name = "FilterMenu" })
	local y = pad
	local function section(title: string, list: { string }, copy: any, current: string, set: (string) -> ())
		Blocks7.text(card, { text = title, token = "label", form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(W - pad * 2, headH), Position = UDim2.fromOffset(pad, y), ZIndex = 24, fit = true })
		y += headH + 8
		for i, mode in list do
			local col = (i - 1) % cols
			local row = math.floor((i - 1) / cols)
			optionChip(card, api, copy[mode] or mode, mode == current, pad + col * (cw + gap), y + row * (chipH + gap), cw, chipH, function()
				set(mode)
				api.clearOverlay()
				api.refresh()
			end)
		end
		y += rowsOf(#list) * (chipH + gap) - gap + 16
	end
	section(PetsCopy.ui7.sortTitle, PetsModel.SORTS, PetsCopy.sort, session.sort, function(m: string)
		session.sort = m
	end)
	section(PetsCopy.ui7.showTitle, PetsModel.FILTERS, PetsCopy.filter, session.filter, function(m: string)
		session.filter = m
	end)
	Motion.pop(card, { peak = 1.04 })
end

local function filterButton(parent: Instance, api: any, r: PageLayout.Rect): GuiObject
	local holder, face = Blocks7.button(parent, {
		variant = "quiet", text = "", form = api.form, Name = "Filter",
		Size = UDim2.fromOffset(r.w, r.h), Position = UDim2.fromOffset(r.x, r.y), ZIndex = 6, audio = api.audio,
		onClick = function()
			openFilterMenu(api)
		end,
	})
	-- QA pass 9 (phone): through the empty label row the icon came out blank, a white tile beside the team row. The
	-- icon is drawn straight on the face, centred, at most 70 % of the face.
	local content = face:FindFirstChild("Content")
	if content then
		content:Destroy()
	end
	local ic = Blocks7.icon("leaderboard", math.floor(math.min(r.w, r.h - T7.component.button.edge) * 0.7), face)
	ic.Name = "FilterIcon"
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 8
	return holder
end

------------------------------------------------------------------------ the grid
-- The last tile: "Get more pets" (pink is pets and eggs), the pen count under it. It opens Shop > Eggs.
local function getMoreTile(parent: Instance, api: any, r: PageLayout.Rect, owned: number, cap: number, order: number): GuiObject
	local holder, face = Blocks7.block(parent, { ramp = "pink", radius = T7.radius.card, outline = T7.outline.normal, edge = T7.edge.card, bevel = false,
		className = "TextButton", Size = UDim2.fromOffset(r.w, r.h), Position = UDim2.fromOffset(r.x, r.y), ZIndex = 4, Name = "GetMore", LayoutOrder = order })
	local L = PageLayout.tile(r.w, r.h, T7.edge.card)
	local art = Blocks7.icon("egg", L.art.w, face)
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.new(0.5, 0, 0, L.art.y)
	art.ZIndex = 6
	-- white with the ink stroke: it sits on pink, not on paper
	Blocks7.text(face, { text = PetsCopy.ui7.getMore, token = "label", form = api.form, colour = T7.colours.white, onColour = true,
		Size = UDim2.fromOffset(L.name.w, L.name.h), Position = UDim2.fromOffset(L.name.x, L.name.y), ZIndex = 6, fit = true })
	Blocks7.text(face, { text = PetsCopy.render(PetsCopy.ui7.count, { n = owned, max = cap }), token = "micro", form = api.form, colour = T7.colours.white, onColour = true,
		Size = UDim2.fromOffset(L.name.w, L.stars.h + 4), Position = UDim2.fromOffset(L.name.x, L.look.y), ZIndex = 6, fit = true })
	local btn = face :: any
	Blocks7.pressable(btn, face)
	btn.Activated:Connect(function()
		api.audio.play("uiClick", 0.5)
		api.open("shop", { tab = 3 })
	end)
	return holder
end

local function renderGrid(parent: Instance, api: any, P: PageLayout.Page, state: any, depsNow: PetsModel.Deps, cards: { PetsModel.Card }): GuiObject
	local g = P.grid
	local wp, ws = at(g.well)
	local wellHolder, well = Ui.well({ Name = "GridWell", Position = wp, Size = ws, ZIndex = 3 }, parent)
	-- a kit scroll area inside the well: it grows only down the scroll (the tiles keep g.pad of air at the sides)
	local scroll = Ui.scrollArea({
		Name = "Grid", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.fromOffset(0, g.contentH),
		AutomaticCanvasSize = Enum.AutomaticSize.None, ScrollBarThickness = 6, ScrollBarImageColor3 = Ui.rgb(T7.colours.inkFaint),
		ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 4,
	}, well, { x = 0, y = 0 })
	local coins = api.coins()
	local upgradeOpen = not PetsDeps.locked("PetUpgrade")
	local fuseOpen = not PetsDeps.locked("Fusion")
	-- what can be done with a pet right now, for its badge and the "Ready" filter
	local function actionFor(c: PetsModel.Card): string?
		local canLevel = upgradeOpen and not c.atCap and c.xpReady and coins >= c.upgradeCost
		local canStar, canFuse = false, false
		if fuseOpen then
			for _, a in FuseModel.actions(c, state, depsNow, session.substitute == true, coins) do
				if a.ready and not PetsDeps.locked(a.featureId) then
					if a.action == "Star" then
						canStar = true
					else
						canFuse = true
					end
				end
			end
		end
		return PageLayout.badge(canLevel, canStar, canFuse)
	end
	local rest = PenRest.get(state)
	local list = PetsModel.filter(PetsModel.sort(cards, session.sort), session.filter, function(c: PetsModel.Card): boolean
		return actionFor(c) ~= nil
	end)
	local cells: { GuiObject } = {}
	-- "Get more pets" is the FIRST tile, so it is in view however far the collection scrolls (QA ui8)
	local more = PageLayout.cell(g, 1)
	table.insert(cells, getMoreTile(scroll, api, more, #cards, state.penCapacity or #cards, 1))
	for i, r in list do
		local c = r
		local rect = PageLayout.cell(g, i + 1)
		local cell = PetCard.tile(scroll, api, c, {
			width = rect.w, height = rect.h, order = i + 1, selected = c.uid == session.selected, action = actionFor(c),
			-- over pen capacity: it earns nothing until there is room (it still works as a pet)
			resting = rest.set[r.uid] == true, restingText = Copy.panels.restingTag, audio = api.audio,
			newTag = if NewPets.isNew(c.uid) then HatchCopy.newTag else nil,
			onTap = function()
				if session.selected == c.uid then
					-- second tap on the selected pet: equip or unequip it
					PetsNet.equip(api, c.uid, not c.equipped)
				else
					session.selected = c.uid
					if NewPets.seen(c.uid) then -- looked at: the NEW tag goes, and stays gone (saved)
						Deps.Net.send("HatchSeen", "pet", c.uid)
					end
					api.refresh()
				end
			end,
		})
		cell.Position = UDim2.fromOffset(rect.x, rect.y)
		if i <= 11 then
			table.insert(cells, cell)
		end
	end
	local last = PageLayout.cell(g, #list + 1)
	Ui.setCanvasHeight(scroll, last.y + last.h + g.pad)
	scroll.ScrollBarThickness = if last.y + last.h + g.pad > g.well.h then 6 else 0
	if api.firstRender and #cells > 0 then
		Motion.entrance(cells, { step = 0.035, cap = 12 })
	end
	return wellHolder
end

------------------------------------------------------------------------ the detail column
local function renderDetail(parent: Instance, api: any, P: PageLayout.Page, state: any, depsNow: PetsModel.Deps, selected: PetsModel.Card?): GuiObject
	local col = P.detailCol
	local cp, cs = at(col)
	-- three columns: everything fits, so no scroll bar at all; otherwise the column scrolls (phones: below the
	-- first screen only)
	local scrolls = P.detailContentH > col.h
	-- a kit scroll area: the cards fill the column's width, and their outline and edge draw past it (iPad 16 Dec)
	local scroll = Ui.scrollArea({
		Name = "DetailColumn", BackgroundTransparency = 1, BorderSizePixel = 0, Position = cp, Size = cs, CanvasSize = UDim2.fromOffset(0, math.max(P.detailContentH, col.h)),
		AutomaticCanvasSize = Enum.AutomaticSize.None, ScrollBarThickness = if scrolls then 6 else 0, ScrollBarImageColor3 = Ui.rgb(T7.colours.inkFaint),
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollingEnabled = scrolls, ZIndex = 3,
	}, parent)
	local w = if P.mode == "three" then col.w else col.w - 8
	if not selected then
		local _, face = Blocks7.block(scroll, { ramp = "paper", radius = T7.radius.card, outline = T7.outline.thick, edge = T7.edge.card, bevel = false,
			Size = UDim2.fromOffset(w, 120), ZIndex = 3, Name = "NoPet" })
		Blocks7.text(face, { text = Copy.pets.empty, token = "body", form = api.form, colour = INK_SOFT, wrap = true,
			Size = UDim2.new(1, -PageLayout.PAD * 2, 1, -PageLayout.PAD * 2), Position = UDim2.fromOffset(PageLayout.PAD, PageLayout.PAD), ZIndex = 5 })
		Ui.setCanvasHeight(scroll, 128)
		return scroll
	end
	local card = selected :: PetsModel.Card
	local say = function(text: string)
		notice(api, text)
	end
	DetailCard.build(scroll, api, card, depsNow, { x = 0, y = 0, w = w, h = P.detail.h + T7.edge.card }, {
		slotTarget = slotTarget,
		onReleased = function(_uid: string)
			session.selected = nil
			api.refresh()
		end,
		layout = P.detail,
		notice = say,
		-- the compact phone card carries the fuse ladder strip itself
		extra = if P.detail.compact then function(face: GuiObject)
			UpgradeSection.renderCompact(face, api, state, depsNow, card, session, P.detail, say)
		end else nil,
	})
	local upgrade = P.upgrade
	if upgrade and P.upgradeCol then
		-- three columns: the Upgrade card has its own column, always in view
		local uc = P.upgradeCol
		UpgradeSection.render(parent, api, state, depsNow, card, session, uc.x, uc.y, uc.w, upgrade, say)
	elseif upgrade then
		local upY = PageLayout.upgradeY(P, T7.edge.card)
		UpgradeSection.render(scroll, api, state, depsNow, card, session, 0, upY, w, upgrade, say)
		if focusUpgrade then
			task.defer(function()
				scroll.CanvasPosition = Vector2.new(0, upY)
			end)
		end
	end
	focusUpgrade = false
	return scroll
end

-- The HUD badge starts with the UI (Panels/init requires this module at start). Panels is required lazily: it is
-- this module's parent and is still loading at this point.
task.defer(function()
	local function panels(): any
		return require(script.Parent :: any)
	end
	PetsHud.start(function()
		panels().open("pets")
	end)
	-- the hub Fusion Forge opens the page scrolled to the Upgrade card (closing any other panel first)
	Forge.start(function()
		local P = panels()
		focusUpgrade = true
		if P.current() == "pets" then
			P.refresh()
		else
			P.open("pets", { upgrade = true })
		end
	end)
end)

return {
	title = Copy.pets.title,
	feature = "pets",
	accent = "pink",
	icon = "pets",
	icon7 = "pets",
	watch = { "pets", "pen", "passes", "petBuffs", "copies", "tree", "hatch" },
	-- one fixed page: the grid well (and, below their first screen, the phone's detail column) are all that scroll
	fixed = true,
	-- the large window (Theme7.largeCoverage, about 80 x 80 percent on PC): owner, "UI should take up more of the screen"
	large = true,
	render = function(body: Instance, api: any, args: any)
		if api.firstRender and type(args) == "table" then
			if type(args.uid) == "string" then
				session.selected = args.uid
			end
			if args.upgrade then
				focusUpgrade = true
			end
		end
		local state = api.state()
		local depsNow = PetsDeps.get(state)
		local cards = PetsModel.cards(state, depsNow)
		local slots = PetView.slots(state, petsCfg, api.config.Stages)
		local shown = shownSlots(api, slots)
		local P = PageLayout.page(api.contentW, api.contentH, api.form, api.minTouch, #cards + 1, #shown, T7.edge.button, T7.edge.card)
		-- the selected pet: kept between renders, else the strongest
		local selected: PetsModel.Card? = nil
		for _, c in cards do
			if c.uid == session.selected then
				selected = c
			end
		end
		if not selected and #cards > 0 then
			selected = PetsModel.sort(cards, "Power")[1]
			session.selected = (selected :: PetsModel.Card).uid
		end
		session.fuseUid = session.selected
		-- a pet the player has looked at is no longer new (pass 9 NEW badge); pets gone from the pen drop out too
		local present: { [string]: boolean } = {}
		for _, c in cards do
			present[c.uid] = true
		end
		NewPets.sync(state.hatch and state.hatch.newUids)
		NewPets.keepOnly(present)
		if api.firstRender and type(args) == "table" and type(args.uid) == "string" and NewPets.seen(args.uid) then
			Deps.Net.send("HatchSeen", "pet", args.uid) -- opened on this pet: it has been looked at
		end
		local items: { GuiObject } = { teamStrip(body, api, P, shown, cards, depsNow) }
		for i, r in P.chips do
			table.insert(items, sortChip(body, api, r, i == 1))
		end
		if P.filter then
			table.insert(items, filterButton(body, api, P.filter))
		end
		table.insert(items, renderGrid(body, api, P, state, depsNow, cards))
		table.insert(items, renderDetail(body, api, P, state, depsNow, selected))
		Kit.enter(items, api)
	end,
}
