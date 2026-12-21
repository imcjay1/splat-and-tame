--!strict
-- Pass 11 luck tiers (W3): the small odds panel. Shows the live chance of each tame tier at the player's current
-- luck (from the server's LuckState), the Luck stand level and its buy button, and the luck boost timer. Opened by:
-- tapping the upgrade-spin medallion, a LuckStand prompt in the world, or a luck product in the Shop (then it also
-- shows the boosted odds and the Buy button, before Roblox's purchase prompt: paid random items rule).
-- Hidden until unlocked: FeatureGate "luck_odds" when that module exists (W1/W2), else LuckModel.oddsUnlocked.
-- A side card, never centre-screen; nothing here runs per frame (the boost timer is a 1 s loop while open).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local LuckCopy = require(script.Parent.LuckCopy)
local LuckModel = require(script.Parent.LuckModel)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Luck = require(Shared:WaitForChild("Logic"):WaitForChild("Luck")) :: any

local LuckOdds = {}

local P = Theme7.colours
local net: any = nil
local latest: any = nil
local gui: ScreenGui? = nil
local card: GuiObject? = nil
local openArgs: any = nil

local function cfg(): any
	return Config.LuckTiers or Luck.DEFAULT_TIERS
end

-- FeatureGate is W1/W2's (src/Shared/Logic/FeatureGate). Until it lands, fall back to our own condition.
local function unlocked(): boolean
	local state = ClientState.get()
	local ok, gate = pcall(function()
		local m = Shared:FindFirstChild("Logic") and Shared.Logic:FindFirstChild("FeatureGate")
		return if m then require(m) :: any else nil
	end)
	if ok and gate and type(gate.isUnlocked) == "function" then
		local ok2, v = pcall(gate.isUnlocked, state, "luck_odds")
		if ok2 and type(v) == "boolean" then
			return v
		end
	end
	return LuckModel.oddsUnlocked(state)
end
LuckOdds.unlocked = unlocked

local function ensureGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	gui = Ui.make("ScreenGui", {
		Name = "LuckOdds", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 22,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	return gui :: ScreenGui
end

local function swatch(parent: Instance, tier: string, colour: number)
	local s = Ui.make("Frame", { Name = "Swatch", BackgroundColor3 = Ui.rgb(colour), BorderSizePixel = 0, Size = UDim2.fromOffset(26, 26),
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) }, parent)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, s)
	Ui.make("UIStroke", { Thickness = 3, Color = Ui.rgb(P.ink) }, s)
	if tier == "Rainbow" or tier == "Cosmic" then
		Ui.make("UIGradient", { Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Ui.rgb(0xFF4D4D)), ColorSequenceKeypoint.new(0.5, Ui.rgb(0x4DE07A)),
			ColorSequenceKeypoint.new(1, Ui.rgb(if tier == "Cosmic" then 0x7B5CFF else 0x4DB8FF)),
		}), Rotation = 45 }, s)
	end
end

function LuckOdds.close()
	local c = card
	card, openArgs = nil, nil
	if c and c.Parent then
		Motion.slideOut(c, "right", function()
			c:Destroy()
		end)
	end
end

local function render()
	if card then
		card:Destroy()
		card = nil
	end
	local st = latest
	if st == nil then
		return
	end
	local c = cfg()
	local root = ensureGui()
	local product = if openArgs then openArgs.product else nil
	local w = if product then 340 else 280
	local rowH = 40
	local rows = LuckModel.rows(st.chances, c.tiers)
	local boostedRows = nil
	if product then
		local econ = Config.Economy and Config.Economy.luck
		local mult = if product == "LuckBoost30" and econ then econ.luckBoostMultiplier elseif product == "VIP" and econ then econ.vipMultiplier else 1
		local boosted = st.boostUntil ~= nil and st.boostUntil > workspace:GetServerTimeNow() and product == "LuckBoost30"
		local l2 = LuckModel.boostedLuck(st.luck, boosted, mult, c.luckCap)
		boostedRows = LuckModel.rows(Luck.tierChances(l2, c), c.tiers)
	end
	local h = 56 + 34 + #rows * (rowH + 6) + 56 + 44 + (if product then 64 else 0)
	local holder, face = Ui.surface({ Name = "OddsCard", Size = UDim2.fromOffset(w, h), AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0), fill = "paper", radius = 18, elevation = 3 }, root)
	card = holder
	-- header: clover + "Odds" + close
	local head = Ui.make("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56) }, face)
	local ic = Ui.icon("stat_luck", 36, nil, head)
	ic.Position = UDim2.fromOffset(12, 10)
	Ui.text({ text = LuckCopy.title, type = "title", ink = true, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -120, 1, 0), Position = UDim2.fromOffset(56, 0) }, head)
	local closeBtn = Ui.button({ Name = "Close", icon = "close", width = 44, height = 44, minSize = 44, variant = "danger",
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), onClick = LuckOdds.close }, head)
	closeBtn.ZIndex = 6
	-- luck line
	local luckRow = Ui.make("Frame", { Name = "Luck", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 56) }, face)
	Ui.text({ text = LuckCopy.luck .. " " .. LuckModel.luckText(st.luck), type = "value", ink = true, align = Enum.TextXAlignment.Left }, luckRow)
	if st.boostUntil and st.boostUntil > workspace:GetServerTimeNow() then
		local t = Ui.text({ text = Format.clock(st.boostUntil - workspace:GetServerTimeNow()), type = "label", ink = "soft",
			align = Enum.TextXAlignment.Right }, luckRow)
		local ci = Ui.icon("clock", 22, nil, luckRow)
		ci.AnchorPoint = Vector2.new(1, 0.5)
		ci.Position = UDim2.new(1, -64, 0.5, 0)
		task.spawn(function()
			while t.Parent and latest and latest.boostUntil > workspace:GetServerTimeNow() do
				t.Text = Format.clock(latest.boostUntil - workspace:GetServerTimeNow())
				task.wait(1)
			end
		end)
	end
	-- tier rows
	local y = 90
	if boostedRows then
		Ui.text({ text = LuckCopy.now, type = "label", ink = "soft", Size = UDim2.fromOffset(90, 20), AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -108, 0, y - 22), align = Enum.TextXAlignment.Right }, face)
		Ui.text({ text = LuckCopy.boosted, type = "label", ink = "soft", Size = UDim2.fromOffset(90, 20), AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, y - 22), align = Enum.TextXAlignment.Right }, face)
	end
	for i, r in rows do
		local row = Ui.make("Frame", { Name = "Row" .. r.tier, BackgroundColor3 = Ui.rgb(P.paperWell), BorderSizePixel = 0,
			Size = UDim2.new(1, -24, 0, rowH), Position = UDim2.fromOffset(12, y) }, face)
		Ui.make("UICorner", { CornerRadius = UDim.new(0, 10) }, row)
		swatch(row, r.tier, r.colour)
		Ui.text({ text = LuckCopy.tiers[r.tier] or r.tier, type = "bodyL", ink = true, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(0.45, 0, 1, 0), Position = UDim2.fromOffset(46, 0) }, row)
		Ui.text({ text = r.percent, type = "value", ink = true, align = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(96, rowH), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, if boostedRows then -96 else -10, 0, 0) }, row)
		if boostedRows then
			Ui.text({ text = boostedRows[i].percent, type = "value", colour = 0x1FA84F, align = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(86, rowH), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0) }, row)
		end
		y += rowH + 6
	end
	-- Luck stand: level and buy
	local standRow = Ui.make("Frame", { Name = "Stand", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, 52), Position = UDim2.fromOffset(12, y + 4) }, face)
	Ui.text({ text = LuckCopy.stand .. " " .. tostring(st.stand) .. "/" .. tostring(st.standMax), type = "bodyL", ink = true,
		align = Enum.TextXAlignment.Left, Size = UDim2.new(0.45, 0, 1, 0) }, standRow)
	local maxed = st.stand >= st.standMax
	local buyBtn = Ui.button({ Name = "BuyStand", icon = if maxed then nil else "coin", label = if maxed then LuckCopy.max else Format.coins(st.standCost),
		width = 150, height = 48, variant = if maxed then "neutral" else "primary", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
		onClick = function()
			if maxed or net == nil then
				return
			end
			local res = net.invoke("BuyLuckStand")
			if type(res) == "table" and res.ok then
				Motion.confetti(standRow.AbsolutePosition + standRow.AbsoluteSize / 2, 24, { 0x4DE07A, 0xFFFFFF, 0xFFE84D }, {})
			elseif card then
				Motion.shake(card :: GuiObject, { amplitude = 6 })
			end
		end }, standRow)
	buyBtn.ZIndex = 5
	y += 60
	if product then
		Ui.button({ Name = "BuyProduct", label = LuckCopy.buy, width = w - 24, height = 52, variant = "premium",
			Position = UDim2.fromOffset(12, y), onClick = function()
				local buy = openArgs and openArgs.buy
				LuckOdds.close()
				if type(buy) == "function" then
					buy()
				end
			end }, face)
		y += 64
	end
	Ui.text({ text = LuckCopy.rounded, type = "label", ink = "faint", wrapped = true, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -24, 0, 40), Position = UDim2.fromOffset(12, y) }, face)
	Motion.slideIn(holder, "right")
end

-- args: nil (plain odds) or { product = ProductId, buy = function } (shop pre-purchase view). A shop product
-- always opens (disclosure before purchase), whatever the unlock.
function LuckOdds.open(args: any?)
	local a = args or {}
	if a.product == nil and a.stand ~= true and not unlocked() then
		return
	end
	openArgs = a
	if latest == nil then
		-- No LuckState yet (first seconds of a session): show the base odds at luck x1, which is what a new
		-- player has, so a purchase is never shown without odds.
		local c = cfg()
		latest = { luck = 1, chances = Luck.tierChances(1, c), stand = 0, standMax = c.stand and c.stand.maxLevel or 0,
			standCost = 0, standPer = 0, boostUntil = 0, upgrades = 0 }
	end
	render()
end

function LuckOdds.state(): any
	return latest
end

function LuckOdds.start(n: any)
	net = n
	n.onEvent("LuckState", function(st: any, open: boolean?)
		if type(st) ~= "table" or type(st.chances) ~= "table" then
			return
		end
		latest = st
		if open == true then
			LuckOdds.open({ stand = true })
		elseif card ~= nil then
			render() -- live odds while open (a boost started or ended, a stand level bought)
		end
	end)
end

return LuckOdds
