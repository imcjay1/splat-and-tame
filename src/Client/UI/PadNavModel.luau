--!strict
-- Gamepad menu navigation rules. Pure: boxes in, a choice out. PadNav does the Roblox wiring.

local PadNavModel = {}

export type Item = { id: number, x: number, y: number, w: number, h: number, visible: boolean, selectable: boolean }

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
