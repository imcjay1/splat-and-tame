--!strict
-- HUD chip with the total pet buffs ("Coins +12%  Luck +8%"). Tap opens the Pets panel. Hidden while no pet is
-- equipped or every buff is zero. Roblox runtime; text and placement are BuffModel (Lune-tested).

local ClientState = require(script.Parent.ClientState)
local BuffModel = require(script.Parent.BuffModel)
local Copy = require(script.Parent.Copy)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local BuffChip = {}

local els: any = {}
local lastText = ""
local lastW = 0

function BuffChip.build(parent: Instance, onTap: () -> ())
	local holder, label = Ui.chip({ Name = "BuffChip", text = "", icon = "stat_petpower", iconSize = 18, width = 140, height = BuffModel.CHIP_H, variant = "good", stroke = Theme.stroke.thin, pad = 8 }, parent)
	els.holder, els.label = holder, label
	holder.Visible = false
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, holder)
	hit.Activated:Connect(onTap)
	Motion.press(hit, { face = holder })
	BuffChip.refresh()
	ClientState.onChanged("petBuffs", BuffChip.refresh)
	ClientState.onChanged("pets", BuffChip.refresh)
end

-- Place the chip in its block rect (design px); `rect` nil hides it (no room).
function BuffChip.applyLayout(rect: BuffModel.Rect?)
	if not els.holder then
		return
	end
	els.rect = rect
	if rect then
		els.holder.Size = UDim2.fromOffset(rect.w, rect.h)
		els.holder.Position = UDim2.fromOffset(0, 0)
	end
	lastText = ""
	BuffChip.refresh()
end

function BuffChip.refresh()
	if not els.holder then
		return
	end
	local state = ClientState.get()
	local rect: BuffModel.Rect? = els.rect
	local text: string? = nil
	if state and rect then
		text = BuffModel.text(state.petBuffs, Copy.hud.buffNames, BuffModel.fitCount(rect.w), Copy.hud.buffMore)
	end
	els.holder.Visible = text ~= nil
	if text and text ~= lastText then
		els.label.Text = text
		if lastText ~= "" then
			Motion.punch(els.holder, 0.08)
		end
		lastText = text
	end
end

return BuffChip
