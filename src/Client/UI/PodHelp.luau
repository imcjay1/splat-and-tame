--!strict
-- Plain-words helpers for pods (pass 10, "pods are easy to understand"). Pure: no requires, no Roblox globals, so Lune
-- tests it (tests/ui10_pods.spec.luau). Three jobs:
--   * rate / duration         "56" and "1.5 hours": whole numbers for anything of 10 or more, never "/s" or "about"
--   * incomeLine / earnBack   the two lines on a pod card, from the Copy templates
--   * howLayout               the "How pods work" card the (i) button opens: a 3-step picture strip and two buttons
--   * guide steps             the first-time walk (shop, buy, nest, collect) as a pure step machine, shown once

local PodHelp = {}

export type Rect = { x: number, y: number, w: number, h: number }

------------------------------------------------------------------------ numbers in words
local function trim(n: number): string
	local s = string.format("%.1f", n)
	return (string.gsub(s, "%.0$", ""))
end

-- Coins per second for a kid: 55.7 -> "56", 2.46 -> "2.5", 1234 -> "1,234", 2500000 -> "2.5 million".
function PodHelp.rate(n: number): string
	if n ~= n or n < 0 then
		return "0"
	end
	if n >= 1e9 then
		return trim(n / 1e9) .. " billion"
	elseif n >= 1e6 then
		return trim(n / 1e6) .. " million"
	elseif n >= 10 then
		local whole = tostring(math.floor(n + 0.5))
		local out = whole
		while true do
			local r, c = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
			out = r
			if c == 0 then
				break
			end
		end
		return out
	end
	return trim(n)
end

-- "30 seconds", "12 minutes", "1.5 hours", "3 days", "over 100 days".
function PodHelp.duration(seconds: number): string
	if seconds ~= seconds or seconds == math.huge or seconds > 100 * 86400 then
		return "over 100 days"
	end
	if seconds < 90 then
		local s = math.max(1, math.floor(seconds + 0.5))
		return if s == 1 then "1 second" else s .. " seconds"
	elseif seconds < 90 * 60 then
		local m = math.floor(seconds / 60 + 0.5)
		return if m == 1 then "1 minute" else m .. " minutes"
	elseif seconds < 36 * 3600 then
		local h = seconds / 3600
		local text = if h < 10 then trim(h) else tostring(math.floor(h + 0.5))
		return if text == "1" then "1 hour" else text .. " hours"
	end
	local d = math.floor(seconds / 86400 + 0.5)
	return if d == 1 then "1 day" else d .. " days"
end

-- The card's income line. `copy.income` has {rate}, `copy.incomeOne` is the singular ("Makes 1 coin every second").
function PodHelp.incomeLine(copy: { income: string, incomeOne: string }, perSecond: number): string
	local r = PodHelp.rate(perSecond)
	local template = if r == "1" then copy.incomeOne else copy.income
	return (string.gsub(template, "{rate}", r))
end

-- The card's pay-back line: "Earns back its price in 1.5 hours".
function PodHelp.earnBack(template: string, seconds: number): string
	return (string.gsub(template, "{time}", PodHelp.duration(seconds)))
end

------------------------------------------------------------------------ the How pods work card
export type HowSizes = { heading: number, label: number, body: number, button: number, touch: number }
export type Step = { box: Rect, icon: Rect, number: Rect, title: Rect, body: Rect }
export type How = {
	card: Rect, title: Rect, close: Rect, intro: Rect, facts: Rect, steps: { Step }, odds: Rect, done: Rect, stacked: boolean,
}

local function r(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x + 0.5), y = math.floor(y + 0.5), w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
end

-- The card in a W x H window. Three step tiles side by side (a short window or a wide one), or stacked as three rows
-- in a narrow portrait window. Every gap is 12 or more between tiles and 16 inside the card.
function PodHelp.howLayout(W: number, H: number, sz: HowSizes): How
	-- a short window (a phone held sideways) is tighter: one-line intro, smaller pictures, 12 inside and 8 between
	local compact = H < 420
	local pad, gap = if compact then 15 else 16, if compact then 8 else 12 -- 15: 12 inside the card, drawn edges included
	local tp = if compact then 6 else 8 -- inside a step tile
	local tg = 14 -- around the step tiles: each draws a 3 px outline, so 14 leaves 8 between drawn edges
	local btnH = math.max(sz.button, sz.touch)
	local headH = math.max(btnH, sz.heading)
	local stacked = W < 560
	local cw = math.min(W - 24, 640)
	-- compact: the intro line sits under the title, beside the close button, so the header row carries both
	local introH = if compact then sz.body + 4 else sz.body * 2 + 4
	local topH = if compact then math.max(headH, sz.heading + 4 + introH) else headH + 12 + introH
	local factsH = sz.label + 4
	local iconS = if compact then 32 else 48
	local tileH: number
	local tileW: number
	if stacked then
		tileW = cw - pad * 2
		tileH = math.max(iconS + 12, sz.label + sz.body * 2 + 18)
	else
		tileW = math.floor((cw - pad * 2 - tg * 2) / 3)
		tileH = tp + iconS + 4 + sz.label + 4 + sz.body * 2 + tp
	end
	local tilesH = if stacked then tileH * 3 + tg * 2 else tileH
	local ch = pad + topH + tg + tilesH + tg + factsH + 12 + btnH + pad
	if ch > H - 16 then
		ch = H - 16 -- the caller scrolls nothing here: the tests pin that every size fits
	end
	local card = r((W - cw) / 2, (H - ch) / 2, cw, ch)
	local ct = math.max(sz.touch, 44)
	local close = r(cw - pad - ct, pad, ct, ct)
	local title: Rect, intro: Rect
	if compact then
		title = r(pad, pad, close.x - 16 - pad, sz.heading)
		intro = r(pad, pad + sz.heading + 4, close.x - 16 - pad, introH)
	else
		title = r(pad, pad + (headH - sz.heading) / 2, close.x - 16 - pad, sz.heading)
		intro = r(pad, pad + headH + 12, cw - pad * 2, introH) -- 12: the close button draws 3 px outside its box
	end
	local top = pad + topH + tg
	local facts = r(pad, top + tilesH + tg, cw - pad * 2, factsH)
	local steps: { Step } = {}
	for i = 1, 3 do
		local bx, by
		if stacked then
			bx, by = pad, top + (i - 1) * (tileH + tg)
		else
			bx, by = pad + (i - 1) * (tileW + tg), top
		end
		local box = r(bx, by, tileW, tileH)
		local step: Step
		if stacked then
			local textX = box.x + 8 + iconS + 10
			step = {
				box = box, icon = r(box.x + 8, box.y + (tileH - iconS) / 2, iconS, iconS), number = r(box.x + 8, box.y + 4, 0, 0),
				title = r(textX, box.y + 6, box.x + box.w - 8 - textX, sz.label),
				body = r(textX, box.y + 6 + sz.label + 4, box.x + box.w - 8 - textX, sz.body * 2),
			}
		else
			step = {
				box = box, icon = r(box.x + (tileW - iconS) / 2, box.y + tp, iconS, iconS), number = r(box.x + 8, box.y + tp, 0, 0),
				title = r(box.x + 8, box.y + tp + iconS + 4, tileW - 16, sz.label),
				body = r(box.x + 8, box.y + tp + iconS + 4 + sz.label + 4, tileW - 16, sz.body * 2),
			}
		end
		steps[i] = step
	end
	local bw = math.min(220, math.floor((cw - pad * 2 - 16) / 2))
	local by = card.h - pad - btnH
	local done = r(cw - pad - bw, by, bw, btnH)
	local odds = r(done.x - 16 - bw, by, bw, btnH) -- 16: two buttons each draw 3 px outside their box
	return { card = card, title = title, close = close, intro = intro, facts = facts, steps = steps, odds = odds, done = done, stacked = stacked }
end

------------------------------------------------------------------------ the first-time walk
-- shop: arrow to the pod shop. buy: the buy button glows. nest: arrow to the Paint Nest while a pod hatches there.
-- collect: it is ready, so the arrow and the glow point at the nest again.
PodHelp.STEPS = { "shop", "buy", "nest", "collect" } :: { string }
PodHelp.FLAG = "podGuide" -- hatch.intros.podGuide, set once the guide has been shown (finished or skipped)

-- Whether to start the walk: never shown before, pods are open to this player, and they can afford a pod or a free
-- pod already sits in the nest (the starter pod); not while something else (a hatch, a card) is on screen.
function PodHelp.shouldStart(seen: boolean, shopOpen: boolean, canAfford: boolean, starterNested: boolean, busy: boolean): boolean
	return not seen and shopOpen and (canAfford or starterNested) and not busy
end

-- The step after `step` when `event` happens, or nil when nothing changes. Events: "shopOpened" (the pod panel opened:
-- the arrow has done its job), "bought" (a pod was bought and opened), "ready" (a nested pod is ready), "collected".
-- `nestBusy`: a pod is growing in the nest, so the walk goes on to it; otherwise buying ends the walk. "done" ends it.
function PodHelp.advance(step: string, event: string, nestBusy: boolean): string?
	if step == "shop" and event == "shopOpened" then
		return "buy"
	elseif step == "buy" and event == "bought" then
		return if nestBusy then "nest" else "done"
	elseif step == "nest" and event == "ready" then
		return "collect"
	elseif step == "collect" and event == "collected" then
		return "done"
	end
	return nil
end

return PodHelp
