--!strict
-- Navigation audit (pass 10): walks every panel in PanelNav.registry and reports taps from the HUD, the close
-- button's place, the keys that close it, stacking, touch targets and tab overflow at four screen sizes. Pure: layout
-- comes from Layout, Kit7 and Theme7; the host's runtime wiring is checked against its source text. Used by
-- tests/nav10_audit.spec.luau and tools/nav_audit.luau (which writes docs/nav10.md).
local fs = require("@lune/fs")
local T = require("../../src/Client/UI/Theme7")
local K = require("../../src/Client/UI/Kit7")
K.use(T)
local L = require("../../src/Client/UI/Layout")
local PanelNav = require("../../src/Client/UI/PanelNav")
local HudModel = require("../../src/Client/UI/HudModel")
local PanelClose = require("../../src/Client/UI/PanelClose")

local Audit = {}

Audit.SIZES = {
	{ name = "phone 667x375", w = 667, h = 375, touch = true },
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "tablet 1024x768", w = 1024, h = 768, touch = true },
	{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
}

local ISLAND_TABS = { "Puffmeadow", "Sugar Shelf", "Glassreach", "Thunderhead", "Rares" }
local TAB_LABELS: { [string]: { string } } = {
	index = ISLAND_TABS,
	map = { "Puffmeadow", "Sugar Shelf", "Glassreach", "Thunderhead" },
	daily = { "Daily", "Gifts", "Spin" },
	shop = { "Passes", "Boosts", "Eggs", "Blasters" },
	quests = { "Today", "Rush Stage 6", "Weekly" },
}

local function read(path: string): string
	return fs.readFile(path)
end

-- What the host's source does (the audit checks the code that is there, not a claim).
function Audit.host(): { [string]: boolean }
	local src = read("src/Client/UI/Panels/init.luau")
	local nav = read("src/Client/UI/PanelNav.luau")
	return {
		oneOpenName = select(2, string.gsub(src, "\nlocal openName", "")) == 1,
		openUsesDecision = string.find(src, "PanelNav.openDecision", 1, true) ~= nil,
		oneCloseButton = select(2, string.gsub(src, "closeHolder = ", "")) <= 2,
		escBound = string.find(src, "Enum.KeyCode.Escape", 1, true) ~= nil,
		padBBound = string.find(src, "Enum.KeyCode.ButtonB", 1, true) ~= nil,
		padBackBound = string.find(src, "Enum.KeyCode.ButtonSelect", 1, true) ~= nil,
		menuCloses = string.find(src, 'requestClose("menu")', 1, true) ~= nil,
		backdropCloses = string.find(src, 'requestClose("backdrop")', 1, true) ~= nil,
		tabMemory = string.find(src, "PanelNav.startTab", 1, true) ~= nil and string.find(src, "PanelNav.remember", 1, true) ~= nil,
		padRing = string.find(read("src/Client/UI/PadNav.luau"), "SelectionImageObject", 1, true) ~= nil,
		pressFeedback = string.find(read("src/Client/UI/UiKit.luau"), "Motion.press(face", 1, true) ~= nil,
		motionTimed = string.find(read("src/Client/UI/Motion.luau"), "PanelNav.OPEN_SECONDS", 1, true) ~= nil,
		toastShortcuts = string.find(read("src/Client/UI/Toasts.luau"), "PanelNav.toastGo", 1, true) ~= nil,
		hasNav = #nav > 0,
	}
end

export type PanelRow = {
	id: string, title: string, icon: string, route: string,
	tapsPhone: number?, tapsPc: number?, tapsTabWorstPhone: number?,
	closeCorner: string, closeKeys: string, stacks: boolean,
}

function Audit.panels(): { PanelRow }
	local rows: { PanelRow } = {}
	local h = Audit.host()
	local keys = "X, tap outside, Esc, menu, pad B" .. (if h.padBackBound then ", pad Back" else "")
	for _, e in PanelNav.registry do
		local worst = 1
		for i = 1, math.max(1, #e.tabs) do
			worst = math.max(worst, PanelNav.taps(e.id, true, i, 1) or 0)
		end
		table.insert(rows, {
			id = e.id, title = e.title, icon = e.icon, route = e.route,
			tapsPhone = PanelNav.taps(e.id, true, 1, 1), tapsPc = PanelNav.taps(e.id, false, 1, 1),
			tapsTabWorstPhone = if e.route == "rail" or e.route == "fan" then worst else nil,
			closeCorner = if e.noClose then "none (Collect closes it)" else PanelNav.CLOSE_CORNER,
			closeKeys = if e.noClose then "none" else keys,
			stacks = PanelNav.simulate({ { "open", e.id }, { "open", "settings" }, { "open", "shop" } }) > 1,
		})
	end
	return rows
end

export type SizeRow = {
	name: string, primary: number, fan: number, hudTilePt: number, closePt: number, tabPt: number,
	smallTargets: { string }, tabOverflow: { string },
}

function Audit.sizes(primaryCount: number?, utilityCount: number?): { SizeRow }
	local out: { SizeRow } = {}
	local nPrimary = primaryCount or 5
	local nUtil = utilityCount or 5
	for _, size in Audit.SIZES do
		local info = L.compute(size.w, size.h, size.touch, nil)
		local hud = L.hud(info, nPrimary, { quest = true, utility = nUtil, players = size.touch })
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false)
		local row: SizeRow = {
			name = size.name, primary = nPrimary, fan = nUtil + (if size.touch then 1 else 0),
			hudTilePt = hud.sideSize * info.scale, closePt = shell.close * info.scale, tabPt = shell.tabs * info.scale,
			smallTargets = {}, tabOverflow = {},
		}
		if size.touch then
			if row.hudTilePt < 44 - 1e-6 then
				table.insert(row.smallTargets, "HUD tile " .. string.format("%.1f", row.hudTilePt))
			end
			if row.closePt < 44 - 1e-6 then
				table.insert(row.smallTargets, "panel close " .. string.format("%.1f", row.closePt))
			end
			if row.tabPt < 44 - 1e-6 then
				table.insert(row.smallTargets, "tab row " .. string.format("%.1f", row.tabPt))
			end
		end
		-- tab rows: natural width of each label against the room (Kit7.tabRow narrows every tab by k when short)
		local b = K.bands(shell, true, false, 0)
		local px = T.type("label", info.form, info.scale) + 2
		local padX = T.component.chip.padX + 2
		local gap = K.pad(K.space("sibling"), K.bleed("tab"), K.bleed("tab"), "x")
		for _, e in PanelNav.registry do
			local labels = TAB_LABELS[e.id]
			if labels and not (e.id == "map" and info.form == "phone") then
				local total, withIcon = 0, if e.id == "shop" or e.id == "daily" or e.id == "quests" then 40 else 0
				for _, l in labels do
					total += #l * px * 0.58 + padX * 2 + withIcon
				end
				local avail = b.tabsW - gap * (#labels - 1)
				if total > avail * 1.0 then
					local k = avail / total
					if k < 0.85 then
						table.insert(row.tabOverflow, string.format("%s (%.0f%%)", e.id, k * 100))
					end
				end
			end
		end
		table.insert(out, row)
	end
	return out
end

-- Counts for the report: BEFORE is main 0e5aa587 (six primary, four utility), AFTER is this branch.
function Audit.summary(): { [string]: number }
	local rows = Audit.panels()
	local over2, taps = 0, 0
	for _, r in rows do
		if r.tapsTabWorstPhone then
			taps += 1
			if r.tapsTabWorstPhone > 2 then
				over2 += 1
			end
		end
	end
	local main = 0
	for _, g in HudModel.slotGroup do
		if g == "main" then
			main += 1
		end
	end
	return { primary = main, panels = #rows, hudPanels = taps, overTwoTaps = over2, closeKeys = #PanelNav.CLOSE_KEYS, sources = #PanelClose.SOURCES }
end

return Audit
