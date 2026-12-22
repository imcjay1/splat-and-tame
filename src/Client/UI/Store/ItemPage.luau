--!strict
-- One item's page: the animal or picture, everything it gives in plain words, the live odds of anything random (asked
-- from the server, shown before the buy button exists), what The Full Paintbox would charge again, gifts, and the price.
-- The words scroll; the buttons never do. Opened from a card, a hub podium, a pop-up or a tile elsewhere.

local Players = game:GetService("Players")

local UI = script.Parent.Parent
local Blocks7 = require(UI.Blocks7)
local Deps = require(UI.Deps)
local Format = require(UI.Format)
local LuckCopy = require(UI.LuckCopy)
local LuckModel = require(UI.LuckModel)
local Theme7 = require(UI.Theme7)
local Ui = require(UI.UiKit) :: any
local Prices = require(script.Parent.Prices)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreParts = require(script.Parent.StoreParts)
local StoreState = require(script.Parent.StoreState)

local EXTRA_ROUND = "Gold" -- a Masterpiece pod variant (a finish), not a Paintbox fill
local ItemPage = {}

local T = Theme7
local U = StoreCopy.ui
local ODDS_FRESH = 10
local oddsCache: { [string]: { at: number, data: any } } = {}
local giving: string? = nil -- the item whose friend list is open
-- The animal's Trick: once as its page opens, and again on a tap. Kept here because the page is drawn again when a price
-- or the save arrives, and the Trick must carry on rather than start over.
local OPEN_WAIT = 0.6
local performed: { id: string, at: number }? = nil

local function creatureName(id: string): string
	local def = Deps.Config.CreatureById[id]
	return if def then def.displayName else id
end

------------------------------------------------------------------------ rows of the words column
type Column = { parent: Instance, api: any, order: number }

local function text(c: Column, words: string, token: string?, colour: number?)
	c.order += 1
	local l = Blocks7.text(c.parent, { text = words, token = token or "body", form = c.api.form, colour = colour or T.colours.ink, align = Enum.TextXAlignment.Left,
		yAlign = Enum.TextYAlignment.Top, wrap = true, Size = UDim2.new(1, 0, 0, 0), ZIndex = 5 })
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.LayoutOrder = c.order
	return l
end

-- name, one or two values on the right ("Gold  96.34%")
local function oddsRow(c: Column, name: string, value: string, before: string?)
	c.order += 1
	local h = T.type("bodyL", c.api.form) + 14
	local well = Blocks7.well(c.parent, { Size = UDim2.new(1, -4, 0, h), LayoutOrder = c.order, ZIndex = 5, Name = "Odds" })
	Blocks7.text(well, { text = name, token = "bodyL", form = c.api.form, align = Enum.TextXAlignment.Left, Size = UDim2.new(0.5, -10, 1, 0), Position = UDim2.fromOffset(10, 0), ZIndex = 6, fit = true })
	Blocks7.text(well, { text = value, token = "bodyL", form = c.api.form, align = Enum.TextXAlignment.Right, Size = UDim2.new(0.25, -10, 1, 0), Position = UDim2.fromScale(0.75, 0), ZIndex = 6, fit = true })
	if before ~= nil then
		Blocks7.text(well, { text = before, token = "body", form = c.api.form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Right, Size = UDim2.fromScale(0.25, 1),
			Position = UDim2.fromScale(0.5, 0), ZIndex = 6, fit = true })
	end
end

local function oddsBlock(c: Column, id: string, data: any)
	text(c, if data.kind == "Pod" and data.fixed then U.inOrder else U.odds, "heading")
	if data.kind == "Pod" then
		if data.fixed then
			for i, r in data.rows do
				oddsRow(c, creatureName(r.id), if id == "MasterpieceSet" then "100%" else tostring(i))
			end
			text(c, if id == "MasterpieceSet" then U.setNote else U.oddsOrder, "body", T.colours.inkSoft)
		else
			for _, r in data.rows do
				oddsRow(c, creatureName(r.id), LuckModel.percent(r.p))
			end
		end
		if id == "MasterpiecePod" then
			local left = StoreModel.podLine(StoreState.podStatus())
			if left ~= nil then
				text(c, left, "bodyL")
			end
		end
		return
	end
	local tiers = LuckCopy.tiers :: any
	if data.kind == "Splat" then
		for _, r in data.rows do
			oddsRow(c, tiers[r.id] or r.id, LuckModel.percent(r.p))
		end
		text(c, if data.fixed then U.fixedSplat else U.rounded, "body", T.colours.inkSoft)
		return
	end
	oddsRow(c, "", U.with, U.now)
	for _, r in data.rows do
		oddsRow(c, tiers[r.id] or r.id, LuckModel.percent(r.p), LuckModel.percent(r.now or 0))
	end
	text(c, U.rounded, "body", T.colours.inkSoft)
end

-- The Full Paintbox for this player: what they get, what they would pay for a second time, what it saves today.
local function boxBlock(c: Column)
	local box = StoreState.paintbox()
	text(c, U.boxGet, "heading")
	for _, id in box.missing do
		text(c, StoreState.words(id).name .. ": " .. StoreState.words(id).short, "bodyL")
	end
	if #box.already > 0 then
		text(c, U.boxAgain, "heading", T.accent.orange.onLight)
		local names: { string } = {}
		for _, id in box.already do
			table.insert(names, StoreState.words(id).name)
		end
		text(c, table.concat(names, ", "), "bodyL", T.accent.orange.onLight)
	end
	if box.show and box.saves ~= nil then
		text(c, StoreCopy.fill(U.boxSaves, { n = box.saves }), "bodyL", T.accent.green.onLight)
	end
end

-- What is saved from an earlier purchase of this kind, with a button to use it when it is a server boost.
local function savedBlock(c: Column, id: string)
	local g = Deps.Config.Store.grants[id]
	local st = StoreState.store()
	if g == nil or g.kind ~= "Token" or st == nil then
		return
	end
	if g.token == "PaintStorm" or g.token == "CoinRush" then
		local left = StoreState.runningLeft(g.token)
		if left > 0 then
			text(c, StoreCopy.fill(U.running, { time = Format.clock(left) }), "bodyL", T.accent.green.onLight)
		end
	end
	local n = st.tokens[g.token] or 0
	if n <= 0 then
		return
	end
	if g.token == "LuckySplat" then
		text(c, StoreCopy.fill(U.banked, { n = n }), "bodyL")
		return
	end
	text(c, StoreCopy.fill(U.bankedMinutes, { n = n }), "bodyL")
	c.order += 1
	local holder = Blocks7.button(c.parent, { variant = "primary", text = StoreCopy.fill(U.use, { n = n }), form = c.api.form, Size = UDim2.new(1, -8, 0, T.touchSize(nil)), ZIndex = 5,
		audio = c.api.audio, onClick = function()
			if StoreState.use(g.token) then
				c.api.refresh()
			end
		end })
	holder.LayoutOrder = c.order
end

------------------------------------------------------------------------ gifts
local function giftOf(id: string): string?
	local gift = "Gift_" .. id
	local st = StoreState.store()
	if Deps.Config.ProductById[gift] == nil or st == nil then
		return nil
	end
	return if StoreState.stateOf(gift) == "buy" or (st.tokens[gift] or 0) > 0 then gift else nil
end

local function giftList(c: Column, gift: string)
	local st = StoreState.store()
	local saved = st ~= nil and (st.tokens[gift] or 0) > 0
	text(c, U.giftTitle, "heading")
	text(c, if saved then U.giftSaved else U.giftNote, "body", T.colours.inkSoft)
	local any = false
	for _, p in Players:GetPlayers() do
		if p ~= Players.LocalPlayer then
			any = true
			c.order += 1
			local h = math.max(StoreModel.MIN_PRICE_H, T.touchSize(nil))
			local row = Instance.new("Frame")
			row.Name = "Friend"
			row.BackgroundTransparency = 1
			row.Size = UDim2.new(1, -8, 0, h + 8)
			row.LayoutOrder = c.order
			row.ZIndex = 5
			row.Parent = c.parent
			Blocks7.text(row, { text = p.DisplayName, token = "bodyL", form = c.api.form, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -160, 0, h), ZIndex = 6, fit = true })
			local at = { Size = UDim2.fromOffset(148, h), Position = UDim2.fromScale(1, 0), AnchorPoint = Vector2.new(1, 0), ZIndex = 6 }
			local function to(): { [string]: any }?
				return { toUserId = p.UserId }
			end
			if saved then
				Blocks7.button(row, { variant = "primary", text = U.giftGive, form = c.api.form, Size = at.Size, Position = at.Position, AnchorPoint = at.AnchorPoint, ZIndex = 6, audio = c.api.audio,
					onClick = function()
						task.spawn(StoreState.buy, gift, "gift", to())
					end })
			else
				StoreParts.control(row, c.api, { id = gift, state = StoreState.stateOf(gift) }, at, "gift", nil, to)
			end
		end
	end
	if not any then
		text(c, U.giftNobody, "bodyL")
	end
end

------------------------------------------------------------------------ the page
-- p: { id, variant?, source }. back(): to the shelf.
function ItemPage.render(body: Instance, api: any, p: any, back: () -> ())
	local id: string = p.id
	local w, h = api.contentW, api.contentH
	local touch = T.touchSize(nil)
	local wide = w > h * 1.15 or w >= 560
	local btnH = math.max(StoreModel.MIN_PRICE_H, touch)
	local picW = if wide then math.floor(w * 0.4) else w
	local picH = if wide then h - 8 else math.floor(h * 0.34)
	local row = { id = id, state = StoreState.stateOf(id), variant = p.variant }
	if id == "MasterpiecePod" and row.state == "buy" and StoreState.podStatus().gold and p.variant ~= "Gold" and p.variant ~= "Set" then
		row.variant = EXTRA_ROUND -- opened from a podium after the first set: this is the extra round, and says so
	elseif p.variant == "Set" then
		row.state = "done"
	end
	local words = StoreState.words(id, row.variant)

	local _, _, trick = StoreParts.picture(body, id, { Size = UDim2.fromOffset(picW, picH), Position = UDim2.fromOffset(4, 4), ZIndex = 3 }, math.floor(math.min(picW, picH) * 0.8), true)
	if StoreModel.animalOf(Deps.Config, id) ~= nil then
		local last = performed
		if last == nil or last.id ~= id then
			last = { id = id, at = os.clock() + OPEN_WAIT }
			performed = last
		end
		trick((last :: any).at)
		StoreParts.hit(body, api, UDim2.fromOffset(picW, picH), 7, function()
			local now = os.clock()
			if trick(now) then -- (not while one is playing)
				performed = { id = id, at = now }
			end
		end)
	end
	StoreParts.badge(body, api, row, UDim2.fromOffset(12, picH - 34), 9)
	Blocks7.button(body, { variant = "quiet", text = U.back, token = "label", form = api.form, Name = "Back", Size = UDim2.fromOffset(92, touch), Position = UDim2.fromOffset(12, 12), ZIndex = 10, audio = api.audio,
		onClick = function()
			if giving ~= nil then
				giving = nil
				api.refresh()
			else
				performed = nil
				back()
			end
		end })

	local x, y = if wide then picW + 20 else 6, if wide then 4 else picH + 12
	local colW, colH = w - x - 6, h - y - btnH - 20
	local sf = Ui.scrollArea({ Name = "Words", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(colW, colH), Position = UDim2.fromOffset(x, y),
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 4 }, body, 0)
	sf.ScrollBarImageColor3 = Blocks7.rgb(T.colours.inkSoft)
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = sf
	local c: Column = { parent = sf, api = api, order = 0 }
	text(c, words.name, "title")

	local gift = giftOf(id)
	if giving == id and gift ~= nil then
		giftList(c, gift)
		return -- the friends' buttons carry the price; there is nothing to buy for yourself here
	end
	giving = nil

	for _, line in words.lines do
		text(c, line, "bodyL")
	end
	if StoreModel.animalOf(Deps.Config, id) ~= nil then
		text(c, StoreCopy.fill(U.share, StoreModel.params(Deps.Config, id)), "body", T.colours.inkSoft)
	end
	if row.state == "trial" then
		text(c, U.tryingNote, "bodyL", T.accent.teal.onLight)
	elseif row.state == "stopped" then
		text(c, U.stoppedNote, "bodyL", T.colours.inkSoft)
	end
	if id == "FullPaintbox" and row.state == "buy" then
		boxBlock(c)
	end
	savedBlock(c, id)

	-- the buttons: a gift beside the price when this item can be given
	local barY = h - 8
	local giftW = if gift ~= nil then math.floor(colW * 0.36) else 0
	local buyAt = { Size = UDim2.fromOffset(colW - giftW - (if gift ~= nil then 12 else 0) - 6, btnH), Position = UDim2.fromOffset(x, barY), AnchorPoint = Vector2.new(0, 1), ZIndex = 8 }
	if gift ~= nil then
		Blocks7.button(body, { variant = "quiet", text = U.gift, form = api.form, Name = "Gift", Size = UDim2.fromOffset(giftW, btnH), Position = UDim2.fromOffset(x + colW - 6, barY),
			AnchorPoint = Vector2.new(1, 1), ZIndex = 8, audio = api.audio, onClick = function()
				giving = id
				Prices.load({ gift })
				api.refresh()
			end })
	end
	local function bar()
		StoreParts.control(body, api, row, buyAt, p.source)
	end
	if not StoreState.random(id) or row.state ~= "buy" then
		bar()
		return
	end
	-- Random: the odds first. The button is drawn only once they are on screen.
	local key = id .. tostring(#StoreState.view().pulls)
	local cached = oddsCache[key]
	if cached ~= nil and os.clock() - cached.at < ODDS_FRESH then
		oddsBlock(c, id, cached.data)
		bar()
		return
	end
	local wait = text(c, StoreCopy.refuse.NotReady, "body", T.colours.inkSoft)
	task.spawn(function()
		local data = StoreState.odds(id)
		if wait.Parent == nil then
			return -- another page or a redraw took over
		end
		if data == nil then
			return -- the words stay: no odds, no button. Opening the page again asks again.
		end
		oddsCache[key] = { at = os.clock(), data = data }
		wait:Destroy()
		oddsBlock(c, id, data)
		bar()
	end)
end

function ItemPage.reset()
	giving, performed = nil, nil
	table.clear(oddsCache)
end

return ItemPage
