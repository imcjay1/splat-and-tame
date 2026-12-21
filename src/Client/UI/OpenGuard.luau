--!strict
-- QA4 (Studio, 21 Dec: the full-screen Skill Tree opened by itself at level 3, over the stand's buy panel).
-- Root cause: the XP bar (with its level badge) is one big button docked just under the walk-up BuyPanel, and the
-- HUD goal card ("spend your points" at level 3) opens the tree on a tap. A Buy press that landed on the panel's edge,
-- or a second tap after the Buy button changed under the finger (level 3 came from that very buy), fell through to
-- the XP bar or the goal card and opened the full-screen tree.
-- Rule: a full-screen panel opens only from a deliberate tap, never while another panel or the BuyPanel is up, and
-- never within QUIET seconds of the BuyPanel showing, hiding or buying (a fall-through tap). Pure: Lune tests it.
local OpenGuard = {}

OpenGuard.QUIET = 0.75 -- seconds after any BuyPanel activity during which nothing full-screen opens from a tap

export type Ctx = {
	deliberate: boolean, -- a real press on the opener (Activated / prompt Triggered), not code
	otherPanel: string?, -- the panel open now (nil = none)
	target: string, -- the panel asked for
	buyPanelOpen: boolean,
	sinceBuyPanel: number, -- seconds since the BuyPanel last showed, hid or bought (math.huge = never)
}

function OpenGuard.allow(c: Ctx): (boolean, string)
	if not c.deliberate then
		return false, "auto"
	end
	if c.otherPanel ~= nil and c.otherPanel ~= c.target then
		return false, "panel"
	end
	if c.buyPanelOpen then
		return false, "buyPanel"
	end
	if c.sinceBuyPanel < OpenGuard.QUIET then
		return false, "fallThrough"
	end
	return true, "ok"
end

-- Runtime probes (UI.client / BuyPanel fill these in; the defaults allow everything so Lune can load callers).
local probes = {
	current = function(): string?
		return nil
	end,
	buyPanelOpen = function(): boolean
		return false
	end,
	sinceBuyPanel = function(): number
		return math.huge
	end,
}

function OpenGuard.setProbes(p: { current: (() -> string?)?, buyPanelOpen: (() -> boolean)?, sinceBuyPanel: (() -> number)? })
	for k, fn in p :: any do
		(probes :: any)[k] = fn
	end
end

-- The live check for a deliberate tap asking for `target`.
function OpenGuard.tapMayOpen(target: string): boolean
	local ok = OpenGuard.allow({
		deliberate = true, otherPanel = probes.current(), target = target,
		buyPanelOpen = probes.buyPanelOpen(), sinceBuyPanel = probes.sinceBuyPanel(),
	})
	return ok
end

return OpenGuard
