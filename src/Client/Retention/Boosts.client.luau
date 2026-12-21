--!strict
-- Pass 9 one-time boost moments on the client (docs/retention9.md R2, R4). Roblox runtime; the rules that decide
-- are Shared/Logic/Boosts, and the server saves that each moment was shown (BoostSeen), so no device repeats it.
--
-- Favourite prompt (R4): once per account, after the first gate opens this session (highestStage reaches
-- Config.Boosts.favourite.afterStage), a few seconds after the gate moment has left the screen. It goes through Present
-- (one centre moment at a time, never during a reveal). Nothing is granted for favouriting (Roblox rules).
--
-- Friends tip (R2): once per account, after the tutorial, a few minutes into a session with no friend in the server,
-- the coach line "Play with friends for bonus coins" for a few seconds. A player whose friend is already here met the
-- feature through its toast, so the tip is marked seen without showing.

local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent
local UI = Client:WaitForChild("UI")
local AloneHints = require(UI:WaitForChild("AloneHints"))
local BoostCopy = require(UI:WaitForChild("BoostCopy"))
local ClientState = require(UI:WaitForChild("ClientState"))
local Deps = require(UI:WaitForChild("Deps"))
local Present = require(UI:WaitForChild("Present"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Boosts")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local Net = Deps.Net
local player = Players.LocalPlayer
local cfg = Config.Boosts

-- Onboarding's state and coach, optional so this never breaks without them.
local function optional(folder: string, name: string): any
	local f = Client:FindFirstChild(folder)
	local mod = f and f:WaitForChild(name, 10)
	if not mod then
		return nil
	end
	local ok, m = pcall(require, mod)
	return if ok then m else nil
end
local OnboardingState = optional("Onboarding", "OnboardingState")
local Coach = optional("Onboarding", "Coach")

local function bonuses(): any
	local s = ClientState.get()
	return if s and type(s.bonuses) == "table" then s.bonuses else nil
end

-- Waits until the centre has been free for `quiet` seconds in a row (no reveal, card or gate moment).
local function waitQuiet(quiet: number)
	local freeSince = os.clock()
	while true do
		task.wait(0.5)
		if Present.isBusy() then
			freeSince = os.clock()
		elseif os.clock() - freeSince >= quiet then
			return
		end
	end
end

------------------------------------------------------------------------ favourite prompt
local favouriteQueued = false
local function favourite()
	if favouriteQueued then
		return
	end
	favouriteQueued = true
	task.spawn(function()
		waitQuiet(cfg.favourite.delaySeconds)
		local b = bonuses()
		if not b or b.favouriteAsked then
			return
		end
		Present.enqueue({
			id = "boosts:favourite",
			priority = Present.priority.low,
			ttl = 120,
			-- pass 11 QA2: Roblox draws this prompt, not us (Studio draws nothing at all): it never hides the HUD and
			-- frees the queue after RELEASE_SECONDS even if the player has not answered; the answer is still recorded.
			external = true,
			maxSeconds = 20,
			show = function(done: () -> ())
				local finished = false
				local released = false
				local function release()
					if not released then
						released = true
						done()
					end
				end
				local function finish(accepted: boolean)
					if finished then
						return
					end
					finished = true
					Net.send("BoostSeen", "Favourite", accepted)
					release()
				end
				local conn: RBXScriptConnection? = nil
				conn = AvatarEditorService.PromptSetFavoriteCompleted:Connect(function(result: Enum.AvatarPromptResult)
					if conn then
						conn:Disconnect()
					end
					finish(result == Enum.AvatarPromptResult.Success)
				end)
				-- the place id as an Asset is how an experience is favourited (verify in Studio: Studio may not show it)
				local ok = pcall(function()
					AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
				end)
				if not ok then
					if conn then
						conn:Disconnect()
					end
					finished = true -- not marked as asked: it could not be shown
					warn("Boosts: the favourite prompt could not be shown")
					release()
					return
				end
				task.delay(15, release)
				task.delay(80, function()
					finish(false)
				end)
			end,
		})
	end)
end

------------------------------------------------------------------------ friends tip
local TIP_AFTER_SECONDS = 4 * 60
local TIP_SECONDS = 7
local function friendsTip()
	task.wait(TIP_AFTER_SECONDS)
	while OnboardingState and OnboardingState.isActive() do
		task.wait(10)
	end
	local b = bonuses()
	if not b or b.friendsTipSeen then
		return
	end
	if (player:GetAttribute(World.PlayerAttributes.FriendsHere) or 0) > 0 then
		Net.send("BoostSeen", "FriendsTip", nil) -- met through the "friend is here" toast already
		return
	end
	if not Coach then
		return
	end
	AloneHints.waitVisible() -- pass 10: "play with friends" needs someone here; it waits until a second player joins
	waitQuiet(3)
	Coach.set(BoostCopy.friendsTip, "heart")
	Net.send("BoostSeen", "FriendsTip", nil)
	task.wait(TIP_SECONDS)
	if not (OnboardingState and OnboardingState.isActive()) then
		Coach.set(nil)
	end
end

------------------------------------------------------------------------ start
task.spawn(function()
	ClientState.waitForReady()
	local s = ClientState.get()
	local startStage = if s then s.highestStage or 1 else 1
	local b = bonuses()
	if b and not b.favouriteAsked then
		ClientState.onChanged("highestStage", function()
			local now = ClientState.get()
			local hs = if now then now.highestStage else nil
			-- a gate opened this session and the first gate is behind the player
			if type(hs) == "number" and hs > startStage and Logic.favouriteDue((bonuses() or {}).favouriteAsked == true, hs, cfg.favourite) then
				favourite()
			end
		end)
	end
	if b and not b.friendsTipSeen then
		task.spawn(friendsTip)
	end
end)
