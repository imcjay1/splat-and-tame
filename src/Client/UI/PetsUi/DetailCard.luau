--!strict
-- The selected pet, large, above the grid: Power, every boost, level and XP, and the three actions: Upgrade (tap for
-- one level, hold to keep buying with bigger batches; the Power number ticks up and punches on every buy), Equip or
-- Unequip, and Fuse (jumps to the Fuse tab with this pet). Roblox runtime; timing is HoldRepeat, numbers PetsModel.

local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Parent.Theme)
local Motion = require(script.Parent.Parent.Motion)
local Locks = require(script.Parent.Parent.Locks)
local Kit = require(script.Parent.Parent.Panels.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetIcon = require(script.Parent.PetIcon)
local PetsDeps = require(script.Parent.PetsDeps)
local PetsCopy = require(script.Parent.PetsCopy)
local PetsModel = require(script.Parent.PetsModel)
local HoldRepeat = require(script.Parent.HoldRepeat)
local PetCard = require(script.Parent.PetCard)
local PetsNet = require(script.Parent.PetsNet)
local EquipGate = require(script.Parent.EquipGate)
local PetView = require(script.Parent.Parent.PetView)
local Blocks7 = require(script.Parent.Parent.Blocks7)

local DetailCard = {}

local C = Theme.colours :: any
local GOLD = PetCard.GOLD
local T7 = require(script.Parent.Parent.Theme7)
local P = T7.colours
local TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }

export type Hooks = {
	slotTarget: () -> GuiObject?, -- where an equipped pet flies to
	onReleased: (uid: string) -> (), -- the pet is gone: pick another
	-- the one-page panel (PetsUi/PageLayout.detail): the card's layout at its natural height, with a `power` rect
	-- beside the render; nil = PetsModel.detailLayout for the rect
	layout: any?,
	-- a refusal (no slot, not enough coins or XP) said in the panel (Panels.notice); nil = said on the card / toast
	notice: ((text: string) -> ())?,
	-- called with the card's face once it is built (the compact phone card draws the fuse ladder strip into it)
	extra: ((face: GuiObject) -> ())?,
	-- pass 10: the favourite toggle (a favourite is never released, singly or in a batch). favourite = its state now.
	favourite: boolean?,
	onLock: ((on: boolean) -> ())?,
}

-- UI pass 7 detail card (Paintbox). It never scrolls: PetsModel.detailLayout places everything for the card's size.
-- Tall (PC, tablet): the creature on a wide rarity block with its rarity tag, then name and level, the XP bar and
-- three stat rows. Compact (phones): a rarity tile beside the name, the bar, one line of stat chips. Then the three
-- actions in the brand's order of weight: Equip (green, the one primary action of the screen), Level up with its
-- coin cost (blue; hold to buy more), Release (red, the smallest; a second tap confirms).
-- `rect` is the card's place inside `parent` (design px).
function DetailCard.build(parent: Instance, api: any, card: PetsModel.Card, deps: PetsModel.Deps, rect: PetsModel.Rect, hooks: Hooks): GuiObject
	local touch = math.max(api.minTouch, 40)
	local edge = T7.edge.button
	local L: any = hooks.layout or PetsModel.detailLayout(rect.w, rect.h - T7.edge.card, touch, edge)
	local holder, face = Ui.surface({
		Name = "Detail", Position = UDim2.fromOffset(rect.x, rect.y), Size = UDim2.fromOffset(rect.w, rect.h - T7.edge.card),
		fill = "card", radius = T7.component.card.radius, elevation = 2, edge = T7.edge.card, stroke = T7.outline.normal, gloss = false, ZIndex = 3, -- A5: a card has one 3 pt outline
	}, parent)
	local function at(r: PetsModel.Rect): (UDim2, UDim2)
		return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
	end
	local rarity = api.config.RarityById[card.rarity]
	local rarityName = (if card.tier then card.tier .. " " elseif card.variant then card.variant .. " " else "") .. (if rarity then rarity.displayName or card.rarity else card.rarity)

	-- the creature: the shared rarity block (no name on it here: the name is beside or under it)
	local artPos, artSize = at(L.art)
	local artHolder = Ui.make("Frame", { Name = "Art", BackgroundTransparency = 1, Position = artPos, Size = artSize, ZIndex = 4 }, face)
	local art = PetCard.block(artHolder, api, { creatureId = card.creatureId, rarity = card.rarity, name = "", look = card.look, variant = card.variant, tier = card.tier, lookIcon = true, z = 4 })
	local img = art.icon
	local rarityChip = Ui.chip({
		Name = "Rarity", text = rarityName, variant = "rarity:" .. card.rarity, width = L.rarity.w, height = L.rarity.h - T7.edge.chip,
		size = Kit.type("label"), Position = UDim2.fromOffset(L.rarity.x, L.rarity.y), ZIndex = 9,
	}, face)
	rarityChip.Name = "Rarity"
	local namePos, nameSize = at(L.name)
	Kit.fit(face, card.name, Kit.type("heading"), P.ink, Enum.TextXAlignment.Left, nameSize, namePos).ZIndex = 6
	local levelPos, levelSize = at(L.level)
	-- the one-page layouts give the level its own line (a `power` rect): label size, so it fits its line height
	local levelLabel = Kit.fit(face, "", Kit.type(if L.power then "label" else "bodyL"), P.inkSoft, if L.tall then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left, levelSize, levelPos)
	levelLabel.ZIndex = 6
	-- XP: a pink striped bar with the numbers on it
	-- (the compact phone card has no XP bar: Level up says what is missing when pressed)
	local xpBar: any = nil
	local xpLabel: TextLabel? = nil
	if L.xp then
		xpBar = Ui.progress(face, { height = L.xp.h, variant = "pink", ratio = card.xpRatio, stripes = true })
		xpBar.frame.Position = UDim2.fromOffset(L.xp.x, L.xp.y)
		xpBar.frame.Size = UDim2.fromOffset(L.xp.w, L.xp.h)
		xpBar.frame.ZIndex = 6
		local xl = Kit.fit(xpBar.frame, "", Kit.type("label"), P.ink, Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
		xl.ZIndex = 9
		xpLabel = xl
	end

	-- three facts: power, the pet's own boost, its trait share. With a `power` rect (the one-page panel) power sits
	-- beside the render as the big number, and the rows hold the other two.
	local powerLabel: TextLabel? = nil
	local function powerWords(n: number): string -- beside the paw on a phone: the number says what it is
		if L.power and L.power.w < 190 then
			return PetsModel.short(n) -- a narrow card (a small desktop window): the paw says it, and "1.75K..." says nothing
		end
		return PetsCopy.render(PetsCopy.ui7.powerShort, { n = PetsModel.short(n) })
	end
	local incomeLabel: TextLabel? = nil -- look12: coins a second, live: a level or a fuse moves it at once
	if L.power then
		local pr = L.power
		local left = if pr.w < 190 then 0.49 else 0.55 -- where the coins start
		local row = Ui.make("Frame", { Name = "Power", BackgroundTransparency = 1, Position = UDim2.fromOffset(pr.x, pr.y), Size = UDim2.fromOffset(pr.w, pr.h), ZIndex = 6 }, face)
		local ic = Ui.icon("stat_petpower", pr.h, nil, row)
		ic.ZIndex = 7
		local v = Kit.fit(row, powerWords(card.power), Kit.type("bodyL"), P.ink, Enum.TextXAlignment.Left, UDim2.new(if card.income > 0 then left else 1, -(pr.h + 6), 1, 0), UDim2.fromOffset(pr.h + 6, 0))
		v.ZIndex = 7
		powerLabel = v
		if card.income > 0 then
			local coin = Ui.coin(pr.h, row)
			coin.Position = UDim2.fromScale(left + 0.02, 0)
			coin.ZIndex = 7
			local iv = Kit.fit(row, PetsModel.rate(card.income), Kit.type("bodyL"), P.ink, Enum.TextXAlignment.Left, UDim2.new(0.98 - left, -(pr.h + 6), 1, 0), UDim2.new(left + 0.02, pr.h + 6, 0, 0))
			iv.Name = "Income"
			iv.ZIndex = 7
			incomeLabel = iv
		end
	end
	local facts = {
		{ icon = "stat_petpower", label = PetsCopy.ui7.power, value = PetsModel.short(card.power), power = true },
		{ icon = "stat_coins", label = PetsCopy.render(PetsCopy.ui7.ownBoost, { trait = PetCard.traitName(card.trait) }), value = "+" .. PetsModel.percent(card.ownBoost) },
		{ icon = "stat_luck", label = PetsCopy.render(PetsCopy.ui7.traitLine, { trait = PetCard.traitName(card.trait) }),
			value = if card.allShare > 0 then "+" .. PetsModel.percent(card.allShare) else "-" },
	}
	if L.power then
		table.remove(facts, 1)
	end
	for i, r in L.stats do
		local f = facts[i]
		if L.statRows then
			local row = Ui.make("Frame", { Name = "Stat" .. i, BackgroundTransparency = 1, Position = UDim2.fromOffset(r.x, r.y), Size = UDim2.fromOffset(r.w, r.h), ZIndex = 6 }, face)
			local ic = Ui.icon(f.icon, math.min(r.h - 2, 26), nil, row)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.fromScale(0, 0.5)
			ic.ZIndex = 7
			Kit.fit(row, f.label, Kit.type("body"), P.inkSoft, Enum.TextXAlignment.Left, UDim2.new(0.62, -34, 1, 0), UDim2.fromOffset(34, 0)).ZIndex = 7
			local v = Kit.fit(row, f.value, Kit.type("bodyL"), P.ink, Enum.TextXAlignment.Right, UDim2.new(0.38, 0, 1, 0), UDim2.fromScale(0.62, 0))
			v.ZIndex = 7
			if f.power then
				powerLabel = v
			end
		else
			local chipHolder, label = Ui.chip({
				Name = "Stat" .. i, text = f.value, variant = "paper", icon = f.icon, width = r.w, height = r.h, size = Kit.type("label"),
				Position = UDim2.fromOffset(r.x, r.y), ZIndex = 6,
			}, face)
			chipHolder.Name = "Stat" .. i
			if f.power then
				powerLabel = label
			end
		end
	end

	-- the live card: patched locally while a hold buys levels (the panel does not re-render under a held finger)
	local live = card
	local entryXp = 0
	for _, e in api.state().pen or {} do
		if e.uid == card.uid then
			entryXp = e.petXp or 0
		end
	end

	-- actions
	local upBtn: any
	local priceRow: Frame? = nil -- the button's second line: a coin and the price, or the XP still needed
	local priceText: TextLabel? = nil
	local priceCoin: any = nil
	local pulse: Motion.Handle? = nil
	local function paint()
		levelLabel.Text = PetsCopy.render(PetsCopy.ui7.level, { n = live.level })
		if xpLabel and xpBar then
			xpLabel.Text = if live.atCap then PetsCopy.ui7.xpMax else PetsCopy.render(PetsCopy.ui7.xp, { have = PetsModel.short(live.xpInto), need = PetsModel.short(live.xpNeed) })
			xpBar.setVariant(if live.atCap then "gold" elseif live.xpReady then "green" else "pink")
			xpBar.set(if live.atCap then 1 else live.xpRatio, true)
		end
		if upBtn then
			local can = not live.atCap and live.xpReady and api.coins() >= live.upgradeCost
			-- two lines: what it does, then the price beside a coin (a bare number told nobody it was a price)
			Ui.setButtonText(upBtn, if live.atCap then PetsCopy.detail.maxLevel else PetsCopy.ui7.levelUp)
			local label = upBtn:FindFirstChild("Label", true)
			if label and label:IsA("TextLabel") then
				label.AnchorPoint = Vector2.new(0.5, 0)
				label.Position = UDim2.fromScale(0.5, if live.atCap then 0 else 0.07)
				label.Size = UDim2.new(1, -12, if live.atCap then 1 else 0.46, 0)
			end
			if priceRow and priceText and priceCoin then
				priceRow.Visible = not live.atCap
				priceCoin.Visible = live.xpReady
				priceText.Text = if live.xpReady then PetsModel.short(live.upgradeCost)
					else PetsCopy.render(PetsCopy.ui7.levelUpNeeds, { have = PetsModel.short(live.xpInto), need = PetsModel.short(live.xpNeed) })
			end
			-- grey is for locked only (brand 2.3, QA ui7b N14): an unlocked Level up keeps its action colour whether or not
			-- it can be bought this second (the press says why when it cannot); at max level it goes quiet; while the
			-- feature is locked, Locks draws the grey padlock state over it
			Ui.setVariant(upBtn, if live.atCap then "paper" else "blue")
			-- a gentle pulse on the button while it is ready (XP full and affordable); off the moment it is not
			if can and not PetsDeps.locked("PetUpgrade") and Motion.effects().loops then
				if not pulse then
					pulse = Motion.breathe(upBtn, { peak = 1.04, period = 1.2 })
				end
			elseif pulse then
				pulse:cancel()
				pulse = nil
			end
		end
	end

	upBtn = Ui.button({
		text = PetsCopy.ui7.levelUp, label = PetsCopy.ui7.levelUp, -- the compact phone button has no icon: "Lv up 84" needs the whole face (QA pass 9: it showed as "Lv...")
				width = L.levelUp.w, height = L.levelUp.h, minSize = 1, size = Kit.type("label") + 2,
		variant = "blue", Position = UDim2.fromOffset(L.levelUp.x, L.levelUp.y), ZIndex = 8, sound = false,
	}, face)
	upBtn:SetAttribute("OnboardingKey", "PetUpgrade") -- onboarding4 points its guide at this
	do
		local lineH = math.floor(L.levelUp.h * 0.38)
		local row = Ui.make("Frame", { Name = "Price", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.93, 0),
			Size = UDim2.new(1, -8, 0, lineH), ZIndex = 9, Active = false }, upBtn)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local coin = Ui.coin(lineH, row)
		coin.LayoutOrder, coin.ZIndex = 1, 9
		local txt = Ui.text({ Name = "Cost", text = "", font = "bodyBold", size = math.floor(lineH * 0.86), colour = T7.colours.white, ZIndex = 9 }, row)
		txt.LayoutOrder, txt.AutomaticSize, txt.Size, txt.Active = 2, Enum.AutomaticSize.X, UDim2.new(0, 0, 1, 0), false
		priceRow, priceText, priceCoin = row, txt, coin
	end
	paint()
	Locks.bind(upBtn, "PetUpgrade", { compact = true, name = PetsCopy.detail.upgrade })

	-- hold to repeat
	local hold = HoldRepeat.new()
	local holding = false
	local inFlight = false
	local heartbeat: RBXScriptConnection? = nil
	local function stop()
		if not holding then
			return
		end
		holding = false
		HoldRepeat.release(hold)
		if heartbeat then
			heartbeat:Disconnect()
			heartbeat = nil
		end
		task.delay(0.35, function()
			if not holding then
				api.resumeRender()
			end
		end)
	end
	local function buy(levels: number)
		if inFlight then
			return
		end
		inFlight = true
		local before = live
		local res = PetsNet.upgrade(api, live.uid, levels)
		inFlight = false
		if not res.ok then
			stop()
			Motion.shake(upBtn.Parent or upBtn)
			return
		end
		local data = res.data or {}
		local newLevel = if type(data.petLevel) == "number" then data.petLevel else before.level + levels
		local entry = { uid = live.uid, creatureId = live.creatureId, rarity = live.rarity, finish = live.finish, petLevel = newLevel,
			star = live.star, petXp = entryXp, islandId = live.islandId, stageOrder = live.stageOrder, tamedAt = live.tamedAt, tier = live.tier }
		local nc = PetsModel.card(entry, api.state(), deps, { [live.uid] = live.equipped })
		if nc then
			live = nc
		end
		local gained = live.level - before.level
		local pl = powerLabel
		if pl then
			Motion.countTo(pl, before.power, live.power, 0.35, if L.power then powerWords else PetsModel.short)
			Motion.punch(pl, 0.18 + math.min(0.2, gained * 0.03))
		end
		local il = incomeLabel
		if il then
			Motion.countTo(il, before.income, live.income, 0.35, PetsModel.rate)
			Motion.punch(il, 0.18 + math.min(0.2, gained * 0.03))
		end
		Motion.floatText(Kit.centre(upBtn), PetsCopy.render(PetsCopy.detail.levelUp, { n = gained }), T7.accent.green.base, { size = 26 })
		api.audio.play(if gained > 1 then "petLevelUp" else "upgradeBuy", 0.6)
		paint()
	end
	local function press()
		if holding or PetsDeps.locked("PetUpgrade") then
			return
		end
		if live.atCap or not live.xpReady or api.coins() < live.upgradeCost then
			api.audio.play("denied", 0.5)
			Motion.shake(upBtn.Parent or upBtn)
			local why = if live.atCap then PetsCopy.codes.MaxLevel elseif not live.xpReady then PetsCopy.codes.NotEnoughXp else PetsCopy.codes.NotEnoughCoins
			if hooks.notice then
				hooks.notice(why)
			else
				api.toasts.showText("PetUpgrade", why, "bad", 2)
			end
			return
		end
		holding = true
		api.pauseRender(60)
		Motion.squash(upBtn, 0.08)
		local first = HoldRepeat.press(hold)
		task.spawn(buy, first)
		heartbeat = RunService.Heartbeat:Connect(function(dt: number)
			if not upBtn.Parent then
				stop()
				return
			end
			local n = HoldRepeat.step(hold, dt)
			if n and not inFlight then
				task.spawn(buy, n)
			end
		end)
	end
	upBtn.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA then
			press()
		end
	end)
	upBtn.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA then
			stop()
		end
	end)
	upBtn.MouseLeave:Connect(stop)
	upBtn.AncestryChanged:Connect(function()
		if not upBtn:IsDescendantOf(game) then
			stop()
		end
	end)

	-- equip / unequip: the one primary (green) action of the screen, but only when a slot is free; otherwise the grey
	-- locked block that says why on tap (EquipGate, QA ui7b N4)
	local gate: EquipGate.Verdict = { enabled = true }
	do
		local ok, v = pcall(function(): EquipGate.Verdict
			local state = api.state()
			local cfg = api.config
			local slots = PetView.slots(state, cfg.Pets, cfg.Stages)
			local open = PetView.openSlots(slots)
			local used = if state.pets and state.pets.equipped then #state.pets.equipped else 0
			local nextStage: string? = nil
			for _, sl in slots do
				if sl.status == "locked" and sl.stage then
					nextStage = sl.stage.displayName
					break
				end
			end
			return EquipGate.verdict(open, used, card.equipped, nextStage, PetsCopy.detail)
		end)
		if ok and v then
			gate = v
		end
	end
	Kit.action(face, api, if card.equipped then PetsCopy.detail.unequip elseif gate.swap then PetsCopy.detail.swap else PetsCopy.detail.equip, true, function()
		if not gate.enabled then
			api.audio.play("denied", 0.5)
			-- said right above the Equip button, inside the card: never a toast over the panel (QA ui7b N8) and never a
			-- notice over the Level up / Release row (QA ui7c m5)
			local reason = gate.reason or PetsCopy.codes.NoSlot
			if hooks.notice then
				hooks.notice(reason) -- the one-page panel: Panels.notice along the window's foot
				return
			end
			local old = face:FindFirstChild("EquipReason")
			if old then
				old:Destroy()
			end
			local line = Ui.text({
				Name = "EquipReason", text = reason, type = "label", ink = "soft", fit = true, minSize = 11,
				AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromOffset(L.equip.x, L.equip.y - 4),
				Size = UDim2.fromOffset(L.equip.w, 22), ZIndex = 9,
			}, face)
			Motion.pop(line, { peak = 1.08 })
			task.delay(3, function()
				if line.Parent then
					Motion.tween(line, 0.25, "exit", { TextTransparency = 1 }):onDone(function()
						line:Destroy()
					end)
				end
			end)
			return
		end
		if gate.swap and not card.equipped then
			-- full team: the weakest member goes back to the pen and this pet takes its place
			local team = {}
			local state = api.state()
			for _, c in PetsModel.cards(state, deps) do
				if c.equipped then
					table.insert(team, { uid = c.uid, power = c.power })
				end
			end
			local out = EquipGate.swapOut(team)
			if not out then
				return
			end
			if hooks.notice and gate.reason then
				hooks.notice(gate.reason)
			end
			local off = PetsNet.equip(api, out, false)
			if not off.ok then
				return
			end
		end
		local res = PetsNet.equip(api, card.uid, not card.equipped)
		if res.ok and not card.equipped then
			local target = hooks.slotTarget()
			if target and img then
				local iconId = api.config.Icons and api.config.Icons[card.creatureId]
				Motion.flyFrom(img, target, if type(iconId) == "string" then iconId else "pets", 1, { size = 64 })
			end
			api.audio.play("goalDone", 0.5)
		end
	end, { variant = if card.equipped then "paper" elseif gate.swap then "blue" elseif gate.enabled then "green" else "locked", icon = if gate.enabled then nil else "lock", width = L.equip.w, height = L.equip.h, size = Kit.type("button"),
		Position = UDim2.fromOffset(L.equip.x, L.equip.y), ZIndex = 8 })

	-- release: red and the smallest. It asks first: a confirm card slides over the three buttons, with Keep (the
	-- safe choice) the larger button and Release the red one. Nothing leaves the pen on a single tap.
	local confirm: GuiObject? = nil
	local function closeConfirm()
		local c = confirm
		confirm = nil
		if c then
			Motion.cancelAll(c)
			c:Destroy()
		end
	end
	local function doRelease()
		closeConfirm()
		local ok, res = pcall(api.net.invoke, "ReleaseCreature", card.uid)
		if ok and type(res) == "table" and res.ok then
			local gained = if type(res.data) == "table" and type(res.data.coinsGained) == "number" then res.data.coinsGained else 0
			api.toasts.showText("PetReleased", PetsCopy.render(PetsCopy.ui7.released, { coins = PetsModel.short(gained) }), "good", 2.2)
			hooks.onReleased(card.uid)
		else
			api.audio.play("denied", 0.5)
		end
	end
	local function openConfirm()
		if confirm then
			return
		end
		local CL: any
		if L.confirm then
			-- the compact card: the confirm is one screen tall and ends under Release (PageLayout.compact)
			local box = L.confirm
			local bh = math.max(math.min(touch, 56), 40)
			local by = box.h - 8 - edge - bh
			local releaseW = math.floor(math.clamp((box.w - 16) * 0.38, math.max(touch, 64), 160))
			CL = {
				box = box, text = { x = 8, y = 8, w = box.w - 16, h = math.max(16, by - 16) },
				keep = { x = 8, y = by, w = box.w - 16 - releaseW - 8, h = bh }, release = { x = box.w - 8 - releaseW, y = by, w = releaseW, h = bh },
			}
		else
			CL = PetsModel.releaseConfirm(L, touch, edge)
		end
		local cHolder, cFace = Ui.surface({
			Name = "ReleaseConfirm", Position = UDim2.fromOffset(CL.box.x, CL.box.y), Size = UDim2.fromOffset(CL.box.w, CL.box.h),
			fill = "paper", radius = T7.component.card.radius, elevation = 1, edge = 0, stroke = T7.outline.normal, gloss = false, ZIndex = 20,
		}, face)
		confirm = cHolder
		-- taps on the confirm never reach the buttons under it
		local sink = Ui.make("TextButton", { Name = "Sink", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 20 }, cFace)
		sink.Active = true
		local text = Ui.text({
			Name = "Question", text = PetsCopy.render(PetsCopy.ui7.releaseAsk, { name = card.name }), type = "bodyL", ink = true, wrapped = true, scaled = true,
			Position = UDim2.fromOffset(CL.text.x, CL.text.y), Size = UDim2.fromOffset(CL.text.w, CL.text.h), ZIndex = 21,
		}, cFace)
		text.Active = false
		Kit.action(cFace, api, PetsCopy.ui7.releaseKeep, true, closeConfirm, {
			variant = "blue", width = CL.keep.w, height = CL.keep.h, size = Kit.type("button"), Position = UDim2.fromOffset(CL.keep.x, CL.keep.y), ZIndex = 22,
		})
		Kit.action(cFace, api, PetsCopy.ui7.release, true, doRelease, {
			variant = "red", width = CL.release.w, height = CL.release.h, size = Kit.type("label"), Position = UDim2.fromOffset(CL.release.x, CL.release.y), ZIndex = 22,
		})
		Motion.slideIn(cHolder, "bottom", { distance = 16 })
		api.audio.play("uiOpen", 0.5)
	end
	Kit.action(face, api, PetsCopy.ui7.release, not card.equipped and hooks.favourite ~= true, openConfirm, { variant = "red", width = L.release.w, height = L.release.h, size = Kit.type("label"),
		Position = UDim2.fromOffset(L.release.x, L.release.y), ZIndex = 8 })
	-- favourite: a 44 pt square (PageLayout.detail: beside Equip; compact: beside Release); blue while it is on
	if L.lock and hooks.onLock then
		local on = hooks.favourite == true
		Blocks7.button(face, {
			variant = if on then "secondary" else "quiet", text = "", icon = "lock", token = "label", form = api.form, Name = "Favourite",
			Size = UDim2.fromOffset(L.lock.w, L.lock.h), Position = UDim2.fromOffset(L.lock.x, L.lock.y), ZIndex = 8, audio = api.audio,
			onClick = function()
				if hooks.onLock then
					hooks.onLock(not on)
				end
			end,
		})
	end
	if hooks.extra then
		hooks.extra(face)
	end
	return holder
end

return DetailCard
