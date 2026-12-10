--!strict
-- Toast system: Notify keys -> Copy.toasts -> rows at the top-centre. Roblox runtime.

local RunService = game:GetService("RunService")

local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local ToastQueue = require(script.Parent.ToastQueue)
local Ui = require(script.Parent.UiKit)
local Audio = require(script.Parent.Audio)
local Deps = require(script.Parent.Deps)

local Toasts = {}

local ROW_H, ROW_GAP = 44, 6
local TONE: { [string]: number } = {
	good = 0x2E9E4F,
	bad = 0xC8374B,
	info = 0x4B4690,
	warn = 0xD98E0B,
}

local queue = ToastQueue.new(3)
local container: Frame
local views: { [number]: { frame: Frame, count: TextLabel, label: TextLabel } } = {}

local function numberFmt(_: string, v: any): string
	if type(v) == "number" then
		return Format.coins(v)
	end
	return tostring(v)
end

local function layoutRows()
	for i, it in queue.items do
		local v = views[it.id]
		if v then
			Ui.tween(v.frame, 0.15, { Position = UDim2.fromOffset(0, (i - 1) * (ROW_H + ROW_GAP)) })
		end
	end
end

-- Creature id for a toast that is about one creature (a tame); the icon is drawn on the left of the row.
local iconFor: { [number]: string } = {}

local function build(item: ToastQueue.Item)
	local frame = Ui.frame({
		Name = "Toast", Size = UDim2.new(1, 0, 0, ROW_H),
		Position = UDim2.fromOffset(0, -ROW_H), BackgroundColor3 = Ui.rgb(TONE[item.tone] or TONE.info),
		BackgroundTransparency = 1,
	}, container)
	Ui.corner(frame, Theme.radius.normal)
	local stroke = Ui.stroke(frame, Theme.stroke.thick, Theme.colours.ink)
	stroke.Transparency = 1
	local icon = Ui.creatureIcon(frame, Deps.Config.Icons, iconFor[item.id], true, { Size = UDim2.fromOffset(ROW_H - 8, ROW_H - 8), Position = UDim2.fromOffset(6, 4), ImageTransparency = 1 })
	iconFor[item.id] = nil
	local textX = if icon then ROW_H + 2 else 10
	local label = Ui.text({ text = item.text, size = 20, Size = UDim2.new(1, -(textX + 46), 1, 0), Position = UDim2.fromOffset(textX, 0), align = Enum.TextXAlignment.Left }, frame)
	label.TextTransparency = 1
	-- long text wraps to two lines and shrinks to fit the row instead of being cut off
	label.TextWrapped = true
	label.TextScaled = true
	Ui.make("UITextSizeConstraint", { MaxTextSize = 20, MinTextSize = 11 }, label)
	local count = Ui.text({ text = "", size = 20, Size = UDim2.fromOffset(44, ROW_H), Position = UDim2.new(1, -48, 0, 0), colour = Theme.colours.coin }, frame)
	views[item.id] = { frame = frame, count = count, label = label }
	Ui.tween(frame, 0.18, { BackgroundTransparency = 0 }, Enum.EasingStyle.Back)
	Ui.tween(stroke, 0.18, { Transparency = 0 })
	Ui.tween(label, 0.18, { TextTransparency = 0 })
	if icon then
		Ui.tween(icon, 0.18, { ImageTransparency = 0 })
	end
end

local function remove(item: ToastQueue.Item)
	local v = views[item.id]
	views[item.id] = nil
	if not v then
		return
	end
	Ui.tween(v.frame, 0.2, { BackgroundTransparency = 1, Position = v.frame.Position - UDim2.fromOffset(0, 10) })
	for _, d in v.frame:GetDescendants() do
		if d:IsA("TextLabel") then
			Ui.tween(d, 0.2, { TextTransparency = 1 })
		elseif d:IsA("ImageLabel") then
			Ui.tween(d, 0.2, { ImageTransparency = 1 })
		elseif d:IsA("UIStroke") then
			Ui.tween(d, 0.2, { Transparency = 1 })
		end
	end
	task.delay(0.25, function()
		v.frame:Destroy()
	end)
end

function Toasts.showText(key: string, text: string, tone: string, seconds: number?, creatureId: string?)
	local item, isNew = ToastQueue.push(queue, key, text, tone, os.clock(), seconds)
	if isNew then
		if creatureId then
			iconFor[item.id] = creatureId
		end
		-- the queue may have dropped its oldest row
		for id, v in views do
			local alive = false
			for _, it in queue.items do
				if it.id == id then
					alive = true
					break
				end
			end
			if not alive then
				views[id] = nil
				v.frame:Destroy()
			end
		end
		build(item)
		Audio.play(if tone == "bad" then "denied" else "toast", 0.6)
	else
		local v = views[item.id]
		if v then
			v.count.Text = "x" .. item.count
			Ui.tween(v.frame, 0.08, { Size = UDim2.new(1, 6, 0, ROW_H + 4) }).Completed:Once(function()
				Ui.tween(v.frame, 0.12, { Size = UDim2.new(1, 0, 0, ROW_H) })
			end)
		end
	end
	layoutRows()
end

-- Notify remote entry point: unknown keys are dropped, never shown raw.
function Toasts.show(key: string, params: { [string]: any }?)
	local entry = Copy.toast(key)
	if not entry then
		warn("Toasts: no copy for Notify key '" .. tostring(key) .. "'")
		return
	end
	local creatureId = if params and type(params.creatureId) == "string" then params.creatureId else nil
	Toasts.showText(key, Copy.render(entry.text, params, numberFmt), entry.tone, entry.seconds, creatureId)
end

-- Result code of a failed C2S Function -> toast.
function Toasts.showCode(code: string)
	local key = (Copy.codeToKey :: any)[code]
	if key then
		Toasts.show(key)
	end
end

function Toasts.applyLayout(rect: { x: number, y: number, w: number, h: number }, rows: number)
	container.Position = UDim2.fromOffset(rect.x, rect.y)
	container.Size = UDim2.fromOffset(rect.w, rect.h)
	ToastQueue.setMax(queue, rows)
	layoutRows()
end

function Toasts.init(root: Instance)
	container = Ui.make("Frame", { Name = "Toasts", BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 144), ZIndex = 5 }, root)
	RunService.Heartbeat:Connect(function()
		local gone = ToastQueue.update(queue, os.clock())
		for _, it in gone do
			remove(it)
		end
		if #gone > 0 then
			layoutRows()
		end
	end)
end

return Toasts
