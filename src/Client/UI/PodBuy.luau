--!strict
-- Buying a pod from the pod shop, shared by the Eggs panel and the shop's Eggs tab. Roblox runtime.
-- The server checks price, stock and the pen (BuyEgg) and answers with a TameResult that plays the normal reveal.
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
local Theme7 = require(script.Parent.Theme7)

local PodBuy = {}

local T = Theme7

function PodBuy.copy(): PanelModels.PodCopy
	local panels = Copy.panels :: any
	return {
		best = panels.eggsBest, earlierLow = panels.eggsEarlierLow, locked = panels.eggsLocked,
		income = panels.eggsIncome, payback = panels.eggsPayback, noIncome = panels.eggsNoIncome,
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
		Deps.EggValue, PodBuy.copy(), { rate = Format.rate, render = Copy.render }))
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

local function buyNow(api: any, slot: number)
	local res = api.net.invoke("BuyEgg", slot)
	if res.ok then
		api.close()
		api.playTame(res.data)
	else
		api.toasts.showCode(res.code)
	end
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
			buyNow(api, row.slot)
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
		buyNow(api, row.slot)
	end
end

return PodBuy
