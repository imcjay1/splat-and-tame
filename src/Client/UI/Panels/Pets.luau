--!strict
-- Pets: the slot row (equipped, empty, or locked with the stage or pass that opens it), the summed buffs, "Equip best",
-- and a grid of every pen creature sorted by trait value with level and XP bars. Tap a creature to equip or unequip it.
-- The Pets builder owns the rules; this only reads ClientState (pets, pen, passes, petBuffs) and calls EquipPet and
-- EquipBestPets. Maths is PetView (Lune-tested). Roblox runtime.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local PenRest = require(script.Parent.Parent.PenRest)
local PetView = require(script.Parent.Parent.PetView)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any
local petsCfg = Deps.Config.Pets
local busy = false

local function traitName(trait: string): string
	return (Copy.pets :: any)["trait" .. trait] or trait
end

local function percentText(fraction: number): string
	return Copy.render(Copy.pets.bonus, { percent = string.format("%d%%", math.floor(fraction * 100 + 0.5)) })
end

local function call(api: any, name: string, ...: any)
	if busy then
		return
	end
	busy = true
	local res = api.net.invoke(name, ...)
	busy = false
	if not res.ok then
		api.toasts.show((Copy.petCodeToKey :: any)[res.code] or "Busy")
		api.audio.play("denied", 0.4)
	end
	return res
end

local function buffsCard(content: Instance, api: any, state: any, order: number): GuiObject
	local h = 78
	local card = Kit.card(content, h, nil, order)
	local buffs = PetView.buffs(state.petBuffs, petsCfg)
	local n = #buffs
	local W = api.contentW
	local colW = math.floor((W - 12) / n)
	for i, b in buffs do
		local x = 6 + (i - 1) * colW
		local ic = Ui.icon(PetView.traitIcon[b.trait] or "star", 26, if b.value > 0 then C.white else C.faint, card)
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.fromOffset(x + colW / 2, 6)
		ic.ZIndex = 5
		Kit.fit(card, if b.value > 0 then percentText(b.value) else "-", Kit.type("bodyL"), if b.atCap then Theme.grad.gold.top elseif b.value > 0 then Theme.grad.good.top else C.faint, Enum.TextXAlignment.Center, UDim2.fromOffset(colW - 4, 22), UDim2.fromOffset(x + 2, 34)).ZIndex = 5
		Kit.fit(card, traitName(b.trait), Kit.type("micro"), C.muted, Enum.TextXAlignment.Center, UDim2.fromOffset(colW - 4, 16), UDim2.fromOffset(x + 2, 56)).ZIndex = 5
	end
	return Kit.holder(card)
end

local function slotTile(parent: Instance, api: any, slot: PetView.Slot, size: number, rowByUid: { [string]: PetView.Row })
	local holder = Ui.make("Frame", { Name = "Slot" .. slot.index, BackgroundTransparency = 1, LayoutOrder = slot.index }, parent)
	local f = Ui.frame({ Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(if slot.status == "locked" then C.sunkDeep else C.sunk) }, holder)
	Ui.corner(f, Theme.radius.normal)
	local row = if slot.uid then rowByUid[slot.uid] else nil
	local strokeCol = if row then Theme.rarityText(row.rarity) elseif slot.status == "locked" then C.faint else C.muted
	Ui.stroke(f, if row then Theme.stroke.thick else Theme.stroke.thin, strokeCol).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, f)
	if row then
		Ui.creatureIcon(f, api.config.Icons, row.creatureId, true, { Size = UDim2.fromOffset(size - 16, size - 24), Position = UDim2.new(0.5, 0, 0, 4), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 3 })
		Kit.fit(f, Copy.render(Copy.pets.level, { level = row.level }), Kit.type("micro"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -4, 0, 16), UDim2.new(0, 2, 1, -18)).ZIndex = 5
		hit.Activated:Connect(function()
			api.audio.play("uiClick", 0.5)
			call(api, "EquipPet", row.uid, false)
		end)
	elseif slot.status == "empty" then
		local ic = Ui.icon("plus", math.floor(size * 0.4), C.faint, f)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.new(0.5, 0, 0.42, 0)
		ic.ZIndex = 3
		Kit.fit(f, PetView.slotLabel(slot, Copy.pets), Kit.type("micro"), C.faint, Enum.TextXAlignment.Center, UDim2.new(1, -4, 0, 16), UDim2.new(0, 2, 1, -20)).ZIndex = 5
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

local function slotsCard(content: Instance, api: any, state: any, rows: { PetView.Row }, order: number): { GuiObject }
	local slots = PetView.slots(state, petsCfg, api.config.Stages)
	local rowByUid: { [string]: PetView.Row } = {}
	for _, r in rows do
		rowByUid[r.uid] = r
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
	Kit.fit(card, Copy.render(Copy.pets.slots, { used = used, open = PetView.openSlots(slots) }), Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.new(1, -170, 0, 30), UDim2.fromOffset(14, 8)).ZIndex = 5
	local canBest = #rows > 0 and PetView.openSlots(slots) > 0
	Kit.action(card, api, Copy.buttons.equipBest, canBest, function()
		local res = call(api, "EquipBestPets")
		if res and res.ok then
			api.toasts.show("PetBestDone")
		end
	end, { variant = "good", width = 150, height = math.max(api.minTouch, 44), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), size = Kit.type("label") + 2, ZIndex = 8, shine = canBest })
	local grid = Ui.make("Frame", { Name = "Slots", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, headH), Size = UDim2.new(1, -24, 0, h - headH - 8), ZIndex = 4, Active = false }, card)
	Ui.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(tile, tile), CellPadding = UDim2.fromOffset(gap, gap), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
	}, grid)
	local items: { GuiObject } = {}
	for _, s in slots do
		table.insert(items, slotTile(grid, api, s, tile, rowByUid))
	end
	return items
end

local function petCell(grid: Instance, api: any, r: PetView.Row, i: number, w: number, h: number, resting: boolean): GuiObject
	local holder = Ui.make("Frame", { Name = "Pet", BackgroundTransparency = 1, LayoutOrder = i }, grid)
	local f = Ui.frame({ Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(if r.equipped then C.cardTop else C.panelLight) }, holder)
	Ui.corner(f, Theme.radius.large)
	local rarityCol = Theme.rarityText(r.rarity)
	Ui.stroke(f, if r.equipped then Theme.stroke.thick else Theme.stroke.normal, if r.equipped then Theme.grad.gold.top else rarityCol).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local icon = math.floor(h * 0.42)
	Ui.creatureIcon(f, api.config.Icons, r.creatureId, true, { Size = UDim2.fromOffset(icon, icon), Position = UDim2.new(0.5, 0, 0, 6), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 3 })
	Kit.fit(f, r.name, Kit.type("label"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -8, 0, 16), UDim2.fromOffset(4, icon + 8)).ZIndex = 5
	-- trait row: icon + "+12% Paint"
	local trow = Ui.make("Frame", { Name = "Trait", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, icon + 26), ZIndex = 5, Active = false }, f)
	local tic = Ui.icon(PetView.traitIcon[r.trait] or "star", 16, Theme.grad.good.top, trow)
	tic.AnchorPoint = Vector2.new(0, 0.5)
	tic.Position = UDim2.new(0, 2, 0.5, 0)
	tic.ZIndex = 6
	Kit.fit(trow, percentText(r.value) .. " " .. traitName(r.trait), Kit.type("micro"), Theme.grad.good.top, Enum.TextXAlignment.Left, UDim2.new(1, -22, 1, 0), UDim2.fromOffset(21, 0)).ZIndex = 6
	-- level and XP bar
	Kit.fit(f, if r.maxLevel then Copy.pets.levelMax else Copy.render(Copy.pets.level, { level = r.level }), Kit.type("micro"), C.muted, Enum.TextXAlignment.Left, UDim2.new(1, -16, 0, 14), UDim2.new(0, 8, 1, -28)).ZIndex = 5
	local bar = Ui.progress(f, { height = 8, variant = if r.maxLevel then "gold" else "buttonAlt", ratio = r.ratio, stroke = 0 })
	bar.frame.AnchorPoint = Vector2.new(0, 1)
	bar.frame.Position = UDim2.new(0, 8, 1, -8)
	bar.frame.Size = UDim2.new(1, -16, 0, 8)
	bar.frame.ZIndex = 5
	if r.equipped then
		local chip = Ui.chip({ text = "", icon = "check", variant = "gold", width = 26, height = 26, iconSize = 18, iconTint = C.inkText, stroke = Theme.stroke.thin }, f)
		chip.AnchorPoint = Vector2.new(1, 0)
		chip.Position = UDim2.new(1, -4, 0, 4)
		chip.ZIndex = 8
	end
	if resting then
		-- over capacity: this creature earns nothing until there is room (it still works as a pet)
		local tag = Ui.chip({ text = Copy.panels.restingTag, variant = "buttonAlt", width = math.min(w - 8, 86), height = 22, stroke = Theme.stroke.thin }, f)
		tag.AnchorPoint = Vector2.new(0, 0)
		tag.Position = UDim2.fromOffset(4, 4)
		tag.ZIndex = 8
	end
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 10 }, f)
	Motion.press(hit, { face = holder })
	hit.Activated:Connect(function()
		api.audio.play("uiClick", 0.5)
		call(api, "EquipPet", r.uid, not r.equipped)
	end)
	return holder
end

-- Shown only when the pen is over capacity: how many creatures are resting (not earning).
local function restingCard(content: Instance, api: any, count: number, order: number): GuiObject
	local card = Kit.card(content, 44, nil, order)
	Kit.fit(card, Copy.render(Copy.panels.restingBody, { n = count }), Kit.type("body"), C.white, Enum.TextXAlignment.Left, UDim2.new(1, -28, 0, 24), UDim2.fromOffset(14, 10)).ZIndex = 5
	return Kit.holder(card)
end

local function passCard(content: Instance, api: any, order: number): GuiObject?
	local product = api.config.ProductById[petsCfg.passProductId]
	if not product or (api.state().passes or {})[product.id] then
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
	local blurb = Ui.text({ text = Copy.pets.passBody, size = Kit.type("body") - 2, wrapped = true, colour = C.muted, outline = false, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -bw - 78, 0, 30), Position = UDim2.fromOffset(62, 36), ZIndex = 5 }, card)
	blurb.TextYAlignment = Enum.TextYAlignment.Top
	local buyable = product.robloxId > 0
	Kit.action(card, api, if buyable then tostring(product.priceRobux) else Copy.pets.passSoon, buyable, function()
		MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, product.robloxId)
	end, { variant = "good", width = bw, height = api.minTouch, icon = if buyable then "robux" else nil, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), size = Kit.type("heading"), ZIndex = 8 })
	return Kit.holder(card)
end

return {
	title = Copy.pets.title,
	accent = "good",
	icon = "heart",
	watch = { "pets", "pen", "passes", "petBuffs" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local rows = PetView.rows(state, petsCfg, api.config.CreatureById, api.config.RarityById)
		local items: { GuiObject } = {}
		table.insert(items, buffsCard(content, api, state, 1))
		for _, it in slotsCard(content, api, state, rows, 2) do
			table.insert(items, it)
		end
		local rest = PenRest.get(state)
		if rest.count > 0 then
			table.insert(items, restingCard(content, api, rest.count, 3))
		end
		local pass = passCard(content, api, 4)
		if pass then
			table.insert(items, pass)
		end
		local head = Kit.section(content, Copy.pets.gridTitle, 5)
		table.insert(items, head)
		if #rows == 0 then
			local r = Kit.row(content, 48, 6)
			Kit.label(r, Copy.pets.empty, Kit.type("body"), C.muted, Enum.TextXAlignment.Center, true)
			return
		end
		local W = api.contentW
		local gap = 10
		local cols = math.clamp(math.floor((W + gap) / (104 + gap)), 2, 6)
		local cw = math.floor((W - (cols - 1) * gap) / cols)
		local ch = math.floor(cw * 1.28)
		local grid = Ui.make("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 6 }, content)
		Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(cw, ch), CellPadding = UDim2.fromOffset(gap, gap), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left }, grid)
		for i, r in rows do
			petCell(grid, api, r, i, cw, ch, rest.set[r.uid] == true)
		end
		Kit.enter(items, api)
	end,
}
