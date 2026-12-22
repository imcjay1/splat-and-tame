--!strict
-- Welcome back (mock ui7_mock_welcome_*, polish pass 8 "Welcome back" 1 to 4): teal header, the pen scene tile
-- (creatures, pen, coin stack on a teal wash with a burst), "Your pen kept earning while you were away", the amount
-- in `hero` counting up from 0 and landing with a punch, the "Away 1h 42m" and "Earns for up to 2h" chips, and one
-- Collect button. The card is exactly as tall as its rows (popupBody), so no paper is left under Collect.
-- Collect is the only way out (noClose); on Collect the coins fly to the coin plate first and the card leaves after
-- them. Pays through ClaimOfflineEarnings, unchanged. Sizes are OfflineModel (Lune-tested).
-- robux12: while coins are for sale (Config.Store.coinsForSale, off) and there is something to double, "Double it" sits
-- beside Collect, the same size, with its live price on it. Collect always works without it.
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local OfflineModel = require(script.Parent.Parent.OfflineModel)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local BoostCopy = require(script.Parent.Parent.BoostCopy)
local ClientState = require(script.Parent.Parent.ClientState)
local Prices = require(script.Parent.Parent.Store.Prices)
local StoreCopy = require(script.Parent.Parent.Store.StoreCopy)
local StoreState = require(script.Parent.Parent.Store.StoreState)

local T = Theme7
local P = Copy.ui7panels :: any

-- Pass 9 (docs/retention9.md R6): the welcome-back boost rides on this card (one card, not two) while it is fresh:
-- granted in the last 15 minutes and still running. The server grants it before it sends the card.
local function comebackMinutes(state: any): number?
	if type(state) ~= "table" or type(state.boosts) ~= "table" or type(state.bonuses) ~= "table" then
		return nil
	end
	local now = workspace:GetServerTimeNow()
	local untilT, at = state.boosts.comebackUntil or 0, state.bonuses.comebackAt or 0
	if untilT <= now or at <= 0 or now - at > 15 * 60 then
		return nil
	end
	return math.max(1, math.ceil((untilT - at) / 60))
end

-- display9: the rate and hours the pen earns while away, summed the way Data pays them (Logic/AwayRules: the late
-- fall past Candy_10, Night Shift, Long Nap and the streak), so the chip never promises more than the claim.
local Logic = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic")
local AwayRules = require(Logic:WaitForChild("AwayRules")) :: any
local AWAY_L = { Design4 = require(Logic:WaitForChild("Design4")), Daily = require(Logic:WaitForChild("Daily")) }
local function awayChip(api: any): string
	local r = AwayRules.rules(AWAY_L, api.config, api.state(), os.time())
	return Copy.render(P.earnsFor, { rate = Format.percent(r.rate), hours = Format.away(r.capSeconds) })
end

-- The scene: a pet, the pen and a stack of coins, on a pale teal wash with the burst behind (the mock's pen scene).
local function scene(content: Instance, h: number): GuiObject
	local pale = T.lerpHex(T.accent.teal.top, T.colours.white, 0.72)
	local well = Blocks7.well(content, { Size = UDim2.new(1, 0, 0, h), LayoutOrder = 1, ZIndex = 2, Name = "Scene", fill = pale })
	local tile = Blocks7.artTile(well, "teal", {
		Size = UDim2.fromScale(1, 1), ZIndex = 2, radius = T.component.well.radius,
		top = T.lerpHex(T.accent.teal.top, T.colours.white, 0.55), bottom = pale,
	})
	local _ = tile
	local s = math.floor(h * 0.8)
	Blocks7.art(well, "pen", s, { Position = UDim2.new(0.5, 0, 1, -math.floor(h * 0.06)), ZIndex = 4 })
	Blocks7.art(well, "pets", math.floor(s * 0.6), { Position = UDim2.new(0.5, -math.floor(s * 0.66), 1, -math.floor(h * 0.26)), ZIndex = 5 })
	-- the coin stack: three coins, one on another, bobbing a little
	local coin = math.floor(s * 0.36)
	local stack = Instance.new("Frame")
	stack.Name = "CoinStack"
	stack.BackgroundTransparency = 1
	stack.AnchorPoint = Vector2.new(0.5, 1)
	stack.Position = UDim2.new(0.5, math.floor(s * 0.62), 1, -math.floor(h * 0.3))
	stack.Size = UDim2.fromOffset(coin, coin + 2 * math.floor(coin * 0.28))
	stack.ZIndex = 5
	stack.Parent = well
	for i = 0, 2 do
		Blocks7.art(stack, "coin", coin, { Position = UDim2.new(0.5, 0, 1, -i * math.floor(coin * 0.28)), ZIndex = 5 + i })
	end
	if Motion.effects().loops then
		Motion.loop(stack, 1.6, "sine", { Position = UDim2.new(0.5, math.floor(s * 0.62), 1, -math.floor(h * 0.3) - 5) }, true)
	end
	return well
end

return {
	title = P.welcomeTitle,
	accent = "buttonAlt",
	feature = "offline",
	icon = "clock",
	noClose = true,
	popup = true, -- a compact centred card, not a full panel (QA ui7 M9)
	-- the card is as tall as its rows, art tile included (the host caps it to the screen)
	popupBody = function(form: string): number
		return OfflineModel.want(T, form, comebackMinutes(ClientState.get()) ~= nil)
	end,
	onClose = function()
		Prices.onChanged("offline", nil)
	end,
	noScroll = true, -- its rows are budgeted to the body (OfflineModel.layout), so nothing scrolls
	watch = { "offline", "bonuses", "store" },
	render = function(content: Instance, api: any, _args: any)
		local form: string = api.form
		local m = PanelModels.offline(api.state(), api.config.Economy.offlineMinSeconds)
		if m.coins <= 0 and api.firstRender then
			-- the welcome-back card (Client/Retention) already paid these coins: never show an empty card
			task.defer(api.close)
		end
		local boostMinutes = comebackMinutes(api.state())
		local rows = OfflineModel.layout(T, form, api.contentH or 300, boostMinutes ~= nil)
		local items: { GuiObject } = {}
		if rows.scene > 0 then
			table.insert(items, scene(content, rows.scene))
		end
		if rows.body > 0 then
			local body = Kit.row(content, rows.body, 2)
			Blocks7.text(body, { text = P.welcomeBody, token = "bodyL", form = form, colour = T.colours.inkSoft, ZIndex = 4, fit = true })
			table.insert(items, body)
		end

		-- the amount: coin and number, centred, sized so the full figure fits with 12 px clear each side
		local finalText = "+" .. Format.withCommas(m.coins)
		local rowW: number = (api.contentW or 380) - 4
		local coinSize = rows.amount - 12
		local textSize, pairW = OfflineModel.amountFit(finalText, rowW, T.type("hero", form), coinSize, 10)
		local amountRow = Kit.row(content, rows.amount, 3)
		local pair = Instance.new("Frame")
		pair.Name = "Amount"
		pair.BackgroundTransparency = 1
		pair.AnchorPoint = Vector2.new(0.5, 0)
		pair.Position = UDim2.fromScale(0.5, 0)
		pair.Size = UDim2.fromOffset(pairW, rows.amount)
		pair.Parent = amountRow
		local coin = Blocks7.icon("coin", coinSize, pair)
		coin.AnchorPoint = Vector2.new(0, 0.5)
		coin.Position = UDim2.fromScale(0, 0.5)
		-- gold on paper: the on-paper tone and no stroke (A3); the size is set here, never shrunk or cut by the engine
		local amount = Blocks7.text(pair, {
			text = if api.firstRender then "+0" else finalText, token = "hero", size = textSize, form = form, colour = T.accent.gold.onLight,
			align = Enum.TextXAlignment.Left, ZIndex = 5, Name = "Number",
			Size = UDim2.new(1, -(coinSize + 10), 1, 0), Position = UDim2.fromOffset(coinSize + 10, 0),
		})
		if api.firstRender and m.coins > 0 then
			Motion.countTo(amount, 0, m.coins, OfflineModel.countSeconds(m.coins), function(n: number): string
				return "+" .. Format.withCommas(math.floor(n))
			end):onDone(function()
				if pair.Parent then
					amount.Text = finalText
					Motion.punch(pair, 0.08) -- lands at 1.08
				end
			end)
		end
		table.insert(items, amountRow)

		local chips = Kit.row(content, rows.chips, 4)
		local cl = Instance.new("UIListLayout")
		cl.FillDirection = Enum.FillDirection.Horizontal
		cl.HorizontalAlignment = Enum.HorizontalAlignment.Center
		cl.Padding = UDim.new(0, 8)
		cl.SortOrder = Enum.SortOrder.LayoutOrder
		cl.Parent = chips
		Blocks7.chip(chips, { text = Copy.render(P.away, { away = Format.away(m.seconds) }), ramp = "teal", icon = "clock", form = form, LayoutOrder = 1 })
		Blocks7.chip(chips, { text = awayChip(api), ramp = "paper", form = form, LayoutOrder = 2 })
		table.insert(items, chips)

		-- pass 9: the welcome-back boost row (double coins and a free pod), under the chips
		if boostMinutes and rows.boost > 0 then
			local boostRow = Kit.row(content, rows.boost, 4)
			Blocks7.chip(boostRow, { text = Copy.render(BoostCopy.comebackRow, { minutes = boostMinutes }), ramp = "gold", icon = "shop_doublecoins", form = form,
				AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
			table.insert(items, boostRow)
		end

		local btnRow = Kit.row(content, rows.button, 5)
		local claimed = false
		local double = StoreState.stateOf("OfflineDouble") == "buy"
		local price = if double then Prices.get("OfflineDouble") else nil
		if double and price == nil then
			Prices.load({ "OfflineDouble" }) -- no button without its price; the card draws again when it is known
			Prices.onChanged("offline", api.refresh)
		end
		local pair2 = price ~= nil and m.coins > 0
		if pair2 and price ~= nil then
			local offer = (StoreState.store() or {}).offlineOffer or 0
			Blocks7.button(btnRow, { variant = "premium", text = tostring(math.floor(price)) .. "  " .. StoreCopy.offline.button .. " +" .. Format.coins(offer), robux = true, token = "label", form = form, Name = "Double",
				Size = UDim2.new(0.5, -9, 0, rows.btnH), Position = UDim2.fromScale(1, 0), AnchorPoint = Vector2.new(1, 0), ZIndex = 6, audio = api.audio,
				onClick = function()
					task.spawn(StoreState.buy, "OfflineDouble", "welcome")
				end })
		end
		local holder = Blocks7.button(btnRow, { variant = "primary", text = P.collect, form = form, Size = if pair2 then UDim2.new(0.5, -9, 0, rows.btnH) else UDim2.new(1, 0, 0, rows.btnH), ZIndex = 6, audio = api.audio,
			onClick = function()
				if claimed then
					return
				end
				claimed = true
				local res = api.net.invoke("ClaimOfflineEarnings")
				if not res.ok then
					api.toasts.showCode(res.code)
					api.close()
					return
				end
				-- the coins arc to the coin plate first; the card leaves when they have landed (or after a beat,
				-- should the flight be cut short)
				local closed = false
				local function leave()
					if not closed then
						closed = true
						api.close()
					end
				end
				local target = api.coinsTarget()
				if target and pair.Parent then
					Motion.flyTo(Kit.centre(pair), target, "coin", 12, {
						onDone = function()
							if target.Parent then
								Motion.punch(target, 0.08)
							end
							leave()
						end,
					})
					task.delay(1.3, leave)
				else
					api.coinBurst(12)
					leave()
				end
			end })
		if m.coins > 0 then
			Motion.breathe(holder, { peak = 1.04, period = 1.6 })
			Motion.shine(holder, { period = 3.5 })
		end
		table.insert(items, btnRow)
		Kit.enter(items, api)
	end,
}
