--!strict
-- The gold VIP name and tag in chat, for everybody whose player carries the VIP attribute (Server/Commerce/VipLook).
-- TextChatService has one OnIncomingMessage callback; this is the only script that sets it.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local StoreCopy = require(script.Parent.StoreCopy)
local Deps = require(script.Parent.Parent.Deps)

local VipTag = {}

function VipTag.init()
	local colour = string.format("#%06X", Deps.Config.Store.vip.paint)
	TextChatService.OnIncomingMessage = function(message: TextChatMessage): TextChatMessageProperties?
		local source = message.TextSource
		local player = if source ~= nil then Players:GetPlayerByUserId(source.UserId) else nil
		if player == nil or player:GetAttribute(Deps.World.PlayerAttributes.VIP) ~= true then
			return nil
		end
		local props = Instance.new("TextChatMessageProperties")
		props.PrefixText = string.format('<font color="%s">%s %s</font>', colour, StoreCopy.ui.tag, message.PrefixText)
		return props
	end
end

return VipTag
