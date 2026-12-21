--!strict
-- Paint Nest (pass 9, R9): what the nest shows. Pure: config, state and the clock come in, so Lune tests it
-- (tests/ui9_nest.spec.luau). The server decides everything (NestPod, CollectNest); this only reads the saved slots.
--   slots(nestState, cfg, highestStage, now)  each slot: locked, empty, growing (with time left) or ready
--   timeText(seconds)                         "9:41" under an hour, "7 h 05 min" above
--   chooser(W, H, sizes)                      the tier chooser card: Quick, Nap, Overnight side by side
--   panel(W, H, n, sizes)                     the Nest panel: one card per slot

local NestModel = {}

export type Tier = { id: string, minutes: number, luck: number, minRarity: string? }
export type Cfg = { tiers: { Tier }, slotStages: { number } }
export type Slot = {
	index: number,
	status: string, -- "locked" | "empty" | "growing" | "ready"
	opensAt: number, -- Stage.order that opens it
	eggId: string?, tierId: string?, readyAt: number?, left: number?, progress: number?,
}

function NestModel.tier(cfg: Cfg, id: string?): Tier?
	for _, t in cfg.tiers do
		if t.id == id then
			return t
		end
	end
	return nil
end

function NestModel.slots(nest: any, cfg: Cfg, highestStage: number, now: number): { Slot }
	local saved = if type(nest) == "table" and type(nest.slots) == "table" then nest.slots else {}
	local out: { Slot } = {}
	for i, order in cfg.slotStages do
		local s: Slot = { index = i, status = "locked", opensAt = order }
		local pod = saved[tostring(i)]
		if type(pod) == "table" then
			-- a nested pod always shows, even if the slot's stage rule changed since
			local tier = NestModel.tier(cfg, pod.tierId)
			local total = if tier then tier.minutes * 60 else 0
			local readyAt = (pod.startedAt or now) + total
			local left = math.max(0, readyAt - now)
			s.eggId, s.tierId, s.readyAt, s.left = pod.eggId, pod.tierId, readyAt, left
			s.progress = if total > 0 then math.clamp(1 - left / total, 0, 1) else 1
			s.status = if left <= 0 then "ready" else "growing"
		elseif highestStage >= order then
			s.status = "empty"
		end
		table.insert(out, s)
	end
	return out
end

-- How many slots can take a pod now, and how many are ready to open.
function NestModel.counts(list: { Slot }): (number, number)
	local free, ready = 0, 0
	for _, s in list do
		if s.status == "empty" then
			free += 1
		elseif s.status == "ready" then
			ready += 1
		end
	end
	return free, ready
end

-- Whether the pedestal offers its "Open nest" prompt: only while a nested pod is ready to open. Otherwise there is
-- nothing to do there, and the prompt card was the loudest thing in the spawn view: on an iPhone 14 it took the phone
-- HUD to 20.7 % and the centre box to 11 % (QA pass 9 m1, M3). Pods are nested from the pod shop's "Nest it"; the
-- pedestal's billboard still names the nest and counts a growing pod down.
function NestModel.promptOn(list: { Slot }): boolean
	for _, s in list do
		if s.status == "ready" then
			return true
		end
	end
	return false
end

-- The two lines on the pedestal's sign (pass 10): what is happening, and what is inside. "Ready! Tap to collect" when a
-- pod is ready; "Hatching... 3:12 left" for the soonest growing one; otherwise it says what the nest is for. `copy` has
-- readyBubble, readyIn ("{time}"), holds ("{pod}"), emptyBubble; nameOf(eggId) is the pod's display name.
export type Bubble = { line: string, sub: string? }
function NestModel.bubble(list: { Slot }, copy: { readyBubble: string, readyIn: string, holds: string, emptyBubble: string }, nameOf: (string) -> string?): Bubble
	local pick: Slot? = nil
	for _, s in list do
		if s.status == "ready" then
			pick = s
			break
		end
	end
	local line: string
	if pick then
		line = copy.readyBubble
	else
		pick = NestModel.soonest(list)
		if pick then
			line = (string.gsub(copy.readyIn, "{time}", NestModel.timeText((pick :: Slot).left or 0)))
		else
			return { line = copy.emptyBubble, sub = nil }
		end
	end
	local name = if (pick :: Slot).eggId then nameOf((pick :: Slot).eggId :: string) else nil
	return { line = line, sub = if name then (string.gsub(copy.holds, "{pod}", name)) else nil }
end

-- The slot that is ready first among the growing ones (for the pedestal's one line), or nil.
function NestModel.soonest(list: { Slot }): Slot?
	local best: Slot? = nil
	for _, s in list do
		if s.status == "growing" and (best == nil or (s.left or 0) < ((best :: Slot).left or 0)) then
			best = s
		end
	end
	return best
end

-- Pass 11 QA1: the pedestal sign is wordless. "empty": the pod icon and a bobbing arrow down at the nest; "growing":
-- a ring of lit dots (progress) round the pod and a clock ("3:12", "1:05:00"); "ready": the pod wobbles with a tick.
export type Glyph = { mode: string, eggId: string?, progress: number?, time: string? }
function NestModel.glyph(list: { Slot }): Glyph
	for _, s in list do
		if s.status == "ready" then
			return { mode = "ready", eggId = s.eggId }
		end
	end
	local g = NestModel.soonest(list)
	if g then
		return { mode = "growing", eggId = g.eggId, progress = g.progress or 0, time = NestModel.clockText(g.left or 0) }
	end
	return { mode = "empty" }
end

-- Digits only: "3:12", "1:05:00".
function NestModel.clockText(seconds: number): string
	local s = math.max(0, math.ceil(seconds - 1e-9))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

-- How many of `dots` ring dots are lit for a progress in 0..1.
function NestModel.litDots(progress: number, dots: number): number
	return math.clamp(math.floor(progress * dots + 1e-9), 0, dots)
end

function NestModel.timeText(seconds: number): string
	local s = math.max(0, math.ceil(seconds - 1e-9))
	if s >= 3600 then
		return string.format("%d h %02d min", s // 3600, (s % 3600) // 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

-- "10 min", "1 h", "8 h": the tier's length on its card.
function NestModel.lengthText(minutes: number): string
	if minutes >= 60 and minutes % 60 == 0 then
		return string.format("%d h", minutes // 60)
	elseif minutes >= 60 then
		return string.format("%d h %d min", minutes // 60, minutes % 60)
	end
	return string.format("%d min", minutes)
end

function NestModel.luckText(luck: number): string
	if luck == math.floor(luck) then
		return string.format("x%d luck", luck)
	end
	return (string.gsub(string.format("x%.2f", luck), "0$", "")) .. " luck"
end

------------------------------------------------------------------------ layouts
export type Rect = { x: number, y: number, w: number, h: number }
local function r(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end
export type Sizes = { heading: number, value: number, label: number, button: number, touch: number }
export type TierCard = { card: Rect, name: Rect, time: Rect, luck: Rect, floor: Rect, button: Rect }
export type Chooser = { card: Rect, title: Rect, intro: Rect, close: Rect, tiers: { TierCard } }

NestModel.GAP = 20 -- card | card: 12 drawn with a 3 pt outline each side and room

-- The tier chooser over a W x H window: a header (title, close), one intro line, then n tier cards in a row.
function NestModel.chooser(W: number, H: number, n: number, sz: Sizes): Chooser
	local pad = 16
	local cw = math.min(W - 24, 760)
	local btnH = math.max(sz.button, sz.touch)
	local headH = math.max(sz.touch, sz.heading)
	local cardPad = 12
	local tierH = cardPad + sz.heading + 6 + sz.value + 6 + sz.label + 4 + sz.label + 12 + btnH + cardPad
	-- short windows (landscape phones): the intro line sits under the title inside the header row
	local stacked = sz.heading + 4 + sz.label <= headH and pad + headH + 12 + sz.label + 16 + tierH + 5 + pad > H - 16
	local ch = math.min(H - 16, pad + headH + (if stacked then 0 else 12 + sz.label) + 16 + tierH + 5 + pad)
	local card = r((W - cw) / 2, (H - ch) / 2, cw, ch)
	local close = r(cw - pad - sz.touch, pad, sz.touch, sz.touch)
	local title, intro, y
	if stacked then
		local ty = pad + (headH - (sz.heading + 4 + sz.label)) / 2
		title = r(pad, ty, close.x - 16 - pad, sz.heading)
		intro = r(pad, ty + sz.heading + 4, close.x - 16 - pad, sz.label)
		y = pad + headH + 16
	else
		title = r(pad, pad + (headH - sz.heading) / 2, close.x - 16 - pad, sz.heading)
		intro = r(pad, pad + headH + 12, cw - pad * 2, sz.label)
		y = intro.y + sz.label + 16
	end
	local count = math.max(1, n)
	local tw = math.floor((cw - pad * 2 - (count - 1) * NestModel.GAP) / count)
	local tiers: { TierCard } = {}
	for i = 1, count do
		local x = pad + (i - 1) * (tw + NestModel.GAP)
		local inner = tw - cardPad * 2
		local ny = y + cardPad
		local ty = ny + sz.heading + 6
		local ly = ty + sz.value + 6
		local fy = ly + sz.label + 4
		tiers[i] = {
			card = r(x, y, tw, tierH),
			name = r(x + cardPad, ny, inner, sz.heading),
			time = r(x + cardPad, ty, inner, sz.value),
			luck = r(x + cardPad, ly, inner, sz.label),
			floor = r(x + cardPad, fy, inner, sz.label),
			button = r(x + cardPad, y + tierH - cardPad - btnH, inner, btnH),
		}
	end
	return { card = card, title = title, intro = intro, close = close, tiers = tiers }
end

export type SlotCard = { card: Rect, art: Rect, name: Rect, status: Rect, bar: Rect, button: Rect }
-- The Nest panel body (W x H): one card per slot, side by side; the art on top, the tier name, the status line, a
-- progress bar while it grows and the action button at the foot.
function NestModel.panel(W: number, H: number, n: number, sz: Sizes): { SlotCard }
	local count = math.max(1, n)
	local gap = NestModel.GAP
	local cw = math.min(260, math.floor((W - 8 - (count - 1) * gap) / count))
	local rowW = count * cw + (count - 1) * gap
	local x0 = math.floor((W - rowW) / 2)
	local btnH = math.max(sz.button, sz.touch)
	local pad = 12
	local ch = math.min(H - 12, 360)
	local fixed = pad + sz.heading + 6 + sz.label + 12 + 12 + 14 + btnH + pad
	local art = math.max(40, math.min(cw - pad * 2, ch - fixed - 8))
	local out: { SlotCard } = {}
	for i = 1, count do
		local x = x0 + (i - 1) * (cw + gap)
		local ay = pad
		local ny = ay + art + 8
		local sy = ny + sz.heading + 6
		local by = sy + sz.label + 12
		out[i] = {
			card = r(x, 0, cw, ch),
			art = r(x + (cw - art) / 2, ay, art, art),
			name = r(x + pad, ny, cw - pad * 2, sz.heading),
			status = r(x + pad, sy, cw - pad * 2, sz.label),
			bar = r(x + pad, by, cw - pad * 2, 12),
			button = r(x + pad, ch - pad - btnH, cw - pad * 2, btnH),
		}
	end
	return out
end

-- Whether a nest pedestal is the local player's (NestSpot draws its board and "Open nest" prompt only on theirs).
-- spotPlot: the pedestal's own PlotIndex attribute (hub.json markers carry it); inPlots / inMyPlot: where it sits in
-- Workspace.Plots; myPlot: the player's PlotIndex attribute. The pedestal's own index wins: every plot has a nest, and
-- another plot's must never offer its prompt (owner, v140: "Open nest" on the Puff Bridge). A pedestal with no index
-- outside every plot is a shared hub one: everyone's.
function NestModel.spotIsMine(spotPlot: any, inPlots: boolean, inMyPlot: boolean, myPlot: any): boolean
	if type(spotPlot) == "number" then
		return type(myPlot) == "number" and spotPlot == myPlot
	end
	if inPlots then
		return inMyPlot
	end
	return true
end

return NestModel
