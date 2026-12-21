--!strict
-- Pass 11 pet popups (ui/petpop11): every per-pet reward pops ABOVE the animal (Cameron 21 Dec), one world-anchored
-- system (PetPopup + PetPopupModel). Anchor choice, queueing and stacking limits, tier escalation, the off-screen
-- fallback, and an audit that every producer is routed.
local t = require("./lib/t")
local fs = require("@lune/fs")
local M = require("../src/Client/UI/PetPopupModel") :: any

------------------------------------------------------------------------ anchor
t.test("anchor: the following pet, then the caught creature, a pen copy, its last spot, a spot beside the player", function()
	local cands = {
		{ kind = "character", dist = 12, onScreen = true },
		{ kind = "beside", dist = 14, onScreen = true },
		{ kind = "snap", dist = 25, onScreen = true },
		{ kind = "pen", dist = 30, onScreen = true },
		{ kind = "live", dist = 50, onScreen = true },
		{ kind = "follow", dist = 20, onScreen = true },
	}
	local order = {}
	for _ = 1, 5 do
		local i, fb = M.pickAnchor(cands)
		t.eq(fb, false)
		table.insert(order, cands[i :: number].kind)
		cands[i :: number].onScreen = false
	end
	t.eq(table.concat(order, ","), "follow,live,pen,snap,beside")
	local i, fb = M.pickAnchor(cands)
	t.eq(cands[i :: number].kind, "character"); t.eq(fb, true, "the character only when no model is left")
	-- the nearest of a kind
	i = M.pickAnchor({ { kind = "pen", dist = 40, onScreen = true }, { kind = "pen", dist = 10, onScreen = true } })
	t.eq(i, 2)
end)

t.test("a caught creature that left the screen still gets its popup on a clone, not on the character", function()
	local i, fb = M.pickAnchor({
		{ kind = "live", dist = 30, onScreen = false },
		{ kind = "snap", dist = 30, onScreen = true },
		{ kind = "character", dist = 14, onScreen = true },
	})
	t.eq(i, 2); t.eq(fb, false)
end)

t.test("off-screen or gone with no art at all: the popup plays above the player's character", function()
	local i, fb = M.pickAnchor({
		{ kind = "live", dist = 30, onScreen = false },
		{ kind = "pen", dist = M.MAX_DIST + 1, onScreen = true },
		{ kind = "character", dist = 14, onScreen = false },
	})
	t.eq(i, 3); t.eq(fb, true)
	local j, fb2 = M.pickAnchor({})
	t.eq(j, nil); t.eq(fb2, true)
end)

------------------------------------------------------------------------ queue
t.test("queue: one visible per pet, the rest wait best first; at most 3 world popups at once", function()
	local q = M.newQueue()
	t.eq(M.push(q, "a", { kind = "new" }), "show")
	t.eq(M.push(q, "a", { kind = "luck", tier = "Gold" }), "queued", "a second popup for the same pet waits")
	t.eq(M.push(q, "a", { kind = "luck", tier = "Rainbow" }), "queued")
	t.eq(M.push(q, "b", { kind = "luck", tier = "Gold" }), "show")
	t.eq(M.push(q, "c", { kind = "shiny" }), "show")
	t.eq(q.count, 3)
	t.eq(M.push(q, "d", { kind = "new" }), "queued", "a fourth pet waits for a slot")
	-- a's next one is the best waiting (Rainbow), not the first pushed
	local k, it = M.finish(q, "a")
	t.eq(k, "a"); t.eq(it.tier, "Rainbow")
	t.eq(q.count, 3, "never more than 3")
	k, it = M.finish(q, "b")
	t.eq(k, "d", "a is still showing, so the freed slot goes to the next waiting pet")
	k, it = M.finish(q, "a")
	t.eq(k, "a"); t.eq(it.tier, "Gold", "then a's last one")
end)

t.test("queue: never two at once for a pet, bounded waiting, slots freed", function()
	local q = M.newQueue()
	t.eq(M.push(q, "p", { kind = "new" }), "show")
	for _ = 1, M.MAX_WAITING do
		t.eq(M.push(q, "p", { kind = "luck", tier = "Rainbow" }), "queued")
	end
	t.eq(M.push(q, "p", { kind = "luck", tier = "Gold" }), "dropped", "worst one drops when the pet's line is full")
	t.eq(M.push(q, "p", { kind = "jackpot", tier = "Rainbow" }), "queued", "a jackpot pushes a lesser one out")
	local shown = 1
	local k, it = M.finish(q, "p")
	t.eq(it.kind, "jackpot", "the jackpot plays next")
	while k do
		shown += 1
		t.eq(q.count, 1, "only one for the pet")
		k, it = M.finish(q, "p")
	end
	t.eq(shown, 1 + M.MAX_WAITING)
	t.eq(q.count, 0)
	t.eq(#q.order, 0)
end)

t.test("queue: a waiting pet gets the slot another pet frees", function()
	local q = M.newQueue()
	M.push(q, "a", { kind = "new" }); M.push(q, "b", { kind = "new" }); M.push(q, "c", { kind = "new" })
	t.eq(M.push(q, "d", { kind = "hatch" }), "queued")
	local k = M.finish(q, "b")
	t.eq(k, "d")
	t.eq(q.count, 3)
end)

t.test("a repeat catch's +1 never waits: it shows now or not at all", function()
	local q = M.newQueue()
	t.eq(M.push(q, "a", { kind = "caught" }), "show")
	t.eq(M.push(q, "a", { kind = "caught" }), "dropped")
	M.push(q, "b", { kind = "new" }); M.push(q, "c", { kind = "new" })
	t.eq(M.push(q, "d", { kind = "caught" }), "dropped", "no slot: dropped")
	local c = M.look("caught")
	t.ok(c.size < M.look("new").size and c.hold < M.look("new").hold, "small and quick")
	t.ok(c.landSound ~= "", "pass 11 QA3: the repeat beat has its tame pop (it read as flat)")
end)

t.test("rarer pets get a bigger popup", function()
	local common, legend = M.look("new", nil, 1), M.look("new", nil, 5)
	t.ok(legend.size > common.size and legend.sparkles > common.sparkles and legend.raySeconds < common.raySeconds)
end)

t.test("the same popup never plays twice for a pet (two producers, one tame)", function()
	local q = M.newQueue()
	t.eq(M.firstTime(q, "u1", "luck"), true)
	t.eq(M.firstTime(q, "u1", "luck"), false)
	t.eq(M.firstTime(q, "u1", "hatch"), true)
	for i = 1, 80 do
		M.firstTime(q, "x" .. i, "new")
	end
	t.ok(#q.seenOrder <= 64, "bounded")
end)

------------------------------------------------------------------------ escalation
t.test("tier escalation: Gold < Rainbow < Cosmic, the jackpot on top", function()
	local g, r, c = M.look("luck", "Gold"), M.look("luck", "Rainbow"), M.look("luck", "Cosmic")
	for _, f in { "size", "peak", "hold", "sparkles", "rim", "bob" } do
		t.ok(g[f] < r[f] and r[f] < c[f], f .. " grows per tier")
	end
	t.ok(g.raySeconds > r.raySeconds and r.raySeconds > c.raySeconds, "rays spin faster per tier")
	t.eq(g.rainbow, false); t.eq(r.rainbow, true); t.eq(c.rainbow, true)
	t.eq(r.starfield, false); t.eq(c.starfield, true)
	t.ok(c.stars > 0)
	t.eq(g.landSound, "LuckLand_Gold"); t.eq(r.landSound, "LuckLand_Rainbow"); t.eq(c.landSound, "Jackpot")
	for _, l in { g, r, c } do
		t.eq(l.spin, true); t.eq(l.count, true); t.eq(l.rays, true); t.eq(l.flyTo, "pet")
	end
	local j = M.look("jackpot", "Rainbow")
	t.ok(j.size > r.size and j.hold > r.hold and j.sparkles > r.sparkles, "the jackpot is a step above its tier")
	t.eq(j.landSound, "Jackpot")
	t.ok(j.screenFlash > 0)
	t.eq(M.look("new").flyTo, "pets"); t.eq(M.look("hatch").flyTo, "pets"); t.eq(M.look("new").landSound, "Reveal")
	t.eq(M.look("luck", "Normal").spin, false, "Normal never spins")
	t.ok(M.look("shiny").sparkles > M.look("new").sparkles)
end)

t.test("the multiplier counts up to the tier's power and reads x1.5 / x2.5 / x4", function()
	for _, p in { 1.5, 2.5, 4 } do
		local s = M.countSteps(p, 8)
		t.eq(#s, 8); t.eq(s[8], p)
		for i = 2, #s do
			t.ok(s[i] >= s[i - 1], "rises")
		end
	end
	t.eq(M.multText(1.5), "x1.5"); t.eq(M.multText(2.5), "x2.5"); t.eq(M.multText(4), "x4"); t.eq(M.multText(3.96), "x4")
end)

------------------------------------------------------------------------ sizing
t.test("billboard: readable on phone 844x390 through PC 1280x720, near and far", function()
	for _, vh in { 390, 655, 720, 1024 } do
		for _, kind in { "new", "luck", "jackpot" } do
			local look = M.look(kind, "Cosmic")
			local b = M.billboard(vh, 70, look)
			t.ok(b.studs > 0 and b.offset > 0, "a pixel part and a studs part")
			for _, d in { 2, M.NEAR, 8, 24, 60, 200, 10000 } do
				local px = M.pxAt(b, d, vh, 70)
				t.ok(px <= vh * 0.45 + 0.5, string.format("vh %d %s d %d: %.0f px not over 45%% of the screen", vh, kind, d, px))
				t.ok(px >= 72, string.format("vh %d %s d %d: %.0f px still readable", vh, kind, d, px))
			end
		end
	end
	t.ok(M.billboard(720, 70, M.look("jackpot", "Cosmic")).px > M.billboard(720, 70, M.look("luck", "Gold")).px, "bigger tier, bigger badge on PC")
end)

------------------------------------------------------------------------ producers
-- file, the token that proves it routes through the pet popup (or sits above the animal), what it shows
local PRODUCERS: { { string } } = {
	{ "src/Client/UI/LuckSpin.luau", "PetPopup.show(spec)", "luck spin and land (Gold, Rainbow, Cosmic)" },
	{ "src/Client/UI/LuckSpin.luau", 'kind = if result.tierForced == true then "jackpot" else "luck"', "first-session jackpot" },
	{ "src/Client/UI/UI.client.luau", 'Hatch.onLanded(function', "egg hatch result above the hatched pet" },
	{ "src/Client/UI/TamePopupRoute.luau", 'return "shiny", "ui"', "shiny and new pet caught (pass 11 QA3: TamePopupRoute)" },
	{ "src/Client/UI/UI.client.luau", 'petPopupFor(result, "reveal")', "at each first-time reveal" },
	{ "src/Client/UI/UI.client.luau", 'petPopupFor(result, "toast")', "a repeat catch's +1 (was a top toast)" },
	{ "src/Client/UI/UI.client.luau", "return Hatch.isPlaying()", "only the hatch screen makes a popup wait" },
	{ "src/Client/UI/PetPopup.luau", 'if uid and (spec.kind == "new" or spec.kind == "shiny") and CinematicState.covers(uid) then', "a first catch is told once: by its unlock moment, never by a popup as well" },
	{ "src/Client/UI/HatchModel.luau", "local podY = y0 + cardH + cardBleed + 12", "hatch screen: the card above the hatched pet" },
	{ "src/Client/Blaster/TameMoment.luau", "Sfx.cue(SND.newSpecies, pos)", "NEW SPECIES: stinger only, the star popup is PetPopup" },
}

t.test("every per-pet producer is routed above the animal", function()
	for _, p in PRODUCERS do
		local src = fs.readFile(p[1])
		t.ok(string.find(src, p[2], 1, true) ~= nil, p[1] .. " routes " .. p[3] .. " via " .. p[2])
	end
end)

t.test("no worded pet stamp or pet toast is left", function()
	local tm = fs.readFile("src/Client/Blaster/TameMoment.luau")
	t.ok(not string.find(tm, "CombatCopy.newSpecies", 1, true), "no NEW SPECIES text")
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(not string.find(ui, "Toasts.showCollect", 1, true), "repeat catches no longer toast at the top")
	t.ok(not string.find(ui, "Cinematics.isShowing", 1, true), "popups do not wait for the reveal")
end)

t.test("LuckSpin draws nothing on the screen itself any more", function()
	local src = fs.readFile("src/Client/UI/LuckSpin.luau")
	for _, bad in { "ScreenGui", "fromScale(0.5, 0.2)", "Motion.confetti" } do
		t.ok(not string.find(src, bad, 1, true), "LuckSpin has no " .. bad)
	end
end)

t.test("PetPopup: follows the animal on its own layer, never blocks input, one transient handler, self-destructs", function()
	local src = fs.readFile("src/Client/UI/PetPopup.luau")
	t.ok(not string.find(src, 'Instance.new("BillboardGui")', 1, true), "live11: an AlwaysOnTop billboard never showed in a capture")
	t.ok(string.find(src, "PetPopupModel.seat(", 1, true) ~= nil, "clamped to the screen")
	t.ok(string.find(src, "f.Active = false", 1, true) ~= nil)
	t.ok(string.find(src, "tracking:Disconnect()", 1, true) ~= nil, "the handler goes with the last popup")
	t.ok(string.find(src, "PetPopupModel.billboard(", 1, true) ~= nil, "sized by the model")
	t.ok(string.find(src, "bb:Destroy()", 1, true) ~= nil)
	t.ok(string.find(src, "task.delay(look.hold + 8, cleanup)", 1, true) ~= nil, "a safety net always frees the slot")
	for _, bad in { "TextButton", "ImageButton", "Heartbeat", "BindToRenderStep", "TutorialHold", "Present." } do
		t.ok(not string.find(src, bad, 1, true), "PetPopup has no " .. bad)
	end
	-- wordless: no copy strings, the only text is the multiplier
	t.ok(not string.find(src, "Copy", 1, true), "no copy table: icons and numbers only")
	for _, k in M.KINDS do
		t.ok(type(M.look(k, "Gold")) == "table", k)
	end
end)

return t.finish()
