--!strict
-- "Invite friends": opens Roblox's own invite prompt (SocialService:PromptGameInvite). The reward is granted by the
-- server when an invited friend joins; this module only asks and reports whether the prompt can be shown. Roblox runtime.

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local InviteModel = require(script.Parent.InviteModel)

local Invite = {}

local player = Players.LocalPlayer
local canCache: boolean? = nil
local checkedAt = 0

-- Whether the prompt can be shown for this player right now (age, privacy and region settings can say no). Cached 60 s.
function Invite.canSend(): boolean
	if canCache ~= nil and os.clock() - checkedAt < 60 then
		return canCache
	end
	local ok, res = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	canCache = ok and res == true
	checkedAt = os.clock()
	return canCache
end

-- Shows the prompt. Returns true when it was asked for (false: not available).
function Invite.prompt(message: string): boolean
	if not Invite.canSend() then
		return false
	end
	local ok = pcall(function()
		local options = Instance.new("ExperienceInviteOptions")
		options.PromptMessage = message
		options.LaunchData = InviteModel.launchData(player.UserId)
		SocialService:PromptGameInvite(player, options)
	end)
	return ok
end

return Invite
