--!strict
-- Gamepad menu navigation rules. Pure: boxes in, a choice out. PadNav does the Roblox wiring.

local PadNavModel = {}

export type Item = { id: number, x: number, y: number, w: number, h: number, visible: boolean, selectable: boolean, primary: boolean?, close: boolean? }

-- Reading order: rows top to bottom (items whose tops are within half the smaller height share a row), then left to
-- right. Returns the id of the first usable item, or nil.
function PadNavModel.first(items: { Item }): number?
	local usable: { Item } = {}
	for _, it in items do
		if it.visible and it.selectable and it.w > 4 and it.h > 4 then
			table.insert(usable, it)
		end
	end
	table.sort(usable, function(a, b)
		local sameRow = math.abs(a.y - b.y) < math.min(a.h, b.h) / 2
		if sameRow then
			if a.x ~= b.x then
				return a.x < b.x
			end
			return a.id < b.id
		end
		return a.y < b.y
	end)
	return if usable[1] then usable[1].id else nil
end

local function usableOf(items: { Item }): { Item }
	local usable: { Item } = {}
	for _, it in items do
		if it.visible and it.selectable and it.w > 4 and it.h > 4 then
			table.insert(usable, it)
		end
	end
	return usable
end

-- The whole reading order (pass 9): rows top to bottom, left to right inside a row. This is the order the D-pad
-- walks when it steps through everything, and what the tests hold: every usable button appears exactly once.
function PadNavModel.order(items: { Item }): { number }
	local usable = usableOf(items)
	table.sort(usable, function(a, b)
		local sameRow = math.abs(a.y - b.y) < math.min(a.h, b.h) / 2
		if sameRow then
			if a.x ~= b.x then
				return a.x < b.x
			end
			return a.id < b.id
		end
		if a.y ~= b.y then
			return a.y < b.y
		end
		return a.id < b.id
	end)
	local out = {}
	for i, it in usable do
		out[i] = it.id
	end
	return out
end

-- Where selection starts when a panel opens: on its PRIMARY action (the green button) when it has one that can be
-- pressed, else the first button in reading order that is not the close button, else the close button.
function PadNavModel.start(items: { Item }): number?
	local order = PadNavModel.order(items)
	local byId: { [number]: Item } = {}
	for _, it in items do
		byId[it.id] = it
	end
	for _, id in order do
		if byId[id].primary then
			return id
		end
	end
	for _, id in order do
		if not byId[id].close then
			return id
		end
	end
	return order[1]
end

-- The item the D-pad moves to from `from` in a direction ("left", "right", "up", "down"): the nearest usable item
-- whose centre lies that way, preferring ones in line with it. nil at an edge (selection stays put).
function PadNavModel.neighbour(items: { Item }, from: number, dir: string): number?
	local cur: Item? = nil
	for _, it in items do
		if it.id == from then
			cur = it
		end
	end
	if not cur then
		return nil
	end
	local cx, cy = cur.x + cur.w / 2, cur.y + cur.h / 2
	local best, bestScore = nil, math.huge
	for _, it in usableOf(items) do
		if it.id ~= from then
			local dx, dy = it.x + it.w / 2 - cx, it.y + it.h / 2 - cy
			local along = if dir == "left" then -dx elseif dir == "right" then dx elseif dir == "up" then -dy else dy
			local across = if dir == "left" or dir == "right" then math.abs(dy) else math.abs(dx)
			if along > 1 then
				local score = along + across * 2.5 -- off-axis distance costs more: stay in the row or column
				if score < bestScore then
					best, bestScore = it.id, score
				end
			end
		end
	end
	return best
end

-- Is a face colour the primary action's? (green by brand role; "primary" is the kit's alias for it)
function PadNavModel.isPrimaryVariant(variant: any): boolean
	return variant == "green" or variant == "primary" or variant == "good"
end

-- LB and RB step through a panel's tabs and wrap round. dir is -1 (LB) or 1 (RB). nil when there are no tabs.
function PadNavModel.tabStep(current: number, count: number, dir: number): number?
	if count < 2 then
		return nil
	end
	return (current - 1 + dir) % count + 1
end

-- What a gamepad button does (pass 9). keys: ButtonL1 / ButtonR1 switch tabs in an open panel; with no panel
-- open, DPadLeft puts selection on the HUD rail and DPadRight on the utility row (after that the D-pad walks the
-- buttons as usual); ButtonB with a HUD button selected lets go of it. ButtonA is Roblox's own press, and B
-- closing a panel is Panels.requestClose. Returns the action name, or nil to pass the input on.
function PadNavModel.action(key: string, panelOpen: boolean, hasSelection: boolean): string?
	if panelOpen then
		if key == "ButtonL1" then
			return "tabPrev"
		elseif key == "ButtonR1" then
			return "tabNext"
		end
		return nil
	end
	if hasSelection then
		return if key == "ButtonB" then "clear" else nil -- the D-pad is moving the selection: leave it to Roblox
	end
	if key == "DPadLeft" or key == "ButtonY" then
		return "rail"
	elseif key == "DPadRight" then
		return "utility"
	end
	return nil
end

-- The selection ring (brand: thick, the brand blue, gently animated): a 5 px blue line with a 2 px white line
-- outside it so it reads on any colour, breathing between `min` and `max` thickness once every `period` seconds.
-- Reduced motion holds it still at `max`.
PadNavModel.ring = { thickness = 5, min = 4, max = 6, halo = 2, period = 1.4, inset = 4 }
function PadNavModel.ringThickness(t: number, reduced: boolean): number
	local r = PadNavModel.ring
	if reduced then
		return r.max
	end
	local phase = (math.sin(t / r.period * math.pi * 2) + 1) / 2
	return r.min + (r.max - r.min) * phase
end

-- What to do after a frame: "focus" when a panel just opened while the player is on a gamepad, "release" when it just
-- closed (so a stale selection does not eat the next press), else "none".
function PadNavModel.step(onGamepad: boolean, wasOpen: boolean, isOpen: boolean): string
	if isOpen and not wasOpen and onGamepad then
		return "focus"
	elseif wasOpen and not isOpen then
		return "release"
	end
	return "none"
end

-- Input types that count as "on a gamepad".
function PadNavModel.isGamepad(inputTypeName: string): boolean
	return string.sub(inputTypeName, 1, 7) == "Gamepad"
end

-- A full-screen decoration should never take focus: anything covering most of the window is skipped.
function PadNavModel.coversWindow(item: Item, winW: number, winH: number): boolean
	return item.w >= winW * 0.95 and item.h >= winH * 0.9
end

return PadNavModel
