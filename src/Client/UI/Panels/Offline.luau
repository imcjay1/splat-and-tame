--!strict
-- Welcome back (pass 7 Paintbox, mock ui7_mock_welcome_*): teal header, the pen scene in a well, "Your pen kept
-- earning while you were away", the amount in gold `hero` ticking up from 0, the "Away 1h 42m" and "Earns for up to
-- 2h" chips, and one Collect button. Collect is the only way out (noClose asks the shell to drop its close button);
-- on Collect the coins fly to the coin plate. Pays through ClaimOfflineEarnings, unchanged.
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)

local T = Theme7
local P = Copy.ui7panels :: any

local function capHours(api: any): string
	local cfg = api.config.Retention
	local hours = if cfg and cfg.offline then cfg.offline.capHours else 2
	return tostring(hours) .. "h"
end

-- The scene: a pet, the pen and a coin stack, on a pale teal wash with a burst behind (the mock's pen scene).
local function scene(content: Instance, api: any, h: number): GuiObject
	local well = Blocks7.well(content, { Size = UDim2.new(1, 0, 0, h), LayoutOrder = 1, ZIndex = 2, Name = "Scene",
		fill = T.lerpHex(T.accent.teal.top, T.colours.white, 0.72) })
	local tile = Blocks7.artTile(well, "teal", { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	tile.GroupTransparency = 0.78
	local s = math.floor(h * 0.78)
	Blocks7.art(well, "pen", s, { Position = UDim2.new(0.5, 0, 1, -math.floor(h * 0.08)), ZIndex = 4 })
	Blocks7.art(well, "pets", math.floor(s * 0.62), { Position = UDim2.new(0.5, -math.floor(s * 0.62), 1, -math.floor(h * 0.3)), ZIndex = 5 })
	local coins = Blocks7.art(well, "coin", math.floor(s * 0.46), { Position = UDim2.new(0.5, math.floor(s * 0.56), 1, -math.floor(h * 0.42)), ZIndex = 5 })
	if Motion.effects().loops then
		Motion.loop(coins, 1.4, "sine", { Position = UDim2.new(0.5, math.floor(s * 0.56), 1, -math.floor(h * 0.42) - 6) }, true)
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
	noScroll = true, -- its rows are budgeted to the body (PanelModels.offlineBudget), so nothing scrolls
	watch = { "offline" },
	render = function(content: Instance, api: any, _args: any)
		local form = api.form
		local m = PanelModels.offline(api.state(), api.config.Economy.offlineMinSeconds)
		if m.coins <= 0 and api.firstRender then
			-- the welcome-back card (Client/Retention) already paid these coins: never show an empty card
			task.defer(api.close)
		end
		local H = api.contentH or 300
		local btnH = T.pick(T.component.button.height.large, form)
		local chipH = T.pick(T.component.chip.height, form)
		local amountH = T.type("hero", form) + 12
		local bodyH = T.type("bodyL", form) + 8
		local sceneH, showBody = PanelModels.offlineBudget(H, bodyH, amountH, chipH + 4, btnH + 4 + T.edge.button, 10, 8)
		local items: { GuiObject } = {}
		if sceneH > 0 then
			table.insert(items, scene(content, api, sceneH))
		end
		if showBody then
			local body = Kit.row(content, bodyH, 2)
			Blocks7.text(body, { text = P.welcomeBody, token = "bodyL", form = form, colour = T.colours.inkSoft, ZIndex = 4, fit = true })
			table.insert(items, body)
		end

		local amountRow = Kit.row(content, amountH, 3)
		local row = Instance.new("Frame")
		row.Name = "Amount"
		row.BackgroundTransparency = 1
		row.AnchorPoint = Vector2.new(0.5, 0)
		row.Position = UDim2.fromScale(0.5, 0)
		row.Size = UDim2.fromOffset(0, amountH)
		row.AutomaticSize = Enum.AutomaticSize.X
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.Padding = UDim.new(0, 10)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = row
		row.Parent = amountRow
		local coin = Blocks7.icon("coin", amountH, row)
		coin.LayoutOrder = 1
		local amount = Blocks7.text(row, { text = "+" .. Format.withCommas(if api.firstRender then 0 else m.coins), token = "hero", form = form,
			colour = T.accent.gold.base, onColour = true, ZIndex = 5, Name = "Amount" })
		amount.AutomaticSize = Enum.AutomaticSize.X
		amount.Size = UDim2.fromOffset(0, amountH)
		amount.LayoutOrder = 2
		if api.firstRender then
			Motion.countTo(amount, 0, m.coins, nil, function(n: number): string
				return "+" .. Format.withCommas(math.floor(n))
			end)
		end
		table.insert(items, amountRow)

		local chips = Kit.row(content, chipH + 4, 4)
		local cl = Instance.new("UIListLayout")
		cl.FillDirection = Enum.FillDirection.Horizontal
		cl.HorizontalAlignment = Enum.HorizontalAlignment.Center
		cl.Padding = UDim.new(0, 10)
		cl.SortOrder = Enum.SortOrder.LayoutOrder
		cl.Parent = chips
		Blocks7.chip(chips, { text = Copy.render(P.away, { away = Format.away(m.seconds) }), ramp = "teal", icon = "clock", form = form, LayoutOrder = 1 })
		Blocks7.chip(chips, { text = Copy.render(P.earnsFor, { hours = capHours(api) }), ramp = "paper", form = form, LayoutOrder = 2 })
		table.insert(items, chips)

		local btnRow = Kit.row(content, btnH + 4, 5)
		local claimed = false
		local holder = Blocks7.button(btnRow, { variant = "primary", text = P.collect, form = form, Size = UDim2.new(1, 0, 0, btnH), ZIndex = 6, audio = api.audio,
			onClick = function()
				if claimed then
					return
				end
				claimed = true
				local res = api.net.invoke("ClaimOfflineEarnings")
				local at = Kit.centre(amount)
				if res.ok then
					local target = api.coinsTarget()
					if target then
						Motion.flyTo(at, target, "coin", 12, {})
					else
						api.coinBurst(12)
					end
				else
					api.toasts.showCode(res.code)
				end
				api.close()
			end })
		if m.coins > 0 then
			Motion.breathe(holder, { peak = 1.03 })
		end
		table.insert(items, btnRow)
		Kit.enter(items, api)
	end,
}
