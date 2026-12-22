--!strict
-- The Upgrade card of the one-page Pets panel: fusing the selected pet as a three-step ladder (UI polish 8, section
-- 3): Add star, then Make Shiny, then Make Gold, as 56 px step tiles joined left to right. Each step shows where the
-- pet is (done with a tick, open, later, or locked with a padlock); the chosen step (the first one ready, or the one
-- the player taps) has the blue selection outline, and under the ladder its name, one result line and its
-- `progress` button (the kit's Ui.stateButton): a grey face that fills pink as copies come in ("7 / 20 copies", padlock
-- on the left), then the green "Fuse [coin] 400" (A4). A locked step names its gate ("Make Gold unlocks at Sprinkle
-- Landing") and a later step what it needs, with no button (A10). The Substitutes switch sits at the foot with its
-- one line. Rules and prices are FuseModel; FusePet decides (FuseCeremony sends it). Layout is PageLayout.upgrade.
-- Roblox runtime.

local Blocks7 = require(script.Parent.Parent.Blocks7)
local Locks = require(script.Parent.Parent.Locks)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Theme7 = require(script.Parent.Parent.Theme7)
local PetsDeps = require(script.Parent.PetsDeps)
local Deps = require(script.Parent.Parent.Deps)
local PetsCopy = require(script.Parent.PetsCopy)
local PetsModel = require(script.Parent.PetsModel)
local FuseModel = require(script.Parent.FuseModel)
local FuseCeremony = require(script.Parent.FuseCeremony)
local PageLayout = require(script.Parent.PageLayout)

local UpgradeSection = {}

local T = Theme7
local INK, INK_SOFT = T.colours.ink, T.colours.inkSoft

local ICON = { Star = "star", Shiny = "shiny", Gold = "golden" } :: { [string]: string }
-- A5: an icon tile is the item's colour washed to 25 percent
local WASH = { Star = 0xFFF1C4, Shiny = 0xDDF5FF, Gold = 0xFFF1C4 } :: { [string]: number }

local function reasonText(a: FuseModel.Action, deps: any): string
	if a.reason == "MaxStars" then
		return PetsCopy.fuse.maxStars
	elseif a.reason == "AlreadyShiny" then
		return PetsCopy.fuse.alreadyShiny
	elseif a.reason == "AlreadyGold" then
		return PetsCopy.fuse.alreadyGold
	elseif a.reason == "NeedShiny" then
		return PetsCopy.fuse.needShiny
	elseif a.reason == "NeedStars" then
		return PetsCopy.render(PetsCopy.fuse.needStars, { n = deps.power.goldMinStar })
	end
	return PetsCopy.fuse.notFusable
end

-- What the step makes of this pet, in one line of 40 characters or fewer.
local function resultText(a: FuseModel.Action, card: PetsModel.Card, deps: any): string
	if a.action == "Star" then
		local cur = deps.power.starMultiplier[card.star] or 1
		local nxt = deps.power.starMultiplier[math.min(deps.power.maxStar, card.star + 1)] or cur
		return PetsCopy.render(PetsCopy.fuse.StarShort, { star = card.star + 1, mult = string.format("%.2g", nxt / cur),
			income = string.format("%.2g", Deps.Income.upgradeMultiplier(1, card.star + 1) / Deps.Income.upgradeMultiplier(1, card.star)) })
	end
	local fid = if a.action == "Shiny" then deps.shinyFinishId else deps.goldFinishId
	local v = PetsModel.variantOf(deps.variants, fid)
	local key = if a.action == "Shiny" then PetsCopy.fuse.ShinyShort else PetsCopy.fuse.GoldShort
	return PetsCopy.render(key, { mult = if v then v.petMultiplier else 1, income = if v then v.incomeMultiplier else 1 })
end

local function stepLabel(action: string, card: PetsModel.Card, deps: any): string
	if action == "Star" then
		return PetsCopy.render(PetsCopy.fuse.StarStep, { star = card.star, max = deps.power.maxStar })
	end
	return (PetsCopy.fuse :: any)[action .. "Step"] or action
end

local function place(obj: GuiObject, rr: PageLayout.Rect)
	obj.Position = UDim2.fromOffset(rr.x, rr.y)
	obj.Size = UDim2.fromOffset(rr.w, rr.h)
end

-- One step tile of the ladder.
local function stepTile(face: Instance, api: any, step: FuseModel.Step, chosen: boolean, rr: PageLayout.Rect, onPick: () -> ())
	local locked = step.state == "locked"
	local later = step.state == "later"
	local holder, tile = Blocks7.block(face, {
		ramp = if locked then "grey" else nil, top = if locked or later then nil else WASH[step.action], bottom = if locked or later then nil else WASH[step.action],
		radius = T.radius.button, outline = if chosen then T.outline.thick else T.outline.normal, edge = 5, bevel = false, className = "TextButton",
		Size = UDim2.fromOffset(rr.w, rr.h), Position = UDim2.fromOffset(rr.x, rr.y), ZIndex = 5, Name = "Step_" .. step.action,
	})
	if later then
		tile.BackgroundColor3 = Ui.rgb(T.colours.paperWell)
		local g = tile:FindFirstChildOfClass("UIGradient")
		if g then
			g:Destroy()
		end
	end
	if chosen then
		-- the selection: the tile's own outline turns blue (a ring outside would reach the joins)
		local st = holder:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = Ui.rgb(T.accent.blue.base)
		end
	end
	local ic = Blocks7.icon(ICON[step.action] or "star", math.floor(rr.w * 0.72), tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 7
	if (locked or later) and ic:IsA("ImageLabel") then
		ic.ImageTransparency = 0.45
	end
	-- the corner mark: a tick when done, a padlock when locked (inside the tile, A10)
	local mark = if step.state == "done" then "check" elseif locked then "lock" else nil
	if mark then
		local m = Blocks7.icon(mark, math.floor(rr.w * 0.36), tile)
		m.AnchorPoint = Vector2.new(1, 0)
		m.Position = UDim2.new(1, -2, 0, 2)
		m.ZIndex = 8
	end
	local btn = tile :: any
	Blocks7.pressable(btn, tile)
	btn.Activated:Connect(function()
		api.audio.play("uiClick", 0.5)
		onPick()
	end)
end

-- The `progress` button (A4, the kit's Ui.stateButton): grey, filling pink with the copies (own and substitutes) and
-- a padlock on the left until there are enough; then the green coin button with the price.
local COPIES_FULL_W = 150 -- narrower than this (the compact phone ladder), the count drops the word "copies"
local function progressButton(face: Instance, api: any, a: FuseModel.Action, rr: PageLayout.Rect, notice: (string) -> (), onFuse: () -> ())
	if a.enoughCopies then
		local holder = Blocks7.button(face, {
			variant = "coin", coin = true, text = PetsCopy.render(PetsCopy.fuse.fuseFor, { coins = PetsModel.short(a.coins) }), form = api.form, token = "button",
			Name = "Fuse", Size = UDim2.fromOffset(rr.w, rr.h), Position = UDim2.fromOffset(rr.x, rr.y), ZIndex = 6, audio = api.audio,
			onClick = function()
				if FuseCeremony.isRunning() then
					return
				end
				if not a.enoughCoins then
					notice(PetsCopy.codes.NotEnoughCoins)
					return
				end
				onFuse()
			end,
		})
		if Motion.effects().shine then
			Motion.shine(holder, { period = 3.5 })
		end
		return
	end
	local sb = Ui.stateButton(face, {
		state = "progress", ramp = "pink", size = "medium", width = rr.w, height = rr.h, Name = "Fuse",
		ratio = math.clamp(a.have / math.max(1, a.need), 0, 1),
		text = PetsCopy.render(if rr.w < COPIES_FULL_W then PetsCopy.fuse.needCopiesShort else PetsCopy.fuse.needCopies, { have = a.have, need = a.need }),
		Position = UDim2.fromOffset(rr.x, rr.y), ZIndex = 6,
		onClick = function(_done: boolean)
			api.audio.play("denied", 0.5)
			notice(PetsCopy.codes.NotEnoughCopies)
		end,
	})
	-- A3: the count is plain ink on the light grey and pink faces, never outlined
	local label = sb.face:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.TextColor3 = Ui.rgb(INK)
		if rr.w < COPIES_FULL_W then
			label.TextWrapped = true
			label.TextTruncate = Enum.TextTruncate.None
			-- the words get the whole face: beside the padlock "Fuse" broke in two (the pink fill says it is not full yet)
			label.TextScaled = false
			label.TextSize = math.min(18, math.floor(rr.h * 0.3))
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, 0.5)
			label.Size = UDim2.new(1, -8, 1, 0)
			label.TextXAlignment = Enum.TextXAlignment.Center
			for _, d in sb.face:GetDescendants() do
				if d:IsA("ImageLabel") then
					d.Visible = false
				end
			end
		end
		local st = label:FindFirstChildOfClass("UIStroke")
		if st then
			st.Enabled = false
		end
	end
end

-- Where the ladder's parts go (in `face`'s coordinates): the three steps, optionally the joins and the step labels,
-- then the chosen step's name and line, its fuse button (whole footprint) and the Substitutes switch and line.
export type LadderRects = {
	steps: { PageLayout.Rect }, links: { PageLayout.Rect }?, stepLabels: { PageLayout.Rect }?, stepTitle: PageLayout.Rect,
	result: PageLayout.Rect, button: PageLayout.Rect, switch: PageLayout.Rect, switchLabel: PageLayout.Rect,
}

local function drawLadder(face: Instance, api: any, state: any, deps: any, card: PetsModel.Card, session: any, R: LadderRects, notice: (string) -> ())
	local coins = api.coins()
	local actions = FuseModel.actions(card, state, deps, session.substitute == true, coins)
	local steps = FuseModel.ladder(actions, PetsDeps.locked)
	local pick = FuseModel.pickStep(steps, actions, session.fuseStep)
	-- the joins first (behind), then the three steps and their labels
	for i, l in R.links or {} do
		local done = steps[i].state == "done"
		local link = Ui.make("Frame", { Name = "Link" .. i, BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(if done then T.accent.green.base else T.colours.paperEdge), ZIndex = 4 }, face)
		place(link, l)
		Ui.pill(link)
	end
	local byAction: { [string]: FuseModel.Action } = {}
	for _, a in actions do
		byAction[a.action] = a
	end
	for i, st in steps do
		stepTile(face, api, st, st.action == pick, R.steps[i], function()
			session.fuseStep = st.action
			api.refresh()
		end)
		local lr = if R.stepLabels then R.stepLabels[i] else nil
		if lr then
			Blocks7.text(face, { text = stepLabel(st.action, card, deps), token = "label", form = api.form,
				colour = if st.state == "done" then T.accent.green.onLight elseif st.action == pick then T.accent.blue.onLight else INK_SOFT,
				Size = UDim2.fromOffset(lr.w, lr.h), Position = UDim2.fromOffset(lr.x, lr.y), ZIndex = 5, fit = true })
		end
	end
	-- the chosen step: its name, one line, and its progress button (only an open step has a button)
	local a = if pick then byAction[pick] else nil
	local stepState = "done"
	for _, st in steps do
		if st.action == pick then
			stepState = st.state
		end
	end
	-- the compact strip has no labels under its steps, so its title carries the star count
	-- (QA pass 9: on the phone the title sits beside the steps, about 100 pt wide, so the Star step says its count alone)
	local compactTitle = R.stepLabels == nil and R.stepTitle.w < 140
	local starNote = if a and a.action == "Star" and R.stepLabels == nil and not compactTitle then "  " .. stepLabel("Star", card, deps) else ""
	local titleText = if a and compactTitle and a.action == "Star" then stepLabel("Star", card, deps)
		elseif a then (PetsCopy.fuse :: any)[a.action] .. starNote else PetsCopy.fuse.allDone
	local line = if not a then PetsCopy.fuse.allDoneLine
		elseif stepState == "locked" then Locks.text(a.featureId)
		elseif stepState == "open" then resultText(a, card, deps)
		else reasonText(a, deps)
	Blocks7.text(face, { text = titleText, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(R.stepTitle.w, R.stepTitle.h), Position = UDim2.fromOffset(R.stepTitle.x, R.stepTitle.y), ZIndex = 5, fit = true })
	Blocks7.text(face, { text = line, token = "label", form = api.form, colour = if stepState == "open" then T.accent.green.onLight else INK_SOFT,
		align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(R.result.w, R.result.h), Position = UDim2.fromOffset(R.result.x, R.result.y), ZIndex = 5, fit = true })
	if a and stepState == "open" then
		local act = a
		progressButton(face, api, act, R.button, notice, function()
			if PetsDeps.locked(act.featureId) then
				return
			end
			FuseCeremony.play(api, card, act.action, session.substitute == true, act.need, act.result, function(_ok: boolean)
				api.refresh()
			end)
		end)
	end
	-- Substitutes: a switch and its one line (A10), other species of this rarity count 3 for 1
	local tog = Ui.toggle(face, { on = session.substitute == true, onChange = function(on: boolean)
		session.substitute = on
		api.audio.play("uiClick", 0.4)
		task.delay(0.15, api.refresh)
	end })
	place(tog.frame, R.switch)
	tog.frame.ZIndex = 6
	local rarity = api.config.RarityById[card.rarity]
	Blocks7.text(face, { text = PetsCopy.render(PetsCopy.fuse.substitute, { rarity = if rarity then rarity.displayName or card.rarity else card.rarity }),
		token = "label", form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left, wrap = true, -- up to two lines (QA ui8: it was cut)
		Size = UDim2.fromOffset(R.switchLabel.w, R.switchLabel.h), Position = UDim2.fromOffset(R.switchLabel.x, R.switchLabel.y), ZIndex = 5 })
end

-- The Upgrade card (modes "three", "two", "stacked") into `parent` at (x, y), width w (U = PageLayout.upgrade for w).
-- session: PetsDeps.session (substitute and the picked step persist). Returns the card's holder.
function UpgradeSection.render(parent: Instance, api: any, state: any, deps: any, card: PetsModel.Card, session: any, x: number, y: number, w: number,
	U: PageLayout.Upgrade, notice: (string) -> ()): GuiObject
	local holder, face = Blocks7.block(parent, {
		ramp = "paper", top = T.colours.card, bottom = T.colours.card, radius = T.radius.card, outline = T.outline.normal, edge = T.edge.card, bevel = false,
		Size = UDim2.fromOffset(w, U.h + T.edge.card), Position = UDim2.fromOffset(x, y), ZIndex = 3, Name = "Upgrade",
	})
	Blocks7.text(face, { text = PetsCopy.detail.upgrade, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(U.title.w, U.title.h), Position = UDim2.fromOffset(U.title.x, U.title.y), ZIndex = 5, fit = true })
	drawLadder(face, api, state, deps, card, session, {
		steps = U.steps, links = U.links, stepLabels = U.stepLabels, stepTitle = U.stepTitle, result = U.result,
		button = U.button, switch = U.switch, switchLabel = U.switchLabel,
	}, notice)
	return holder
end

-- The ladder strip inside the compact phone detail card (PageLayout.compact: L.ladder and L.extra), drawn into the
-- card's face.
function UpgradeSection.renderCompact(face: Instance, api: any, state: any, deps: any, card: PetsModel.Card, session: any, L: any, notice: (string) -> ())
	local lad, e = L.ladder, L.extra
	if not lad or not e then
		return
	end
	local edge = T.component.button.edge
	local b = lad.button
	drawLadder(face, api, state, deps, card, session, {
		steps = lad.steps, stepTitle = e.stepTitle, result = e.result, button = { x = b.x, y = b.y, w = b.w, h = b.h + edge },
		switch = e.switch, switchLabel = e.switchLabel,
	}, notice)
end

return UpgradeSection
