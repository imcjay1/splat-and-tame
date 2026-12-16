--!strict
-- Paint Nest panel (pass 9, R9): one card per nest slot. A growing pod shows its tier, the time left and a bar; a
-- ready one wobbles and has Open (the egg hatch in nest mode: one step bigger); an empty slot sends the player to
-- the pod shop (nest a pod from a pod's drop table); a locked slot says where it opens. Opened by the nest on the
-- plot (NestSpot) and from the HUD flow. Geometry is NestModel.panel (pure, Lune-tested); the server owns the timer
-- (CollectNest refuses early) and nothing can be paid to skip it.
local Blocks7 = require(script.Parent.Parent.Blocks7)
local ClientEvents = require(script.Parent.Parent.ClientEvents)
local HatchCopy = require(script.Parent.Parent.HatchCopy)
local Motion = require(script.Parent.Parent.Motion)
local NestModel = require(script.Parent.Parent.NestModel)
local ShopModel = require(script.Parent.Parent.ShopModel)
local Theme7 = require(script.Parent.Parent.Theme7)
local Ui = require(script.Parent.Parent.UiKit)

local T = Theme7
local N = HatchCopy.nest

local function now(): number
	return os.time() -- nest times are os.time() epoch seconds, the server's clock for CollectNest
end

return {
	title = N.title,
	accent = "teal",
	feature = "eggs",
	icon = "egg",
	watch = { "nest", "highestStage" },
	fixed = true,
	render = function(body: Instance, api: any, _args: any)
		local cfg = api.config.Retention and api.config.Retention.nest
		if not cfg then
			api.close()
			return
		end
		local form = api.form
		local state = api.state()
		local list = NestModel.slots(state.nest, cfg, state.highestStage or 1, now())
		local sz: NestModel.Sizes = {
			heading = T.type("heading", form), value = T.type("value", form), label = T.type("label", form),
			button = T.pick(T.component.button.height.medium, form), touch = api.minTouch,
		}
		local cards = NestModel.panel(api.contentW, api.contentH, #list, sz)
		local statusLabels: { [number]: TextLabel } = {}
		local bars: { [number]: any } = {}
		local items: { GuiObject } = {}
		for i, slot in list do
			local c = cards[i]
			local ready = slot.status == "ready"
			local holder, face = Blocks7.block(body, { ramp = if slot.status == "locked" then "grey" else "paper", radius = T.radius.card, outline = T.outline.normal,
				edge = T.edge.card, bevel = false, Size = UDim2.fromOffset(c.card.w, c.card.h), Position = UDim2.fromOffset(c.card.x, c.card.y), ZIndex = 3,
				Name = "Slot" .. i })
			table.insert(items, holder)
			local function loc(r: NestModel.Rect): (UDim2, UDim2)
				return UDim2.fromOffset(r.x - c.card.x, r.y - c.card.y), UDim2.fromOffset(r.w, r.h)
			end
			local ap, as = loc(c.art)
			local artBox = Ui.make("Frame", { Name = "Art", BackgroundTransparency = 1, Position = ap, Size = as, ZIndex = 4 }, face)
			if slot.eggId then
				local art = Blocks7.icon(ShopModel.eggArt(slot.eggId, Blocks7.Icons7), c.art.w, artBox)
				art.AnchorPoint = Vector2.new(0.5, 0.5)
				art.Position = UDim2.fromScale(0.5, 0.5)
				art.ZIndex = 5
				if ready and not Motion.isReduced() then
					-- a ready pod wobbles (R9: "the nest wobbles when ready")
					art.Rotation = -6
					Motion.loop(art, 0.35, "sine", { Rotation = 6 }, true)
				end
			else
				local ic = Blocks7.icon(if slot.status == "locked" then "lock" else "egg", math.floor(c.art.w * 0.6), artBox)
				ic.AnchorPoint = Vector2.new(0.5, 0.5)
				ic.Position = UDim2.fromScale(0.5, 0.5)
				ic.ZIndex = 5
			end
			local np, ns = loc(c.name)
			local tierName = if slot.tierId then N.tierName[slot.tierId] or slot.tierId else nil
			-- pass 10: the card says what is inside (the pod's name) before how it is waiting (the tier)
			local egg = if slot.eggId then api.config.EggById[slot.eggId] else nil
			Blocks7.text(face, { text = if egg then egg.displayName elseif tierName then HatchCopy.render(N.slotName, { tier = tierName }) elseif slot.status == "locked" then N.title else N.empty,
				token = "heading", form = form, Size = ns, Position = np, ZIndex = 5, fit = true })
			local sp, ss = loc(c.status)
			local statusText: string
			if slot.status == "ready" then
				statusText = N.ready
			elseif slot.status == "growing" then
				statusText = HatchCopy.render(N.readyIn, { time = NestModel.timeText(slot.left or 0) })
			elseif slot.status == "empty" then
				statusText = N.emptyHint
			else
				local st = api.config.Stages[slot.opensAt]
				statusText = HatchCopy.render(N.locked, { stage = if st then st.displayName else tostring(slot.opensAt) })
			end
			statusLabels[i] = Blocks7.text(face, { text = statusText, token = "label", form = form,
				colour = if ready then T.accent.green.onLight else T.colours.inkSoft, Size = ss, Position = sp, ZIndex = 5, fit = true, Name = "Status" })
			if slot.status == "growing" then
				local bp, bs = loc(c.bar)
				local barHolder = Ui.make("Frame", { Name = "BarHolder", BackgroundTransparency = 1, Position = bp, Size = bs, ZIndex = 5 }, face)
				bars[i] = Ui.progress(barHolder, { height = c.bar.h, variant = "teal", ratio = slot.progress or 0 })
			end
			local bp, bs = loc(c.button)
			if slot.status == "ready" then
				Blocks7.button(face, { variant = "primary", text = N.open, token = "label", form = form, Size = bs, Position = bp, ZIndex = 6, audio = api.audio, Name = "Open",
					onClick = function()
						local res = api.net.invoke("CollectNest", slot.index)
						if res.ok and type(res.data) == "table" then
							local r = api.config.RarityById[res.data.rarity]
							api.net.send("ClientEvent", "NestCollected", ClientEvents.nestCollected(if r then r.rank else 1, slot.tierId or "", res.data.rarity or ""))
							api.close()
							api.playTame(res.data, { mode = "nest", nest = true, eggId = slot.eggId })
						elseif res.code == "NotReady" then
							api.toasts.showText("nest", N.notReady, "info", 2)
						else
							api.toasts.showCode(res.code or "Busy")
						end
					end })
			elseif slot.status == "empty" then
				Blocks7.button(face, { variant = "secondary", text = N.podShop, token = "label", form = form, Size = bs, Position = bp, ZIndex = 6, audio = api.audio, Name = "PodShop",
					onClick = function()
						api.open("eggs")
					end })
			elseif slot.status == "growing" then
				-- no skip of any kind: the button says how long is left
				Blocks7.button(face, { variant = "locked", text = N.notReady, token = "label", form = form, Size = bs, Position = bp, ZIndex = 6, audio = api.audio, Name = "Wait" })
			end
		end
		Motion.entrance(items, { step = 0.05 })
		-- the countdowns tick; a slot that becomes ready re-renders the panel (its Open button appears)
		local sentinel = items[1]
		task.spawn(function()
			while sentinel and sentinel.Parent do
				task.wait(1)
				local fresh = NestModel.slots(api.state().nest, cfg, api.state().highestStage or 1, now())
				for i, s in fresh do
					local lbl = statusLabels[i]
					if s.status == "growing" and lbl and lbl.Parent then
						lbl.Text = HatchCopy.render(N.readyIn, { time = NestModel.timeText(s.left or 0) })
						local b = bars[i]
						if b and b.set then
							b.set(s.progress or 0)
						end
					elseif s.status == "ready" and list[i].status ~= "ready" then
						api.refresh()
						return
					end
				end
			end
		end)
	end,
}
