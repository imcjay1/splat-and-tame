--!strict
local t = require("./lib/t")
local TL = require("../src/Client/UI/CinematicTimeline")
local Fx = require("../src/Client/UI/CinematicFx")
local Cel = require("../src/Client/UI/Celebration")
local Rarities = require("../src/Shared/Config/Rarities")

local function planFor(r: any, over: any?): any
	local o: any = { cinematic = r.cinematic, seconds = r.cinematicSeconds, rank = r.rank, repeatTame = false, skipSetting = false, lowEffects = false }
	if over then
		for k, v in over do
			o[k] = v
		end
	end
	return TL.plan(o)
end

local byId: { [string]: any } = {}
for _, r in Rarities do
	byId[r.id] = r
end

t.test("presets escalate: no column drops as the rank rises", function()
	local cols = { "coins", "confetti", "flashPeak", "rays" } -- vignette follows the spec table, which dips at Legendary
	for rank = 2, 7 do
		local a, b = Cel.forRank(rank - 1), Cel.forRank(rank)
		for _, c in cols do
			t.ok((b :: any)[c] >= (a :: any)[c], c .. " at rank " .. rank)
		end
		t.ok(b.coins > a.coins or rank == 7, "coins strictly rise until the top")
	end
	t.eq(Cel.forRank(1).coins, 5)
	t.eq(Cel.forRank(2).coins, 6)
	t.eq(Cel.forRank(3).coins, 8)
	t.eq(Cel.forRank(4).coins, 10)
	t.eq(Cel.forRank(5).coins, 16)
	t.eq(Cel.forRank(6).coins, 20)
end)

t.test("only Legendary and up hide the HUD, letterbox and slam", function()
	for rank = 1, 4 do
		local p = Cel.forRank(rank)
		t.eq(p.hudHidden, false)
		t.eq(p.letterbox, false)
		t.eq(p.tierSlam, false)
	end
	for rank = 5, 7 do
		local p = Cel.forRank(rank)
		t.eq(p.hudHidden, true)
		t.eq(p.letterbox, true)
		t.eq(p.tierSlam, true)
	end
end)

t.test("reduced motion: no confetti, no shake, no slam, no slow motion, flash capped; low effects halve confetti", function()
	for rank = 1, 7 do
		local p = Cel.forRank(rank, { reduced = true })
		t.eq(p.confetti, 0)
		t.eq(p.slamShake, 0)
		t.eq(p.slowMo, false)
		t.eq(p.tierSlam, false)
		t.ok(p.flashPeak <= 0.35)
		local lo = Cel.forRank(rank, { lowEffects = true })
		t.eq(lo.confetti, math.floor(Cel.forRank(rank).confetti / 2))
		t.eq(lo.rays, 0)
		t.ok(lo.coins <= 5)
	end
end)

t.test("the first tame is a Common with Rare extras and 18 coins", function()
	local p = Cel.forRank(1, { isFirst = true })
	t.eq(p.coins, 18)
	t.eq(p.confetti, 12)
	t.eq(p.shine, true)
	t.eq(p.iconPop, true)
	t.eq(Cel.forRank(3, { isFirst = true }).coins, 8, "only Common and Uncommon are lifted")
end)

t.test("every tier's events are sorted, in range, and pair hide with show", function()
	for _, r in Rarities do
		local plan = planFor(r)
		local preset = Cel.forRank(r.rank)
		local ev = Fx.events(plan, preset, if r.rank >= 4 then 5000 else nil)
		local last = -1
		local hides, shows = 0, 0
		for _, e in ev do
			t.ok(e.t >= last, r.id .. " sorted")
			t.ok(e.t >= 0 and e.t <= plan.total + 1e-9, r.id .. " " .. e.kind .. " in range")
			last = e.t
			if e.kind == "hudHide" then
				hides += 1
			elseif e.kind == "hudShow" then
				shows += 1
			end
		end
		t.eq(hides, shows, r.id .. " hide and show balance")
		t.eq(hides, if r.rank >= 5 then 1 else 0, r.id .. " HUD hidden only from Legendary")
	end
end)

t.test("Mythic and Secret fake-out ticks: 3 and 5, ascending, before the flash; crackle from the 4th", function()
	local m = planFor(byId.Mythic)
	local s = planFor(byId.Secret)
	t.eq(#Fx.ticks(m), 3)
	t.eq(#Fx.ticks(s), 5)
	for _, plan in { m, s } do
		local prev = 0
		for _, at in Fx.ticks(plan) do
			t.ok(at > prev and at < plan.flashStart, "tick inside the fake-out")
			prev = at
		end
	end
	local crackles = 0
	for _, e in Fx.events(s, Cel.forRank(7), 250000) do
		if e.kind == "crackle" then
			crackles += 1
		end
	end
	t.eq(crackles, 2)
	t.eq(Fx.tickIndex(m, 0.5), 0)
	t.eq(Fx.tickIndex(m, m.flashStart - 0.01), 3)
end)

t.test("Mythic shot timings match the spec table", function()
	local plan = planFor(byId.Mythic)
	local ev = Fx.events(plan, Cel.forRank(6), 5000)
	local at: { [string]: number } = {}
	for _, e in ev do
		if at[e.kind] == nil then
			at[e.kind] = e.t
		end
	end
	t.near(at.blobs, 3.05, 1e-9)
	t.near(at.slam, 3.1, 1e-9)
	t.near(at.rays, 4.0, 1e-9)
	t.near(at.cardTitle, 4.6, 1e-9)
	t.near(at.confetti, 4.7, 1e-9)
	t.near(at.shine, 5.3, 1e-9)
	t.near(at.hudShow, plan.total - 0.4, 1e-9)
end)

t.test("layers: letterbox and vignette ramp in, out by the end; Secret is darker and more desaturated", function()
	local m, s = planFor(byId.Mythic), planFor(byId.Secret)
	local pm, ps = Cel.forRank(6), Cel.forRank(7)
	local l0 = Fx.layers(m, pm, 0, false)
	local l1 = Fx.layers(m, pm, 1.0, false)
	local lEnd = Fx.layers(m, pm, m.total, false)
	t.eq(l0.letterbox, 0)
	t.near(l1.letterbox, 1, 1e-9)
	t.near(l1.vignette, 0.55, 1e-9)
	t.near(l1.saturation, -0.35, 1e-9)
	t.near(lEnd.vignette, 0, 1e-9)
	t.near(lEnd.letterbox, 0, 1e-9)
	local sl = Fx.layers(s, ps, 1.0, false)
	t.near(sl.vignette, 0.7, 1e-9)
	t.near(sl.saturation, -0.6, 1e-9)
	t.ok(Fx.layers(s, ps, 1.5, false).skyDim < 0, "Secret pre-darkens the sky")
	t.eq(Fx.layers(m, pm, 1.5, false).skyDim, 0)
	-- saturation is restored at the flash
	t.ok(math.abs(Fx.layers(m, pm, m.flashStart + 0.3, false).saturation) < 1e-9)
end)

t.test("the edge glow follows the fake-out colour then settles on the tier", function()
	local m = planFor(byId.Mythic)
	local pm = Cel.forRank(6)
	local ticks = Fx.ticks(m)
	for i, at in ticks do
		local e = Fx.layers(m, pm, at + 0.01, false).edge
		t.eq(e.rarity, m.fakeOut[i])
		t.near(e.amount, 0.6, 1e-9)
	end
	local after = Fx.layers(m, pm, m.flashEnd + 0.1, false).edge
	t.eq(after.rarity, "Mythic")
	t.ok(after.amount > 0 and after.amount <= 0.4)
end)

t.test("Secret double flash: white 1.0, black 0.6, then aurora fading; reduced is one capped aurora flash", function()
	local s = planFor(byId.Secret)
	local ps = Cel.forRank(7)
	local f = function(dt: number, reduced: boolean): any
		return Fx.layers(s, ps, s.flashStart + dt, reduced).flash
	end
	t.eq((f(0.09, false)).mode, "white")
	t.near((f(0.09, false)).alpha, 1, 1e-9)
	t.eq((f(0.15, false)).mode, "black")
	t.near((f(0.15, false)).alpha, 0.6, 1e-9)
	t.eq((f(0.3, false)).mode, "aurora")
	t.ok((f(0.3, false)).alpha > 0.5)
	t.ok((f(0.79, false)).alpha < 0.1)
	for _, dt in { 0.02, 0.1, 0.2, 0.4 } do
		local r = f(dt, true)
		t.ok(r.alpha <= 0.35 + 1e-9, "capped at " .. dt)
		t.eq(r.mode, "aurora")
	end
	-- Mythic: white then tier, never black
	local m = planFor(byId.Mythic)
	local pm = Cel.forRank(6)
	t.eq(Fx.layers(m, pm, m.flashStart + 0.09, false).flash.mode, "white")
	t.eq(Fx.layers(m, pm, m.flashStart + 0.3, false).flash.mode, "tier")
	t.ok(Fx.layers(m, pm, m.flashStart + 0.3, true).flash.alpha <= 0.35 + 1e-9)
end)

t.test("slam: 2.4 to 1 over 0.18 s then a decaying shake; none in reduced motion", function()
	local s0 = Fx.slam(0, 2.4, 0.18, 6, false)
	t.near(s0, 2.4, 1e-9)
	local s1 = Fx.slam(0.18, 2.4, 0.18, 6, false)
	t.near(s1, 1, 1e-9)
	local _, shake = Fx.slam(0.25, 2.4, 0.18, 6, false)
	t.ok(math.abs(shake) <= 6)
	local _, none = Fx.slam(0.5, 2.4, 0.18, 6, false)
	t.eq(none, 0)
	local rs, rk = Fx.slam(0.05, 2.4, 0.18, 6, true)
	t.eq(rs, 1)
	t.eq(rk, 0)
end)

t.test("centre tier word hands over to the card", function()
	local m = planFor(byId.Mythic)
	local pm = Cel.forRank(6)
	t.eq(Fx.layers(m, pm, 2.0, false).title.alpha, 0)
	t.ok(Fx.layers(m, pm, 3.5, false).title.alpha > 0.99)
	t.near(Fx.layers(m, pm, m.cardStart + 0.3, false).title.alpha, 0, 1e-9)
	-- reduced: it fades in rather than slamming
	local r = Fx.layers(m, pm, m.flashStart + 0.15, true).title
	t.ok(r.alpha > 0 and r.alpha < 1)
	t.eq(r.scale, 1)
end)

t.test("card pose: Pop slides from -40 px, Epic and up scale in, all exit by the end", function()
	local common = planFor(byId.Common)
	local pc = Cel.forRank(1)
	local p0 = Fx.cardPose(common, pc, common.cardStart, false)
	t.near(p0.dy, -40, 1e-9)
	t.near(p0.alpha, 0, 1e-9)
	local mid = Fx.cardPose(common, pc, common.total * 0.6, false)
	t.near(mid.dy, 0, 1e-9)
	t.near(mid.alpha, 1, 1e-9)
	t.near(Fx.cardPose(common, pc, common.total, false).alpha, 0, 1e-9)

	local epic = planFor(byId.Epic)
	local pe = Cel.forRank(4)
	local e0 = Fx.cardPose(epic, pe, epic.cardStart, false)
	t.near(e0.scale, 0.6, 1e-9)
	local e1 = Fx.cardPose(epic, pe, epic.cardStart + 0.3, false)
	t.near(e1.scale, 1, 1e-9)
	-- back overshoot in motion, none when reduced
	local peak = 0
	for i = 0, 30 do
		peak = math.max(peak, Fx.cardPose(epic, pe, epic.cardStart + i * 0.01, false).scale)
	end
	t.ok(peak > 1.0)
	for i = 0, 30 do
		t.ok(Fx.cardPose(epic, pe, epic.cardStart + i * 0.01, true).scale <= 1 + 1e-9)
	end
	local myth = planFor(byId.Mythic)
	t.near(Fx.cardPose(myth, Cel.forRank(6), myth.cardStart, false).scale, 0.7, 1e-9)
end)

t.test("Rare edge glow is 0.5 s in and 0.5 s out; Epic is vignette plus edge for 0.8 s", function()
	local rare = planFor(byId.Rare)
	local pr = Cel.forRank(3)
	t.near(Fx.layers(rare, pr, rare.cardStart + 0.5, false).edge.amount, 0.3, 1e-9)
	t.near(Fx.layers(rare, pr, rare.cardStart + 1.0, false).edge.amount, 0, 1e-9)
	t.eq(Fx.layers(rare, pr, rare.cardStart + 0.3, false).edge.rarity, "Rare")
	local epic = planFor(byId.Epic)
	local pe = Cel.forRank(4)
	local peakL = Fx.layers(epic, pe, epic.flashStart + 0.15, false)
	t.near(peakL.vignette, 0.6, 1e-9)
	t.near(peakL.edge.amount, 0.5, 1e-9)
	t.near(Fx.layers(epic, pe, epic.flashStart + 0.15 + 0.8, false).edge.amount, 0, 1e-9)
end)

return t.finish()
