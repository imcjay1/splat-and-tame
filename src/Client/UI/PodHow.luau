--!strict
-- "How pods work" (pass 10): the card the (i) button on a pod card opens. One plain line, a 3-step picture strip
-- (Buy, Open or nest, Collect), what this pod earns, and two buttons: "What can hatch" (the drop table) and "Got it".
-- Drawn in the panel overlay, Paintbox style; geometry is PodHelp.howLayout (pure, Lune-tested). Roblox runtime.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Blocks7 = require(script.Parent.Blocks7)
local ClientEvents = require(script.Parent.ClientEvents)
local Deps = require(script.Parent.Deps)
local HatchCopy = require(script.Parent.HatchCopy)
local Motion = require(script.Parent.Motion)
local PadNavModel = require(script.Parent.PadNavModel)
local PodHelp = require(script.Parent.PodHelp)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local PodHow = {}

local T = Theme7
local P = HatchCopy.pod

local function at(r: PodHelp.Rect): (UDim2, UDim2)
	return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

-- row: the pod's card row (valueText has its two lines joined by a newline). seeOdds: opens the drop table.
function PodHow.open(api: any, row: any, seeOdds: () -> ())
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	local form = api.form
	local sz: PodHelp.HowSizes = {
		heading = T.type("heading", form), label = T.type("label", form), body = T.type("body", form),
		button = T.pick(T.component.button.height.medium, form), touch = api.minTouch,
	}
	local L = PodHelp.howLayout(api.windowW, api.windowH, sz)
	Deps.Net.send("ClientEvent", "PodHowOpened", ClientEvents.podHowOpened(row.eggId or ""))
	local dim = Instance.new("TextButton")
	dim.Name = "HowDim"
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
	local cp = at(L.card)
	local _, card = Blocks7.block(dim, { ramp = "paper", radius = T.radius.card, outline = T.outline.thick, edge = T.edge.card, bevel = false,
		className = "TextButton", Size = UDim2.fromOffset(L.card.w, L.card.h + T.edge.card), Position = cp, ZIndex = 22, Name = "PodHow" })
	local z = 24
	local function text(rect: PodHelp.Rect, s: string, token: string, extra: { [string]: any }?)
		local pos, size = at(rect)
		local props: { [string]: any } = { text = s, token = token, form = form, Size = size, Position = pos, ZIndex = z, fit = true }
		for k, v in extra or {} do
			props[k] = v
		end
		return Blocks7.text(card, props)
	end
	text(L.title, P.howTitle, "heading", { align = Enum.TextXAlignment.Left })
	text(L.intro, P.idea, "body", { wrap = true, align = Enum.TextXAlignment.Left, yAlign = Enum.TextYAlignment.Top, colour = T.colours.inkSoft })
	local steps = { { P.stepBuy, "coin" }, { P.stepOpen, "egg" }, { P.stepCollect, "pen" } }
	for i, st in L.steps do
		local copy = steps[i][1]
		local bp, bs = at(st.box)
		local holder, face = Blocks7.block(card, { ramp = "paper", radius = T.radius.card, outline = T.outline.normal, edge = 0, bevel = false,
			Size = bs, Position = bp, ZIndex = z, Name = "Step" .. i })
		local _ = holder
		local function loc(rect: PodHelp.Rect): (UDim2, UDim2)
			return UDim2.fromOffset(rect.x - st.box.x, rect.y - st.box.y), UDim2.fromOffset(rect.w, rect.h)
		end
		local ip, is = loc(st.icon)
		local art = Ui.make("Frame", { Name = "Art", BackgroundTransparency = 1, Position = ip, Size = is, ZIndex = z + 2 }, face)
		Blocks7.icon(steps[i][2], st.icon.w, art)
		local align = if L.stacked then Enum.TextXAlignment.Left else nil
		local tp, ts = loc(st.title)
		Blocks7.text(face, { text = i .. ". " .. copy.title, token = "label", form = form, Size = ts, Position = tp, ZIndex = z + 2, fit = true, align = align })
		local yp, ys = loc(st.body)
		Blocks7.text(face, { text = copy.body, token = "body", form = form, colour = T.colours.inkSoft, wrap = true, fit = true, Size = ys, Position = yp,
			ZIndex = z + 2, align = align, yAlign = Enum.TextYAlignment.Top })
	end
	if row.valueText then
		text(L.facts, HatchCopy.render(P.thisPod, { value = string.gsub(row.valueText :: string, "\n", ". ") }), "label", { colour = T.colours.inkSoft })
	end
	Blocks7.button(card, { variant = "secondary", text = P.howOdds, token = "label", form = form, Size = UDim2.fromOffset(L.odds.w, L.odds.h),
		Position = UDim2.fromOffset(L.odds.x, L.odds.y), ZIndex = z, audio = api.audio, Name = "SeeOdds", onClick = seeOdds })
	local _, doneBtn = Blocks7.button(card, { variant = "primary", text = P.howDone, token = "label", form = form, Size = UDim2.fromOffset(L.done.w, L.done.h),
		Position = UDim2.fromOffset(L.done.x, L.done.y), ZIndex = z, audio = api.audio, Name = "Done", onClick = close })
	Blocks7.button(card, { variant = "quiet", text = "", icon = "close", form = form, Size = UDim2.fromOffset(L.close.w, L.close.h),
		Position = UDim2.fromOffset(L.close.x, L.close.y), ZIndex = z, audio = api.audio, onClick = close, Name = "Close" })
	Motion.pop(card, { peak = 1.03 })
	if PadNavModel.isGamepad(UserInputService:GetLastInputType().Name) then
		GuiService.SelectedObject = doneBtn
	end
end

return PodHow
