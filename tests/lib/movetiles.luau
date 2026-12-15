--!strict
-- Shared by the HUD specs (ui_phone_hud, ui_hud7, ui_spacing): the touch sprint and auto-run tiles exactly as
-- src/Client/Movement/TouchButtons places them (MovementLayout.place in the HUD's design px), and the checks every
-- size must pass. Requires are relative to the caller in tests/.
local L = require("../../src/Client/UI/Layout")
local ML = require("../../src/Client/Movement/MovementLayout")
local Movement = require("../../src/Shared/Config/Movement")

local M = {}

M.TOP = 58 -- Roblox's top bar row, screen px (the HUD frame starts under it)

function M.tokens(info: any): any
	return ML.tokensFor(info, Movement.touchButton, L.SPACING)
end

-- Roblox's jump button for this HUD frame, in its design px: the frame is the screen under the top bar.
function M.jumpIn(info: any): any
	local s = info.scale
	local w, h = info.viewW * s, info.viewH * s + M.TOP
	local j = ML.robloxJump(w, h)
	return { x = j.x / s, y = (j.y - M.TOP) / s, w = j.w / s, h = j.h / s }
end

function M.place(info: any, hud: any): any
	return ML.place(info, L.keepOuts(info, true)[2], ML.avoidFrom(hud), M.tokens(info), M.jumpIn(info))
end

-- Pairs that never show together on a compact phone: the gate detail and the fan are tap-only drop-downs from the
-- HUD gui (DisplayOrder 10), drawn over the tiles' gui (9) while open.
function M.dropDowns(hud: any): { [string]: boolean }
	return if hud.compact then { utility = true, players = true } else {} -- the gate chip also stands (QA pass 9, v145)
end

local function gapPt(a: any, b: any, s: number): number
	local B = L.SPACING.hudBleed
	return ML.clearance(ML.drawn(a, B), ML.drawn(b, B)) * s
end
M.gapPt = gapPt

-- Every check for one HUD frame. `t` is the caller's tests/lib/t; returns the placement.
function M.check(t: any, name: string, info: any, hud: any): any
	local p = M.place(info, hud)
	local s = info.scale
	local hudGap = L.SPACING.hudGap[info.form] or 12
	t.ok(p.fits, name .. ": the movement tiles do not fit")
	local keep = L.keepOuts(info, true)[2]
	local zones = L.phoneZones(info)
	local skip = M.dropDowns(hud)
	for tn, r in { sprint = p.sprint, autoRun = p.autoRun } :: any do
		local who = name .. ": " .. tn .. " tile"
		t.ok(r.w * s >= 44 - 1e-9 and r.h * s >= 44 - 1e-9, who .. " under 44 pt")
		t.ok(math.abs(r.w - r.h) < 1e-9, who .. " is not square")
		t.ok(L.inside(r, info.viewW, info.viewH, info.margin), who .. " outside the safe area")
		t.ok(not L.overlaps(r, M.jumpIn(info)), who .. " on Roblox's jump button")
		if p.arrangement == "low" then
			-- QA pass 9, v145: the low column stands in the keep-out's right column, 12 pt clear of the jump button
			-- itself and of the fire button
			t.ok(ML.clearance(ML.drawn(r, L.SPACING.hudBleed), M.jumpIn(info)) * s >= 12 - 1e-6, who .. " closer than 12 pt to the jump button")
			t.ok(ML.clearance(ML.drawn(r, L.SPACING.hudBleed), L.fireButton(info)) * s >= 12 - 1e-6, who .. " closer than 12 pt to the fire button")
		else
			t.ok(not L.overlaps(r, keep), who .. " in the jump keep-out")
			-- design note: 12 pt between the drawn tile and the jump keep-out (the keep-out itself draws nothing)
			t.ok(ML.clearance(ML.drawn(r, L.SPACING.hudBleed), keep) * s >= 12 - 1e-6, who .. " closer than 12 pt to the jump keep-out")
		end
		t.ok(not L.overlaps(r, zones.stick), who .. " in the thumbstick zone")
		t.ok(not L.overlaps(r, hud.centre), who .. " in the centre box")
		for _, n in { "coins", "goal", "quest", "stage", "gateChip", "rail", "utility", "players", "xp", "more", "toasts", "tip", "paint", "goalTab" } do
			local o = hud[n]
			if o and o.w > 0 and o.h > 0 and not skip[n] then
				local d = gapPt(r, o, s)
				t.ok(d >= math.max(8, hudGap) - 1e-6, string.format("%s %.1f pt from %s", who, d, n))
			end
		end
	end
	t.ok(gapPt(p.sprint, p.autoRun, s) >= L.SPACING.tileGap - 1e-6, name .. ": the two tiles closer than the tile gap")
	return p
end

-- The tiles on a real screen (w x h, the HUD frame under the top bar) against Roblox's jump button and the
-- Blaster's fire button, in screen pt. The fire button is also tried 22 pt higher (Reticle adds a 36 px inset where
-- the top bar is now 58).
function M.checkScreen(t: any, name: string, w: number, h: number)
	local info = L.compute(w, h - M.TOP, true, nil)
	local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
	local p = M.place(info, hud)
	local s = info.scale
	local jump = ML.robloxJump(w, h)
	local fire = ML.reticleFire(jump)
	local fireHigh = { x = fire.x, y = fire.y - 22, w = fire.w, h = fire.h }
	for tn, r in { sprint = p.sprint, autoRun = p.autoRun } :: any do
		local d = ML.drawn(r, L.SPACING.hudBleed)
		local sr = { x = d.x * s, y = M.TOP + d.y * s, w = d.w * s, h = d.h * s }
		for bn, b in { jump = jump, fire = fire, fireHigh = fireHigh } :: any do
			local c = ML.clearance(sr, b)
			t.ok(c >= 8 - 1e-6, string.format("%s: %s tile %.1f pt from the %s button", name, tn, c, bn))
		end
		t.ok(sr.y + sr.h <= h and sr.x + sr.w <= w, name .. ": " .. tn .. " tile off screen")
	end
end

return M
