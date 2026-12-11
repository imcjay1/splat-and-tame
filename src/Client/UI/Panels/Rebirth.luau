--!strict
-- Rebirth: before and after hero, what you keep and what resets, cost and progress, and a hold-to-confirm button
-- (1.2 s, PanelModels.holdProgress). Row heights come from PanelModels.rebirthLayout.
local UserInputService = game:GetService("UserInputService")

local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
-- Required lazily: Celebrations pulls in the HUD, which pulls in the panels.
local function celebrations(): any
	return require(script.Parent.Parent.Celebrations)
end

local C = Theme.colours :: any

-- What the server really does (Engine.rebirth): coins, upgrades and islands reset; creatures, the index, the pen and
-- the multiplier stay. Local copy on purpose: the spec's "Pen space" under Resets does not match the server.
local KEEP = { "Creatures", "Index", "Rebirth bonus" }
local LOSE = { "Coins", "Upgrades", "Islands" }
local TIGHT = "Keeps creatures and Index. Resets coins, upgrades and islands."

local function heroCard(parent: Instance, x: number, w: number, h: number, title: string, value: string, after: boolean, api: any): GuiObject
	local holder, face = Ui.surface({
		Name = if after then "After" else "Now", Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, 0),
		fill = if after then "gold" else "surface", radius = Theme.radius.large, elevation = 1, stroke = Theme.stroke.normal, ZIndex = 3,
	}, parent)
	local ink = after
	local t = Kit.fit(face, title, Kit.type("label"), if ink then C.ink else C.muted, Enum.TextXAlignment.Center, UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 8))
	t.ZIndex = 6
	local big = Kit.fit(face, value, Kit.type("hero"), if ink then C.ink else C.white, Enum.TextXAlignment.Center, UDim2.new(1, -12, 1, -36), UDim2.fromOffset(6, 30))
	big.ZIndex = 6
	return holder
end

local function listColumn(parent: Instance, x: number, w: number, h: number, title: string, items: { string }, good: boolean, compact: boolean)
	local col = Ui.make("Frame", { Name = if good then "Keep" else "Lose", BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(w, h) }, parent)
	local colour = Kit.grad(if good then "good" else "bad").top
	local titleH = if compact then 20 else 24
	Kit.fit(col, title, if compact then Kit.type("body") else Kit.type("heading"), colour, Enum.TextXAlignment.Left, UDim2.new(1, 0, 0, titleH), UDim2.new())
	local rowH = math.floor((h - titleH) / #items)
	for i, text in items do
		local y = titleH + (i - 1) * rowH
		local ic = Ui.icon(if good then "check" else "close", math.min(16, rowH - 2), colour, col)
		ic.Position = UDim2.fromOffset(0, y + math.floor((rowH - math.min(16, rowH - 2)) / 2))
		Kit.fit(col, text, math.max(12, math.min(Kit.type("body"), rowH - 2)), C.text, Enum.TextXAlignment.Left, UDim2.new(1, -22, 0, rowH), UDim2.fromOffset(22, y)).ZIndex = 4
	end
end

return {
	title = Copy.panels.rebirthTitle,
	accent = "gold",
	icon = "rebirth",
	watch = { "coins", "rebirths" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local v = PanelModels.rebirth(state, api.config.Economy, api.rebirthCosts)
		local r = PanelModels.rebirthLayout(api.contentH - 8, api.minTouch)
		local W = api.contentW
		local items: { GuiObject } = {}

		-- before and after hero
		local heroRow = Kit.row(content, r.hero + 4, 1)
		local gapW = 44
		local cw = math.floor((W - gapW) / 2)
		local now = heroCard(heroRow, 0, cw, r.hero, Copy.panels.rebirthNowLabel, Copy.render(Copy.panels.rebirthTimes, { value = Format.value(v.multiplier) }), false, api)
		local after = heroCard(heroRow, cw + gapW, cw, r.hero, Copy.panels.rebirthAfterLabel, Copy.render(Copy.panels.rebirthTimes, { value = Format.value(v.nextMultiplier) }), true, api)
		-- rays sit on the card face inside a clipping frame, so they never spill past the card or the panel (QA 10 Dec issue 13)
		local afterFace = after:FindFirstChild("Face") or after
		local rayClip = Ui.make("Frame", { Name = "RayClip", BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false }, afterFace)
		Ui.corner(rayClip, Theme.radius.large)
		Motion.rays(rayClip, C.coin)
		Motion.shine(after, { period = 3 })
		local arrow = Ui.icon("arrowRight", 40, 0xFFFFFF, heroRow)
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.fromOffset(cw + gapW / 2 - 3, r.hero / 2)
		arrow.ZIndex = 5
		if not Motion.isReduced() then
			-- the arrow nudges right 6 px and back every 1.2 s
			task.spawn(function()
				local base = arrow.Position
				while arrow.Parent do
					Motion.tween(arrow, 0.6, "sine", { Position = base + UDim2.fromOffset(6, 0) })
					task.wait(0.6)
					if not arrow.Parent then
						break
					end
					Motion.tween(arrow, 0.6, "sine", { Position = base })
					task.wait(0.6)
				end
			end)
		end
		table.insert(items, heroRow)

		if r.count > 0 then
			local count = Kit.row(content, r.count, 2)
			Kit.fit(count, Copy.render(Copy.panels.rebirthCount, { count = v.count }), Kit.type("body"), C.muted, Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
			table.insert(items, count)
		end

		-- what you keep and what resets
		local lists = Kit.row(content, r.lists, 3)
		if r.tier == "tight" then
			Kit.label(lists, TIGHT, Kit.type("body"), C.muted, Enum.TextXAlignment.Center, true)
		else
			local colW = math.floor((W - 16) / 2)
			listColumn(lists, 4, colW, r.lists, Copy.panels.rebirthKeepTitle, KEEP, true, r.tier == "compact")
			listColumn(lists, colW + 16, colW, r.lists, Copy.panels.rebirthLoseTitle, LOSE, false, r.tier == "compact")
		end
		table.insert(items, lists)

		-- cost row: coin icon plus the cost, green when affordable and red when not
		local costRow = Kit.row(content, r.cost, 4)
		local inner = Ui.make("Frame", { Name = "Inner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, r.cost), AutomaticSize = Enum.AutomaticSize.X }, costRow)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, inner)
		local coin = Ui.coin(math.min(26, r.cost - 2), inner)
		coin.LayoutOrder = 1
		local ct = Ui.text({ text = Copy.render(Copy.panels.rebirthCost, { cost = Format.coins(v.cost) }), size = math.min(Kit.type("heading"), r.cost - 2), colour = if v.canAfford then Kit.grad("good").top else Kit.grad("bad").top, Size = UDim2.fromOffset(0, r.cost), strokeThickness = Theme.stroke.normal }, inner)
		ct.AutomaticSize = Enum.AutomaticSize.X
		ct.LayoutOrder = 2
		table.insert(items, costRow)

		local barRow = Kit.row(content, r.bar + 4, 5)
		Kit.bar(barRow, v.ratio, if v.canAfford then "good" else "gold", r.bar)
		table.insert(items, barRow)

		-- confirm
		local btnRow = Kit.row(content, r.button + 6, 6)
		local bw = math.min(320, W)
		if not v.canAfford then
			Kit.action(btnRow, api, Copy.render(Copy.panels.rebirthNeed, { coins = Format.coins(PanelModels.rebirthNeed(v.cost, state.coins or 0)) }), false, function() end, {
				width = bw, height = r.button, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), size = Kit.type("heading"),
			})
		else
			local btn = Kit.action(btnRow, api, Copy.panels.rebirthHold, true, function() end, {
				variant = "gold", width = bw, height = r.button, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
				size = Kit.type("heading"), breathe = true, quiet = true,
				-- the glow ring stays inside the 10 px list gap above the button, so it never lies over the progress bar
				glowScale = PanelModels.ringScale(r.button, 10, 6, 1.06),
			})
			-- white fill that sweeps left to right while held; drains in 0.2 s on an early release
			local overlay = Ui.frame({ Name = "HoldFill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.rgb(0xFFFFFF), BackgroundTransparency = 0.45, ZIndex = 12, Active = false }, btn)
			Ui.corner(overlay, Theme.radius.normal)
			local startedAt: number? = nil
			local holdId = 0
			local finished = false
			local function drain()
				Motion.tween(overlay, PanelModels.HOLD_DRAIN, "exit", { Size = UDim2.fromScale(0, 1) })
			end
			local function release()
				if startedAt == nil or finished then
					return
				end
				startedAt = nil
				holdId += 1
				local id = holdId
				drain()
				-- rebuilding now would snap the fill to 0 and hide the drain: wait for it, unless a new hold began
				task.delay(PanelModels.HOLD_DRAIN + 0.05, function()
					if holdId == id and startedAt == nil then
						api.resumeRender()
					end
				end)
			end
			local function complete()
				finished = true
				startedAt = nil
				celebrations().rebirthStarting()
				local res = api.net.invoke("Rebirth")
				if res.ok then
					local d = res.data or {}
					api.toasts.show("RebirthDone", { rebirths = d.rebirths or "", multiplier = Format.value(d.multiplier or 0) })
					api.close()
				else
					finished = false
					celebrations().rebirthFailed()
					api.toasts.showCode(res.code)
					drain()
					task.delay(PanelModels.HOLD_DRAIN + 0.05, function()
						if startedAt == nil then
							api.resumeRender()
						end
					end)
				end
			end
			local function start()
				if startedAt ~= nil or finished then
					return
				end
				holdId += 1
				local id = holdId
				startedAt = os.clock()
				api.pauseRender(PanelModels.HOLD_SECONDS + 2) -- coin ticks must not rebuild the button under the thumb
				overlay.Size = UDim2.fromScale(0, 1)
				Motion.tween(overlay, PanelModels.HOLD_SECONDS, "linear", { Size = UDim2.fromScale(1, 1) })
				for _, tick in PanelModels.holdTicks() do
					task.delay(tick.at, function()
						if holdId == id and startedAt then
							api.audio.play("coinTick", tick.volume)
						end
					end)
				end
				task.delay(PanelModels.HOLD_SECONDS + 0.03, function()
					if holdId == id and startedAt then
						local _, done = PanelModels.holdProgress(startedAt, os.clock())
						if done then
							complete()
						end
					end
				end)
			end
			btn.InputBegan:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					start()
					input.Changed:Connect(function()
						if input.UserInputState == Enum.UserInputState.End then
							release()
						end
					end)
				end
			end)
			btn.MouseLeave:Connect(function()
				-- a mouse that slides off the button cancels; a touch keeps its own input object
				if UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
					release()
				end
			end)
		end
		table.insert(items, btnRow)
		Kit.enter(items, api)
	end,
}
