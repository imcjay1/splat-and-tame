--!strict
-- After a purchase (StoreGrant): say thank you and show what arrived. An animal, a pod or a gift gets the full card:
-- inside the shop when it is open, else in its turn through Present. Everything else gets one line. A purchase is never
-- silent. Also the server boosts (ServerBoost): everybody sees who to thank, and the store shows the time left.

local UI = script.Parent.Parent
local Audio = require(UI.Audio)
local Banners = require(UI.Banners)
local Blocks7 = require(UI.Blocks7)
local Cursor = require(UI.Cursor)
local Deps = require(UI.Deps)
local Format = require(UI.Format)
local Motion = require(UI.Motion)
local Present = require(UI.Present)
local Theme7 = require(UI.Theme7)
local Ui = require(UI.UiKit) :: any
local AnimalView = require(script.Parent.AnimalView)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreState = require(script.Parent.StoreState)

local Thanks = {}

local T = Theme7
local root: GuiObject? = nil
local shown = 0

local function name(id: string): string
	local p = Deps.Config.ProductById[id]
	return if p then p.displayName else id
end

local function creatureName(id: string): string
	local def = Deps.Config.CreatureById[id]
	return if def then def.displayName else id
end

-- One true line about what a receipt gave.
function Thanks.line(productId: string, data: any, saved: boolean): string
	local W = StoreCopy.thanks
	if data.kind == "Pass" then
		return StoreCopy.fill(W.Pass, { item = name(productId) })
	elseif data.kind == "Luck" then
		return StoreCopy.fill(W.Luck, { n = data.minutes })
	elseif data.kind == "Coins" or (data.kind == "Offline" and data.coins ~= nil) then
		return StoreCopy.fill(W.Coins, { n = Format.coins(data.coins) })
	elseif data.kind == "Gift" then
		return if data.toName ~= nil then StoreCopy.fill(W.Gift, { name = data.toName }) else W.GiftSaved
	elseif data.token == "LuckySplat" then
		return StoreCopy.fill(W.LuckySplat, { n = data.count })
	elseif data.token == "OfflineDouble" then
		return W.OfflineDouble
	elseif saved then
		return W.Saved
	elseif data.token == "PaintStorm" or data.token == "CoinRush" then
		return (W :: any)[data.token]
	elseif data.stageId ~= nil then
		return W.Gate
	end
	return W.Saved
end

local function needsCard(data: any): boolean
	return data.kind == "Pass" or data.kind == "Gift" or (data.kind == "Pod" and type(data.pulls) == "table" and #data.pulls > 0)
end

-- Draws the card's content into `parent` (w x h). Pod animals come one by one, each out of its shadow. done(): Nice.
function Thanks.draw(parent: Instance, api: any, w: number, h: number, productId: string, data: any, _saved: boolean, done: () -> ())
	local pulls: { any } = if data.kind == "Pod" then data.pulls else {}
	local btnH = math.max(StoreModel.MIN_PRICE_H, T.touchSize(nil))
	local hold = Instance.new("Frame")
	hold.Name = "Thanks"
	hold.BackgroundTransparency = 1
	hold.Size = UDim2.fromScale(1, 1)
	hold.ZIndex = 4
	hold.Parent = parent
	local at = if type(data.at) == "number" then data.at else 1 -- kept on the data: the panel may draw this card again
	local function step()
		hold:ClearAllChildren()
		local pull = pulls[at]
		local animal = if pull then pull.creatureId else StoreModel.animalOf(Deps.Config, productId)
		local picH = h - 30 - 34 - btnH - 36
		local tile = Instance.new("Frame")
		tile.Name = "Tile"
		tile.BackgroundTransparency = 1
		tile.AnchorPoint = Vector2.new(0.5, 0)
		tile.Position = UDim2.fromOffset(math.floor(w / 2), 6)
		tile.Size = UDim2.fromOffset(math.floor(math.min(w - 12, picH * 1.7)), math.max(60, picH))
		tile.ZIndex = 4
		tile.Parent = hold
		Blocks7.artTile(tile, if pull and pull.gold then "gold" else StoreModel.tile(productId), { Size = UDim2.fromScale(1, 1), ZIndex = 4 })
		local reveal = AnimalView.fill(tile, animal, StoreModel.art(productId, Blocks7.hasIcon), math.floor(picH * 0.8), 6, pull ~= nil and not Motion.isReduced())
		local title = Blocks7.text(hold, { text = if pull then creatureName(pull.creatureId) else StoreCopy.ui.thanks, token = "title", form = api.form, Size = UDim2.new(1, -16, 0, 34),
			Position = UDim2.new(0, 8, 1, -(btnH + 24 + 30 + 34)), ZIndex = 6, fit = true })
		local words = if pull then StoreCopy.fill(if pull.gold then StoreCopy.thanks.PodGold else StoreCopy.thanks.Pod, { creature = creatureName(pull.creatureId) })
			else Thanks.line(productId, data, _saved)
		Blocks7.text(hold, { text = words, token = "bodyL", form = api.form, colour = T.colours.inkSoft, Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 1, -(btnH + 24 + 26)), ZIndex = 6, fit = true })
		local function land()
			if tile.Parent == nil then
				return
			end
			reveal()
			Motion.punch(tile, 0.08)
			local g = T.accent.gold
			Motion.confetti(tile.AbsolutePosition + tile.AbsoluteSize / 2, 40, { g.top, g.base, T.colours.white, T.accent.pink.base }, {})
			Audio.play("upgradeBuy", 0.8)
		end
		if pull ~= nil and not Motion.isReduced() then
			title.TextTransparency = 1
			task.delay(0.7, function()
				if title.Parent ~= nil then
					title.TextTransparency = 0
					Motion.pop(title, { peak = 1.15 })
				end
				land()
			end)
		else
			task.defer(land)
		end
		Blocks7.button(hold, { variant = "primary", text = StoreCopy.ui.nice, form = api.form, Size = UDim2.fromOffset(math.min(260, w - 24), btnH), Position = UDim2.new(0.5, 0, 1, -8), AnchorPoint = Vector2.new(0.5, 1),
			ZIndex = 8, audio = Audio, onClick = function()
				if at < #pulls then
					at += 1
					data.at = at
					step()
				else
					hold:Destroy()
					done()
				end
			end })
	end
	step()
end

-- The same card on its own, when the shop is closed (a purchase at a gate, a podium, an offer, or Roblox's own page).
local function card(productId: string, data: any, saved: boolean)
	local parent = root
	if parent == nil then
		return
	end
	shown += 1
	local holder: GuiObject? = nil
	-- not a tile on the unlock summary: a pod's animals are opened here one by one. No ttl, and the top priority, so a
	-- crowded queue (PresentQueue.config.cap) drops something else, never what was paid for.
	Present.enqueue({
		id = "storeThanks:" .. tostring(shown), priority = Present.priority.urgent, maxSeconds = 45,
		show = function(done: () -> ())
			local size = parent.AbsoluteSize / math.max(0.01, Ui.scale()) -- design px, as the root's children are placed
			local w, h = math.min(420, size.X * 0.8), math.min(380, size.Y * 0.8)
			local C = T.component.shopCard
			local hd, face = Blocks7.block(parent, { radius = C.radius, outline = C.outline, edge = C.edge, bevel = false, Name = "StoreThanks",
				Size = UDim2.fromOffset(w, h), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 20 })
			holder = hd
			Cursor.hold("storeThanks")
			Motion.pop(hd, { peak = 1.05 })
			Thanks.draw(face, { form = nil }, w, h, productId, data, saved, function()
				holder = nil
				hd:Destroy()
				Cursor.release("storeThanks")
				done()
			end)
		end,
		hide = function()
			if holder ~= nil then
				(holder :: GuiObject):Destroy()
				holder = nil
				Cursor.release("storeThanks")
			end
		end,
	})
end

-- shopOpen(): is the Store tab on screen now?  showInShop: StorePage.showResult.
function Thanks.init(parent: GuiObject, shopOpen: () -> boolean, showInShop: (string, any, boolean) -> ())
	root = parent
	Deps.Net.onEvent("StoreGrant", function(productId: any, data: any, saved: any)
		if type(productId) ~= "string" or type(data) ~= "table" then
			return
		end
		if needsCard(data) then
			if shopOpen() then
				showInShop(productId, data, saved == true)
			else
				card(productId, data, saved == true)
			end
			return
		end
		Audio.play("upgradeBuy", 0.8)
		StoreState.say(StoreCopy.ui.thanks .. " " .. Thanks.line(productId, data, saved == true), "good", 4)
	end)
	Deps.Net.onEvent("ServerBoost", function(kind: any, endsAt: any, buyer: any, fresh: any)
		if type(kind) ~= "string" or type(endsAt) ~= "number" then
			return
		end
		StoreState.setRunning(kind, endsAt)
		local words = (StoreCopy.boost :: any)[kind]
		if fresh == true and words ~= nil and type(buyer) == "string" then
			local minutes = math.max(1, math.ceil(StoreState.runningLeft(kind) / 60))
			Banners.showText(StoreCopy.fill(words, { name = buyer, n = minutes }), (if kind == "CoinRush" then T.accent.gold else T.accent.blue).base, 5, 1)
		end
	end)
end

return Thanks
