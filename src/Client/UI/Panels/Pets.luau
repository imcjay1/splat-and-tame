--!strict
-- Pets panel v2 (pass 4, design section 3). Two tabs:
--   Pets: team power and the five summed boosts (capped ones in gold), the slot row with Equip Best (it pulses when
--         it would change the team), the selected pet's detail card (Upgrade with hold to repeat, Equip, Fuse), sort
--         and filter chips, and the grid of pet cards (power, boost, stars, Shiny/Gold badge, level and XP, copies).
--   Fuse: FuseTab (three actions, substitute toggle, the ceremony). Locked until Fusion with the Locks padlock.
-- Rules and prices come from Shared/Logic/Design4 through PetsUi/PetsModel and FuseModel (Lune-tested); the server
-- (pets4-server: EquipPet, EquipBestPets, UpgradePet, FusePet) decides. Roblox runtime.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Locks = require(script.Parent.Parent.Locks)
local PenRest = require(script.Parent.Parent.PenRest)
local PetView = require(script.Parent.Parent.PetView)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetsUi = script.Parent.Parent.PetsUi
local PetIcon = require(PetsUi.PetIcon)
local PetsCopy = require(PetsUi.PetsCopy)
local PetsModel = require(PetsUi.PetsModel)
local FuseModel = require(PetsUi.FuseModel)
local PetsDeps = require(PetsUi.PetsDeps)
local PetCard = require(PetsUi.PetCard)
local DetailCard = require(PetsUi.DetailCard)
local FuseTab = require(PetsUi.FuseTab)
local PetsNet = require(PetsUi.PetsNet)
local PetsHud = require(PetsUi.PetsHud)
local Forge = require(PetsUi.Forge)

local C = Theme.colours :: any
local petsCfg = Deps.Config.Pets
local session = PetsDeps.session
local TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }
local slotTiles: { GuiObject } = {}

------------------------------------------------------------------------ team
local function teamCard(content: Instance, api: any, team: PetsModel.Team, order: number): GuiObject
	local W = api.contentW
	local h = 104
	local face = Kit.card(content, h, nil, order)
	local bolt = Ui.icon("lightning", 30, PetCard.GOLD, face)
	bolt.Position = UDim2.fromOffset(12, 10)
	bolt.ZIndex = 6
	Kit.fit(face, PetsCopy.team.title, Kit.type("micro"), C.muted, Enum.TextXAlignment.Left, UDim2.fromOffset(160, 14), UDim2.fromOffset(48, 8)).ZIndex = 6
	local p = Kit.fit(face, if team.count > 0 then PetsModel.short(team.power) else "-", Kit.type("heading") + 4, PetCard.GOLD, Enum.TextXAlignment.Left,
		UDim2.fromOffset(200, 28), UDim2.fromOffset(48, 20))
	p.ZIndex = 6
	if team.count == 0 then
		Kit.fit(face, PetsCopy.team.none, Kit.type("micro"), C.faint, Enum.TextXAlignment.Right, UDim2.fromOffset(W - 260, 16), UDim2.new(1, -12 - (W - 260), 0, 20)).ZIndex = 6
	end
	local colW = math.floor((W - 16) / #TRAITS)
	for i, t in TRAITS do
		local v = team.boosts[t] or 0
		local capped = team.capped[t] == true
		local col = if capped then PetCard.GOLD elseif v > 0 then Theme.grad.good.top else C.faint
		local x = 8 + (i - 1) * colW
		local ic = Ui.icon(PetCard.TRAIT_ICON[t] or "star", 18, if v > 0 then C.white else C.faint, face)
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.fromOffset(x + colW / 2, 54)
		ic.ZIndex = 6
		Kit.fit(face, if v > 0 then "+" .. PetsModel.percent(v) .. (if capped then " " .. PetsCopy.team.capped else "") else "-", Kit.type("label"), col,
			Enum.TextXAlignment.Center, UDim2.fromOffset(colW - 4, 18), UDim2.fromOffset(x + 2, 72)).ZIndex = 6
		Kit.fit(face, PetCard.traitName(t), Kit.type("micro") - 2, C.muted, Enum.TextXAlignment.Center, UDim2.fromOffset(colW - 4, 12), UDim2.fromOffset(x + 2, 90)).ZIndex = 6
	end
	return Kit.holder(face)
end

------------------------------------------------------------------------ slots
local function slotTile(parent: Instance, api: any, slot: PetView.Slot, size: number, byUid: { [string]: PetsModel.Card })
	local holder = Ui.make("Frame", { Name = "Slot" .. slot.index, BackgroundTransparency = 1, LayoutOrder = slot.index }, parent)
	local f = Ui.frame({ Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(if slot.status == "locked" then C.sunkDeep else C.sunk) }, holder)
	Ui.corner(f, Theme.radius.normal)
	local card = if slot.uid then byUid[slot.uid] else nil
	local strokeCol = if card then PetCard.rarityColour(card.rarity) elseif slot.status == "locked" then C.faint else C.muted
	Ui.stroke(f, if card then Theme.stroke.thick else Theme.stroke.thin, strokeCol).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, f)
	if card then
		PetIcon.draw(f, api, card.creatureId, { Size = UDim2.fromOffset(size - 18, size - 26), Position = UDim2.new(0.5, 0, 0, 3), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 3 })
		if card.star > 0 then
			PetCard.stars(f, card.star, 8, UDim2.new(0.5, 0, 0, 2), Vector2.new(0.5, 0), 6)
		end
		Kit.fit(f, PetsModel.short(card.power), Kit.type("micro"), PetCard.GOLD, Enum.TextXAlignment.Center, UDim2.new(1, -4, 0, 16), UDim2.new(0, 2, 1, -18)).ZIndex = 5
		Motion.press(hit, { face = holder })
		hit.Activated:Connect(function()
			api.audio.play("uiClick", 0.5)
			session.selected = card.uid
			api.refresh()
		end)
	elseif slot.status == "empty" then
		local ic = Ui.icon("plus", math.floor(size * 0.4), C.faint, f)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.new(0.5, 0, 0.42, 0)
		ic.ZIndex = 3
		Kit.fit(f, PetsCopy.slots.empty, Kit.type("micro"), C.faint, Enum.TextXAlignment.Center, UDim2.new(1, -4, 0, 16), UDim2.new(0, 2, 1, -20)).ZIndex = 5
		hit.Activated:Connect(function()
			api.toasts.show("PetSlotHint")
		end)
	else
		local ic = Ui.icon("lock", math.floor(size * 0.36), C.faint, f)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.new(0.5, 0, 0.38, 0)
		ic.ZIndex = 3
		Kit.fit(f, PetView.slotLabel(slot, Copy.pets), Kit.type("micro"), C.muted, Enum.TextXAlignment.Center, UDim2.new(1, -4, 0, 16), UDim2.new(0, 2, 1, -20)).ZIndex = 5
		hit.Activated:Connect(function()
			if slot.unlock == "pass" then
				api.open("shop", { tab = 1 })
			elseif slot.stage then
				api.toasts.show("PetSlotLocked", { stage = slot.stage.displayName })
			end
		end)
	end
	return holder
end

local function slotsCard(content: Instance, api: any, state: any, cards: { PetsModel.Card }, order: number): { GuiObject }
	local slots = PetView.slots(state, petsCfg, api.config.Stages)
	local byUid: { [string]: PetsModel.Card } = {}
	for _, c in cards do
		byUid[c.uid] = c
	end
	local W = api.contentW
	local gap = 8
	local cols = math.clamp(math.floor((W - 24 + gap) / (math.max(api.minTouch, 56) + gap)), 3, #slots)
	local tile = math.floor((W - 24 - (cols - 1) * gap) / cols)
	local gridRows = math.ceil(#slots / cols)
	local headH = math.max(api.minTouch, 44) + 8
	local h = headH + gridRows * tile + (gridRows - 1) * gap + 14
	local card = Kit.card(content, h, nil, order)
	local used = 0
	for _, s in slots do
		if s.status == "equipped" then
			used += 1
		end
	end
	local open = PetView.openSlots(slots)
	Kit.fit(card, PetsCopy.render(PetsCopy.slots.title, { used = used, open = open }), Kit.type("heading"), C.white, Enum.TextXAlignment.Left,
		UDim2.new(1, -170, 0, 30), UDim2.fromOffset(14, 8)).ZIndex = 5
	local differs = #cards > 0 and open > 0 and PetsModel.bestDiffers(cards, open)
	local bestBtn = Kit.action(card, api, PetsCopy.slots.equipBest, #cards > 0 and open > 0, function()
		local res = PetsNet.equipBest(api)
		if res and res.ok then
			api.toasts.showText("PetsBest", PetsCopy.slots.bestDone, "good", 1.6)
			api.audio.play("goalDone", 0.5)
			for i, t in slotTiles do
				if t.Parent then
					Motion.pop(t, { delay = (i - 1) * 0.05 })
				end
			end
		end
	end, { variant = "good", width = 150, height = math.max(api.minTouch, 44), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4),
		size = Kit.type("label") + 2, ZIndex = 8, shine = differs, breathe = differs })
	bestBtn:SetAttribute("OnboardingKey", "EquipBest") -- onboarding4 points its guide at this
	local grid = Ui.make("Frame", { Name = "Slots", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, headH), Size = UDim2.new(1, -24, 0, h - headH - 8), ZIndex = 4, Active = false }, card)
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(tile, tile), CellPadding = UDim2.fromOffset(gap, gap), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left }, grid)
	local items: { GuiObject } = {}
	table.clear(slotTiles)
	for _, s in slots do
		local t = slotTile(grid, api, s, tile, byUid)
		table.insert(items, t)
		table.insert(slotTiles, t)
	end
	return items
end

-- First empty slot (or the first slot): where an equipped pet flies.
local function slotTarget(): GuiObject?
	for _, t in slotTiles do
		if t.Parent and t:FindFirstChild("Face") then
			local face = t:FindFirstChild("Face") :: any
			if face:FindFirstChild("Hit") and not face:FindFirstChildWhichIsA("ImageLabel") then
				return t
			end
		end
	end
	return slotTiles[1]
end

------------------------------------------------------------------------ misc cards
local function restingCard(content: Instance, count: number, order: number): GuiObject
	local card = Kit.card(content, 44, nil, order)
	Kit.fit(card, Copy.render(Copy.panels.restingBody, { n = count }), Kit.type("body"), C.white, Enum.TextXAlignment.Left, UDim2.new(1, -28, 0, 24), UDim2.fromOffset(14, 10)).ZIndex = 5
	return Kit.holder(card)
end

-- The Pet Slots pass offer. Nothing paid shows during the onboarding flow (design 7; QA pass 4, B1), and the offer
-- only appears once every open slot is in use, when more slots would actually help.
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

local function passCard(content: Instance, api: any, order: number): GuiObject?
	local product = api.config.ProductById[petsCfg.passProductId]
	if not product or (api.state().passes or {})[product.id] then
		return nil
	end
	local state = api.state()
	local open = PetView.openSlots(PetView.slots(state, petsCfg, api.config.Stages))
	local equipped = #((state.pets and state.pets.equipped) or {})
	if open == 0 or equipped < open or onboardingActive() then
		return nil
	end
	local h = math.max(76, api.minTouch + 20)
	local card = Kit.card(content, h, nil, order)
	local ic = Ui.icon("heart", 40, Theme.grad.pink.top, card)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, 12, 0.5, 0)
	ic.ZIndex = 5
	local bw = 130
	Kit.fit(card, Copy.pets.passTitle, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.new(1, -bw - 78, 0, 26), UDim2.fromOffset(62, 10)).ZIndex = 5
	local blurb = Ui.text({ text = Copy.pets.passBody, size = Kit.type("body") - 2, wrapped = true, colour = C.muted, outline = false, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -bw - 78, 0, 30), Position = UDim2.fromOffset(62, 36), ZIndex = 5 }, card)
	blurb.TextYAlignment = Enum.TextYAlignment.Top
	local buyable = product.robloxId > 0
	Kit.action(card, api, if buyable then tostring(product.priceRobux) else Copy.pets.passSoon, buyable, function()
		MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, product.robloxId)
	end, { variant = "good", width = bw, height = api.minTouch, icon = if buyable then "robux" else nil, AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0), size = Kit.type("heading"), ZIndex = 8 })
	return Kit.holder(card)
end

-- Sort and filter chips: one tap cycles each.
local function controls(content: Instance, api: any, order: number): GuiObject
	local touch = math.max(api.minTouch, 44)
	local row = Kit.row(content, touch, order)
	local half = math.floor((api.contentW - 8) / 2)
	Kit.action(row, api, PetsCopy.render(PetsCopy.sort.label, { mode = (PetsCopy.sort :: any)[session.sort] }), true, function()
		session.sort = PetsModel.cycle(PetsModel.SORTS, session.sort)
		api.refresh()
	end, { variant = "neutral", width = half, height = touch, size = Kit.type("label"), Position = UDim2.fromOffset(0, 0) })
	Kit.action(row, api, PetsCopy.render(PetsCopy.filter.label, { mode = (PetsCopy.filter :: any)[session.filter] }), true, function()
		session.filter = PetsModel.cycle(PetsModel.FILTERS, session.filter)
		api.refresh()
	end, { variant = "neutral", width = half, height = touch, size = Kit.type("label"), Position = UDim2.fromOffset(half + 8, 0) })
	return row
end

------------------------------------------------------------------------ tabs
-- The Fuse tab button gets the Fusion padlock (Locks) once per tabs build.
local function bindFuseTab(content: Instance)
	local face = content.Parent and content.Parent.Parent
	local row = face and face:FindFirstChild("TabsRow")
	local tabs = row and row:FindFirstChild("Tabs")
	local tab2 = tabs and tabs:FindFirstChild("Tab2")
	if tab2 and tab2:IsA("GuiObject") and tab2:GetAttribute("PetsLock") ~= true then
		tab2:SetAttribute("PetsLock", true)
		-- The compact padlock sits at the tab's right edge with a light scrim, so "Fuse" stays readable beside it
		-- (QA pass 4, B10: centred, it covered the label). It is re-placed whenever Locks rebuilds the overlay.
		local function place(overlay: Instance)
			if overlay.Name ~= "LockOverlay" or not overlay:IsA("GuiObject") then
				return
			end
			(overlay :: any).BackgroundTransparency = 0.7
			local icon = overlay:FindFirstChild("Padlock")
			if icon and icon:IsA("GuiObject") then
				icon.AnchorPoint = Vector2.new(1, 0.5)
				icon.Position = UDim2.new(1, -10, 0.5, 0)
				icon:SetAttribute("RestPosition", icon.Position)
			end
		end
		tab2.ChildAdded:Connect(function(child: Instance)
			task.defer(place, child)
		end)
		Locks.bind(tab2, "Fusion", { compact = true, name = PetsCopy.fuse.title })
		local existing = tab2:FindFirstChild("LockOverlay")
		if existing then
			place(existing)
		end
	end
end

local function openFuse(api: any, uid: string)
	session.fuseUid = uid
	if PetsDeps.locked("Fusion") then
		return
	end
	api.setTab(2) -- the Fuse tab reads session.fuseUid; the panel stays open and the content swaps across
end

local function renderPets(content: Instance, api: any, state: any, deps: PetsModel.Deps, cards: { PetsModel.Card }): { GuiObject }
	local items: { GuiObject } = {}
	local rest = PenRest.get(state)
	table.insert(items, teamCard(content, api, PetsModel.team(cards, deps), 1))
	for _, it in slotsCard(content, api, state, cards, 2) do
		table.insert(items, it)
	end
	if rest.count > 0 then
		table.insert(items, restingCard(content, rest.count, 3))
	end
	local pass = passCard(content, api, 4)
	if pass then
		table.insert(items, pass)
	end
	if #cards == 0 then
		local r = Kit.row(content, 48, 6)
		Kit.label(r, Copy.pets.empty, Kit.type("body"), C.muted, Enum.TextXAlignment.Center, true)
		return items
	end
	local selected: PetsModel.Card? = nil
	for _, c in cards do
		if c.uid == session.selected then
			selected = c
		end
	end
	if not selected then
		selected = PetsModel.sort(cards, "Power")[1]
		session.selected = (selected :: PetsModel.Card).uid
	end
	table.insert(items, DetailCard.build(content, api, selected :: PetsModel.Card, deps, 5, {
		onFuse = function(uid: string)
			openFuse(api, uid)
		end,
		slotTarget = slotTarget,
	}))
	table.insert(items, controls(content, api, 6))

	local coins = api.coins()
	local upgradeOpen = not PetsDeps.locked("PetUpgrade")
	local fuseOpen = not PetsDeps.locked("Fusion")
	local function ready(c: PetsModel.Card): boolean
		if upgradeOpen and not c.atCap and c.xpReady and coins >= c.upgradeCost then
			return true
		end
		if fuseOpen then
			for _, a in FuseModel.actions(c, state, deps, false, coins) do
				if a.ready and not PetsDeps.locked(a.featureId) then
					return true
				end
			end
		end
		return false
	end
	local list = PetsModel.filter(PetsModel.sort(cards, session.sort), session.filter, ready)
	table.insert(items, Kit.section(content, Copy.pets.gridTitle, 7, tostring(#list)))
	local W = api.contentW
	local gap = 10
	local cols = math.clamp(math.floor((W + gap) / (112 + gap)), 2, 6)
	local cw = math.floor((W - (cols - 1) * gap) / cols)
	local ch = math.max(196, math.floor(cw * 1.6))
	local grid = Ui.make("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 8 }, content)
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(cw, ch), CellPadding = UDim2.fromOffset(gap, gap), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left }, grid)
	local cells: { GuiObject } = {}
	for i, r in list do
		local c = r
		local p = if fuseOpen then FuseModel.primary(c, state, deps) else nil
		local cell = PetCard.build(grid, api, c, {
			width = cw, height = ch, order = i, selected = c.uid == session.selected, ready = ready(c),
			-- over pen capacity: it earns nothing until there is room (it still works as a pet)
			resting = rest.set[r.uid] == true, restingText = Copy.panels.restingTag,
			meterHave = if p then p.haveOwn else nil, meterNeed = if p then p.need else nil, audio = api.audio,
			onTap = function()
				if session.selected == c.uid then
					-- second tap on the selected pet: equip or unequip it, as the old panel did
					PetsNet.equip(api, c.uid, not c.equipped)
				else
					session.selected = c.uid
					api.refresh()
				end
			end,
		})
		if i <= 12 then
			table.insert(cells, cell)
		end
	end
	if api.firstRender and #cells > 0 then
		Motion.entrance(cells, { step = 0.035, cap = 12 })
	end
	return items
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
	-- the hub Fusion Forge opens straight onto the Fuse tab (closing any other panel first)
	Forge.start(function()
		local P = panels()
		if P.current() == "pets" then
			P.setTab(2) -- already open: slide to the Fuse tab
		else
			P.open("pets", { tab = 2 })
		end
	end)
end)

return {
	title = Copy.pets.title,
	accent = "good",
	icon = "heart",
	watch = { "pets", "pen", "passes", "petBuffs", "copies", "tree" },
	tabs = function(_api: any): { string }
		return { PetsCopy.tabs.pets, PetsCopy.tabs.fuse }
	end,
	render = function(content: Instance, api: any, args: any)
		if api.firstRender and type(args) == "table" and type(args.uid) == "string" then
			session.selected = args.uid
			session.fuseUid = args.uid
		end
		bindFuseTab(content)
		local state = api.state()
		local deps = PetsDeps.get(state)
		local cards = PetsModel.cards(state, deps)
		local items = if api.tab == 2 then FuseTab.render(content, api, state, deps, cards, session, api.refresh)
			else renderPets(content, api, state, deps, cards)
		Kit.enter(items, api)
	end,
}
