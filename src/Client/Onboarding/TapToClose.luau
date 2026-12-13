--!strict
-- Lets an onboarding card close with a tap anywhere around it, and gives it an extra bounce as it lands (Roblox
-- runtime). Notify draws the card and its dim backdrop (PlayerGui.SplatPopups.Root.Backdrop); this module only
-- listens to that backdrop and asks Notify to close the card it marked, so it never closes anyone else's popup.
-- Taps in the first moment after the card lands are ignored: a player who was firing must not dismiss it unread.

local Players = game:GetService("Players")

local UI = script.Parent.Parent:WaitForChild("UI")
local Motion = require(UI:WaitForChild("Motion"))
local Notify = require(UI:WaitForChild("Notify"))

local TapToClose = {}

local GRACE = 0.45
local ATTR = "OnboardingTapClose"

local current: string? = nil
local shownAt = 0.0
local hooked: Instance? = nil
local onTap: (() -> ())? = nil

local function popupRoot(): Instance?
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local gui = pg and pg:FindFirstChild("SplatPopups")
	return gui and gui:FindFirstChild("Root")
end

local function cardFor(id: string): Instance?
	local root = popupRoot()
	if not root then
		return nil
	end
	for _, c in root:GetChildren() do
		if c.Name == "Popup" and c:GetAttribute(ATTR) == id then
			return c
		end
	end
	return nil
end

local function hook()
	local root = popupRoot()
	local backdrop = root and root:FindFirstChild("Backdrop")
	if not backdrop or backdrop == hooked or not backdrop:IsA("GuiButton") then
		return
	end
	hooked = backdrop
	backdrop.Activated:Connect(function()
		local id = current
		if id and os.clock() - shownAt >= GRACE and cardFor(id) then
			current = nil
			local fn = onTap
			onTap = nil
			if fn then
				fn()
			end
			Notify.cancelPopup(id)
		end
	end)
end

-- Call from the popup's onShow: marks the card (the newest "Popup" in the root) and adds the landing bounce.
-- `tapped` runs when a tap around the card closes it (before its onClose), so the caller can tell a player's close
-- from Notify stepping the card aside for a reveal.
function TapToClose.attach(id: string, tapped: (() -> ())?)
	hook()
	local root = popupRoot()
	if not root then
		return
	end
	local newest: Instance? = nil
	for _, c in root:GetChildren() do
		if c.Name == "Popup" and c:IsA("GuiObject") then
			newest = c
		end
	end
	if not newest then
		return
	end
	newest:SetAttribute(ATTR, id)
	current = id
	onTap = tapped
	shownAt = os.clock()
	-- the icon hops in after the card's spring, a beat later: the "premium" second bounce
	local face = newest:FindFirstChildWhichIsA("CanvasGroup") or newest:FindFirstChildWhichIsA("Frame")
	local icon = face and face:FindFirstChild("Icon")
	if icon and icon:IsA("GuiObject") then
		Motion.pop(icon, { peak = 1.35, rotate = 10, delay = 0.12 })
	end
end

return TapToClose
