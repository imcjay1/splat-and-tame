--!strict
-- Floating paint-drop numbers over hit creatures (pass 4): white for a hit, big gold for a crit, a soft
-- word for a dodge. Pooled BillboardGuis on attachments of one hidden anchor part; capped by
-- Config.Combat.feedback.maxNumbers (halved in low effects). Reduced motion keeps them still.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Combat")) :: any
local FeelMath = require(script.Parent.FeelMath)
local FxSettings = require(script.Parent.FxSettings)
local JuiceMath = require(script.Parent.JuiceMath)
local NumberMerge = require(script.Parent.NumberMerge)

local HitNumbers = {}

local FB = Combat.feedback
local WHITE = Color3.new(1, 1, 1)
local CRIT = Color3.fromRGB(255, 196, 40)
local SOFT = Color3.fromRGB(190, 220, 255)
local INK = Color3.fromRGB(25, 22, 40)

type Item = {
	gui: BillboardGui,
	label: TextLabel,
	att: Attachment,
	t0: number,
	base: Vector3,
	crit: boolean,
	size: number,
	life: number,
	slotId: number, -- big1: the merge slot this number shows (0 = none)
}

local anchor: Part? = nil
local live: { Item } = {}
local pool: { Item } = {}
local rng = Random.new()
local started = false

local function getAnchor(): Part
	if anchor and anchor.Parent then
		return anchor
	end
	local p = Instance.new("Part")
	p.Name = "HitNumberAnchor"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.1
	p.CFrame = CFrame.new()
	p.Parent = Workspace:FindFirstChild("BlasterEffects") or Workspace
	anchor = p
	return p
end

local function make(): Item
	local att = Instance.new("Attachment")
	att.Parent = getAnchor()
	local gui = Instance.new("BillboardGui")
	gui.Name = "HitNumber"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(120, 48)
	gui.Adornee = att
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.TextStrokeColor3 = INK
	label.TextStrokeTransparency = 0.1
	label.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return { gui = gui, label = label, att = att, t0 = 0, base = Vector3.zero, crit = false, size = 28, life = 0.7, slotId = 0 }
end

-- Pass 9: phones keep fewer numbers alive (maxNumbersPhone); low effects halves either cap.
local function cap(): number
	return JuiceMath.numberCap(FxSettings.form(), FxSettings.low(), FB)
end

local function acquire(): Item
	if #live >= cap() then
		local oldest = table.remove(live, 1) :: Item
		return oldest
	end
	local it = table.remove(pool) or make()
	if it.att.Parent ~= getAnchor() then
		it.att.Parent = getAnchor()
	end
	return it
end

local merge = NumberMerge.new()

local function show(pos: Vector3, text: string, colour: Color3, size: number, crit: boolean): Item
	local it = acquire()
	it.slotId = 0
	it.base = pos + Vector3.new(FeelMath.numberJitter(rng:NextNumber(), 0.8), 0.6, FeelMath.numberJitter(rng:NextNumber(), 0.8))
	it.att.WorldPosition = it.base
	it.t0 = os.clock()
	it.crit = crit
	it.size = size
	it.life = if crit then FB.numberSeconds * 1.2 else FB.numberSeconds
	it.label.Text = text
	it.label.TextColor3 = colour
	it.label.TextTransparency = 0
	it.label.TextStrokeTransparency = 0.1
	it.gui.Size = UDim2.fromOffset(size * 3.2, size)
	it.gui.Enabled = true
	table.insert(live, it)
	return it
end

-- drops: the paint drops the server reported. crit: gold and bigger. small: pet hits (smaller, softer).
-- key (big1): the creature; hits on it within NumberMerge.WINDOW add into one number instead of stacking.
function HitNumbers.damage(pos: Vector3, drops: number, crit: boolean, small: boolean?, key: any?)
	local amount = math.max(1, math.floor(drops))
	if key ~= nil then
		local now = os.clock()
		local slot, fresh = NumberMerge.offer(merge, key, now, amount, crit)
		NumberMerge.prune(merge, now)
		if not fresh then
			for _, it in live do
				if it.slotId == slot.id then
					it.label.Text = tostring(slot.total)
					if slot.crit and not it.crit then
						it.crit, it.size, it.life = true, 40, FB.numberSeconds * 1.2
						it.label.TextColor3 = CRIT
					end
					it.t0 = now -- pop again and hold: the number grows in place
					return
				end
			end
		end
		local c = slot.crit
		local it = show(pos, tostring(slot.total), if c then CRIT elseif small then SOFT else WHITE, if c then 40 elseif small then 20 else 28, c)
		it.slotId = slot.id
		return
	end
	local size = if crit then 40 elseif small then 20 else 28
	show(pos, tostring(amount), if crit then CRIT elseif small then SOFT else WHITE, size, crit)
end

function HitNumbers.word(pos: Vector3, text: string)
	show(pos, text, SOFT, 24, false)
end

local function step()
	local now = os.clock()
	local still = FxSettings.reduced()
	local i = 1
	while i <= #live do
		local it = live[i]
		local t = now - it.t0
		if t >= it.life then
			it.gui.Enabled = false
			table.remove(live, i)
			table.insert(pool, it)
		else
			local rise, scale, fade = FeelMath.numberAt(t, it.life, it.crit)
			if not still then
				it.att.WorldPosition = it.base + Vector3.new(0, rise * FB.numberRiseStuds, 0)
				it.gui.Size = UDim2.fromOffset(it.size * 3.2 * scale, it.size * scale)
			end
			it.label.TextTransparency = fade
			it.label.TextStrokeTransparency = 0.1 + fade * 0.9
			i += 1
		end
	end
end

function HitNumbers.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
end

return HitNumbers
