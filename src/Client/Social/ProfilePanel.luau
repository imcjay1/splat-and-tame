--!strict
-- The player card (pass 9, retention9 R10's card): tap another player (or open your own from Achievements) to see
-- their title, rebirths, level, Index share, tames and best pets. On your own card you choose the title you wear.
-- The server builds the card (GetProfile) from the live save of a player in this server; nothing private is sent.

local Players = game:GetService("Players")

local UI = script.Parent.Parent:WaitForChild("UI")
local Blocks7 = require(UI:WaitForChild("Blocks7"))
local Deps = require(UI:WaitForChild("Deps"))
local Format = require(UI:WaitForChild("Format"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))
local Kit = require(UI:WaitForChild("Panels"):WaitForChild("Kit"))

local Copy = require(script.Parent.SocialCopy)

local T: any = Theme7
local A: any = Deps.Config.Achievements
local C = Copy.card

local ProfilePanel = {}

local titleById: { [string]: any } = {}
for _, t in A.titles do
	titleById[t.id] = t
end

-- A title as an ink plate with the name in its rarity's on-dark tone.
local function titlePlate(parent: Instance, titleId: string, form: string, size: UDim2, pos: UDim2): Frame
	local title = titleById[titleId]
	local plate: Frame = Ui.make("Frame", { Name = "Title", BorderSizePixel = 0, BackgroundColor3 = Blocks7.rgb(if title then T.colours.plate else T.colours.paperWell), Size = size, Position = pos, ZIndex = 6, Active = false }, parent)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, T.radius.chip) }, plate)
	local rar = if title then (T.rarity[title.rarity] or T.rarity.Common) else nil
	Blocks7.text(plate, {
		text = if title then title.name else C.noTitle, token = "label", form = form, colour = if rar then rar.onDark else T.colours.inkSoft, fit = true,
		Size = UDim2.new(1, -16, 1, -4), Position = UDim2.fromOffset(8, 2), ZIndex = 7,
	})
	return plate
end

local function statTile(parent: Instance, form: string, label: string, value: string, order: number)
	local tile = Blocks7.well(parent, { Name = "Stat", Size = UDim2.new(0, 0, 1, 0), ZIndex = 5, LayoutOrder = order, radius = T.radius.button })
	Blocks7.text(tile, { text = value, token = "value", form = form, fit = true, Size = UDim2.new(1, -8, 0.55, 0), Position = UDim2.fromOffset(4, 2), ZIndex = 6 })
	Blocks7.text(tile, { text = label, token = "label", form = form, colour = T.colours.inkSoft, fit = true, Size = UDim2.new(1, -8, 0.4, -2), Position = UDim2.new(0, 4, 0.58, 0), ZIndex = 6 })
	return tile
end

local function build(content: Instance, api: any, card: any, mine: boolean)
	local form: string = api.form or "desktop"
	local w: number = api.contentW
	local pad = T.pick({ 10, 12, 14 }, form)

	-- who: avatar, name, the title they wear
	local headH = T.pick({ 72, 88, 96 }, form)
	local head = Kit.card(content, headH, "card", 1)
	local av = headH - 5 - 2 * pad
	local avatar: ImageLabel = Ui.make("ImageLabel", {
		Name = "Avatar", BackgroundColor3 = Blocks7.rgb(T.colours.paperWell), BorderSizePixel = 0, Position = UDim2.fromOffset(pad, pad), Size = UDim2.fromOffset(av, av), ZIndex = 6,
		Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", card.userId), ScaleType = Enum.ScaleType.Fit,
	}, head)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, T.radius.button) }, avatar)
	Blocks7.stroke(avatar, T.outline.thin)
	local textX = pad + av + 12
	local textW = w - textX - pad
	Blocks7.text(head, { Name = "Name", text = tostring(card.name), token = "heading", form = form, align = Enum.TextXAlignment.Left, fit = true, Size = UDim2.fromOffset(textW, math.floor(av * 0.5)), Position = UDim2.fromOffset(textX, pad), ZIndex = 6 })
	local plateH = math.min(math.floor(av * 0.42), 30)
	local headTitle = titlePlate(head, card.title or "", form, UDim2.fromOffset(math.min(textW, 220), plateH), UDim2.fromOffset(textX, pad + av - plateH))

	-- the numbers: one row of equal tiles
	local statH = T.pick({ 52, 60, 64 }, form)
	local stats = Kit.row(content, statH, 2)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 8 + 2 * T.component.well.outline) -- 8 px between the wells' drawn edges
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = stats
	local values = {
		{ C.rebirths, tostring(card.rebirths) }, { C.level, tostring(card.level) }, { C.index, tostring(card.indexPercent) .. "%" },
		{ C.tames, Format.coins(card.tames) }, { C.awards, tostring(card.claimed) },
	}
	local gap = 8 + 2 * T.component.well.outline
	local tileW = math.floor((w - 2 * T.component.well.outline - (#values - 1) * gap) / #values)
	for i, v in values do
		statTile(stats, form, v[1], v[2], i).Size = UDim2.new(0, tileW, 1, 0)
	end

	-- best pets
	local petsH = T.pick({ 116, 124, 130 }, form)
	local pets = Kit.card(content, petsH, "card", 3)
	Blocks7.text(pets, { text = C.bestPets, token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(120, 18), Position = UDim2.fromOffset(pad, pad - 2), ZIndex = 6 })
	local petTop = 32 -- under the "Best pets" line (the tiles sat on it)
	local petSize = petsH - 5 - pad - petTop
	if #card.pets == 0 then
		Blocks7.text(pets, { text = C.noPets, token = "label", form = form, colour = T.colours.inkFaint, Size = UDim2.new(1, -2 * pad, 0, petSize), Position = UDim2.fromOffset(pad, petTop), ZIndex = 6 })
	end
	for i, pet in card.pets do
		local rar = T.rarity[pet.rarity] or T.rarity.Common
		local _, f = Blocks7.block(pets, {
			top = rar.top, bottom = rar.bottom, edgeColour = rar.edge, radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip + 1,
			Size = UDim2.fromOffset(petSize, petSize), Position = UDim2.fromOffset(pad + (i - 1) * (petSize + 12), petTop), ZIndex = 5, Name = "Pet" .. i, bevel = false,
		})
		local img = Ui.creatureIcon(f, api.config.Icons, pet.creatureId, true, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.82, 0.82), ZIndex = 6 })
		if not img then
			local fallback = Blocks7.icon("pets", math.floor(petSize * 0.6), f)
			fallback.AnchorPoint, fallback.Position, fallback.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.48), 6
		end
		-- the level sits in the tile's corner; a full chip hid half the animal
		Blocks7.text(f, { text = Copy.render(C.petLevel, { level = pet.petLevel }), token = "label", form = form, colour = T.colours.white, onColour = true,
			Size = UDim2.new(1, -4, 0, 18), Position = UDim2.new(0, 2, 1, -19), ZIndex = 7, fit = true, Name = "Level" })
	end

	-- your own card: choose the title you wear
	if mine then
		local state = api.state()
		local claimed = if type(state.achievements) == "table" then state.achievements.claimed or {} else {}
		local owned: { any } = {}
		for _, def in A.list do
			if def.title and claimed[def.id] and titleById[def.title] then
				table.insert(owned, titleById[def.title])
			end
		end
		local head2 = Kit.row(content, 24, 4)
		Blocks7.text(head2, { text = if #owned > 0 then C.yourTitles else C.noTitles, token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left })
		local btnH = T.pick(T.component.button.height.medium, form)
		local cols = if w >= 560 then 3 else 2
		local cellGap = 8 + 2 * T.component.button.outline
		local cellW = math.floor((w - 2 * T.component.button.outline - (cols - 1) * cellGap) / cols)
		local options: { any } = { { id = "", name = C.none } }
		for _, t in owned do
			table.insert(options, t)
		end
		if #owned > 0 then
			local rowsN = math.ceil(#options / cols)
			local grid = Kit.row(content, rowsN * btnH + (rowsN - 1) * cellGap + 4, 5)
			for i, opt in options do
				local col, row = (i - 1) % cols, (i - 1) // cols
				local on = (card.title or "") == opt.id
				local holder: Frame
				holder = Blocks7.button(grid, {
					variant = if on then "secondary" else "quiet", text = opt.name, icon = if on then "check" else nil, form = form, token = "label",
					Size = UDim2.fromOffset(cellW, btnH), Position = UDim2.fromOffset(T.component.button.outline + col * (cellW + cellGap), row * (btnH + cellGap)),
					ZIndex = 6, audio = api.audio, Name = "Title_" .. (if opt.id == "" then "None" else opt.id),
					onClick = function()
						if on then
							return
						end
						task.spawn(function()
							local res = api.net.invoke("EquipTitle", opt.id)
							if type(res) == "table" and res.ok then
								api.toasts.showText("title", if opt.id == "" then Copy.toasts.titleOff else Copy.render(Copy.toasts.titleOn, { title = opt.name }), "good", 2.5)
								api.refresh()
							else
								Motion.shake(holder, { flash = false })
								api.toasts.showText("title", Copy.errors[if type(res) == "table" then res.code else "Busy"] or Copy.errors.Invalid, "bad", 2.5)
							end
						end)
					end,
				})
			end
		end
	end
	local _h = headTitle
end

ProfilePanel.module = {
	title = C.title,
	accent = "blue",
	feature = "unlock",
	icon = "pets",
	icon7 = "leaderboard",
	watch = { "title" },
	render = function(content: Instance, api: any, args: any)
		local form: string = api.form or "desktop"
		local me = Players.LocalPlayer.UserId
		local userId: number = if type(args) == "table" and type(args.userId) == "number" then args.userId else me
		local note = Kit.row(content, 40, 1)
		local label = Blocks7.text(note, { text = C.loading, token = "label", form = form, colour = T.colours.inkSoft })
		-- the card comes from the server; the panel may have closed or re-rendered by the time it answers
		task.spawn(function()
			local res = api.net.invoke("GetProfile", userId)
			if not note.Parent then
				return
			end
			if type(res) ~= "table" or not res.ok or type(res.data) ~= "table" then
				label.Text = if type(res) == "table" and res.code == "Invalid" then C.gone else Copy.errors.NotReady
				return
			end
			note:Destroy()
			build(content, api, res.data, userId == me)
		end)
	end,
}

return ProfilePanel
