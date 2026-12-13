--!strict
-- The Fuse tab (design section 3): pick a pet, see its three actions (Add star, Make Shiny, Make Gold) with what
-- each does, the copies it spends against what you have, the coin price, and the Substitute toggle (other species of
-- the same rarity count 3 for 1). An affordable action breathes; pressing it runs FuseCeremony. Locked actions show
-- the padlock line from Locks (Fusion at Meadow_08, Make Shiny Meadow_12, Make Gold Candy_01). Roblox runtime.

local Theme = require(script.Parent.Parent.Theme)
local Motion = require(script.Parent.Parent.Motion)
local Locks = require(script.Parent.Parent.Locks)
local Kit = require(script.Parent.Parent.Panels.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetIcon = require(script.Parent.PetIcon)
local PetsDeps = require(script.Parent.PetsDeps)
local PetsCopy = require(script.Parent.PetsCopy)
local PetsModel = require(script.Parent.PetsModel)
local FuseModel = require(script.Parent.FuseModel)
local PetCard = require(script.Parent.PetCard)
local FuseCeremony = require(script.Parent.FuseCeremony)

local FuseTab = {}

local C = Theme.colours :: any

local function lockedCard(content: Instance, api: any, order: number): GuiObject
	local face = Kit.card(content, 150, nil, order)
	local ic = Ui.icon("lock", 44, C.white, face)
	ic.AnchorPoint = Vector2.new(0.5, 0)
	ic.Position = UDim2.new(0.5, 0, 0, 14)
	ic.ZIndex = 6
	Kit.fit(face, PetsCopy.fuse.title, Kit.type("heading"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 64)).ZIndex = 6
	Kit.fit(face, Locks.text("Fusion"), Kit.type("body"), C.muted, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 96)).ZIndex = 6
	Kit.fit(face, PetsCopy.fuse.pickHint, Kit.type("micro"), C.faint, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 18), UDim2.fromOffset(12, 122)).ZIndex = 6
	Motion.popIn(ic, { from = 0.5 })
	return Kit.holder(face)
end

local function picker(content: Instance, api: any, cards: { PetsModel.Card }, state: any, deps: any, selected: string?, order: number, onPick: (string) -> ()): GuiObject
	local tileW, tileH = 84, 104
	local row = Kit.row(content, tileH + 8, order)
	local scroll = Ui.make("ScrollingFrame", {
		Name = "Picker", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ScrollingDirection = Enum.ScrollingDirection.X,
		CanvasSize = UDim2.fromOffset(#cards * (tileW + 8), 0), ScrollBarThickness = 4, ElasticBehavior = Enum.ElasticBehavior.Always,
		AutomaticCanvasSize = Enum.AutomaticSize.None,
	}, row)
	for i, c in cards do
		local sel = c.uid == selected
		local rc = PetCard.rarityColour(c.rarity)
		local holder = Ui.make("Frame", { Name = "Pick_" .. c.uid, BackgroundTransparency = 1, Size = UDim2.fromOffset(tileW, tileH), Position = UDim2.fromOffset((i - 1) * (tileW + 8) + 2, 4) }, scroll)
		local f = Ui.frame({ Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(if sel then C.cardTop else C.panelLight) }, holder)
		Ui.corner(f, Theme.radius.normal)
		Ui.stroke(f, if sel then Theme.stroke.thick else Theme.stroke.thin, if sel then C.white else rc).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		PetIcon.draw(f, api, c.creatureId, { Size = UDim2.fromOffset(52, 52), Position = UDim2.new(0.5, 0, 0, 6), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 4 })
		PetCard.stars(f, c.star, 9, UDim2.new(0.5, 0, 0, 58), Vector2.new(0.5, 0), 5)
		local p = FuseModel.primary(c, state, deps)
		if p and p.need > 0 then
			local bar = Ui.progress(f, { height = 10, variant = if p.haveOwn >= p.need then "gold" else "pink", ratio = math.clamp(p.haveOwn / p.need, 0, 1), stroke = 0 })
			bar.frame.Position = UDim2.new(0, 6, 1, -30)
			bar.frame.Size = UDim2.new(1, -12, 0, 10)
			bar.frame.ZIndex = 5
		end
		Kit.fit(f, PetsModel.short(c.power), Kit.type("micro"), PetCard.GOLD, Enum.TextXAlignment.Center, UDim2.new(1, -6, 0, 16), UDim2.new(0, 3, 1, -18)).ZIndex = 5
		PetCard.badge(f, c.look, c.variant, 7, UDim2.fromOffset(2, 2))
		local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 10 }, f)
		Motion.press(hit, { face = holder })
		hit.Activated:Connect(function()
			api.audio.play("uiClick", 0.5)
			onPick(c.uid)
		end)
	end
	return row
end

local function reasonText(a: FuseModel.Action, deps: any): string
	if a.reason == "MaxStars" then
		return PetsCopy.fuse.maxStars
	elseif a.reason == "AlreadyShiny" then
		return PetsCopy.fuse.alreadyShiny
	elseif a.reason == "AlreadyGold" then
		return PetsCopy.fuse.alreadyGold
	elseif a.reason == "NeedShiny" then
		return PetsCopy.fuse.needShiny
	elseif a.reason == "NeedStars" then
		return PetsCopy.render(PetsCopy.fuse.needStars, { n = deps.power.goldMinStar })
	end
	return PetsCopy.fuse.notFusable
end

local function bodyText(a: FuseModel.Action, card: PetsModel.Card, deps: any, api: any): string
	if a.action == "Star" then
		local cur = deps.power.starMultiplier[card.star] or 1
		local nxt = deps.power.starMultiplier[math.min(deps.power.maxStar, card.star + 1)] or cur
		return PetsCopy.render(PetsCopy.fuse.StarBody, { star = card.star + 1, mult = string.format("%.2g", nxt / cur) })
	end
	local fid = if a.action == "Shiny" then deps.shinyFinishId else deps.goldFinishId
	local v = PetsModel.variantOf(deps.variants, fid)
	local key = if a.action == "Shiny" then PetsCopy.fuse.ShinyBody else PetsCopy.fuse.GoldBody
	return PetsCopy.render(key, { mult = if v then v.petMultiplier else 1, income = if v then v.incomeMultiplier else 1 })
end

local function actionCard(content: Instance, api: any, card: PetsModel.Card, a: FuseModel.Action, deps: any, order: number, onFuse: (FuseModel.Action) -> ()): GuiObject
	local touch = math.max(api.minTouch, 44)
	local h = 96
	local face = Kit.card(content, h, nil, order)
	local accent = if a.action == "Gold" then PetCard.GOLD elseif a.action == "Shiny" then PetCard.SHINY else 0xFFD86A
	local ic = Ui.icon(if a.action == "Star" then "star" elseif a.action == "Shiny" then "sparkle" else "crown", 34, if a.possible then accent else C.faint, face)
	ic.Position = UDim2.fromOffset(12, 14)
	ic.ZIndex = 6
	local bw = 128
	local tw = api.contentW - 60 - bw - 20
	Kit.fit(face, (PetsCopy.fuse :: any)[a.action], Kit.type("heading"), if a.possible then C.white else C.muted, Enum.TextXAlignment.Left, UDim2.fromOffset(tw, 24), UDim2.fromOffset(56, 8)).ZIndex = 6
	Kit.fit(face, if a.possible then bodyText(a, card, deps, api) else reasonText(a, deps), Kit.type("micro"), if a.possible then C.muted else C.faint,
		Enum.TextXAlignment.Left, UDim2.fromOffset(tw, 16), UDim2.fromOffset(56, 34)).ZIndex = 6
	if a.possible and a.need > 0 then
		-- own copies fill gold, substitutes stack after them in pink
		local barW = tw
		local track = Ui.progress(face, { height = 16, variant = "gold", ratio = math.clamp(a.haveOwn / a.need, 0, 1), stroke = 0 })
		track.frame.Position = UDim2.fromOffset(56, 56)
		track.frame.Size = UDim2.fromOffset(barW, 16)
		track.frame.ZIndex = 6
		if a.haveSub > 0 and a.haveOwn < a.need then
			local subRatio = math.clamp(a.haveSub / a.need, 0, 1 - a.haveOwn / a.need)
			local sub = Ui.frame({ Name = "Sub", BackgroundColor3 = Ui.rgb(Theme.grad.pink.top), Size = UDim2.new(subRatio, 0, 1, 0),
				Position = UDim2.new(math.clamp(a.haveOwn / a.need, 0, 1), 0, 0, 0), ZIndex = 7 }, track.frame)
			Ui.pill(sub)
		end
		local t = Kit.fit(track.frame, PetsCopy.render(PetsCopy.fuse.needCopies, { have = a.have, need = a.need }), Kit.type("micro") - 1, C.white,
			Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
		t.ZIndex = 9
		local price = Kit.fit(face, PetsCopy.render(PetsCopy.fuse.needCoins, { coins = PetsModel.short(a.coins) }), Kit.type("micro"),
			if a.enoughCoins then PetCard.GOLD else Theme.grad.bad.top, Enum.TextXAlignment.Left, UDim2.fromOffset(tw, 16), UDim2.fromOffset(56, 74))
		price.ZIndex = 6
	end
	local btn = Kit.action(face, api, PetsCopy.detail.fuse, a.ready, function()
		onFuse(a)
	end, { variant = if a.action == "Gold" then "gold" elseif a.action == "Shiny" then "buttonAlt" else "pink", width = bw, height = touch,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 8, breathe = a.ready, shine = a.ready,
		size = Kit.type("label") + 2 })
	if a.action ~= "Star" then
		Locks.bind(btn, a.featureId, { compact = true, name = (PetsCopy.fuse :: any)[a.action] })
	end
	return Kit.holder(face)
end

-- Renders the tab. `session` is PetsDeps.session (fuseUid and substitute persist); `refresh` re-renders the panel.
function FuseTab.render(content: Instance, api: any, state: any, deps: any, cards: { PetsModel.Card }, session: any, refresh: () -> ()): { GuiObject }
	local items: { GuiObject } = {}
	if PetsDeps.locked("Fusion") then
		table.insert(items, lockedCard(content, api, 1))
		return items
	end
	if #cards == 0 then
		local r = Kit.row(content, 48, 1)
		Kit.label(r, PetsCopy.fuse.pick, Kit.type("body"), C.muted, Enum.TextXAlignment.Center, true)
		return items
	end
	local coins = api.coins()
	local sorted = PetsModel.sort(cards, "Power")
	local selected: PetsModel.Card? = nil
	for _, c in sorted do
		if c.uid == session.fuseUid then
			selected = c
		end
	end
	if not selected then
		-- default: the strongest pet with something ready, else the strongest
		for _, c in sorted do
			for _, a in FuseModel.actions(c, state, deps, session.substitute, coins) do
				if a.ready and not PetsDeps.locked(a.featureId) then
					selected = c
					break
				end
			end
			if selected then
				break
			end
		end
		selected = selected or sorted[1]
		session.fuseUid = (selected :: PetsModel.Card).uid
	end
	local card = selected :: PetsModel.Card

	table.insert(items, Kit.section(content, PetsCopy.fuse.pick, 1))
	table.insert(items, picker(content, api, sorted, state, deps, card.uid, 2, function(uid: string)
		session.fuseUid = uid
		refresh()
	end))

	-- the chosen pet + substitute toggle
	local head = Kit.card(content, 84, nil, 3)
	local rc = PetCard.rarityColour(card.rarity)
	PetIcon.draw(head, api, card.creatureId, { Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(10, 10), ZIndex = 5 })
	Kit.fit(head, card.name, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(api.contentW - 180, 24), UDim2.fromOffset(84, 8)).ZIndex = 6
	PetCard.stars(head, card.star, 14, UDim2.fromOffset(84, 34), nil, 6)
	Kit.fit(head, PetsModel.short(card.power), Kit.type("label"), PetCard.GOLD, Enum.TextXAlignment.Left, UDim2.fromOffset(120, 18), UDim2.fromOffset(84, 54)).ZIndex = 6
	local rarity = api.config.RarityById[card.rarity]
	local subText = PetsCopy.render(PetsCopy.fuse.substitute, { rarity = if rarity then rarity.displayName or card.rarity else card.rarity })
	Kit.fit(head, PetsCopy.fuse.substituteShort, Kit.type("micro"), C.muted, Enum.TextXAlignment.Right, UDim2.fromOffset(150, 16), UDim2.new(1, -164, 0, 10)).ZIndex = 6
	local tog = Ui.toggle(head, { on = session.substitute == true, onChange = function(on: boolean)
		session.substitute = on
		api.audio.play("uiClick", 0.4)
		task.delay(0.15, refresh)
	end })
	tog.frame.AnchorPoint = Vector2.new(1, 0)
	tog.frame.Position = UDim2.new(1, -12, 0, 30)
	tog.frame.ZIndex = 8
	Kit.fit(head, subText, Kit.type("micro") - 1, C.faint, Enum.TextXAlignment.Right, UDim2.fromOffset(api.contentW * 0.6, 14), UDim2.new(1, -12 - api.contentW * 0.6, 1, -18)).ZIndex = 6
	local _ = rc
	table.insert(items, Kit.holder(head))

	for i, a in FuseModel.actions(card, state, deps, session.substitute == true, coins) do
		table.insert(items, actionCard(content, api, card, a, deps, 3 + i, function(act: FuseModel.Action)
			if FuseCeremony.isRunning() or PetsDeps.locked(act.featureId) then
				return
			end
			FuseCeremony.play(api, card, act.action, session.substitute == true, act.need, act.result, function(_ok: boolean)
				refresh()
			end)
		end))
	end
	return items
end

return FuseTab
