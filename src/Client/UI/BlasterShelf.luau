--!strict
-- The Blasters shop tab (pass 9, blasters9): a well holding one Paintbox card per blaster tier, as one row on
-- tablet and PC or a carousel on phones. Each card: the blaster turning in a ViewportFrame on a tile in its paint
-- colour, its name, its paint speed, what opens it or its price, and Equip / Equipped / Buy / Locked. Roblox
-- runtime; the view-model and the geometry are BlasterShopModel (Lune-tested). The server decides every purchase
-- (BlasterAction); a card only shows what the state says.
--   BlasterShelf.render(content, api, { wellH, order, source? })

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlasterTiers = require(Shared:WaitForChild("Logic"):WaitForChild("BlasterTiers")) :: any

local Blocks7 = require(script.Parent.Blocks7)
local Ui = require(script.Parent.UiKit)
local BlasterShopModel = require(script.Parent.BlasterShopModel)
local BlasterView = require(script.Parent.BlasterView)
local ClientEvents = require(script.Parent.ClientEvents)
local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local Kit7 = require(script.Parent.Kit7)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)

local BlasterShelf = {}

local T = Theme7
local C = Copy.blasters :: any
local scrollX = 0
local introShown = false
local busy = false
-- when the shelf last appeared or moved on screen (a render, a tab swap, the panel opening): Buy ignores taps for
-- BlasterShopModel.BUY_GUARD after it (QA pass 9, v145: switching tabs did not rebuild the cards)
local shownAt = 0

local function stageName(config: any): (number) -> string
	return function(order: number): string
		local st = config.Stages[order]
		return if st then (st.displayName or st.id) else tostring(order)
	end
end

local function fill(text: string, params: { [string]: any }): string
	return (string.gsub(text, "{(%w+)}", function(k: string): string
		local v = params[k]
		return if v == nil then "" else tostring(v)
	end))
end

local function hexToRamp(n: number): (number, number)
	local r, g, b = bit32.extract(n, 16, 8), bit32.extract(n, 8, 8), bit32.extract(n, 0, 8)
	local function mix(c: number, k: number): number
		return math.floor(c + (255 - c) * k + 0.5)
	end
	-- top: the paint colour lifted toward white; bottom: the paint colour
	return bit32.bor(bit32.lshift(mix(r, 0.55), 16), bit32.lshift(mix(g, 0.55), 8), mix(b, 0.55)), n
end

local function act(api: any, action: string, row: BlasterShopModel.Row)
	if busy then
		return
	end
	busy = true
	local ok, res = pcall(api.net.invoke, "BlasterAction", action, row.id)
	busy = false
	if not ok or type(res) ~= "table" then
		api.toasts.showCode("Busy")
		return
	end
	if res.ok then
		api.audio.play(if action == "buy" then "upgradeBuy" else "uiToggle", 0.8)
		api.toasts.showText("blaster", fill(if action == "buy" then C.boughtToast else C.equippedToast, { name = row.name }), "good", 2.5)
		api.refresh()
	elseif res.code == "Locked" then
		local tier = BlasterTiers.tier(api.config.Blasters, row.id)
		local st = api.config.Stages[tier and tier.unlockStage or 1]
		api.toasts.showText("blaster", fill(C.lockedToast, { stage = if st then st.displayName else "" }), "bad", 2.5)
	else
		api.toasts.showCode(res.code or "Busy")
	end
end

local function card(strip: Instance, api: any, row: BlasterShopModel.Row, rect: BlasterShopModel.CardRects, i: number): GuiObject
	local form = api.form
	local cardR = rect.card
	local locked = row.state == "locked"
	local holder, face = Blocks7.block(strip, {
		radius = T.component.shopCard.radius, outline = T.component.shopCard.outline, edge = T.component.shopCard.edge,
		top = if locked then 0xE9EBF3 else nil, bottom = if locked then 0xDADDE9 else nil,
		edgeColour = if locked then T.accent.grey.edge else nil,
		Size = UDim2.fromOffset(cardR.w, cardR.h), Position = UDim2.fromOffset(cardR.x, cardR.y), ZIndex = 3,
		Name = "Blaster_" .. row.id, LayoutOrder = i, bevel = false,
	})
	-- art rects are in strip space: make them card-local
	local function local_(r: BlasterShopModel.Rect): (UDim2, UDim2)
		return UDim2.fromOffset(r.w, r.h), UDim2.fromOffset(r.x - cardR.x, r.y - cardR.y)
	end
	local top, bottom = hexToRamp(row.paintColour)
	local tileSize, tilePos = local_(rect.art)
	local tile = Blocks7.artTile(face, "blue", { Size = tileSize, Position = tilePos, ZIndex = 3,
		top = if locked then 0xD9DCE6 else top, bottom = if locked then 0xC4C8D6 else bottom })
	local _ = tile
	-- the ViewportFrame sits over the tile (not inside its CanvasGroup)
	BlasterView.new(face, row.kitId, row.paintColour, { Size = tileSize, Position = tilePos, ZIndex = 5,
		spin = if row.state == "equipped" then 0.9 else 0.45, dim = locked })
	if locked then
		local lockS = math.max(26, math.floor(rect.art.h * 0.26))
		local lock = Blocks7.icon("lock", lockS, face)
		lock.AnchorPoint = Vector2.new(1, 0)
		lock.Position = UDim2.new(0, rect.art.x - cardR.x + rect.art.w - 6, 0, rect.art.y - cardR.y + 6)
		lock.ZIndex = 9
	end
	local ns, np = local_(rect.name)
	Blocks7.text(face, { text = row.name, token = "heading", form = form, colour = if locked then T.colours.inkSoft else nil,
		Size = ns, Position = np, ZIndex = 6, fit = true })
	local ss, sp = local_(rect.stat)
	Blocks7.text(face, { text = row.statText, token = "label", form = form, colour = T.accent.blue.onLight, Size = ss, Position = sp, ZIndex = 6, fit = true })
	local is, ip = local_(rect.info)
	Blocks7.text(face, { text = row.infoText, token = "label", form = form, colour = T.colours.inkSoft, Size = is, Position = ip, ZIndex = 6, fit = true })
	local bs, bp = local_(rect.button)
	if row.state == "equipped" then
		Blocks7.owned(face, row.buttonText, { Size = bs, Position = bp, ZIndex = 8, form = form })
	elseif row.state == "owned" then
		Blocks7.button(face, { variant = "secondary", text = row.buttonText, form = form, Size = bs, Position = bp, ZIndex = 8, audio = api.audio,
			onClick = function()
				act(api, "equip", row)
			end })
	elseif row.state == "locked" then
		Blocks7.button(face, { variant = "locked", text = row.buttonText, token = "label", form = form, Size = bs, Position = bp, ZIndex = 8, audio = api.audio,
			onRefused = function()
				act(api, "buy", row) -- the server answers Locked, and the toast names the stage
			end })
	else
		local short = row.state == "short"
		local armedAt = 0
		local buyBtn: TextButton? = nil
		local function setArmed(on: boolean)
			local b = buyBtn
			if not b then
				return
			end
			local text, coin = row.buttonText, true
			if on then
				text, coin = BlasterShopModel.confirmText(bs.X.Offset, row.buttonText, C)
			end
			local l = b:FindFirstChild("Label", true)
			if l and l:IsA("TextLabel") then
				l.Text = text
			end
			local fit = b:FindFirstChild("Fit", true)
			if fit then
				for _, c in fit:GetChildren() do
					if c:IsA("GuiObject") and c.Name ~= "Label" then
						c.Visible = coin -- the coin glyph steps aside for the short "Confirm?"
					end
				end
			end
		end
		local _, btn = Blocks7.button(face, { variant = if short then "locked" else "coin", coin = true, text = row.buttonText, form = form,
			Size = bs, Position = bp, ZIndex = 8, audio = api.audio,
			onClick = function()
				-- two taps, never a stray one (BlasterShopModel.buyStep; QA pass 9, v144 and v145)
				local now = os.clock()
				local step = BlasterShopModel.buyStep(now, shownAt, armedAt)
				if step == "ignore" then
					return
				elseif step == "arm" then
					armedAt = now
					setArmed(true)
					local mine = armedAt
					task.delay(BlasterShopModel.BUY_ARM, function()
						if armedAt == mine then
							armedAt = 0
							setArmed(false)
						end
					end)
					return
				end
				armedAt = 0
				setArmed(false)
				act(api, "buy", row)
			end,
			onRefused = function()
				api.toasts.showCode("NotEnoughCoins")
			end })
		buyBtn = btn
	end
	if row.isNew then
		local tag = Blocks7.tag(holder, C.newTag, "red", { Position = UDim2.new(1, 6, 0, 10), AnchorPoint = Vector2.new(1, 0), ZIndex = 20, form = form })
		if api.firstRender then
			Motion.pop(tag, { delay = 0.3 + i * 0.04 })
		end
	end
	return holder
end

-- Returns the well (for the panel's entrance stagger).
function BlasterShelf.render(content: Instance, api: any, o: { wellH: number, order: number, source: string? }): GuiObject
	local config = api.config
	local state = api.state()
	local rows = BlasterShopModel.rows(config, BlasterTiers, state, C, stageName(config), Format.coins)
	local cardBleed = Kit7.bleed("card")
	local l = BlasterShopModel.layout(api.contentW, o.wellH, #rows, {
		heading = T.type("heading", api.form), label = T.type("label", api.form),
		button = math.max(T.pick(T.component.shopCard.priceHeight, api.form), T.touchSize(nil)), touch = T.touchSize(nil),
		cardSide = cardBleed.side, cardBottom = cardBleed.bottom, phone = api.form == "phone",
	})
	local well = Blocks7.well(content, { Size = UDim2.new(1, 0, 0, l.wellH), LayoutOrder = o.order, ZIndex = 2, Name = "BlasterShelf" })
	shownAt = os.clock()
	local function moved()
		shownAt = os.clock()
	end
	well:GetPropertyChangedSignal("AbsolutePosition"):Connect(moved)
	well.AncestryChanged:Connect(moved)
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
		if l.side then
			-- the phone's side cards fill the band: a thin bar drawn over the well's bottom padding
			sf.ScrollBarThickness = 6
			sf.HorizontalScrollBarInset = Enum.ScrollBarInset.None
		end
		sf.ElasticBehavior = Enum.ElasticBehavior.Always
		sf.ZIndex = 3
		sf.Parent = well
		if api.firstRender then
			-- open on the tier the player can act on (a new one to buy), else the one in their hand
			local focus = BlasterShopModel.focus(rows)
			local c = l.cards[focus]
			scrollX = if c then math.max(0, c.card.x - l.cardW * 0.4) else 0
		end
		sf.CanvasPosition = Vector2.new(scrollX, 0)
		sf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			scrollX = sf.CanvasPosition.X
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
	local list: { GuiObject } = {}
	for i, row in rows do
		table.insert(list, card(strip, api, row, l.cards[i], i))
	end
	if api.firstRender and #list > 0 then
		Motion.entrance(list, { step = 0.05 })
		local owned = 0
		for _, r in rows do
			if r.state == "owned" or r.state == "equipped" then
				owned += 1
			end
		end
		pcall(function()
			api.net.send("ClientEvent", "BlastersOpened", ClientEvents.blastersOpened(owned, o.source or "shop"))
		end)
		-- first-time intro: one coach line, once a session until a second tier is owned
		if api.form ~= "phone" and not introShown and owned <= 1 then
			introShown = true
			task.delay(0.6, function()
				local okP, P = pcall(function(): any
					return require(script.Parent.Panels :: any)
				end)
				if okP and P and P.notice then
					P.notice(C.intro, "info")
				end
			end)
		end
	end
	-- re-render only when a tier crosses affordability, not on every coin (a re-render would reset the views)
	local key = BlasterShopModel.affordKey(rows, api.coins())
	task.spawn(function()
		while well.Parent do
			task.wait(0.5)
			if not well.Parent then
				break
			end
			if BlasterShopModel.affordKey(rows, api.coins()) ~= key then
				api.refresh()
				break
			end
		end
	end)
	return well
end

return BlasterShelf
