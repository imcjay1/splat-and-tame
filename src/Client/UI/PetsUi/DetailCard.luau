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

local DetailCard = {}

local C = Theme.colours :: any
local GOLD = PetCard.GOLD
local TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }

export type Hooks = {
	onFuse: (uid: string) -> (),
	slotTarget: () -> GuiObject?, -- where an equipped pet flies to
}

local function boostRow(parent: Instance, card: PetsModel.Card, w: number, y: number): Frame
	local row = Ui.make("Frame", { Name = "Boosts", BackgroundTransparency = 1, Size = UDim2.fromOffset(w, 34), Position = UDim2.fromOffset(0, y), ZIndex = 6, Active = false }, parent)
	local colW = math.floor(w / #TRAITS)
	for i, t in TRAITS do
		local v = card.boosts[t] or 0
		local own = t == card.trait
		local col = if own then Theme.grad.good.top elseif v > 0 then C.white else C.faint
		local ic = Ui.icon(PetCard.TRAIT_ICON[t] or "star", 14, col, row)
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.fromOffset((i - 0.5) * colW, 0)
		ic.ZIndex = 7
		Kit.fit(row, if v > 0 then "+" .. PetsModel.percent(v) else "-", Kit.type("micro"), col, Enum.TextXAlignment.Center,
			UDim2.fromOffset(colW - 2, 16), UDim2.fromOffset((i - 1) * colW + 1, 16)).ZIndex = 7
	end
	return row
end

function DetailCard.build(content: Instance, api: any, card: PetsModel.Card, deps: PetsModel.Deps, order: number, hooks: Hooks): GuiObject
	local W = api.contentW
	local touch = math.max(api.minTouch, 44)
	local h = 206 + touch
	local face = Kit.card(content, h, nil, order, Theme.stroke.thick)
	local rc = PetCard.rarityColour(card.rarity)
	local strokeObj = face:FindFirstChildOfClass("UIStroke")
	if strokeObj then
		strokeObj.Color = Ui.rgb(if card.look == "Gold" then GOLD elseif card.look == "Shiny" then PetCard.SHINY else rc)
	end

	-- left: the creature on a rarity disc
	local disc = Ui.frame({ Name = "Disc", Size = UDim2.fromOffset(118, 118), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = Ui.rgb(Theme.darken(rc, 0.25)), ZIndex = 4 }, face)
	Ui.pill(disc)
	Ui.stroke(disc, Theme.stroke.thick, rc)
	local img = PetIcon.draw(disc, api, card.creatureId, {
		Size = UDim2.fromOffset(100, 100), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5,
	})
	if img and img:IsA("ImageLabel") and card.look == "Gold" then
		img.ImageColor3 = Color3.fromRGB(255, 226, 140)
	end
	if card.look and Motion.effects().loops then
		Motion.rays(disc, if card.look == "Gold" then GOLD else PetCard.SHINY)
	end
	PetCard.badge(face, card.look, card.variant, 9, UDim2.fromOffset(14, 10))
	PetCard.stars(face, card.star, 16, UDim2.fromOffset(71, 134), Vector2.new(0.5, 0), 7)

	-- right: name, power, boosts
	local x = 142
	local rw = W - x - 12
	local rarity = api.config.RarityById[card.rarity]
	Kit.fit(face, card.name, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(rw, 26), UDim2.fromOffset(x, 10)).ZIndex = 6
	Kit.fit(face, (if card.variant then card.variant .. " " else "") .. (if rarity then rarity.displayName or card.rarity else card.rarity),
		Kit.type("micro"), rc, Enum.TextXAlignment.Left, UDim2.fromOffset(rw, 16), UDim2.fromOffset(x, 36)).ZIndex = 6
	local bolt = Ui.icon("lightning", 26, GOLD, face)
	bolt.Position = UDim2.fromOffset(x - 2, 56)
	bolt.ZIndex = 7
	local powerLabel = Kit.fit(face, PetsModel.short(card.power), Kit.type("title"), GOLD, Enum.TextXAlignment.Left, UDim2.fromOffset(rw - 30, 34), UDim2.fromOffset(x + 26, 52))
	powerLabel.ZIndex = 7
	Kit.fit(face, PetsCopy.card.powerLabel, Kit.type("micro"), C.muted, Enum.TextXAlignment.Right, UDim2.fromOffset(80, 16), UDim2.new(0, x + rw - 80, 0, 62)).ZIndex = 6
	local boosts = Ui.make("Frame", { Name = "BoostHost", BackgroundTransparency = 1, Size = UDim2.fromOffset(rw, 34), Position = UDim2.fromOffset(x, 92), ZIndex = 6 }, face)
	boostRow(boosts, card, rw, 0)
	if card.allShare > 0 then
		Kit.fit(face, PetsCopy.render(PetsCopy.card.allStats, { percent = PetsModel.percent(card.allShare) }), Kit.type("micro"), GOLD,
			Enum.TextXAlignment.Left, UDim2.fromOffset(rw, 14), UDim2.fromOffset(x, 126)).ZIndex = 6
	end

	-- level and XP
	local ly = 158
	local levelLabel = Kit.fit(face, "", Kit.type("label"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(W * 0.45, 18), UDim2.fromOffset(12, ly))
	levelLabel.ZIndex = 6
	local xpLabel = Kit.fit(face, "", Kit.type("micro"), C.muted, Enum.TextXAlignment.Right, UDim2.fromOffset(W * 0.5, 18), UDim2.new(1, -12 - W * 0.5, 0, ly))
	xpLabel.ZIndex = 6
	local xpBar = Ui.progress(face, { height = 12, variant = "buttonAlt", ratio = card.xpRatio, stroke = 0 })
	xpBar.frame.Position = UDim2.fromOffset(12, ly + 22)
	xpBar.frame.Size = UDim2.new(1, -24, 0, 12)
	xpBar.frame.ZIndex = 6

	-- the live card: patched locally while a hold buys levels (the panel does not re-render under a held finger)
	local live = card
	local entryXp = 0
	for _, e in api.state().pen or {} do
		if e.uid == card.uid then
			entryXp = e.petXp or 0
		end
	end

	-- buttons
	local by = h - touch - 12
	local gap = 8
	local bw = math.floor((W - 24 - gap * 2) / 3)
	local upBtn: any
	local function paint()
		levelLabel.Text = if live.atCap then PetsCopy.render(PetsCopy.card.levelMax, { level = live.level })
			else PetsCopy.render(PetsCopy.card.level, { level = live.level, cap = live.levelCap })
		xpLabel.Text = if live.atCap then "" elseif live.xpReady then PetsCopy.card.xpReady else PetsCopy.render(PetsCopy.card.xpNeeds, { xp = math.ceil(live.xpShort) })
		xpLabel.TextColor3 = Ui.rgb(if live.xpReady then Theme.grad.good.top else C.muted)
		xpBar.setVariant(if live.atCap then "gold" elseif live.xpReady then "good" else "buttonAlt")
		xpBar.set(live.xpRatio, true)
		if upBtn then
			local can = not live.atCap and live.xpReady and api.coins() >= live.upgradeCost
			Ui.setButtonText(upBtn, if live.atCap then PetsCopy.detail.maxLevel else PetsModel.short(live.upgradeCost))
			Ui.setVariant(upBtn, if can then "good" else "disabled")
		end
	end

	upBtn = Ui.button({
		text = if card.atCap then PetsCopy.detail.maxLevel else PetsModel.short(card.upgradeCost), label = PetsCopy.detail.upgrade,
		icon = if card.atCap then nil else "coin", width = bw, height = touch, minSize = api.minTouch, size = Kit.type("label") + 2,
		variant = "good", Position = UDim2.fromOffset(12, by), ZIndex = 8, sound = false,
	}, face)
	Kit.fit(face, PetsCopy.detail.upgrade, Kit.type("micro"), C.muted, Enum.TextXAlignment.Center, UDim2.fromOffset(bw, 14), UDim2.fromOffset(12, by - 15)).ZIndex = 6
	upBtn:SetAttribute("OnboardingKey", "PetUpgrade") -- onboarding4 points its guide at this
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
			star = live.star, petXp = entryXp, islandId = live.islandId, stageOrder = live.stageOrder, tamedAt = live.tamedAt }
		local nc = PetsModel.card(entry, api.state(), deps, { [live.uid] = live.equipped })
		if nc then
			live = nc
		end
		local gained = live.level - before.level
		Motion.countTo(powerLabel, before.power, live.power, 0.35, PetsModel.short)
		Motion.punch(powerLabel, 0.18 + math.min(0.2, gained * 0.03))
		local at = Kit.centre(powerLabel)
		Motion.floatText(at, PetsCopy.render(PetsCopy.detail.levelUp, { n = gained }), Theme.grad.good.top, { size = 26 })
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
			api.toasts.showText("PetUpgrade", if live.atCap then PetsCopy.codes.MaxLevel elseif not live.xpReady then PetsCopy.codes.NotEnoughXp
				else PetsCopy.codes.NotEnoughCoins, "bad", 2)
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

	-- equip / unequip
	local eqBtn: any
	eqBtn = Kit.action(face, api, if card.equipped then PetsCopy.detail.unequip else PetsCopy.detail.equip, true, function()
		local res = PetsNet.equip(api, card.uid, not card.equipped)
		if res.ok and not card.equipped then
			local target = hooks.slotTarget()
			if target and img then
				local iconId = api.config.Icons and api.config.Icons[card.creatureId]
				Motion.flyFrom(img, target, if type(iconId) == "string" then iconId else "heart", 1, { size = 64 })
			end
			api.audio.play("goalDone", 0.5)
		end
	end, { variant = if card.equipped then "neutral" else "button", width = bw, height = touch, size = Kit.type("label") + 2,
		Position = UDim2.fromOffset(12 + bw + gap, by), ZIndex = 8 })

	-- fuse
	local fuseBtn = Kit.action(face, api, PetsCopy.detail.fuse, true, function()
		hooks.onFuse(card.uid)
	end, { variant = "pink", width = bw, height = touch, size = Kit.type("label") + 2, icon = "sparkle",
		Position = UDim2.fromOffset(12 + (bw + gap) * 2, by), ZIndex = 8 })
	Locks.bind(fuseBtn, "Fusion", { compact = true, name = PetsCopy.fuse.title })
	local _ = eqBtn
	return Kit.holder(face)
end

return DetailCard
