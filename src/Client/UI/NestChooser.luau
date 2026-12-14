--!strict
-- Paint Nest tier chooser (pass 9, R9), opened from "Nest it" on a pod's drop table: Quick, Nap and Overnight side by
-- side with their time, luck and rarity floor, and a Nest button each. Drawn in the panel overlay; geometry is
-- NestModel.chooser (pure, Lune-tested). The server buys and nests the pod (NestPod); nothing can be paid to skip.

local Blocks7 = require(script.Parent.Blocks7)
local Deps = require(script.Parent.Deps)
local HatchCopy = require(script.Parent.HatchCopy)
local Motion = require(script.Parent.Motion)
local NestModel = require(script.Parent.NestModel)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local NestChooser = {}

local T = Theme7
local N = HatchCopy.nest

function NestChooser.sizes(api: any): NestModel.Sizes
	local form = api.form
	return {
		heading = T.type("heading", form), value = T.type("value", form), label = T.type("label", form),
		button = T.pick(T.component.button.height.medium, form), touch = api.minTouch,
	}
end

-- row: the pod row (name, eggId, price); onNest(tierId) buys and nests it.
function NestChooser.open(api: any, row: any, onNest: (string) -> ())
	local cfg = Deps.Config.Retention.nest
	if not cfg then
		return
	end
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	local form = api.form
	local sz = NestChooser.sizes(api)
	local L = NestModel.chooser(api.windowW, api.windowH, #cfg.tiers, sz)
	local dim = Instance.new("TextButton")
	dim.Name = "NestDim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Ui.rgb(T.colours.scrim)
	dim.BackgroundTransparency = 0.45
	dim.ZIndex = 20
	dim.Parent = overlay
	local function close()
		api.clearOverlay()
	end
	dim.Activated:Connect(close)
	local _, card = Blocks7.block(dim, { ramp = "paper", radius = T.radius.card, outline = T.outline.thick, edge = T.edge.card, bevel = false,
		className = "TextButton", Size = UDim2.fromOffset(L.card.w, L.card.h + T.edge.card), Position = UDim2.fromOffset(L.card.x, L.card.y), ZIndex = 22, Name = "NestChooser" })
	local z = 24
	Blocks7.text(card, { text = HatchCopy.render(N.chooserTitle, { pod = row.name or "" }), token = "heading", form = form, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(L.title.w, L.title.h), Position = UDim2.fromOffset(L.title.x, L.title.y), ZIndex = z, fit = true })
	Blocks7.button(card, { variant = "quiet", text = "", icon = "close", form = form, Size = UDim2.fromOffset(L.close.w, L.close.h),
		Position = UDim2.fromOffset(L.close.x, L.close.y), ZIndex = z, audio = api.audio, onClick = close, Name = "Close" })
	-- the first-time intro is this line (saved once seen); afterwards the short reminder
	local st = api.state()
	local seen = type(st.hatch) == "table" and type(st.hatch.intros) == "table" and st.hatch.intros.nest == true
	Blocks7.text(card, { text = if seen then N.introSeen else N.intro, token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(L.intro.w, L.intro.h), Position = UDim2.fromOffset(L.intro.x, L.intro.y), ZIndex = z, fit = true })
	if not seen then
		pcall(function()
			api.net.send("HatchSeen", "intro", "nest")
		end)
	end
	for i, tier in cfg.tiers do
		local tc = L.tiers[i]
		if tc then
			local accent = if i == 1 then "teal" elseif i == 2 then "blue" else "violet"
			local holder, face = Blocks7.block(card, { ramp = "paper", radius = T.radius.card, outline = T.outline.normal, edge = 0, bevel = false,
				Size = UDim2.fromOffset(tc.card.w, tc.card.h), Position = UDim2.fromOffset(tc.card.x, tc.card.y), ZIndex = z, Name = "Tier_" .. tier.id })
			local stroke = holder:FindFirstChildWhichIsA("UIStroke", true)
			if stroke then
				stroke.Color = Ui.rgb(T.accent[accent].edge)
			end
			local function loc(r: NestModel.Rect): (UDim2, UDim2)
				return UDim2.fromOffset(r.x - tc.card.x, r.y - tc.card.y), UDim2.fromOffset(r.w, r.h)
			end
			local p1, s1 = loc(tc.name)
			Blocks7.text(face, { text = N.tierName[tier.id] or tier.id, token = "heading", form = form, colour = T.accent[accent].onLight, Size = s1, Position = p1, ZIndex = z + 2, fit = true })
			local p2, s2 = loc(tc.time)
			Blocks7.text(face, { text = NestModel.lengthText(tier.minutes), token = "value", form = form, Size = s2, Position = p2, ZIndex = z + 2, fit = true })
			local p3, s3 = loc(tc.luck)
			Blocks7.text(face, { text = NestModel.luckText(tier.luck), token = "label", form = form, colour = T.accent.green.onLight, Size = s3, Position = p3, ZIndex = z + 2, fit = true })
			local p4, s4 = loc(tc.floor)
			local rarity = if tier.minRarity then (Deps.Config.RarityById[tier.minRarity] or { displayName = tier.minRarity }).displayName else nil
			Blocks7.text(face, { text = if rarity then HatchCopy.render(N.floor, { rarity = rarity }) else N.noFloor, token = "label", form = form,
				colour = T.colours.inkSoft, Size = s4, Position = p4, ZIndex = z + 2, fit = true })
			local p5, s5 = loc(tc.button)
			local can = api.coins() >= (row.price or math.huge) and not row.soldOut
			Blocks7.button(face, { variant = if can then "primary" else "locked", text = N.nestButton, token = "label", form = form, Size = s5, Position = p5,
				ZIndex = z + 2, audio = api.audio, Name = "Nest_" .. tier.id,
				onClick = function()
					close()
					onNest(tier.id)
				end,
				onRefused = function()
					api.toasts.showCode(if row.soldOut then "OutOfStock" else "NotEnoughCoins")
				end })
		end
	end
	Motion.pop(card, { peak = 1.03 })
end

return NestChooser
