--!strict
-- The Upgrade card of the one-page Pets panel: fusing the selected pet as a three-step ladder (UI polish 8, section
-- 3): Add star, then Make Shiny, then Make Gold, as 56 px step tiles joined left to right. Each step shows where the
-- pet is (done with a tick, open, later, or locked with a padlock); the chosen step (the first one ready, or the one
-- the player taps) has the blue selection outline, and under the ladder its name, one result line and its
-- `progress` button: a grey face that fills pink as copies come in ("7 / 20 copies", padlock on the left), turning
-- green "Fuse [coin] 400" at 100 percent (A4). A locked step names its gate ("Make Gold unlocks at Sprinkle
-- Landing") and a later step what it needs, with no button (A10). The Substitutes switch sits at the foot with its
-- one line. Rules and prices are FuseModel; FusePet decides (FuseCeremony sends it). Layout is PageLayout.upgrade.
-- Roblox runtime.

local Blocks7 = require(script.Parent.Parent.Blocks7)
local Locks = require(script.Parent.Parent.Locks)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Theme7 = require(script.Parent.Parent.Theme7)
local PetsDeps = require(script.Parent.PetsDeps)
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
		return PetsCopy.render(PetsCopy.fuse.StarShort, { star = card.star + 1, mult = string.format("%.2g", nxt / cur) })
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
	local ic = Blocks7.icon(ICON[step.action] or "star", 40, tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 7
	if (locked or later) and ic:IsA("ImageLabel") then
		ic.ImageTransparency = 0.45
	end
	-- the corner mark: a tick when done, a padlock when locked (inside the tile, A10)
	local mark = if step.state == "done" then "check" elseif locked then "lock" else nil
	if mark then
		local m = Blocks7.icon(mark, 20, tile)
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

-- The `progress` button (A4): grey, filling pink with the copies and a padlock on the left until there are enough;
-- then green with the coin and the price. (Builds the A4 state locally until the kit has it.)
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
	local edge = T.component.button.edge
	local holder, bface = Blocks7.block(face, {
		ramp = "grey", radius = T.component.button.radius, outline = T.component.button.outline, edge = edge, bevel = false, className = "TextButton",
		Size = UDim2.fromOffset(rr.w, rr.h), Position = UDim2.fromOffset(rr.x, rr.y), ZIndex = 6, Name = "Fuse",
	})
	local need = math.max(1, a.need)
	local own = math.clamp(a.haveOwn / need, 0, 1)
	local function fill(name: string, from: number, ratio: number, top: number, bottom: number)
		if ratio <= 0 then
			return
		end
		local f = Ui.make("Frame", { Name = name, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 7,
			Position = UDim2.fromScale(from, 0), Size = UDim2.fromScale(ratio, 1) }, bface)
		Ui.make("UISizeConstraint", { MinSize = Vector2.new(rr.h - edge, 0) }, f) -- a pill, never a sliver (A6)
		Ui.corner(f, T.component.button.radius)
		Ui.gradient(f, top, bottom, 90)
	end
	-- own copies pink, substitutes after them in the lighter pink
	fill("Own", 0, own, T.accent.pink.top, T.accent.pink.bottom)
	if a.haveSub > 0 and own < 1 then
		fill("Sub", own, math.clamp(a.haveSub / need, 0, 1 - own), 0xFFD0E6, 0xFFB3D6)
	end
	local lock = Blocks7.icon("lock", math.min(28, rr.h - edge - 12), bface)
	lock.AnchorPoint = Vector2.new(0, 0.5)
	lock.Position = UDim2.new(0, 12, 0.5, 0)
	lock.ZIndex = 9
	-- white with the ink stroke: it sits on the grey and pink faces, not on paper
	Blocks7.text(bface, { text = PetsCopy.render(PetsCopy.fuse.needCopies, { have = a.have, need = a.need }), token = "button", form = api.form,
		colour = T.colours.white, onColour = true, Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(44, 0), ZIndex = 9, fit = true })
	local btn = bface :: any
	Blocks7.pressable(btn, bface)
	btn.Activated:Connect(function()
		api.audio.play("denied", 0.5)
		notice(PetsCopy.codes.NotEnoughCopies)
	end)
	local _ = holder
end

-- Renders the card into `parent` at (x, y), width w (U = PageLayout.upgrade for w). session: PetsDeps.session
-- (substitute and the picked step persist). Returns the card's holder.
function UpgradeSection.render(parent: Instance, api: any, state: any, deps: any, card: PetsModel.Card, session: any, x: number, y: number, w: number,
	U: PageLayout.Upgrade, notice: (string) -> ()): GuiObject
	local holder, face = Blocks7.block(parent, {
		ramp = "paper", top = T.colours.card, bottom = T.colours.card, radius = T.radius.card, outline = T.outline.normal, edge = T.edge.card, bevel = false,
		Size = UDim2.fromOffset(w, U.h + T.edge.card), Position = UDim2.fromOffset(x, y), ZIndex = 3, Name = "Upgrade",
	})
	Blocks7.text(face, { text = PetsCopy.detail.upgrade, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(U.title.w, U.title.h), Position = UDim2.fromOffset(U.title.x, U.title.y), ZIndex = 5, fit = true })
	local coins = api.coins()
	local actions = FuseModel.actions(card, state, deps, session.substitute == true, coins)
	local steps = FuseModel.ladder(actions, PetsDeps.locked)
	local pick = FuseModel.pickStep(steps, actions, session.fuseStep)
	-- the ladder: the joins first (behind), then the three steps and their labels
	for i, l in U.links do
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
		stepTile(face, api, st, st.action == pick, U.steps[i], function()
			session.fuseStep = st.action
			api.refresh()
		end)
		local lr = U.stepLabels[i]
		Blocks7.text(face, { text = stepLabel(st.action, card, deps), token = "label", form = api.form,
			colour = if st.state == "done" then T.accent.green.onLight elseif st.action == pick then T.accent.blue.onLight else INK_SOFT,
			Size = UDim2.fromOffset(lr.w, lr.h), Position = UDim2.fromOffset(lr.x, lr.y), ZIndex = 5, fit = true })
	end
	-- the chosen step: its name, one line, and its progress button (only an open step has a button)
	local a = if pick then byAction[pick] else nil
	local stepState = "done"
	for _, st in steps do
		if st.action == pick then
			stepState = st.state
		end
	end
	local titleText = if a then (PetsCopy.fuse :: any)[a.action] else PetsCopy.fuse.allDone
	local line = if not a then PetsCopy.fuse.allDoneLine
		elseif stepState == "locked" then Locks.text(a.featureId)
		elseif stepState == "open" then resultText(a, card, deps)
		else reasonText(a, deps)
	Blocks7.text(face, { text = titleText, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(U.stepTitle.w, U.stepTitle.h), Position = UDim2.fromOffset(U.stepTitle.x, U.stepTitle.y), ZIndex = 5, fit = true })
	Blocks7.text(face, { text = line, token = "label", form = api.form, colour = if stepState == "open" then T.accent.green.onLight else INK_SOFT,
		align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(U.result.w, U.result.h), Position = UDim2.fromOffset(U.result.x, U.result.y), ZIndex = 5, fit = true })
	if a and stepState == "open" then
		local act = a
		progressButton(face, api, act, U.button, notice, function()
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
	place(tog.frame, U.switch)
	tog.frame.ZIndex = 6
	local rarity = api.config.RarityById[card.rarity]
	Blocks7.text(face, { text = PetsCopy.render(PetsCopy.fuse.substitute, { rarity = if rarity then rarity.displayName or card.rarity else card.rarity }),
		token = "label", form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(U.switchLabel.w, U.switchLabel.h), Position = UDim2.fromOffset(U.switchLabel.x, U.switchLabel.y), ZIndex = 5, fit = true })
	return holder
end

return UpgradeSection
