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
local CreatureIcon = require(script.Parent.Parent.CreatureIcon)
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
		local autoWord, autoSwitch = AltarModel.autoRow(L)

		-- onb2 (Cameron 21 Dec: "make the process easy to understand and use for a kid"): the animals that can hatch, not
		-- a list of rarity words. A picture each on its rarity colour with its chance; one not found yet is a dark shape.
		local index = state.index or {}
		local pets = AltarModel.pets(rows, stage.species or {}, rarityOf, AltarModel.MAX_PETS)
		local tiles = AltarModel.petTiles(L, #pets)
		for i, pet in pets do
			local r = tiles[i]
			local look = (T.rarity :: any)[pet.rarity] or T.rarity.Common
			local found = index[pet.id] ~= nil
			local pp, ps = at(r)
			local f = Ui.make("Frame", { Name = "Pet_" .. pet.id, BackgroundColor3 = Ui.rgb(look.base), BorderSizePixel = 0, Position = pp, Size = ps, ZIndex = 5 }, content)
			Ui.corner(f, T.radius.button)
			Ui.stroke(f, T.outline.normal, T.colours.ink)
			local pct = sz.label + 4
			local img = math.min(r.w - 8, r.h - pct - 6)
			local icon = CreatureIcon.iconFor(Deps.Config.Icons, pet.id, found)
			if icon then
				Ui.make("ImageLabel", { Name = "Pet", BackgroundTransparency = 1, Image = icon.image, ImageColor3 = Ui.rgb(icon.colour), ScaleType = Enum.ScaleType.Fit,
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(img, img), ZIndex = 6 }, f)
			end
			Blocks7.text(f, { text = HatchModel.oddsText(pet.p), token = "label", form = form, colour = T.colours.white, onColour = true,
				Size = UDim2.new(1, -4, 0, pct), Position = UDim2.new(0, 2, 1, -pct - 2), ZIndex = 7, fit = true })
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
			local holder, face = Blocks7.button(content, { variant = if btn.enabled then (if btn.id == "max" then "premium" else "primary") elseif unlocked then "danger" else "locked",
				text = "", form = form, Size = bs, Position = bp, ZIndex = 6, Name = "Open_" .. btn.id, audio = api.audio,
				onClick = function()
					if btn.enabled then
						open(btn.count, btn.id)
					elseif unlocked then -- short of coins: the button is red, a tap says why
						if api.audio then
							api.audio.play("denied", 0.5)
						end
						api.toasts.show("NotEnoughCoins")
					end
				end })
			local _ = holder
			local bright = btn.enabled or unlocked
			local col = if bright then T.colours.white else T.colours.ink
			Blocks7.text(face, { text = label, token = "heading", form = form, colour = col, onColour = bright,
				Size = UDim2.new(1, -12, 0, sz.heading + 4), Position = UDim2.fromOffset(6, 5), ZIndex = 9, fit = true, Name = "Count" })
			local priceRow = Instance.new("Frame")
			priceRow.Name = "Price"
			priceRow.BackgroundTransparency = 1
			priceRow.Size = UDim2.new(1, -12, 0, math.max(sz.label + 6, r.h - sz.heading - 20))
			priceRow.Position = UDim2.fromOffset(6, sz.heading + 9)
			priceRow.ZIndex = 9
			priceRow.Parent = face
			local list = Instance.new("UIListLayout")
			list.FillDirection = Enum.FillDirection.Horizontal
			list.HorizontalAlignment = Enum.HorizontalAlignment.Center
			list.VerticalAlignment = Enum.VerticalAlignment.Center
			list.Padding = UDim.new(0, 4)
			list.Parent = priceRow
			local ic = Blocks7.icon("coin", math.floor(sz.label * 1.5), priceRow)
			ic.ZIndex = 9
			local pl = Blocks7.text(priceRow, { text = Format.coins(btn.cost), token = "value", form = form, colour = col, onColour = bright, ZIndex = 9 })
			pl.AutomaticSize = Enum.AutomaticSize.X
			pl.Size = UDim2.fromScale(0, 1)
			if btn.id == "one" and btn.enabled and not autoOn then
				Motion.breathe(face, { peak = 1.04 })
			end
		end

		-- Auto: keeps opening one egg at a time until switched off, out of coins, or something special hatches
		local ap, as = at(autoSwitch)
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
		knob.Size = UDim2.fromOffset(autoSwitch.h - 10, autoSwitch.h - 10)
		knob.Position = UDim2.new(if autoOn then 1 else 0, if autoOn then -(autoSwitch.h / 2) else autoSwitch.h / 2, 0.5, 0)
		knob.ZIndex = 7
		Ui.pill(knob)
		knob.Parent = sw
		sw.Parent = content
		local alp, als = at(autoWord)
		Blocks7.text(content, { text = AltarCopy.auto, token = "heading", form = form,
			colour = T.colours.white, onColour = true, align = Enum.TextXAlignment.Left, Size = als, Position = alp, ZIndex = 7, fit = true })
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
