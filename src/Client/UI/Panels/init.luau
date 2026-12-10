--!strict
-- Panel host: one modal panel at a time (index, rebirth, daily, eggs, offline, settings, shop).
-- Opening a panel locks the blaster so taps do not fire. Panels live in Panels/<Name>.luau and expose
-- { title, watch = {state paths}, render(content, api, args) }; the host re-renders an open panel when a
-- watched path changes. Roblox runtime.

local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local ClientState = require(script.Parent.ClientState)
local ClientEvents = require(script.Parent.ClientEvents)
local sessionStart = os.clock()
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Layout = require(script.Parent.Layout)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)

local Panels = {}

local C = Theme.colours
local LOCK = "panel"

local modules: { [string]: any } = {
	index = require(script.Index),
	rebirth = require(script.Rebirth),
	daily = require(script.Daily),
	eggs = require(script.Eggs),
	offline = require(script.Offline),
	settings = require(script.Settings),
	shop = require(script.Shop),
	unlock = require(script.Unlock),
}

local backdrop: TextButton
local window: Frame
local titleLabel: TextLabel
local content: ScrollingFrame
local closeButton: any
local layoutInfo: Layout.Info
local openName: string? = nil
local openArgs: any = nil
local eggShop = { slots = {} :: any, restockAt = 0 }
local playTame: (any) -> () = function() end
local coinBurst: (number) -> () = function() end
local dirty = false

local api: any

local function render()
	local mod = if openName then modules[openName] else nil
	if not mod then
		return
	end
	local scroll = content.CanvasPosition
	require(script.Kit).clear(content)
	local ok, err = pcall(mod.render, content, api, openArgs)
	if not ok then
		warn("Panels: " .. tostring(openName) .. " render failed: " .. tostring(err))
	end
	task.defer(function()
		content.CanvasPosition = scroll
	end)
end

function Panels.refresh()
	if openName then
		render()
	end
end

function Panels.isOpen(): boolean
	return openName ~= nil
end

function Panels.close()
	if not openName then
		return
	end
	openName = nil
	backdrop.Visible = false
	BlasterLink.unlock(LOCK)
	Audio.play("uiClose", 0.6)
end

function Panels.open(name: string, args: any?)
	local mod = modules[name]
	if not mod then
		return
	end
	if openName == name and name ~= "eggs" then
		Panels.close() -- tapping the same button again closes it
		return
	end
	openName = name
	openArgs = args
	titleLabel.Text = mod.title
	backdrop.Visible = true
	BlasterLink.lock(LOCK)
	Audio.play("uiOpen", 0.6)
	content.CanvasPosition = Vector2.zero
	render()
	if name == "shop" then
		Deps.Net.send("ClientEvent", "ShopOpened", ClientEvents.shopOpened((os.clock() - sessionStart) / 60, "button"))
	elseif name == "index" then
		Deps.Net.send("ClientEvent", "IndexOpened", ClientEvents.indexOpened(0))
	end
end

function Panels.setEggShop(slots: any, restockAt: number)
	eggShop = { slots = slots, restockAt = restockAt }
	if openName == "eggs" then
		render()
	end
end

function Panels.applyLayout(info: Layout.Info)
	layoutInfo = info
	local m = info.margin
	local w = math.min(540, info.viewW - m.left - m.right)
	local h = math.min(440, info.viewH - m.top - m.bottom)
	window.Size = UDim2.fromOffset(w, h)
	closeButton.Size = UDim2.fromOffset(info.minTouch, info.minTouch)
	-- header band: the title and the close X live here and nothing from the content ever enters it
	local bands = Layout.panelBands(w, info.minTouch)
	titleLabel.Size = UDim2.fromOffset(bands.title.w, bands.title.h)
	content.Position = UDim2.fromOffset(12, bands.contentTop)
	content.Size = UDim2.new(1, -24, 1, -(bands.contentTop + 12))
	api.minTouch = info.minTouch
	api.contentH = Layout.panelContentHeight(info)
	if openName then
		render()
	end
end

function Panels.init(root: Instance, hooks: { playTame: (any) -> (), coinBurst: (number) -> () })
	playTame, coinBurst = hooks.playTame, hooks.coinBurst
	backdrop = Ui.make("TextButton", {
		Name = "PanelBackdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 20,
	}, root)
	backdrop.Activated:Connect(Panels.close)
	window = Ui.frame({ Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(500, 400), BackgroundColor3 = Ui.rgb(C.panel), ZIndex = 21 }, backdrop)
	Ui.corner(window, 18)
	Ui.stroke(window, 5, C.ink)
	-- a window tap must not fall through to the backdrop and close it
	local sink = Ui.make("TextButton", { Name = "Sink", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 21 }, window)
	sink.AutoButtonColor = false
	titleLabel = Ui.text({ text = "", size = 28, Size = UDim2.new(1, -140, 0, 56), Position = UDim2.fromOffset(16, 6), align = Enum.TextXAlignment.Left, ZIndex = 22 }, window)
	closeButton = Ui.button({ Name = "Close", text = "X", width = 56, height = 56, fill = 0xC8374B, size = 24, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), ZIndex = 23, onClick = Panels.close }, window)
	content = Ui.make("ScrollingFrame", {
		Name = "Content", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(12, 68), Size = UDim2.new(1, -24, 1, -80),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 22,
	}, window)
	Ui.make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, content)
	Ui.make("UIPadding", { PaddingBottom = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, content)

	api = {
		minTouch = 56,
		net = Deps.Net,
		toasts = Toasts,
		audio = Audio,
		clientState = ClientState,
		config = Deps.Config,
		rebirthCosts = Deps.rebirthCosts,
		state = function(): any
			return ClientState.get() or {}
		end,
		coins = function(): number
			return ClientState.coinsNow()
		end,
		serverNow = function(): number
			return ClientState.serverNow()
		end,
		eggShop = function(): any
			return eggShop
		end,
		close = Panels.close,
		refresh = Panels.refresh,
		playTame = function(r: any)
			playTame(r)
		end,
		coinBurst = function(n: number)
			coinBurst(n)
		end,
	}

	-- re-render an open panel when something it watches changes (debounced to one render per 0.25 s)
	for name, mod in modules do
		for _, path in mod.watch do
			ClientState.onChanged(path, function()
				if openName == name and not dirty then
					dirty = true
					task.delay(0.25, function()
						dirty = false
						if openName == name then
							render()
						end
					end)
				end
			end)
		end
	end
end

return Panels
