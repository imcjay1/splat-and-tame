--!strict
-- Egg altar (Outpost and Summit stages), 16 Dec rework. A compact centred card that stays open between eggs: the pod
-- large and bobbing on its pink tile, the rarity odds strip with a lit "new species" marker, Open 1 / Open 3 /
-- Open Max with the price on each button, and an Auto switch. Each open plays the hatch over the card (Hatch, its
-- own ScreenGui above panels) and the card is still here afterwards, ready for the next one. Altars never sell out.
-- Numbers and decisions: AltarModel (Lune-tested). The server re-checks price, coins, distance and the cap.
local Copy = require(script.Parent.Parent.Copy)
local AltarCopy = require(script.Parent.Parent.AltarCopy)
local AltarModel = require(script.Parent.Parent.AltarModel)
local ClientEvents = require(script.Parent.Parent.ClientEvents)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Hatch = require(script.Parent.Parent.Hatch)
local HatchModel = require(script.Parent.Parent.HatchModel)
local Kit7 = require(script.Parent.Parent.Kit7)
local Motion = require(script.Parent.Parent.Motion)
local Theme7 = require(script.Parent.Parent.Theme7)
local ShopModel = require(script.Parent.Parent.ShopModel)
local Ui = require(script.Parent.Parent.UiKit)

local T = Theme7

local function fill(template: string, params: { [string]: any }): string
	return (string.gsub(template, "{(%w+)}", function(k: string): string
		local v = params[k]
		return if v ~= nil then tostring(v) else "{" .. k .. "}"
	end))
end

local function sizes(form: string): AltarModel.Sizes
	return {
		heading = T.type("heading", form), label = T.type("label", form), chip = T.pick(T.component.chip.height, form),
		button = T.pick(T.component.button.height.medium, form), touch = Ui.minTouch(),
	}
end

local function bleeds(): AltarModel.Bleeds
	return { card = Kit7.bleed("card"), button = Kit7.bleed("button"), chip = Kit7.bleed("chip") }
end

local function rankOf(rarity: string): number
	local r = Deps.Config.RarityById[rarity]
	return if r then r.rank else 1
end

local function rarityOf(id: string): string?
	local c = Deps.Config.CreatureById[id]
	return if c then c.rarity else nil
end

-- The altar's egg, its price (stage-1 altars sell the island pod at priceGateFraction x the gate, like the server)
local function eggOf(stage: any): (any?, number)
	local C = Deps.Config
	local se = C.StageEggById[stage.eggId]
	if se then
		return se, se.price
	end
	local pod = C.EggById[stage.eggId]
	if not pod then
		return nil, math.huge
	end
	local gate = 0
	for _, g in stage.gate or {} do
		if g.kind == "Coins" then
			gate = g.amount
		end
	end
	local want = C.Eggs.StageShop.priceGateFraction * gate
	-- two significant figures, as Logic/EggShop.sig2 (the server's price)
	if want > 0 then
		local p = 10 ^ (math.floor(math.log10(want)) - 1)
		want = math.floor(want / p + 0.5) * p
	end
	return pod, math.max(pod.price, want)
end

local function oddsRows(stage: any, egg: any): { AltarModel.OddsRow }
	local C = Deps.Config
	local shop = C.Eggs.StageShop
	local floorR = C.RarityById[shop.rareBoostMinRarity or "Rare"]
	return AltarModel.odds(C.Rarities, stage.rarityWeights or {}, stage.species or {}, rarityOf, shop.rareWeightBoost or 1,
		if floorR then floorR.rank else 3, egg.luckBonus or 1)
end

local autoOn = false -- survives re-renders while the card is open

local function popupWidth(form: string): number
	local info = Ui.info
	if not info then
		return 520
	end
	local c = T.popupCoverage[form] or T.popupCoverage.phone
	return math.max(math.floor(info.viewW * c.w), Kit7.POPUP_MIN.w) - 2 * T.pick(T.component.panel.padding, form)
end

return {
	title = Copy.stage.eggTitle,
	accent = "pink",
	feature = "eggs",
	icon = "egg",
	popup = true, -- a compact centred card sized to its rows: no empty paper, nothing under the HUD
	fixed = true, -- lays out its own body (AltarModel.layout); nothing scrolls
	popupBody = function(form: string): number
		return AltarModel.bodyHeight(sizes(form), bleeds(), 5, popupWidth(form))
	end,
	watch = { "coins", "stages", "index" },
	onClose = function(_api: any)
		if autoOn then
			autoOn = false
			Hatch.stopAuto()
		end
	end,
	render = function(content: Instance, api: any, args: any)
		local stage = if args and args.stageId then Deps.stages.byId[args.stageId] else nil
		local egg, price = nil, math.huge
		if stage and stage.eggId then
			egg, price = eggOf(stage)
		end
		if not stage or not egg then
			api.close()
			return
		end
		local form = api.form
		local sz = sizes(form)
		local b = bleeds()
		local state = api.state() or {}
		local unlocked = Deps.StageModel.isUnlocked(state, stage.id)
		local coins = api.coins()
		local rows = oddsRows(stage, egg)
		local L = AltarModel.layout(api.contentW, api.contentH, sz, b, #rows)
		local cap = Deps.Config.Eggs.Hatch.maxPerBuy
		local multi = Deps.Config.Eggs.Hatch.multiCount
		local art = ShopModel.eggArt(egg.id, Blocks7.Icons7)
		local function at(r: AltarModel.Rect): (UDim2, UDim2)
			return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
		end

		-- the egg card: the pod large, centred and gently bobbing on the pink tile
		local ep, es = at(L.egg)
		local tile = Blocks7.artTile(content, "pink", { Size = es, Position = ep, ZIndex = 4, rays = true })
		local pod = Blocks7.art(tile, art, L.art.w, { Position = UDim2.fromOffset(L.art.x + L.art.w / 2, L.art.y + L.art.h / 2), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 })
		if not Motion.isReduced() then
			local home = pod.Position
			Motion.loop(pod, 1.4, "sine", { Position = home - UDim2.fromOffset(0, AltarModel.bob(L.art.w)) }, true)
		end
		local np, ns = at(L.name)
		Blocks7.text(tile, { text = egg.displayName, token = "heading", form = form, Size = ns, Position = np, ZIndex = 6, fit = true })
		local lp, ls = at(L.luck)
		Blocks7.chip(tile, { text = fill(AltarCopy.luck, { luck = egg.luckBonus or 1 }), icon = "stat_luck", ramp = "paper", form = form, Size = ls, Position = lp, ZIndex = 6 })

		-- the odds strip: one chip per rarity in its colour, with its chance
		local tp, ts = at(L.oddsTitle)
		Blocks7.text(content, { text = AltarCopy.odds, token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, Size = ts, Position = tp, ZIndex = 5, fit = true })
		for i, row in rows do
			local rc = L.chips[i]
			if rc then
				local look = (T.rarity :: any)[row.rarity] or T.rarity.Common
				local f = Instance.new("Frame")
				f.Name = "Odds" .. row.rarity
				f.BackgroundColor3 = Ui.rgb(look.base)
				f.BorderSizePixel = 0
				f.Position, f.Size = at(rc)
				f.ZIndex = 5
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, T.component.chip.radius)
				corner.Parent = f
				local stroke = Instance.new("UIStroke")
				stroke.Thickness = T.component.chip.outline
				stroke.Color = Ui.rgb(look.edge)
				stroke.Parent = f
				f.Parent = content
				local name = (Deps.Config.RarityById[row.rarity] or { displayName = row.rarity }).displayName
				Blocks7.text(f, { text = fill(AltarCopy.chip, { rarity = name, p = HatchModel.oddsText(row.p) }), token = "label", form = form,
					colour = if look.chipLabel == "ink" then T.colours.ink else T.colours.white, onColour = look.chipLabel ~= "ink",
					Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), ZIndex = 6, fit = true })
			end
		end
		-- the new-species marker: lit (gold, sparkling) while there is something left to find here
		local index = state.index or {}
		local pNew = AltarModel.newChance(rows, stage.species or {}, rarityOf, function(id: string): boolean
			return index[id] ~= nil
		end)
		local mp, ms = at(L.newMark)
		local lit = pNew > 0
		local mark = Blocks7.chip(content, { text = if lit then fill(AltarCopy.newChance, { p = HatchModel.oddsText(pNew) }) else AltarCopy.allFound,
			icon = if lit then "star" else nil, ramp = if lit then "gold" else "paper", form = form, Size = ms, Position = mp, ZIndex = 5, Name = "NewSpecies" })
		if lit and not Motion.isReduced() then
			Motion.shine(mark, { period = 2.4 })
		end

		-- Open 1 / Open 3 / Open Max, the price on each
		local function open(count: number, which: string)
			if Hatch.isPlaying() then
				return
			end
			local res = api.net.invoke("BuyStageEggs", stage.id, count)
			local after = AltarModel.afterOpen(res, Copy.stageEggCodeToKey :: any)
			if after.toast then
				api.toasts.show(after.toast)
			end
			if #after.results > 0 then
				api.net.send("ClientEvent", "AltarOpened", ClientEvents.altarOpened(#after.results, egg.id, which))
				api.playTame(after.results, { mode = after.mode, eggId = egg.id, art = art })
			end
			-- the panel stays open: the hatch plays over it and it is ready for the next press
		end
		local buttons = AltarModel.buttons(coins, price, cap, multi, not unlocked)
		local rects = { one = L.one, three = L.three, max = L.max }
		for _, btn in buttons do
			local r = rects[btn.id]
			local label = if btn.id == "one" then AltarCopy.openOne elseif btn.id == "three" then AltarCopy.openThree
				elseif btn.count > 1 then fill(AltarCopy.openMaxN, { n = btn.count }) else AltarCopy.openMax
			local bp, bs = at(r)
			local holder, face = Blocks7.button(content, { variant = if btn.enabled then (if btn.id == "max" then "premium" else "primary") else "locked",
				text = "", form = form, Size = bs, Position = bp, ZIndex = 6, Name = "Open_" .. btn.id, audio = api.audio,
				onClick = function()
					if btn.enabled then
						open(btn.count, btn.id)
					end
				end })
			local _ = holder
			local col = if btn.enabled then T.colours.white else T.colours.ink
			Blocks7.text(face, { text = label, token = "label", form = form, colour = col, onColour = btn.enabled,
				Size = UDim2.new(1, -12, 0, sz.label), Position = UDim2.fromOffset(6, 6), ZIndex = 9, fit = true, Name = "Count" })
			local priceRow = Instance.new("Frame")
			priceRow.Name = "Price"
			priceRow.BackgroundTransparency = 1
			priceRow.Size = UDim2.new(1, -12, 0, math.max(sz.label + 6, r.h - sz.label - 18))
			priceRow.Position = UDim2.fromOffset(6, sz.label + 8)
			priceRow.ZIndex = 9
			priceRow.Parent = face
			local list = Instance.new("UIListLayout")
			list.FillDirection = Enum.FillDirection.Horizontal
			list.HorizontalAlignment = Enum.HorizontalAlignment.Center
			list.VerticalAlignment = Enum.VerticalAlignment.Center
			list.Padding = UDim.new(0, 4)
			list.Parent = priceRow
			local ic = Blocks7.icon("coin", math.floor(sz.label * 1.2), priceRow)
			ic.ZIndex = 9
			local pl = Blocks7.text(priceRow, { text = Format.coins(btn.cost), token = "value", form = form, colour = col, onColour = btn.enabled, ZIndex = 9 })
			pl.AutomaticSize = Enum.AutomaticSize.X
			pl.Size = UDim2.fromScale(0, 1)
			if btn.id == "one" and btn.enabled and not autoOn then
				Motion.breathe(face, { peak = 1.04 })
			end
		end

		-- Auto: keeps opening one egg at a time until switched off, out of coins, or something special hatches
		local ap, as = at(L.auto)
		local sw = Instance.new("TextButton")
		sw.Name = "AutoSwitch"
		sw.Text = ""
		sw.AutoButtonColor = false
		sw.BorderSizePixel = 0
		sw.BackgroundColor3 = Ui.rgb(if autoOn then T.accent.green.base else T.colours.paperWell)
		sw.Position, sw.Size = ap, as
		sw.ZIndex = 6
		Ui.pill(sw)
		local swStroke = Instance.new("UIStroke")
		swStroke.Thickness = T.outline.normal
		swStroke.Color = Ui.rgb(T.colours.ink)
		swStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		swStroke.Parent = sw
		local knob = Instance.new("Frame")
		knob.BackgroundColor3 = Ui.rgb(T.colours.white)
		knob.BorderSizePixel = 0
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Size = UDim2.fromOffset(L.auto.h - 10, L.auto.h - 10)
		knob.Position = UDim2.new(if autoOn then 1 else 0, if autoOn then -(L.auto.h / 2) else L.auto.h / 2, 0.5, 0)
		knob.ZIndex = 7
		Ui.pill(knob)
		knob.Parent = sw
		sw.Parent = content
		local alp, als = at(L.autoLabel)
		Blocks7.text(content, { text = if L.compact then AltarCopy.auto else AltarCopy.auto .. ": " .. (if autoOn then AltarCopy.autoOnHint else AltarCopy.autoHint), token = "label", form = form,
			colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, Size = als, Position = alp, ZIndex = 5, fit = true })
		sw.Activated:Connect(function()
			if autoOn then
				autoOn = false
				Hatch.stopAuto()
				api.refresh()
				return
			end
			if not unlocked or api.coins() < price then
				api.toasts.show("NotEnoughCoins")
				return
			end
			autoOn = true
			api.net.send("ClientEvent", "AltarOpened", ClientEvents.altarOpened(0, egg.id, "auto"))
			Hatch.startAutoWith({
				eggId = egg.id, art = art,
				buy = function(): ({ any }?, string?)
					local go, why = AltarModel.autoStep(autoOn, api.coins(), price, nil, rankOf, HatchModel.LEGENDARY)
					if not go then
						return nil, why
					end
					local res = api.net.invoke("BuyStageEggs", stage.id, 1)
					if not res or not res.ok then
						local code = if res then res.code else nil
						return nil, if code == "NotEnoughCoins" then "Coins" elseif code == "PenFull" then "PenFull" elseif code == "TooFar" then "TooFar" else "Error"
					end
					return res.data.tames, nil
				end,
				onStop = function(reason: string)
					autoOn = false
					api.toasts.showText("altarAuto", AltarCopy.autoStopped[reason] or AltarCopy.autoStopped.Player,
						if reason == "Rare" or reason == "NewSpecies" then "good" else "info", 3)
					api.refresh()
				end,
			})
			api.refresh()
		end)
	end,
}
