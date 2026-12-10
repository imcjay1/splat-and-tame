--!strict
-- Shared builders for panel contents. Roblox runtime.

local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)

local Kit = {}

local C = Theme.colours

function Kit.clear(content: Instance)
	for _, child in content:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

-- A full-width row with a fixed height inside the content list.
function Kit.row(content: Instance, height: number, order: number?): Frame
	local f = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = order or 0 }, content)
	return f
end

function Kit.card(content: Instance, height: number, fill: number?, order: number?): Frame
	local f = Ui.frame({ Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = Ui.rgb(fill or C.panelLight), LayoutOrder = order or 0 }, content)
	Ui.corner(f, Theme.radius.normal)
	Ui.stroke(f, Theme.stroke.normal, C.ink)
	return f
end

function Kit.label(parent: Instance, text: string, size: number, colour: number?, align: Enum.TextXAlignment?, wrapped: boolean?): TextLabel
	local l = Ui.text({ text = text, size = size, colour = colour or C.text, align = align or Enum.TextXAlignment.Left, wrapped = wrapped, Size = UDim2.fromScale(1, 1) }, parent)
	return l
end

function Kit.bar(parent: Instance, ratio: number, fill: number): Frame
	local bar = Ui.frame({ Size = UDim2.new(1, 0, 0, 14), BackgroundColor3 = Ui.rgb(C.ink) }, parent)
	Ui.pill(bar)
	local f = Ui.frame({ Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = Ui.rgb(fill) }, bar)
	Ui.pill(f)
	return bar
end

-- Primary action button sized for thumbs (api.minTouch).
function Kit.action(parent: Instance, api: any, text: string, enabled: boolean, onClick: () -> (), fill: number?): TextButton
	local b = Ui.button({
		text = text, width = 200, height = api.minTouch, minSize = api.minTouch, size = 22,
		fill = if enabled then (fill or C.button) else 0x4A4670, onClick = function()
			if enabled then
				api.audio.play("uiClick", 0.7)
				onClick()
			else
				api.audio.play("denied", 0.5)
			end
		end,
	}, parent)
	return b
end

return Kit
