--!strict
-- Pets panel (UI pass 7, Paintbox; rules from pass 4, design section 3). Three tabs:
--   All pets: a fixed body. The grid well (the only thing that scrolls) holds the pets as rarity blocks, equipped
--         first with a tick; the detail card beside it never scrolls: Equip (primary), Level up with its coin cost
--         (hold to repeat), Release (danger, smallest). Tablet and PC add the Team well above the grid; phones show
--         a "Team 3 / 4" chip at the end of the tab row instead.
--   Fuse: FuseTab (three actions, substitute toggle, the ceremony). Locked until Fusion with the Locks padlock.
--   Eggs: the way to the pods panel.
-- Layout is PetsModel.panelLayout and detailLayout; rules and prices come from Shared/Logic/Design4 through
-- PetsUi/PetsModel and FuseModel (all Lune-tested); the server (EquipPet, UpgradePet, FusePet, ReleaseCreature)
-- decides. Roblox runtime.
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

local T7 = require(script.Parent.Parent.Theme7)
local ClientState = require(script.Parent.Parent.ClientState)

local C = Theme.colours :: any
local petsCfg = Deps.Config.Pets
local session = PetsDeps.session
local TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }
local slotTiles: { GuiObject } = {}
local sortFloats = false -- the tab row has no room for Sort: it floats on the grid well
local sortButtonFn: ((Instance, number, boolean, number) -> any)? = nil

------------------------------------------------------------------------ team
local function deps(): PetsModel.Deps
	return PetsDeps.get(ClientState.get() or {})
end

-- UI pass 7 (Paintbox). The Team well (tablet and PC): the equipped pets as rarity blocks, the next empty slot as a
-- dashed well with a plus, the next locked slot as a grey lock tile naming what opens it, and the team's boost.
local function slotCell(parent: Instance, api: any, slot: PetView.Slot, x: number, y: number, size: number, byUid: { [string]: PetsModel.Card }): GuiObject
	local holder = Ui.make("Frame", { Name = "Slot" .. slot.index, BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size + PetsModel.EDGE), ZIndex = 5 }, parent)
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, holder)
	local card = if slot.uid then byUid[slot.uid] else nil
	if card then
		PetCard.block(holder, api, { creatureId = card.creatureId, rarity = card.rarity, name = card.name, level = card.level, equipped = true, selected = card.uid == session.selected, z = 5 })
		Motion.press(hit, { face = holder })
		hit.Activated:Connect(function()
			api.audio.play("uiClick", 0.5)
			session.selected = card.uid
			api.refresh()
		end)
	elseif slot.status == "empty" then
		-- an empty slot: a dashed well with a plus
		local well = Ui.make("Frame", { Name = "Empty", BackgroundColor3 = Ui.rgb(T7.colours.paperWell), BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -PetsModel.EDGE), ZIndex = 5 }, holder)
		Ui.corner(well, T7.component.slot.radius)
		local st = Ui.stroke(well, T7.component.slot.outline, T7.colours.inkSoft)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pcall(function()
			(st :: any).DashPattern = { 6, 5 } -- a dashed outline where the engine has it; solid otherwise
		end)
		local plus = Ui.icon("plus", math.floor(size * 0.4), T7.colours.inkSoft, well)
		plus.AnchorPoint = Vector2.new(0.5, 0.5)
		plus.Position = UDim2.fromScale(0.5, 0.5)
		plus.ZIndex = 6
		hit.Activated:Connect(function()
			api.toasts.show("PetSlotHint")
		end)
	else
		local _, tile = Ui.surface({ Name = "Locked", Size = UDim2.new(1, 0, 1, -PetsModel.EDGE), fill = "grey", radius = T7.component.slot.radius, elevation = 2, edge = PetsModel.EDGE, ZIndex = 5 }, holder)
		local lock = Ui.icon("lock", math.floor(size * 0.42), T7.colours.white, tile)
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.4)
		lock.ZIndex = 6
		if size >= 48 then -- a compact (phone) slot has no room for the words: the padlock says it
			local label = Ui.text({ text = PetView.slotLabel(slot, Copy.pets), type = "micro", colour = T7.colours.white, fit = true, Size = UDim2.new(1, -6, 0, 18), Position = UDim2.new(0, 3, 1, -22), ZIndex = 7 }, tile)
			label.Active = false
		else
			lock.Position = UDim2.fromScale(0.5, 0.5)
		end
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

local function teamWell(parent: Instance, api: any, state: any, cards: { PetsModel.Card }, rect: PetsModel.Rect): GuiObject
	local holder, face = Ui.well({ Name = "Team", Position = UDim2.fromOffset(rect.x, rect.y), Size = UDim2.fromOffset(rect.w, rect.h), ZIndex = 3 }, parent)
	local slots = PetView.slots(state, petsCfg, api.config.Stages)
	local byUid: { [string]: PetsModel.Card } = {}
	for _, c in cards do
		byUid[c.uid] = c
	end
	local used, open = 0, PetView.openSlots(slots)
	for _, s in slots do
		if s.status == "equipped" then
			used += 1
		end
	end
	local pad = 12
	local labelW = 96
	if rect.h < 70 then
		-- the compact phone strip: "Team" and the count on one line each at the left, then the slots; no boost text
		local lw = 58
		Kit.fit(face, PetsCopy.ui7.teamTitle, Kit.type("label"), T7.colours.ink, Enum.TextXAlignment.Left, UDim2.fromOffset(lw, 18), UDim2.new(0, 10, 0.5, -19)).ZIndex = 6
		Kit.fit(face, PetsCopy.render(PetsCopy.ui7.teamOut, { n = used, max = open }), Kit.type("micro"), T7.accent.pink.onLight, Enum.TextXAlignment.Left, UDim2.fromOffset(lw, 16), UDim2.new(0, 10, 0.5, 0)).ZIndex = 6
		local shownC: { PetView.Slot } = {}
		local lockedC = false
		for _, s in slots do
			if s.status ~= "locked" then
				table.insert(shownC, s)
			elseif not lockedC then
				lockedC = true
				table.insert(shownC, s)
			end
		end
		local gapC = 8
		local roomC = rect.w - 10 - lw - 8 - 10
		local sizeC = math.floor(math.min(rect.h - 14 - PetsModel.EDGE, (roomC - (#shownC - 1) * gapC) / math.max(#shownC, 1)))
		local yC = math.floor((rect.h - sizeC - PetsModel.EDGE) / 2)
		table.clear(slotTiles)
		for i, s in shownC do
			table.insert(slotTiles, slotCell(face, api, s, 10 + lw + 8 + (i - 1) * (sizeC + gapC), yC, sizeC, byUid))
		end
		return holder
	end
	Kit.fit(face, PetsCopy.ui7.teamTitle, Kit.type("heading"), T7.colours.ink, Enum.TextXAlignment.Left, UDim2.fromOffset(labelW, 26), UDim2.new(0, pad, 0.5, -26)).ZIndex = 6
	Kit.fit(face, PetsCopy.render(PetsCopy.ui7.teamOut, { n = used, max = open }), Kit.type("label"), T7.accent.pink.onLight, Enum.TextXAlignment.Left, UDim2.fromOffset(labelW, 20), UDim2.new(0, pad, 0.5, 2)).ZIndex = 6
	-- the boost at the right end: the team's biggest boost, in green
	local team = PetsModel.team(cards, deps())
	local best, bestTrait = 0, nil :: string?
	for _, t in TRAITS do
		local v = team.boosts[t] or 0
		if v > best then
			best, bestTrait = v, t
		end
	end
	local boostW = 124
	Kit.fit(face, PetsCopy.ui7.teamBoost, Kit.type("label"), T7.colours.inkSoft, Enum.TextXAlignment.Right, UDim2.fromOffset(boostW, 20), UDim2.new(1, -pad - boostW, 0.5, -30)).ZIndex = 6
	Kit.fit(face, if bestTrait then "+" .. PetsModel.percent(best) .. " " .. string.lower(PetCard.traitName(bestTrait)) else PetsCopy.ui7.teamBoostNone,
		Kit.type("heading"), T7.accent.green.onLight, Enum.TextXAlignment.Right, UDim2.fromOffset(boostW, 30), UDim2.new(1, -pad - boostW, 0.5, -8)).ZIndex = 6
	-- slots between the label and the boost: every open slot, then the next locked one
	local shown: { PetView.Slot } = {}
	local lockedShown = false
	for _, s in slots do
		if s.status ~= "locked" then
			table.insert(shown, s)
		elseif not lockedShown then
			lockedShown = true
			table.insert(shown, s)
		end
	end
	local room = rect.w - pad * 2 - labelW - boostW - 16
	local gap = 10
	local size = math.floor(math.min(rect.h - 28 - PetsModel.EDGE, (room - (#shown - 1) * gap) / math.max(#shown, 1)))
	local x = pad + labelW + 8
	local y = math.floor((rect.h - size - PetsModel.EDGE) / 2) + 4
	table.clear(slotTiles)
	for i, s in shown do
		table.insert(slotTiles, slotCell(face, api, s, x + (i - 1) * (size + gap), y, size, byUid))
	end
	return holder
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
	local ic = Ui.icon("shop_petslots", 40, nil, card)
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
-- Chips at the free end of the tab row: the team count on phones (there is no Team well there), the sort mode
-- (tap to change) and how many pets the player owns.
local function tabChips(api: any, state: any, cards: { PetsModel.Card })
	local right: Instance? = api.tabsRight
	if not right then
		return
	end
	for _, c in right:GetChildren() do
		c:Destroy()
	end
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, right)
	local chipH = T7.pick(T7.component.chip.height, api.form)
	local rightW = if right:IsA("GuiObject") then math.max(0, (right :: GuiObject).AbsoluteSize.X / math.max(Ui.scale(), 0.01)) else 0
	local chips, sortInGrid = PetsModel.tabChips(rightW, api.form, 8)
	sortFloats = sortInGrid
	local function sortButton(parent: Instance, w: number, compact: boolean, order: number): any
		local mode: string = (PetsCopy.sort :: any)[session.sort]
		local btn = Ui.button({
			Name = "Sort", label = if compact then mode else PetsCopy.render(PetsCopy.ui7.sort, { mode = mode }), variant = "paper", width = w,
			height = math.max(chipH, 32), minSize = 1, size = Kit.type("label"), elevation = 1, LayoutOrder = order,
			onClick = function()
				session.sort = PetsModel.cycle(PetsModel.SORTS, session.sort)
				api.refresh()
			end,
		}, parent)
		btn.Name = "Sort"
		return btn
	end
	sortButtonFn = sortButton
	for i, c in chips do
		if c.id == "sort" then
			sortButton(right, c.w, c.compact, i)
		elseif c.id == "team" then
			local slots = PetView.slots(state, petsCfg, api.config.Stages)
			local used, open = 0, PetView.openSlots(slots)
			for _, sl in slots do
				if sl.status == "equipped" then
					used += 1
				end
			end
			local team = Ui.chip({ Name = "TeamChip", text = PetsCopy.render(PetsCopy.ui7.count, { n = used, max = open }), variant = "pink", width = c.w, height = chipH, LayoutOrder = i })
			team.Name = "TeamChip"
			team.Parent = right
		else
			local cap = state.penCapacity or #cards
			local count = Ui.chip({ Name = "Count", text = PetsCopy.render(PetsCopy.ui7.count, { n = #cards, max = cap }), variant = "paper", width = c.w, height = chipH, LayoutOrder = i })
			count.Name = "Count"
			count.Parent = right
		end
	end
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
		-- Locks greys the tab and puts its small padlock on the corner, clear of the word "Fuse" (QA ui7 B4)
		Locks.bind(tab2, "Fusion", { compact = true, name = PetsCopy.fuse.title })
	end
end

local function openFuse(api: any, uid: string)
	session.fuseUid = uid
	if PetsDeps.locked("Fusion") then
		return
	end
	api.setTab(2) -- the Fuse tab reads session.fuseUid; the panel stays open and the content swaps across
end

local function renderPets(body: Instance, api: any, state: any, depsNow: PetsModel.Deps, cards: { PetsModel.Card }): { GuiObject }
	local items: { GuiObject } = {}
	local rest = PenRest.get(state)
	local hasSide = (api.sideW or 0) > 0
	local L = PetsModel.panelLayout(api.contentW, api.contentH, api.form, api.gap, hasSide)
	tabChips(api, state, cards)
	if L.team then
		table.insert(items, teamWell(body, api, state, cards, L.team))
	else
		table.clear(slotTiles)
	end
	-- the one scrolling well: the grid
	local wellHolder, well = Ui.well({ Name = "GridWell", Position = UDim2.fromOffset(L.grid.x, L.grid.y), Size = UDim2.fromOffset(L.grid.w, L.grid.h), ZIndex = 3 }, body)
	table.insert(items, wellHolder)
	local scroll = Ui.make("ScrollingFrame", {
		Name = "Grid", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(L.wellPad, L.wellPad),
		Size = UDim2.new(1, -L.wellPad * 2 + 4, 1, -L.wellPad * 2), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
		ScrollBarThickness = 6, ScrollBarImageColor3 = Ui.rgb(T7.colours.inkFaint), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 4,
	}, well)
	-- no room for Sort in the tab row (a narrow phone): it floats on the well's bottom-right corner instead
	if sortFloats and sortButtonFn then
		local btn = sortButtonFn(well, 76, true, 0)
		local holder = btn.Parent
		if holder and holder:IsA("GuiObject") then
			holder.AnchorPoint = Vector2.new(1, 1)
			holder.Position = UDim2.new(1, -10, 1, -10)
			holder.ZIndex = 9
		end
	end
	-- room for the level chips and ticks that hang off the top corners of the first row
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 8) }, scroll)
	if #cards == 0 then
		local l = Kit.label(scroll, Copy.pets.empty, Kit.type("body"), T7.colours.inkSoft, Enum.TextXAlignment.Center, true)
		l.Size = UDim2.new(1, 0, 0, 60)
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
	session.fuseUid = session.selected -- the Fuse tab opens on the pet being looked at
	-- two columns: the detail card fills the shell's side column (beside the tabs too); else it sits under the grid
	local detailParent: Instance = if hasSide then api.side else body
	local detailRect: PetsModel.Rect = if hasSide then { x = 0, y = 0, w = api.sideW, h = api.sideH } else L.detail
	table.insert(items, DetailCard.build(detailParent, api, selected :: PetsModel.Card, depsNow, detailRect, {
		slotTarget = slotTarget,
		onReleased = function(_uid: string)
			session.selected = nil
			api.refresh()
		end,
	}))

	local coins = api.coins()
	local upgradeOpen = not PetsDeps.locked("PetUpgrade")
	local fuseOpen = not PetsDeps.locked("Fusion")
	local function ready(c: PetsModel.Card): boolean
		if upgradeOpen and not c.atCap and c.xpReady and coins >= c.upgradeCost then
			return true
		end
		if fuseOpen then
			for _, a in FuseModel.actions(c, state, depsNow, false, coins) do
				if a.ready and not PetsDeps.locked(a.featureId) then
					return true
				end
			end
		end
		return false
	end
	-- equipped pets come first (PetsModel.sort), each with its tick: on phones that is the team
	local list = PetsModel.filter(PetsModel.sort(cards, session.sort), session.filter, ready)
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(L.cellW, L.cellH), CellPadding = UDim2.fromOffset(L.cellGap, L.cellGap + 6), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left }, scroll)
	local cells: { GuiObject } = {}
	for i, r in list do
		local c = r
		local cell = PetCard.build(scroll, api, c, {
			width = L.cellW, height = L.cellH, order = i, selected = c.uid == session.selected, ready = ready(c),
			-- over pen capacity: it earns nothing until there is room (it still works as a pet)
			resting = rest.set[r.uid] == true, restingText = Copy.panels.restingTag, audio = api.audio,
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

-- The Eggs tab (QA ui7 N15): the pod shelf itself, filling the panel, the same cards as the pod shop and the shop's
-- Eggs tab (ShopShelf): each pod on its island-coloured tile with its own art, its value line and a green coin
-- button. The restock time sits at the free end of the tab row.
local function renderEggs(content: Instance, api: any): { GuiObject }
	local ShopModel = require(script.Parent.Parent.ShopModel) :: any
	local ShopShelf = require(script.Parent.Parent.ShopShelf) :: any
	local PodBuy = require(script.Parent.Parent.PodBuy) :: any
	local podRows = PodBuy.rows(api)
	local Blocks7 = require(script.Parent.Parent.Blocks7) :: any
	local rows = ShopModel.capRibbons(ShopModel.eggs(podRows, Blocks7.Icons7))
	local pods: { [number]: any } = {}
	for i, p in podRows do
		pods[i] = p
	end
	local shop = api.eggShop()
	if api.tabsRight and shop.restockAt and shop.restockAt > 0 then
		local Format = require(script.Parent.Parent.Format) :: any
		local label = Ui.text({ text = "", type = "label", colour = T7.colours.inkSoft, align = Enum.TextXAlignment.Right, Size = UDim2.fromScale(1, 1), ZIndex = 6 }, api.tabsRight)
		local function tick()
			label.Text = Copy.render((Copy.ui7shop :: any).caption.Eggs, { time = Format.clock(math.max(0, shop.restockAt - os.time())) })
		end
		tick()
		task.spawn(function()
			while label.Parent do
				task.wait(1)
				if label.Parent then
					tick()
				end
			end
		end)
	end
	local wellH = math.max(220, (api.contentH or 300) - 16)
	local well = ShopShelf.render(content, api, rows, { pods = pods, key = "petsEggs", wellH = wellH, order = 1 })
	if #rows == 0 then
		Ui.text({ text = (Copy.ui7shop :: any).eggsEmpty, type = "bodyL", colour = T7.colours.inkSoft, wrapped = true,
			Size = UDim2.new(1, -32, 1, 0), Position = UDim2.fromOffset(16, 0), ZIndex = 3 }, well)
	end
	return { well }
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
	feature = "pets",
	accent = "pink",
	icon = "pets",
	icon7 = "pets",
	watch = { "pets", "pen", "passes", "petBuffs", "copies", "tree" },
	-- the All pets tab lays out its own fixed body (grid well beside the detail card); Fuse and Eggs use the list
	fixed = function(tab: number): boolean
		return tab == 1
	end,
	side = function(tab: number, fullW: number, form: string?): number
		return if tab == 1 then PetsModel.sideWidth(fullW, form) else 0
	end,
	tabs = function(_api: any): { any }
		return {
			{ label = PetsCopy.tabs.pets, icon = "pets" },
			{ label = PetsCopy.tabs.fuse, icon = "node_forgemaster" },
			{ label = PetsCopy.tabs.eggs, icon = "egg" },
		}
	end,
	render = function(content: Instance, api: any, args: any)
		if api.firstRender and type(args) == "table" and type(args.uid) == "string" then
			session.selected = args.uid
			session.fuseUid = args.uid
		end
		bindFuseTab(content)
		local state = api.state()
		local depsNow = PetsDeps.get(state)
		local cards = PetsModel.cards(state, depsNow)
		if api.tab ~= 1 and api.tabsRight then
			for _, c in api.tabsRight:GetChildren() do
				c:Destroy()
			end
		end
		local items: { GuiObject }
		if api.tab == 2 then
			items = FuseTab.render(content, api, state, depsNow, cards, session, api.refresh)
		elseif api.tab == 3 then
			items = renderEggs(content, api)
		else
			items = renderPets(content, api, state, depsNow, cards)
		end
		Kit.enter(items, api)
	end,
}
