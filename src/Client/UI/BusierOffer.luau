--!strict
-- Pass 10: "Join a busier island?" The server (Social/AloneService) sends BusierOffer once a player has been alone a
-- while and a busier server exists. One small dismissible card through Present at LOW priority (it never shows over a
-- cinematic, a reveal or an open panel). Join and Stay answer with BusierReply; the card also leaves by itself, and a
-- second player arriving takes it away (answer "Gone": nothing counts). Roblox runtime.

local Players = game:GetService("Players")

local Audio = require(script.Parent.Audio)
local Blocks7 = require(script.Parent.Blocks7)
local Copy = require(script.Parent.Copy)
local Cursor = require(script.Parent.Cursor)
local Deps = require(script.Parent.Deps)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local Theme7 = require(script.Parent.Theme7)

local BusierOffer = {}

local T = Theme7
local card: Frame
local presentDone: (() -> ())? = nil
local open = false
local nonce = 0

local function reply(choice: string)
	Deps.Net.send("BusierReply", choice)
end

-- Closes the card. `choice` is sent unless nil (the card left because the player answered elsewhere).
local function hide(choice: string?)
	if not open then
		return
	end
	open = false
	nonce += 1
	Motion.cancelAll(card)
	card.Visible = false
	Cursor.release("busier")
	if choice then
		reply(choice)
	end
	local done = presentDone
	presentDone = nil
	if done then
		done()
	end
end

function BusierOffer.applyLayout(info: any)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromOffset(math.floor(info.viewW / 2), math.floor(info.viewH / 2))
	card.Size = UDim2.fromOffset(math.min(320, info.viewW * 0.6), 128 + math.max(0, info.minTouch - 44))
end

function BusierOffer.show(players: number)
	local cfg = Deps.Config.Alone
	Present.enqueue({
		id = "busier", priority = Present.priority.low, ttl = 30, maxSeconds = cfg.offer.answerSeconds + 5,
		show = function(done: () -> ())
			if #Players:GetPlayers() > 1 then
				reply("Gone") -- someone joined while it waited: no need
				done()
				return
			end
			presentDone = done
			open = true
			card.Visible = true
			Cursor.hold("busier")
			Motion.pop(card, { peak = 1.06 })
			Audio.play("uiOpen", 0.7)
			local mine = nonce
			task.delay(cfg.offer.answerSeconds, function()
				if open and nonce == mine then
					hide("Gone")
				end
			end)
			local _ = players
		end,
		hide = function()
			hide("Gone")
		end,
		onDropped = function()
			reply("Gone")
		end,
	})
end

-- A second player arrived: the offer is moot.
function BusierOffer.cancelIfCrowded()
	if open and #Players:GetPlayers() > 1 then
		hide("Gone")
	end
end

function BusierOffer.init(root: Instance)
	local holder, f = Blocks7.block(root, {
		radius = T.component.shopCard.radius, outline = T.component.shopCard.outline, edge = T.component.shopCard.edge,
		Size = UDim2.fromOffset(320, 128), ZIndex = 6, Name = "BusierOffer", bevel = false,
	})
	holder.Visible = false
	card = holder
	Blocks7.text(f, { text = Copy.busier.title, token = "heading", align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -24, 0, 28),
		Position = UDim2.fromOffset(12, 10), ZIndex = 7, fit = true })
	Blocks7.text(f, { text = Copy.busier.body, token = "label", colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 40), ZIndex = 7, fit = true })
	local btnH = T.pick(T.component.button.height.small, nil) + 4
	Blocks7.button(f, { variant = "primary", text = Copy.busier.join, token = "button", Size = UDim2.new(0.5, -14, 0, btnH),
		Position = UDim2.new(0, 10, 1, -10), AnchorPoint = Vector2.new(0, 1), ZIndex = 7, audio = Audio,
		onClick = function()
			hide("Join")
		end })
	local stay = Blocks7.button(f, { variant = "quiet", text = Copy.busier.stay, token = "label", Size = UDim2.new(0.5, -14, 0, btnH),
		Position = UDim2.new(1, -10, 1, -10), AnchorPoint = Vector2.new(1, 1), ZIndex = 7, audio = Audio,
		onClick = function()
			hide("Stay")
		end })
	stay.Name = "Stay"
	Players.PlayerAdded:Connect(function()
		BusierOffer.cancelIfCrowded()
	end)
end

return BusierOffer
