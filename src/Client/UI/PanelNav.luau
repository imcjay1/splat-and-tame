--!strict
-- Navigation rules for the panels (pass 10, nav10). Pure: the panel host (Panels/init), the toasts and the HUD read
-- these, and tests/nav10_audit.spec.luau walks them at four screen sizes. Nothing here touches Roblox.
--
--   registry     every panel: how a player reaches it from the HUD, its tabs, its title and icon keys
--   openDecision what Panels.open does when asked for a panel while another (or the same) is open: panels never stack
--   tab memory   each panel reopens on the tab the player used last (never a locked tab, never past the last tab)
--   toastGo      toasts that carry a one-tap shortcut to the panel (and tab) they are about
--   badgeCount   a red dot only when there is something to act on

local PanelNav = {}

------------------------------------------------------------------------ motion
-- One timing for every panel: opens in 0.2 s, closes in 0.16 s (brief: 0.15 to 0.2 s). Motion.open and
-- Motion.close read these.
PanelNav.OPEN_SECONDS = 0.2
PanelNav.CLOSE_SECONDS = 0.16
PanelNav.MIN_SECONDS, PanelNav.MAX_SECONDS = 0.15, 0.2

-- The resting position an open slides to. A second open that starts while the first slide is still running reads the
-- window's CURRENT (displaced, mid-slide) position as its rest, offsets it again and slides there: every open pushed the
-- window further out (the egg altar's Window y went from 16k to 27k, pre-publish 1). `pending` is the rest the unfinished
-- open recorded and `age` how long ago; while that open could still be running it wins.
function PanelNav.openBase<T>(pending: T?, age: number, current: T): T
	if pending ~= nil and age < PanelNav.OPEN_SECONDS + 0.1 then
		return pending
	end
	return current
end

------------------------------------------------------------------------ one close, same corner
-- Every route that closes a panel (PanelClose.SOURCES): the X in the header's top-right corner, a tap outside, Escape,
-- the Roblox menu, and gamepad B (also the gamepad's Back / Select button, which Roblox sends as ButtonSelect).
PanelNav.CLOSE_CORNER = "top-right"
PanelNav.CLOSE_KEYS = { "Escape", "ButtonB", "ButtonSelect" }

------------------------------------------------------------------------ registry
export type Entry = {
	id: string,
	route: string, -- "rail" (a primary HUD button), "fan" (under More), "more" (the More button), "world" (a stand or prompt in the world), "auto" (opens itself)
	hud: string?, -- the HUD slot id that opens it
	tabs: { string }, -- tab names in order (empty: no tab row)
	icon: string, -- the ui7 header icon key
	title: string, -- the header title (the player-facing word)
	popup: boolean?, -- a compact card; no tab row
	noClose: boolean?, -- the X is hidden; the panel closes itself (welcome back)
	empty: string?, -- the Copy key of its friendly empty state, when it has one
}

PanelNav.registry = {
	{ id = "quests", route = "rail", hud = "quests", tabs = { "Today", "Rush", "Weekly" }, icon = "quests", title = "Quests", empty = "quests.empty" },
	{ id = "pets", route = "rail", hud = "pets", tabs = {}, icon = "pets", title = "Pets", empty = "pets.empty" },
	{ id = "skills", route = "rail", hud = "skills", tabs = {}, icon = "skills", title = "Skills" },
	{ id = "index", route = "rail", hud = "index", tabs = {}, icon = "index", title = "Index" }, -- one tab per island, then Rares
	{ id = "shop", route = "rail", hud = "shop", tabs = { "Passes", "Boosts", "Eggs", "Blasters" }, icon = "shop", title = "Shop", empty = "panels.eggsEmpty" },
	{ id = "map", route = "fan", hud = "map", tabs = {}, icon = "map", title = "Stage Map" }, -- one tab per island
	{ id = "daily", route = "fan", hud = "daily", tabs = { "Daily", "Gifts", "Spin" }, icon = "daily", title = "Daily" },
	{ id = "rebirth", route = "fan", hud = "rebirth", tabs = {}, icon = "rebirth", title = "Rebirth" },
	{ id = "settings", route = "fan", hud = "settings", tabs = {}, icon = "settings", title = "Settings" },
	-- pass 10, v157: on touch phones the More button opens this sheet of the "fan" tiles (Panels/More)
	{ id = "more", route = "more", tabs = {}, icon = "plus", title = "More" },
	{ id = "eggs", route = "world", tabs = {}, icon = "egg", title = "Pods" },
	{ id = "nest", route = "world", tabs = {}, icon = "egg", title = "Paint Nest" },
	{ id = "stageEgg", route = "world", tabs = {}, icon = "egg", title = "Egg Altar" },
	{ id = "unlock", route = "world", tabs = {}, icon = "island", title = "Unlock", popup = true },
	{ id = "offline", route = "auto", tabs = {}, icon = "clock", title = "Welcome back", popup = true, noClose = true },
} :: { Entry }

function PanelNav.entry(id: string): Entry?
	for _, e in PanelNav.registry do
		if e.id == id then
			return e
		end
	end
	return nil
end

-- Taps from the HUD to see a panel's first screen. `phone`: a compact phone, where the utility tiles sit under the
-- More button (one extra tap). World panels and auto panels cost no HUD taps (a walk-up prompt or none).
-- `tab`: the tab wanted (nil or 1 is the first). `remembered`: the panel reopens on that tab, so it costs no tap.
function PanelNav.taps(id: string, phone: boolean, tab: number?, remembered: number?): number?
	local e = PanelNav.entry(id)
	if not e or e.route == "world" or e.route == "auto" then
		return nil
	end
	-- "fan": under More on a phone (More, then the tile on the More sheet); "more": the More button itself
	local n = if e.route == "fan" and phone then 2 else 1
	local want = tab or 1
	if want > 1 and (remembered or 1) ~= want then
		n += 1
	end
	return n
end

------------------------------------------------------------------------ never two panels
-- What asking for panel `want` does while `current` is open (nil: none is). The host keeps exactly one open name, so
-- a second open swaps the content in place ("switch"), the same button again closes ("toggle"), and nothing stacks.
-- `reopen`: a panel that reopens itself when asked again (the pod shop restocks its content).
function PanelNav.openDecision(current: string?, want: string, reopen: boolean?): string
	if current == nil then
		return "open"
	end
	if current == want then
		return if reopen == true then "refresh" else "toggle"
	end
	return "switch"
end

-- How many panels are open after a run of open/close requests: the host's rule applied to a script, for the tests.
-- steps: { { "open", "shop" }, { "close" }, ... }. Returns the largest number open at once.
function PanelNav.simulate(steps: { { string } }): number
	local current: string? = nil
	local open, peak = 0, 0
	for _, s in steps do
		if s[1] == "open" then
			local d = PanelNav.openDecision(current, s[2] :: string, false)
			if d == "open" or d == "switch" then
				current = s[2]
				open = 1
			elseif d == "toggle" then
				current = nil
				open = 0
			end
		elseif s[1] == "close" then
			current = nil
			open = 0
		end
		peak = math.max(peak, open)
	end
	return peak
end

------------------------------------------------------------------------ tab memory
export type Memory = { [string]: number }

function PanelNav.newMemory(): Memory
	return {}
end

function PanelNav.remember(mem: Memory, id: string, tab: number)
	if tab >= 1 then
		mem[id] = math.floor(tab)
	end
end

-- The tab a panel opens on. `asked`: a tab the caller named (a toast shortcut, the Map's current island), which
-- always wins. Otherwise the remembered one, kept only while it still exists and is not locked; else the first tab.
-- `locked`: { [tabIndex]: true }.
function PanelNav.startTab(mem: Memory, id: string, asked: number?, tabCount: number, locked: { [number]: boolean }?): number
	if asked ~= nil then
		return math.clamp(math.floor(asked), 1, math.max(1, tabCount))
	end
	local m = mem[id]
	if m == nil or m < 1 or m > tabCount then
		return 1
	end
	if locked and locked[m] then
		return 1
	end
	return m
end

-- Panels whose first tab is chosen by the world, not by habit: the Map opens on the island the player is on, and the
-- Index on the island they are tackling. Their callers pass `tab`, so memory only fills in when none is given.

------------------------------------------------------------------------ toast shortcuts
-- A toast key (the queue's key, which may carry "|text") -> where a tap on the toast goes. `tabName` is resolved to
-- an index against the shop's tab list by the caller (tabIndex).
export type Go = { panel: string, tabName: string?, tab: number? }

PanelNav.TOAST_GO = {
	blasterReveal = { panel = "shop", tabName = "Blasters" }, -- "New blaster in the shop: Name"
	nest = { panel = "nest" }, -- "A pod is ready to open"
	QuestComplete = { panel = "quests", tab = 1 },
	QuestsRefreshed = { panel = "quests", tab = 1 },
	DailyGiftReady = { panel = "daily", tab = 1 },
	IndexMilestone = { panel = "index" },
	IndexRewardClaimed = nil,
} :: { [string]: Go }

function PanelNav.toastGo(key: string): Go?
	local base = string.match(key, "^([^|]*)") or key
	return PanelNav.TOAST_GO[base]
end

-- The tab index for a name in a list of tab names (the shop's ShopModel.TABS).
function PanelNav.tabIndex(names: { string }, name: string?): number?
	if name == nil then
		return nil
	end
	return table.find(names, name)
end

------------------------------------------------------------------------ badges
-- A red dot or count shows only for something the player can act on right now, and only after the feature's unlock
-- moment has been announced. 0 hides it; it clears the moment the action is done because the count is read live.
function PanelNav.badgeCount(actionable: number?, announced: boolean): number
	if not announced then
		return 0
	end
	return math.max(0, math.floor(actionable or 0))
end

return PanelNav
