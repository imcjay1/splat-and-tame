--!strict
-- Entry script for the stat tree on the client (one entry script per role). Starts the shared state, then the HUD
-- pieces that hang off it: the Skills side button (HudSlots, order 30, locked by feature StatTree), the XP bar and
-- level badge, and the Skill Shrine prompt. The tree screen itself is mounted by the Skills panel.

local Players = game:GetService("Players")

local UI = script.Parent.Parent:WaitForChild("UI")
local HudSlots = require(UI:WaitForChild("HudSlots"))

local TreeController = require(script.Parent.TreeController)
local TreeCopy = require(script.Parent.TreeCopy)
local XpBar = require(script.Parent.XpBar)
local Shrine = require(script.Parent.Shrine)

-- The interface script builds the HUD and hands Motion its layers; wait for it so nothing here draws first.
Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("SplatUI")
TreeController.start()

local slot = HudSlots.register({
	id = "skills", featureId = TreeController.feature, icon = "star", label = TreeCopy.slotLabel, order = 30, variant = "gold",
	onActivated = function()
		TreeController.open(nil)
	end,
	badge = function(): number?
		return if TreeController.featureOpen() then TreeController.pointsLeft() else 0
	end,
})

-- A new point to spend (a level, a rebirth, a summit): the button hops and glows so the player looks at it.
local lastPoints = TreeController.pointsLeft()
TreeController.onChanged(function()
	local now = TreeController.pointsLeft()
	if now > lastPoints and TreeController.featureOpen() then
		slot.pulse(4)
	end
	lastPoints = now
end)

XpBar.start()
Shrine.start()
