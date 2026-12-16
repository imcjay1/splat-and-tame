--!strict
-- Buying a pod from the pod shop, shared by the Eggs panel and the shop's Eggs tab. Roblox runtime.
-- The server checks price, stock and the pen (BuyEgg, BuyEggs) and answers with TameResults; the egg hatch (Hatch,
-- through api.playTame) plays them. Pass 9: Open 3 and Open all (BuyEggs), Auto open, and the drop table (DropTable).
-- A pod far worse than the best one, or one that takes most of the player's coins, asks for a second tap first
-- (PanelModels.podRows puts the reasons in row.confirm); that card is drawn in the panel overlay, Paintbox style.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Blocks7 = require(script.Parent.Blocks7)
local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local PadNavModel = require(script.Parent.PadNavModel)
local PanelModels = require(script.Parent.PanelModels)
local ShopModel = require(script.Parent.ShopModel)
local Deps = require(script.Parent.Deps)
local DropTable = require(script.Parent.DropTable)
local NestChooser = require(script.Parent.NestChooser)
local HatchCopy = require(script.Parent.HatchCopy)
local NestModel = require(script.Parent.NestModel)
local PodHelp = require(script.Parent.PodHelp)
local PodHow = require(script.Parent.PodHow)
local PodShopMarker = require(script.Parent.PodShopMarker)
local ClientEvents = require(script.Parent.ClientEvents)
local Theme7 = require(script.Parent.Theme7)

local PodBuy = {}

local T = Theme7

function PodBuy.copy(): PanelModels.PodCopy
	local panels = Copy.panels :: any
	return {
		best = panels.eggsBest, earlierLow = panels.eggsEarlierLow, locked = panels.eggsLocked,
		income = panels.eggsIncome, incomeOne = panels.eggsIncomeOne, payback = panels.eggsPayback, noIncome = panels.eggsNoIncome,
		confirmWallet = panels.eggsConfirmWallet, confirmPayback = panels.eggsConfirmPayback,
	}
end

-- The pod rows for the current shop state (the same maths the Eggs panel always used), one per pod: slots that rolled
-- the same pod share a card (ShopModel.mergePods, QA ui7 m4). The hub pods of islands not open yet follow as locked
-- cards ("Opens at Sugar Shelf"), so the shelf is never one lonely card. Only when the shop has slots to show.
function PodBuy.rows(api: any): { PanelModels.PodRow }
	local shop = api.eggShop()
	local cfg = api.config
	local rows = ShopModel.mergePods(PanelModels.podRows(shop.slots, cfg.EggById, cfg.IslandById, cfg.Stages, (api.state() :: any).highestStage or 1, api.coins(),
		Deps.EggValue, PodBuy.copy(), { rate = PodHelp.rate, render = Copy.render, duration = PodHelp.duration,
		income = function(n: number): string
			return PodHelp.incomeLine(PodBuy.copy(), n)
		end }))
	if #rows == 0 then
		return rows
	end
	local shown: { [string]: boolean } = {}
	for _, r in rows do
		shown[r.eggId] = true
	end
	local state = api.state()
	local locked = ShopModel.lockedPods(if cfg.Eggs then cfg.Eggs.Eggs else {}, cfg.IslandById, function(islandId: string): boolean
		return Deps.StageModel.isUnlocked(state, islandId .. "_01")
	end, shown, function(island: string): string
		return Copy.render((Copy.ui7shop :: any).opensAt, { island = island })
	end)
	for _, r in locked do
		table.insert(rows, r)
	end
	return rows
end

local function artOf(row: any): string
	return ShopModel.eggArt(row.eggId, Blocks7.Icons7)
end

-- A refused buy. Away from the egg shop (TooFar) the panel is open, and info toasts wait for it to close, so that
-- refusal said nothing (QA pass 9 m9): it is a "bad" toast that shows at once, with the denied sound.
local function refused(api: any, code: string?)
	if code == "TooFar" then
		if api.audio then
			api.audio.play("denied", 0.5)
		end
		api.toasts.showText("podTooFar", (Copy.panels :: any).eggsTooFar, "bad", 3)
		PodShopMarker.point(12) -- and show the way: the gold arrow and path to the Pod Shop
		return
	end
	api.toasts.showCode(code or "Busy")
end
PodBuy.refused = refused

local function buyNow(api: any, slot: number, row: any?)
	local res = api.net.invoke("BuyEgg", slot)
	if res.ok then
		api.close()
		api.playTame(res.data, { mode = "one", eggId = if row then row.eggId else nil, art = if row then artOf(row) else nil })
	else
		refused(api, res.code)
	end
end

-- Several of one pod in one call (pass 9): Open 3, or Open all, which shows only Epic and better one by one.
function PodBuy.buyMany(api: any, row: PanelModels.PodRow, count: number, mode: string)
	if count <= 1 and mode ~= "all" then
		buyNow(api, row.slot, row)
		return
	end
	local res = api.net.invoke("BuyEggs", row.slot, math.max(1, count))
	if res.ok and type(res.data) == "table" and type(res.data.tames) == "table" then
		api.close()
		api.playTame(res.data.tames, { mode = mode, eggId = row.eggId, art = artOf(row) })
	else
		refused(api, res.code)
	end
end

-- Auto open (pass 9): the hatch keeps buying this pod while the player can pay (Hatch.startAuto).
function PodBuy.autoOpen(api: any, row: PanelModels.PodRow)
	api.close()
	api.autoHatch(row.eggId, artOf(row))
end

-- R9 Paint Nest: buy this pod and nest it for a tier (the server picks the free nest slot and owns the timer).
function PodBuy.nest(api: any, row: PanelModels.PodRow, tierId: string)
	local res = api.net.invoke("NestPod", row.slot, tierId)
	local N = HatchCopy.nest
	if res.ok and type(res.data) == "table" then
		local cfg = Deps.Config.Retention.nest
		local tier = if cfg then NestModel.tier(cfg, tierId) else nil
		local minutes = if tier then tier.minutes else 0
		api.toasts.showText("nest", HatchCopy.render(N.nested, { time = NestModel.lengthText(minutes) }), "good", 3)
		api.net.send("ClientEvent", "NestStarted", ClientEvents.nestStarted(minutes, tierId, row.eggId or ""))
		api.refresh()
	elseif res.code == "NoSlot" then
		api.toasts.showText("nest", N.full, "bad", 3)
	else
		refused(api, res.code)
	end
end

-- The pod's drop table, with Open 1 / 3 / all, the Auto open switch and Nest it.
function PodBuy.odds(api: any, row: PanelModels.PodRow)
	DropTable.open(api, row, function(count: number, mode: string)
		PodBuy.buyMany(api, row, count, mode)
	end, function()
		PodBuy.autoOpen(api, row)
	end, function()
		NestChooser.open(api, row, function(tierId: string)
			PodBuy.nest(api, row, tierId)
		end)
	end)
end

-- The (i) button: the plain "How pods work" card, which can go on to the drop table.
function PodBuy.how(api: any, row: PanelModels.PodRow)
	PodHow.open(api, row, function()
		PodBuy.odds(api, row)
	end)
end

-- Second tap: a white card over the panel with the reasons, "Buy anyway" (primary) and "Not now" (quiet).
local function askFirst(api: any, row: PanelModels.PodRow)
	local panels = Copy.panels :: any
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	local form = api.form
	local W = math.min(340, api.windowW - 32)
	local lineH = T.type("body", form) + 6
	local btnH = T.pick(T.component.button.height.medium, form)
	local H = math.min(api.windowH - 16, 20 + 34 + #row.confirm * lineH * 2 + 16 + btnH + 20)
	local dim = Instance.new("TextButton")
	dim.Name = "ConfirmDim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Blocks7.rgb(T.colours.scrim)
	dim.BackgroundTransparency = 0.45
	dim.ZIndex = 1
	dim.Parent = overlay
	local holder, face = Blocks7.block(dim, {
		ramp = "paper", radius = T.radius.card, outline = T.outline.thick, edge = T.edge.card,
		Size = UDim2.fromOffset(W, H), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2, Name = "Confirm",
	})
	Blocks7.text(face, { text = panels.eggsConfirmTitle, token = "heading", form = form, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 12), ZIndex = 4, fit = true })
	local y = 48
	for _, why in row.confirm do
		Blocks7.text(face, { text = why, token = "body", form = form, colour = T.colours.inkSoft, wrap = true, align = Enum.TextXAlignment.Left,
			yAlign = Enum.TextYAlignment.Top, Size = UDim2.new(1, -24, 0, lineH * 2), Position = UDim2.fromOffset(12, y), ZIndex = 4 })
		y += lineH * 2
	end
	local bw = math.floor((W - 36) / 2)
	local function close()
		api.clearOverlay()
	end
	Blocks7.button(face, { variant = "primary", text = panels.eggsConfirmBuy, form = form, Size = UDim2.fromOffset(bw, btnH),
		Position = UDim2.new(1, -12, 1, -12), AnchorPoint = Vector2.new(1, 1), ZIndex = 6, audio = api.audio, onClick = function()
			close()
			buyNow(api, row.slot, row)
		end })
	local _, no = Blocks7.button(face, { variant = "quiet", text = panels.unlockLater, form = form, Size = UDim2.fromOffset(bw, btnH),
		Position = UDim2.new(0, 12, 1, -12), AnchorPoint = Vector2.new(0, 1), ZIndex = 6, audio = api.audio, onClick = close })
	dim.Activated:Connect(close)
	local _ = holder
	-- on a gamepad the focus goes to the safe choice, not back to the list underneath
	if PadNavModel.isGamepad(UserInputService:GetLastInputType().Name) then
		GuiService.SelectedObject = no
	end
end

-- Buy the pod in `row`: straight away, or after the second tap when the row asks for one.
function PodBuy.buy(api: any, row: PanelModels.PodRow)
	if #row.confirm > 0 then
		askFirst(api, row)
	else
		buyNow(api, row.slot, row)
	end
end

return PodBuy
