--!strict
-- Server announcement banners (RareTame, SkyTakeover, PaintStorm) and any one-off banner text.
-- Banners about the local player's own Secret wait until their cinematic has finished so the sky tint
-- never spoils the reveal. Roblox runtime; wording comes from AnnounceModel + Copy.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local AnnounceModel = require(script.Parent.AnnounceModel)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local CreatureIcon = require(script.Parent.CreatureIcon)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Sky = require(script.Parent.Sky)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local Banners = {}

local Config = Deps.Config
local localPlayer = Players.LocalPlayer

local frame: Frame
local icon: ImageLabel
local label: TextLabel
local accent: Frame
local current: { priority: number, until_: number }? = nil
local pending: { { text: string, colour: number, seconds: number, priority: number, sky: any?, waitForCinematic: boolean, creatureId: string? } } = {}
local isCinematicBusy: () -> boolean = function()
	return false
end

function Banners.setCinematicProbe(fn: () -> boolean)
	isCinematicBusy = fn
end

local function lowEffects(): boolean
	local s = ClientState.get()
	return s ~= nil and s.settings ~= nil and s.settings.lowEffects == true
end

local function display(b: { text: string, colour: number, seconds: number, priority: number, sky: any?, creatureId: string? })
	label.Text = b.text
	-- creature icon on the left; with no icon (unknown id) the text keeps its normal position
	local icon_ = CreatureIcon.iconFor(Config.Icons, b.creatureId, true)
	icon.Visible = icon_ ~= nil
	if icon_ then
		icon.Image = icon_.image
	end
	label.Position = UDim2.fromOffset(if icon_ then 80 else 26, 4)
	label.Size = UDim2.new(1, if icon_ then -94 else -40, 1, -8)
	accent.BackgroundColor3 = Ui.rgb(b.colour)
	label.TextColor3 = Ui.rgb(Theme.colours.white)
	frame.Visible = true
	frame.Position = UDim2.new(0.5, 0, 1, 40)
	Ui.tween(frame, 0.3, { Position = UDim2.new(0.5, 0, 1, -frame:GetAttribute("BottomMargin")) }, Enum.EasingStyle.Back)
	current = { priority = b.priority, until_ = os.clock() + b.seconds }
	Audio.play("bannerRare", 0.8)
	if b.sky then
		Sky.pulse(b.sky.palette, b.sky.duration, lowEffects())
	end
end

local function hide()
	Ui.tween(frame, 0.25, { Position = UDim2.new(0.5, 0, 1, 40) }).Completed:Once(function()
		if current == nil then
			frame.Visible = false
		end
	end)
	current = nil
end

-- Anything shown here is queued by priority; a higher priority replaces the one showing.
function Banners.showText(text: string, colour: number, seconds: number, priority: number?, sky: any?, waitForCinematic: boolean?, creatureId: string?)
	table.insert(pending, { text = text, colour = colour, seconds = seconds, priority = priority or 1, sky = sky, waitForCinematic = waitForCinematic == true, creatureId = creatureId })
	table.sort(pending, function(a, b)
		return a.priority > b.priority
	end)
end

function Banners.announce(kind: string, data: any)
	if type(data) == "table" then
		data.now = ClientState.serverNow()
	end
	local ctx: AnnounceModel.Ctx = {
		selfUserId = localPlayer.UserId,
		copy = Copy,
		format = Format,
		creatureName = function(id: string): string?
			local c = Config.CreatureById[id]
			return if c then c.displayName else nil
		end,
		rarityName = function(id: string): string?
			local r = Config.RarityById[id]
			return if r then r.displayName else nil
		end,
		-- the readable tier colour, not Config's base: Secret's base is near black and vanished on the banner
		rarityColour = function(id: string): number?
			return if Config.RarityById[id] then Theme.rarityText(id) else nil
		end,
		finishName = function(id: string): string?
			local f = Config.FinishById[id]
			return if f then f.displayName else nil
		end,
		nameFor = function(userId: number): string?
			local p = Players:GetPlayerByUserId(userId)
			return if p then p.DisplayName else nil
		end,
	}
	local b = AnnounceModel.build(kind, data, ctx)
	if b then
		local own = type(data) == "table" and data.userId == localPlayer.UserId
		Banners.showText(b.text, b.colour, b.seconds, b.priority, b.sky, own and b.sky ~= nil, b.creatureId)
	end
end

function Banners.applyLayout(info: any)
	frame:SetAttribute("BottomMargin", info.margin.bottom + 4)
	frame.Size = UDim2.fromOffset(math.min(560, info.viewW - info.margin.left - info.margin.right), 64)
	if current then
		frame.Position = UDim2.new(0.5, 0, 1, -(info.margin.bottom + 4))
	end
end

function Banners.init(root: Instance)
	frame = Ui.frame({
		Name = "Banner", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 40),
		Size = UDim2.fromOffset(520, 64), BackgroundColor3 = Ui.rgb(Theme.colours.ink), Visible = false, ZIndex = 8,
	}, root)
	frame:SetAttribute("BottomMargin", 12)
	Ui.corner(frame, Theme.radius.normal)
	Ui.stroke(frame, Theme.stroke.thick, Theme.colours.white, 0.6)
	accent = Ui.frame({ Name = "Accent", Size = UDim2.new(0, 10, 1, -12), Position = UDim2.fromOffset(8, 6), BackgroundColor3 = Ui.rgb(0xFFB31A), ZIndex = 9 }, frame)
	Ui.pill(accent)
	icon = Ui.make("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(52, 52), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 22, 0.5, 0), ScaleType = Enum.ScaleType.Fit, Visible = false, ZIndex = 9 }, frame)
	label = Ui.text({ text = "", size = 21, wrapped = true, Size = UDim2.new(1, -40, 1, -8), Position = UDim2.fromOffset(26, 4), ZIndex = 9 }, frame)
	Ui.make("UITextSizeConstraint", { MaxTextSize = 22, MinTextSize = 12 }, label)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if current and now >= current.until_ then
			hide()
		end
		local top = pending[1]
		if top and (current == nil or top.priority > current.priority) then
			if top.waitForCinematic and isCinematicBusy() then
				-- look for the first banner that may show now
				local idx
				for i, b in pending do
					if not b.waitForCinematic then
						idx = i
						break
					end
				end
				if idx and (current == nil or pending[idx].priority > current.priority) then
					display(table.remove(pending, idx) :: any)
				end
			else
				display(table.remove(pending, 1) :: any)
			end
		end
	end)
end

return Banners
