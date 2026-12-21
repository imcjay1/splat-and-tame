--!strict
-- The shop shelf (brand book 10): a well holding one card per item, as one row on tablet and PC or a carousel with
-- the next card peeking in on phones. Used by the shop's three tabs and by the pod shop panel (Eggs). Roblox runtime;
-- geometry is ShopModel.layout (Lune-tested).
--   ShopShelf.render(content, api, rows, { pods?, key, wellH, order, prompt, cards, justBought })
local Blocks7 = require(script.Parent.Blocks7)
local Kit7 = require(script.Parent.Kit7)
local Ui = require(script.Parent.UiKit)
local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local HatchCopy = require(script.Parent.HatchCopy)
local PodBuy = require(script.Parent.PodBuy)
local PodGuide = require(script.Parent.PodGuide)
local ShopModel = require(script.Parent.ShopModel)
local Theme7 = require(script.Parent.Theme7)
local Motion = require(script.Parent.Motion)

local ShopShelf = {}

local T = Theme7
local S = Copy.ui7shop :: any
local scrollX: { [string]: number } = {} -- carousel position per shelf, kept across re-renders
local oddsTipShown = false

export type Opts = {
	pods: { [number]: any }?, -- pod rows by index (Eggs)
	key: string, -- which shelf, for the carousel memory
	wellH: number,
	order: number,
	prompt: ((ShopModel.Row) -> ())?, -- Robux items
	cards: { [number]: { holder: GuiObject, id: string } }?, -- filled with robloxId -> card for purchase results
	justBought: { [string]: boolean }?,
}

------------------------------------------------------------------------ one card
local function priceControl(face: GuiObject, api: any, row: ShopModel.Row, l: ShopModel.Layout, pod: any?, o: Opts)
	local form = api.form
	local size = UDim2.new(1, -l.btnInset * 2, 0, l.btnH)
	local pos = UDim2.fromOffset(l.btnInset, l.btnY)
	if row.state == "owned" then
		local w = Blocks7.owned(face, S.owned, { Size = size, Position = pos, ZIndex = 8, form = form })
		local jb = o.justBought
		if jb and jb[row.id] then
			jb[row.id] = nil
			-- the Owned well lands from 2x with a slam, then a punch
			local sc = Instance.new("UIScale")
			sc.Scale = 2
			sc.Parent = w
			Motion.tween(sc, 0.18, "backIn", { Scale = 1 }).finished:Once(function()
				Motion.punch(w, 0.12)
			end)
		end
		return
	end
	if row.state == "soon" then
		Blocks7.button(face, { variant = "locked", text = S.soon, form = form, token = "label", Size = size, Position = pos, ZIndex = 8, audio = api.audio })
		return
	end
	if row.currency == "Robux" then
		Blocks7.button(face, { variant = "premium", text = ShopModel.priceText(row), robux = true, token = "hero", form = form,
			Size = size, Position = pos, ZIndex = 8, audio = api.audio, onClick = function()
				if o.prompt then
					o.prompt(row)
				end
			end })
		return
	end
	-- coin-priced pods: green with the coin; sold out or locked say so; short of coins shakes and says so
	if row.state == "soldOut" or row.state == "locked" then
		Blocks7.button(face, { variant = "locked", text = if row.state == "soldOut" then S.soldOut elseif row.promise and l.blurbH <= 0 then row.promise else S.locked, form = form, token = "label",
			Size = size, Position = pos, ZIndex = 8, audio = api.audio })
		return
	end
	local poor = row.state == "poor"
	-- the first-time pod walk (PodGuide): a pulsing gold ring around the buy button of the best pod
	if pod and not poor and PodGuide.wantsGlow(pod.best == true) then
		local ring = Ui.make("Frame", { Name = "BuyGlow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 9,
			Position = UDim2.new(0.5, 0, 0, l.btnY + l.btnH / 2), Size = UDim2.new(1, -l.btnInset * 2 + 16, 0, l.btnH + 16) }, face)
		Ui.corner(ring, 14)
		local stroke = Ui.stroke(ring, 4, T.ramp("gold").base)
		if not Motion.isReduced() then
			Motion.loop(stroke, 0.45, "sine", { Transparency = 0.7 }, true)
		end
	end
	-- onb2: red with the price still readable when the coins are short (grey is for sold out and locked)
	local holder: Frame
	local function short()
		Motion.shake(holder)
		if api.audio then
			api.audio.play("denied", 0.5)
		end
		api.toasts.showCode("NotEnoughCoins")
	end
	holder = Blocks7.button(face, { variant = if poor then "danger" else "coin", coin = true, text = ShopModel.priceText(row, Format.coins), form = form,
		Size = size, Position = pos, ZIndex = 8, audio = api.audio,
		onClick = function()
			if poor then
				short()
			elseif pod then
				PodBuy.buy(api, pod)
			end
		end })
end

local function card(strip: Instance, api: any, row: ShopModel.Row, l: ShopModel.Layout, x: number, order: number, pod: any?, o: Opts): GuiObject
	local form = api.form
	-- a promise card (a pod of an island not open yet) is grey: a light grey face on the grey edge (locked = grey only)
	local promise = row.promise ~= nil
	local grey = T.accent.grey
	local holder, face = Blocks7.block(strip, {
		radius = T.component.shopCard.radius, outline = T.component.shopCard.outline, edge = T.component.shopCard.edge,
		top = if promise then 0xE9EBF3 else nil, bottom = if promise then 0xDADDE9 else nil, edgeColour = if promise then grey.edge else nil,
		Size = UDim2.fromOffset(l.cardW, l.cardH), Position = UDim2.fromOffset(x, l.topRoom), ZIndex = 3, Name = "Card_" .. row.id,
		LayoutOrder = order, bevel = false,
	})
	-- the art tile, square-footed: a strip of the tile's bottom colour hides its lower rounded corners
	local ramp = T.ramp(row.tile)
	local isl = if row.islandId then T.island[row.islandId] else nil
	Blocks7.artTile(face, row.tile, { Size = UDim2.new(1, 0, 0, l.artH), ZIndex = 3, top = if isl then isl.top else nil, bottom = if isl then isl.primary else nil })
	local foot = Instance.new("Frame")
	foot.Name = "TileFoot"
	foot.BackgroundColor3 = Blocks7.rgb(if isl then isl.primary else ramp.bottom)
	foot.BorderSizePixel = 0
	foot.Position = UDim2.fromOffset(0, l.artH - T.radius.card)
	foot.Size = UDim2.new(1, 0, 0, T.radius.card)
	foot.ZIndex = 3
	foot.Parent = face
	local line = Instance.new("Frame")
	line.Name = "TileLine"
	line.BackgroundColor3 = Blocks7.rgb(T.colours.ink)
	line.BorderSizePixel = 0
	line.Position = UDim2.fromOffset(0, l.artH)
	line.Size = UDim2.new(1, 0, 0, T.outline.normal)
	line.ZIndex = 4
	line.Parent = face
	-- the art itself rides on the holder (not the clipped face) so it can break out of the card's top
	local art = Blocks7.art(holder, row.art, l.artSize, { Position = UDim2.new(0.5, 0, 0, l.artH - 4), ZIndex = 6 })
	if promise then
		-- the padlock in the tile's corner; the art is the pod's own at low saturation (manifest eggLocked) and holds still
		local lockS = math.max(28, math.floor(l.artH * 0.3))
		local lock = Blocks7.icon("lock", lockS, holder)
		lock.AnchorPoint = Vector2.new(1, 0)
		lock.Position = UDim2.new(1, -6, 0, 6)
		lock.ZIndex = 9
	elseif not Motion.isReduced() and Motion.effects().loops then
		-- a slow bob, so the shelf feels alive without pulling the eye
		Motion.loop(art, 1.6 + (order % 3) * 0.2, "sine", { Position = UDim2.new(0.5, 0, 0, l.artH - 8) }, true)
	end
	Blocks7.text(face, { text = row.name, token = "heading", form = form, colour = if promise then T.colours.inkSoft else nil,
		Size = UDim2.new(1, -16, 0, l.nameH), Position = UDim2.fromOffset(8, l.nameY), ZIndex = 5, fit = true })
	if l.blurbH > 0 and row.blurb ~= "" then
		local blurb = Blocks7.text(face, { text = if l.blurbLines > 1 then row.blurb else (string.match(row.blurb, "^[^\n]+") or row.blurb), token = "body", form = form, colour = T.colours.inkSoft, wrap = l.blurbLines > 1, fit = true,
			yAlign = Enum.TextYAlignment.Top, Size = UDim2.new(1, -16, 0, l.blurbH), Position = UDim2.fromOffset(8, l.blurbY), ZIndex = 5 })
		-- a line too long for its box ends in "..." instead of running into the price button (QA ui7 M3, Lucky Lure)
		blurb.TextTruncate = Enum.TextTruncate.AtEnd
	end
	priceControl(face, api, row, l, pod, o)
	if pod and not promise then
		-- pass 9: the pod's drop table (odds, the species as silhouettes until found, the best pet you can get,
		-- Open 3 / Open all / Auto open). An info button in the art tile's top-left corner (the ribbon has the right),
		-- and a tap on the art itself opens it too.
		local s = math.max(T.touchSize(nil), 44)
		local _, oddsBtn = Blocks7.button(holder, { variant = "quiet", text = "", icon = "info", form = form, Name = "Odds",
			Size = UDim2.fromOffset(s, s), Position = UDim2.fromOffset(8, 8), ZIndex = 18, audio = api.audio,
			onClick = function()
				PodBuy.how(api, pod)
			end })
		local _ = oddsBtn
		local artHit = Instance.new("TextButton")
		artHit.Name = "ArtHit"
		artHit.Text = ""
		artHit.BackgroundTransparency = 1
		artHit.AutoButtonColor = false
		artHit.Size = UDim2.new(1, 0, 0, l.artH)
		artHit.ZIndex = 7
		artHit.Parent = holder
		artHit.Activated:Connect(function()
			api.audio.play("uiClick", 0.5)
			PodBuy.odds(api, pod)
		end)
	end
	if row.ribbon then
		local best = row.ribbon == "best"
		local text = if row.kind == "Egg" then S.bestForYou elseif best then S.bestValue else S.mostPopular
		local tag = Blocks7.tag(holder, text, if best then "green" else "red", { Position = UDim2.new(1, 6, 0, 10), AnchorPoint = Vector2.new(1, 0), ZIndex = 20, form = form })
		if api.firstRender then
			Motion.pop(tag, { delay = 0.3 + order * 0.04 })
		end
	end
	if row.robloxId > 0 and o.cards then
		o.cards[row.robloxId] = { holder = holder, id = row.id }
	end
	return holder
end

------------------------------------------------------------------------ the shelf
-- Returns the well (for the panel's entrance stagger) and the cards.
function ShopShelf.render(content: Instance, api: any, rows: { ShopModel.Row }, o: Opts): (GuiObject, { GuiObject })
	local form = api.form
	local wellH = o.wellH
	local tab = o.key
	local pods = o.pods or {}
	local well = Blocks7.well(content, { Size = UDim2.new(1, 0, 0, wellH), LayoutOrder = o.order, ZIndex = 2, Name = "Shelf" })
	local cardsList: { GuiObject } = {}
	if #rows == 0 then
		return well, cardsList
	end
	local btnH = math.max(T.pick(T.component.shopCard.priceHeight, form), T.touchSize(nil))
	local wellW = api.contentW
	local l = ShopModel.layout(form, wellW, wellH, #rows, btnH)
	local strip: GuiObject
	if l.mode == "carousel" then
		-- a kit scroll area inside the well: it grows up and down (not sideways) so the cards keep their top and
		-- bottom outlines and block edges (iPad 16 Dec); the canvas adds its padding
		local sf = Ui.scrollArea({ Name = "Carousel", BackgroundTransparency = 1, BorderSizePixel = 0 }, nil, { x = 0, y = Kit7.SCROLL_PAD })
		sf.ScrollingDirection = Enum.ScrollingDirection.X
		Ui.setCanvasWidth(sf, l.canvasW)
		sf.ScrollBarThickness = 8
		sf.ScrollBarImageColor3 = Blocks7.rgb(T.colours.inkSoft)
		sf.ScrollBarImageTransparency = 0.2
		sf.HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar
		sf.ElasticBehavior = Enum.ElasticBehavior.Always
		sf.ZIndex = 3
		sf.Parent = well
		if api.firstRender then
			scrollX[tab] = 0
		else
			sf.CanvasPosition = Vector2.new(scrollX[tab] or 0, 0)
		end
		sf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			scrollX[tab] = sf.CanvasPosition.X
		end)
		strip = sf
	else
		local f = Instance.new("Frame")
		f.Name = "Row"
		f.BackgroundTransparency = 1
		f.Size = UDim2.fromScale(1, 1)
		f.ZIndex = 3
		f.Parent = well
		strip = f
	end
	for i, row in rows do
		table.insert(cardsList, card(strip, api, row, l, ShopModel.cardX(l, i, #rows), i, pods[i], o))
	end
	if api.firstRender and #cardsList > 0 then
		Motion.entrance(cardsList, { step = 0.05 })
	end
	-- pass 9 first-time intro (one coach line, once ever): where the odds and the multi-open live
	local st = api.state()
	local seenTip = type(st.hatch) == "table" and type(st.hatch.intros) == "table" and st.hatch.intros.podOdds == true
	if form ~= "phone" and o.pods and next(o.pods) ~= nil and not oddsTipShown and not seenTip then
		oddsTipShown = true
		pcall(function()
			api.net.send("HatchSeen", "intro", "podOdds") -- once ever: saved
		end)
		task.delay(0.6, function()
			local ok, P = pcall(function(): any
				return require(script.Parent.Panels :: any)
			end)
			if ok and P and P.notice then
				P.notice(HatchCopy.introTip, "info")
			end
		end)
	end
	return well, cardsList
end

return ShopShelf
