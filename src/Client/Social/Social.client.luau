--!strict
-- Entry script for the pass 9 social features on the client: registers the Achievements and Player Card panels,
-- the Awards tile on the HUD (its badge is the number of rewards waiting), the completion toast, and the
-- "Player card" prompt on other players. Nameplates and the hub boards are drawn by the server.

local Players = game:GetService("Players")

local UI = script.Parent.Parent:WaitForChild("UI")
local ClientState = require(UI:WaitForChild("ClientState"))
local Deps = require(UI:WaitForChild("Deps"))
local HudSlots = require(UI:WaitForChild("HudSlots"))
local PromptUi = require(UI:WaitForChild("PromptUi"))
local Toasts = require(UI:WaitForChild("Toasts"))
local RewardCard = require(UI:WaitForChild("RewardCard"))
local UiCopy = require(UI:WaitForChild("Copy"))

local AchievementsPanel = require(script.Parent.AchievementsPanel)
local ProfilePanel = require(script.Parent.ProfilePanel)
local Copy = require(script.Parent.SocialCopy)

local player = Players.LocalPlayer
player:WaitForChild("PlayerGui"):WaitForChild("SplatUI") -- the interface script builds the HUD first
ClientState.waitForReady()

-- The panel host is required late: it pulls in the whole interface, which must finish starting first.
local Panels: any = require(UI:WaitForChild("Panels"))
Panels.register("achievements", AchievementsPanel.module)
Panels.register("profile", ProfilePanel.module)

local sessionStart = os.clock()
local function minutes(): number
	return math.floor((os.clock() - sessionStart) / 60)
end

local function ready(): number
	local s = ClientState.get()
	return if s then AchievementsPanel.ready(s) else 0
end

------------------------------------------------------------------------ the Awards tile
local slot = HudSlots.register({
	id = "achievements", icon = "medal", label = Copy.panel.slot, order = 76, variant = "gold", group = "utility",
	onActivated = function()
		Deps.Net.send("ClientEvent", "AchievementsOpened", string.format("%d|hud", ready()))
		Panels.open("achievements")
	end,
	badge = function(): number?
		return ready()
	end,
})

------------------------------------------------------------------------ completion toast
-- The first one of a session says where to claim; after that the tile's badge is enough.
local toldWhere = false
Deps.Net.onEvent("AchievementDone", function(id: any)
	local words = if type(id) == "string" then Copy.achievements[id] else nil
	if not words then
		return
	end
	toldWhere = true
	-- 16 Dec reward bundling: one reward item (a chip in Compact mode, a row when it batches with other rewards)
	RewardCard.submit({ id = "ach:" .. id, kind = "achievement", icon = "medal", title = words.name, line = UiCopy.rewards.achievementLine })
	slot.pulse(3)
end)

------------------------------------------------------------------------ player cards
-- A prompt on every other player: walk up, press, see their card. (ProximityPrompt works on touch, keyboard and
-- gamepad, and never competes with the blaster for a tap.)
local function attach(other: Player)
	if other == player then
		return
	end
	local function onCharacter(character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if not root or root:FindFirstChild("PlayerCardPrompt") then
			return
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PlayerCardPrompt"
		prompt.ActionText = Copy.card.prompt.action
		prompt.ObjectText = Copy.card.prompt.object
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
		prompt.Parent = root
		PromptUi.style(prompt, "PlayerCard")
		prompt.Triggered:Connect(function()
			Deps.Net.send("ClientEvent", "ProfileViewed", string.format("%d|prompt", minutes()))
			Panels.open("profile", { userId = other.UserId, source = "prompt" })
		end)
	end
	other.CharacterAdded:Connect(onCharacter)
	if other.Character then
		task.spawn(onCharacter, other.Character)
	end
end
Players.PlayerAdded:Connect(attach)
for _, p in Players:GetPlayers() do
	attach(p)
end
