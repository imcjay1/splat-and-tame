--!strict
-- One rule for closing a panel, shared by every way of asking: the X button, a tap on the dim backdrop, Escape,
-- the Roblox menu opening, and B on a gamepad. QA round 3: the pod shop's X did nothing in one test and Escape had no
-- binding at all, because each route was wired on its own. Pure; Panels.requestClose is the one runtime entry.

local PanelClose = {}

PanelClose.SOURCES = { "x", "backdrop", "escape", "menu", "pad_b" }
-- Keys bound to close. Escape cannot always be sunk (Roblox opens its menu on it), so `menu` covers that case.
PanelClose.KEYS = { "Escape", "ButtonB", "ButtonSelect" }

local sourceSet: { [string]: boolean } = {}
for _, s in PanelClose.SOURCES do
	sourceSet[s] = true
end

function PanelClose.isSource(name: string): boolean
	return sourceSet[name] == true
end

function PanelClose.isCloseKey(keyName: string): boolean
	return table.find(PanelClose.KEYS, keyName) ~= nil
end

-- "close": a panel is open and this is a known source. "ignore": nothing to close, or an unknown source.
function PanelClose.decide(panelOpen: boolean, source: string): string
	if panelOpen and sourceSet[source] == true then
		return "close"
	end
	return "ignore"
end

-- Walk-up prompts (the pod stand's among them) are switched off while a panel is open. Their tap button sat under the
-- panel's top-right corner and swallowed clicks meant for the X, re-opening the shop instead of closing it.
function PanelClose.promptsEnabled(panelOpen: boolean): boolean
	return not panelOpen
end

return PanelClose
