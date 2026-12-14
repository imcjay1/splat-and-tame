--!strict
-- Pass 9 Settings rows (docs/retention9.md R4, R8): the codes box and the Kaizen Games group card. Self-contained so the
-- Settings panel only calls BoostRows.render once (the devices pass reworks the rest of Settings).
--
-- Codes: type a code, Redeem (or Enter). The server decides everything (RedeemCode); the answer shows on the card's
-- own status line, since toasts wait while a panel is open. Group: hidden while Config.Boosts.group.groupId is 0;
-- "Join" opens Roblox's group join prompt when it can, "Check again" asks the server (CheckGroup) for a fresh look.

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")

local BoostCopy = require(script.Parent.Parent.BoostCopy)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)

local T = Theme7
local INK, INK_SOFT = T.colours.ink, T.colours.inkSoft
local World: any = nil
do
	local ok, m = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World"))
	end)
	if ok then
		World = m
	end
end

local BoostRows = {}

local function iconTile(card: Instance, key: string)
	local _, tile = Ui.surface({ Name = "IconTile", Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(44, 44), fill = "well",
		radius = T.radius.button, elevation = 0, stroke = T.outline.thin, ZIndex = 4 }, card)
	local ic = Ui.icon(key, 32, nil, tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 5
end

local function pct(f: number): number
	return math.floor(f * 100 + 0.5)
end

-- The status line text for a RedeemCode answer.
local function answerText(res: any): (string, number)
	if res and res.ok and type(res.data) == "table" then
		local r = res.data.reward or {}
		if type(r.coins) == "number" then
			return Copy.render(BoostCopy.codesOk.Coins, { coins = Format.coins(r.coins) }), T.accent.green.onLight
		elseif type(r.luckMinutes) == "number" then
			return Copy.render(BoostCopy.codesOk.LuckBoost, { minutes = r.luckMinutes }), T.accent.green.onLight
		end
		return BoostCopy.codesOk.Egg, T.accent.green.onLight
	end
	local code = if res and type(res.code) == "string" then res.code else "NotReady"
	local template = BoostCopy.codesError[code] or BoostCopy.codesError.Invalid
	local seconds = if res and type(res.data) == "table" and type(res.data.seconds) == "number" then res.data.seconds else 60
	return Copy.render(template, { minutes = math.max(1, math.ceil(seconds / 60)) }), T.accent.red.onLight
end

local function codesCard(content: Instance, api: any, items: { GuiObject })
	local btnW = math.min(150, math.floor(api.contentW * 0.32))
	local boxH = api.minTouch
	local height = 12 + 26 + 8 + boxH + 6 + 20 + 10
	local card = Kit.card(content, height, nil, 0)
	table.insert(items, Kit.holder(card))
	iconTile(card, "sparkle")
	local textX = 68
	Blocks7.text(card, { text = BoostCopy.codesTitle, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -(textX + 12), 0, 26), Position = UDim2.fromOffset(textX, 12), ZIndex = 5, fit = true })
	-- the box: a well with a TextBox, 8 px (one token) left of the Redeem button
	local boxW = api.contentW - textX - 12 - btnW - 8 - 8
	local _, well = Ui.surface({ Name = "CodeWell", Position = UDim2.fromOffset(textX, 12 + 26 + 8), Size = UDim2.fromOffset(boxW, boxH),
		fill = "well", radius = T.radius.button, elevation = 0, stroke = T.outline.normal, ZIndex = 4 }, card)
	local box = Instance.new("TextBox")
	box.Name = "CodeBox"
	box.BackgroundTransparency = 1
	box.ClearTextOnFocus = false
	box.Text = ""
	box.PlaceholderText = BoostCopy.codesPlaceholder
	box.PlaceholderColor3 = Ui.rgb(T.colours.inkFaint)
	box.TextColor3 = Ui.rgb(INK)
	box.FontFace = Blocks7.font(T.typeFont("heading"))
	box.TextSize = Kit.type("heading")
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Size = UDim2.new(1, -20, 1, 0)
	box.Position = UDim2.fromOffset(10, 0)
	box.ZIndex = 6
	box.Parent = well
	local status = Blocks7.text(card, { text = BoostCopy.codesBody, token = "label", form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -(textX + 12), 0, 20), Position = UDim2.fromOffset(textX, 12 + 26 + 8 + boxH + 6), ZIndex = 5, fit = true })
	local busy = false
	local function redeem()
		if busy then
			return
		end
		local text = box.Text
		if string.match(text, "^%s*$") then
			status.Text = BoostCopy.codesError.Empty
			status.TextColor3 = Ui.rgb(T.accent.red.onLight)
			return
		end
		busy = true
		local res = api.net.invoke("RedeemCode", string.sub(text, 1, 40))
		busy = false
		local msg, colour = answerText(res)
		status.Text = msg
		status.TextColor3 = Ui.rgb(colour)
		if res and res.ok then
			box.Text = ""
			api.audio.play("reward", 0.7)
		else
			api.audio.play("denied", 0.5)
		end
	end
	box.FocusLost:Connect(function(enter: boolean)
		if enter then
			redeem()
		end
	end)
	local btn = Kit.action(card, api, BoostCopy.codesRedeem, true, redeem, { variant = "blue", width = btnW, height = boxH, size = Kit.type("label"),
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12 + 26 + 8) })
	btn.ZIndex = 8
end

local function groupCard(content: Instance, api: any, items: { GuiObject })
	local g = api.config.Boosts.group
	local player = Players.LocalPlayer
	local attr = if World then World.PlayerAttributes.GroupMember else "GroupMember"
	local member = player:GetAttribute(attr) == true
	local btnW = math.min(170, math.floor(api.contentW * 0.36))
	local height = math.max(92, api.minTouch + 24)
	local card = Kit.card(content, height, nil, 0)
	table.insert(items, Kit.holder(card))
	iconTile(card, "crown")
	local textW = if member then api.contentW - 68 - 12 else api.contentW - 68 - btnW - 24
	Blocks7.text(card, { text = BoostCopy.groupTitle, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(textW, 26), Position = UDim2.fromOffset(68, 10), ZIndex = 5, fit = true })
	local body = Blocks7.text(card, {
		text = Copy.render(if member then BoostCopy.groupMember else BoostCopy.groupBody, { luck = pct(g.luck) }), token = "label", form = api.form,
		colour = INK_SOFT, align = Enum.TextXAlignment.Left, yAlign = Enum.TextYAlignment.Top, wrap = true, fit = true,
		Size = UDim2.fromOffset(textW, height - 48), Position = UDim2.fromOffset(68, 38), ZIndex = 5,
	})
	if member then
		return
	end
	local joinTried = false
	local btn: any
	btn = Kit.action(card, api, BoostCopy.groupJoin, true, function()
		if not joinTried then
			joinTried = true
			-- Roblox's own join prompt; where it is not available the player joins on the group page and taps again
			pcall(function()
				(GroupService :: any):PromptJoinAsync(g.groupId)
			end)
		end
		local res = api.net.invoke("CheckGroup")
		if res and res.ok and type(res.data) == "table" and res.data.member then
			api.refresh() -- redraw as a member (the server sent the pod and the toast)
		else
			body.Text = BoostCopy.groupNotYet
			local label = btn:FindFirstChild("Label", true)
			if label and label:IsA("TextLabel") then
				label.Text = BoostCopy.groupCheck
			end
		end
	end, { variant = "green", width = btnW, height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0) })
	btn.ZIndex = 8
end

-- Adds the pass 9 cards to the Settings list (after the invite card). items: Settings' entrance list.
function BoostRows.render(content: Instance, api: any, items: { GuiObject })
	local cfg = api.config.Boosts
	if type(cfg) ~= "table" then
		return
	end
	codesCard(content, api, items)
	if type(cfg.group) == "table" and type(cfg.group.groupId) == "number" and cfg.group.groupId > 0 then
		groupCard(content, api, items)
	end
end

-- The invite card's extra line: "Each friend in your server adds +10% coins."
function BoostRows.inviteLine(api: any): string
	local cfg = api.config.Boosts
	if type(cfg) ~= "table" then
		return ""
	end
	return Copy.render(BoostCopy.inviteFriendsLine, { coins = pct(cfg.friends.coinsPerFriend) })
end

return BoostRows
