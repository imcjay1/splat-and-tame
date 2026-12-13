--!strict
-- Pets role: slot counting, buff sums, levels, equip rules, attribute codec, formation offsets and
-- render budget. Also keeps the byte-identical client/server copies honest and the pure modules pure.
local t = require("./lib/t")
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Pets = require("../src/Shared/Config/Pets") :: any
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Creatures = require("../src/Shared/Config/Creatures") :: { any }
local PetMath = require("../src/Server/Pets/PetMathLocal")
local PetAttr = require("../src/Server/Pets/PetAttr")
local PetRules = require("../src/Server/Pets/PetRules")
local Formation = require("../src/Client/Pets/FormationMath")
local Budget = require("../src/Client/Pets/RenderBudget")

------------------------------------------------------------------------ levels and values
t.test("level 25 needs 1,344 xp in total and xp-to-next is 6 + 4 x level", function()
	t.eq(PetMath.xpForLevel(25, Pets), 1344)
	t.eq(PetMath.xpForLevel(1, Pets), 0)
	t.eq(PetMath.xpToNext(1, Pets), 10)
	t.eq(PetMath.xpToNext(10, Pets), 46)
	t.eq(PetMath.xpToNext(25, Pets), 0, "no next level at the cap")
end)

t.test("levelFromXp walks the curve and clamps bad input", function()
	local lv, into, need = PetMath.levelFromXp(0, Pets)
	t.eq(lv, 1); t.eq(into, 0); t.eq(need, 10)
	lv, into, need = PetMath.levelFromXp(9, Pets)
	t.eq(lv, 1); t.eq(into, 9)
	lv, into, need = PetMath.levelFromXp(10, Pets)
	t.eq(lv, 2); t.eq(into, 0); t.eq(need, 14)
	t.eq((PetMath.levelFromXp(1343, Pets)), 24)
	lv, into, need = PetMath.levelFromXp(1344, Pets)
	t.eq(lv, 25); t.eq(need, 0)
	t.eq((PetMath.levelFromXp(10 ^ 9, Pets)), 25)
	t.eq((PetMath.levelFromXp(-5, Pets)), 1)
	t.eq((PetMath.levelFromXp(0 / 0, Pets)), 1)
	for level = 1, 25 do
		t.eq((PetMath.levelFromXp(PetMath.xpForLevel(level, Pets), Pets)), level, "level " .. level)
	end
end)

t.test("trait value follows the spec formula, 3 Epic Paint pets at level 10 = +49%", function()
	local one = PetMath.traitValue("Epic", "None", 10, Pets)
	t.near(one, 0.12 * 1.36, 1e-9)
	t.near(3 * one, 0.4896, 1e-9)
	t.near(PetMath.traitValue("Legendary", "Stormglass", 25, Pets), 0.18 * 3 * 1.96, 1e-9)
	t.eq(PetMath.traitValue("Nope", "None", 1, Pets), 0)
	t.near(PetMath.traitValue("Common", "None", 999, Pets), 0.03 * 1.96, 1e-9, "level clamps to the cap")
end)

------------------------------------------------------------------------ buff sums
t.test("buff sums add per trait and apply each cap", function()
	local out = PetMath.sumBuffs({
		{ trait = "Paint", value = 0.49 }, { trait = "Paint", value = 0.1 },
		{ trait = "Coins", value = 2.0 }, { trait = "Speed", value = 0.3 }, { trait = "Speed", value = 0.3 },
	}, Pets)
	t.near(out.Paint, 0.59, 1e-9)
	t.eq(out.Coins, 1.5, "capped")
	t.eq(out.Speed, 0.4, "capped")
	t.eq(out.Luck, 0); t.eq(out.Reach, 0)
	for _, trait in Pets.traits do
		t.ok(out[trait] ~= nil, trait .. " present")
	end
end)

t.test("buff sums ignore unknown traits, negatives and NaN", function()
	local out = PetMath.sumBuffs({ { trait = "Flying", value = 5 }, { trait = "Luck", value = -1 }, { trait = "Luck", value = 0 / 0 } }, Pets)
	t.eq(out.Luck, 0)
	t.eq(out.Flying, nil)
end)

------------------------------------------------------------------------ slots
t.test("slot total: stage slots up to 5, +2 with the pass, never more than 7", function()
	t.eq(PetMath.slotTotal(0, 0, false, Pets), 0)
	t.eq(PetMath.slotTotal(3, 3, false, Pets), 3)
	t.eq(PetMath.slotTotal(5, 5, false, Pets), 5)
	t.eq(PetMath.slotTotal(9, 9, false, Pets), 5, "stage slots stop at slotsMax")
	t.eq(PetMath.slotTotal(0, 0, true, Pets), 2)
	t.eq(PetMath.slotTotal(5, 5, true, Pets), 7)
	t.eq(PetMath.slotTotal(9, 9, true, Pets), 7)
	t.eq(PetMath.slotTotal(1, 3, false, Pets), 3, "visited PetSlot stages cover a missed increment")
	t.eq(PetMath.slotTotal(nil, 0, false, Pets), 0)
	t.eq(PetMath.slotTotal(0 / 0, 0, false, Pets), 0)
end)

t.test("Config.Stages has exactly the five PetSlot stages the slot count relies on", function()
	local orders = {}
	for _, st in Stages do
		for _, r in st.firstEntry do
			if r.kind == "PetSlot" then
				table.insert(orders, st.order)
			end
		end
	end
	t.eq(table.concat(orders, ","), "3,8,15,21,30")
	t.eq(#orders, Pets.slotsMax)
end)

------------------------------------------------------------------------ equip best
local function cand(uid: string, trait: string, value: number, rank: number): any
	return { uid = uid, trait = trait, value = value, rank = rank }
end

t.test("equip best takes the highest values and fills only the slots it has", function()
	local picks = PetMath.bestSet({
		cand("a", "Paint", 0.10, 3), cand("b", "Coins", 0.30, 5), cand("c", "Luck", 0.20, 4), cand("d", "Reach", 0.05, 1),
	}, 2, Pets)
	t.eq(table.concat(picks, ","), "b,c")
	t.eq(#PetMath.bestSet({ cand("a", "Paint", 0.1, 1) }, 5, Pets), 1, "fewer pets than slots")
	t.eq(#PetMath.bestSet({ cand("a", "Paint", 0.1, 1) }, 0, Pets), 0, "no slots")
end)

t.test("equip best passes over a capped trait while another still adds value", function()
	-- Speed caps at 0.4: three 0.3 Speed pets would add 0.3 + 0.1 + 0 (capped), so a 0.05 Reach pet beats the third
	local picks = PetMath.bestSet({
		cand("s1", "Speed", 0.3, 5), cand("s2", "Speed", 0.3, 5), cand("s3", "Speed", 0.3, 5), cand("r1", "Reach", 0.05, 1),
	}, 3, Pets)
	t.eq(table.concat(picks, ","), "s1,s2,r1")
end)

t.test("equip best ties break by value, then rarity rank, then uid, and are stable", function()
	local list = { cand("z", "Paint", 0.1, 2), cand("b", "Coins", 0.1, 4), cand("a", "Luck", 0.1, 4) }
	t.eq(table.concat(PetMath.bestSet(list, 3, Pets), ","), "a,b,z")
	t.eq(table.concat(PetMath.bestSet({ list[3], list[2], list[1] }, 3, Pets), ","), "a,b,z", "input order never matters")
end)

t.test("equip best still fills slots when every cap is reached (every equipped pet earns xp)", function()
	local picks = PetMath.bestSet({ cand("a", "Speed", 0.5, 3), cand("b", "Speed", 0.4, 3), cand("c", "Speed", 0.3, 3) }, 3, Pets)
	t.eq(#picks, 3)
end)

t.test("every creature's trait is one the buff sums know", function()
	for _, c in Creatures do
		t.ok(table.find(Pets.traits, c.petTrait) ~= nil, c.id)
	end
end)

------------------------------------------------------------------------ attribute codec
t.test("EquippedPets round-trips level, star and uid, and caps at 7 entries", function()
	local pets = {
		{ creatureId = "PuffBun", rarity = "Common", finish = "None", level = 1 },
		{ creatureId = "HaloRam", rarity = "Legendary", finish = "Stormglass", level = 25, star = 3, uid = "c_a1b2-c_77" },
	}
	local text = PetAttr.encode(pets)
	t.eq(text, "PuffBun:Common:None:1:0:;HaloRam:Legendary:Stormglass:25:3:c_a1b2-c_77")
	local back = PetAttr.parse(text)
	t.eq(#back, 2); t.eq(back[2].creatureId, "HaloRam"); t.eq(back[2].finish, "Stormglass"); t.eq(back[2].level, 25)
	t.eq(back[2].star, 3); t.eq(back[2].uid, "c_a1b2-c_77"); t.eq(back[1].star, 0); t.eq(back[1].uid, "")
	local many = {}
	for i = 1, 10 do
		many[i] = { creatureId = "PuffBun", rarity = "Common", finish = "None", level = i }
	end
	t.eq(#PetAttr.parse(PetAttr.encode(many)), 7)
	t.eq(#PetAttr.parse(string.rep("PuffBun:Common:None:1;", 12)), 7, "a long string is capped on parse too")
end)

t.test("EquippedPets still reads the pre-pass-4 form and never lets a field break the format", function()
	local old = PetAttr.parse("PuffBun:Common:None:4;Mudlet:Uncommon:WetPaint:2:1")
	t.eq(#old, 2); t.eq(old[1].level, 4); t.eq(old[1].star, 0); t.eq(old[1].uid, ""); t.eq(old[2].star, 1)
	local odd = PetAttr.encode({ { creatureId = "PuffBun", rarity = "Common", finish = "None", level = 2, star = 99, uid = "a:b;c" } })
	t.eq(odd, "PuffBun:Common:None:2:5:", "a uid with a separator is left out, stars clamp to 5")
	t.eq(#PetAttr.parse(odd), 1)
	t.eq(PetAttr.encode({ { creatureId = "PuffBun", rarity = "Common", finish = "None", level = 2, star = 0 / 0, uid = 7 :: any } }), "PuffBun:Common:None:2:0:")
	t.eq(PetAttr.parse("PuffBun:Common:None:1:77:x")[1].star, 5)
	t.ok(PetAttr.sameStar({ creatureId = "a", rarity = "b", finish = "c", level = 1 }, { creatureId = "a", rarity = "b", finish = "c", level = 1, star = 0 }))
	t.ok(not PetAttr.sameStar(old[1], old[2]))
end)

t.test("EquippedPets parse drops malformed entries and non-strings", function()
	t.eq(#PetAttr.parse(nil), 0); t.eq(#PetAttr.parse(""), 0); t.eq(#PetAttr.parse(42), 0)
	local got = PetAttr.parse("PuffBun:Common:None:1;;bad;Fox:Rare:None:x;Fox:Rare:None:1:x:u;Fox:Rare:None:1:2:u:extra;Mudlet:Common:None:3")
	t.eq(#got, 2); t.eq(got[2].creatureId, "Mudlet"); t.eq(got[2].level, 3)
	t.ok(PetAttr.sameLook(got[1], { creatureId = "PuffBun", rarity = "Common", finish = "None", level = 9 }), "level ignored")
	t.ok(not PetAttr.sameLook(got[1], got[2]))
end)

------------------------------------------------------------------------ equip rules
local pen = { a = true, b = true, c = true, d = true }

t.test("equip: free slot ok, full is NoSlot, unknown uid Invalid, repeat is a no-op", function()
	local r = PetRules.decide({}, pen, "a", true, 1)
	t.ok(r.ok); t.eq(table.concat(r.equipped :: any, ","), "a")
	local full = PetRules.decide({ "a" }, pen, "b", true, 1)
	t.ok(not full.ok); t.eq(full.code, "NoSlot")
	t.eq(PetRules.decide({}, pen, "a", true, 0).code, "NoSlot", "no slots at all")
	t.eq(PetRules.decide({}, pen, "zzz", true, 3).code, "Invalid")
	t.eq(PetRules.decide({}, pen, "", true, 3).code, "Invalid")
	t.eq(PetRules.decide({}, pen, string.rep("x", 200), true, 3).code, "Invalid")
	local again = PetRules.decide({ "a" }, pen, "a", true, 1)
	t.ok(again.ok); t.eq(#(again.equipped :: any), 1)
end)

t.test("unequip never fails for a valid uid, and always works on a stale equipped entry", function()
	local r = PetRules.decide({ "a", "b" }, pen, "a", false, 2)
	t.ok(r.ok); t.eq(table.concat(r.equipped :: any, ","), "b")
	local none = PetRules.decide({ "b" }, pen, "a", false, 2)
	t.ok(none.ok, "in the pen but not equipped is a no-op success")
	local stale = PetRules.decide({ "gone" }, pen, "gone", false, 2)
	t.ok(stale.ok); t.eq(#(stale.equipped :: any), 0)
	t.eq(PetRules.decide({}, pen, "gone", false, 2).code, "Invalid", "neither in pen nor equipped")
end)

t.test("sanitize drops left-the-pen uids, duplicates and anything past the slots", function()
	t.eq(table.concat(PetRules.sanitize({ "a", "gone", "a", "b", "c" }, pen, 2), ","), "a,b")
	t.eq(#PetRules.sanitize({ "a", "b" }, pen, 0), 0, "a refunded pass trims to zero")
	t.ok(PetRules.sameList({ "a", "b" }, { "a", "b" }))
	t.ok(not PetRules.sameList({ "a", "b" }, { "b", "a" }))
end)

t.test("the pen display hides equipped pets but Data's list is never touched", function()
	local data = { { uid = "a" }, { uid = "b" }, { uid = "c" } }
	local shown = PetRules.penWithoutEquipped(data, { "b" })
	t.eq(#shown, 2); t.eq(shown[1].uid, "a"); t.eq(shown[2].uid, "c")
	t.eq(#data, 3, "the source list keeps every creature, so income and capacity are unchanged")
	t.ok(PetRules.penWithoutEquipped(data, {}) == data, "nothing equipped: the same list")
end)

t.test("level-ups are the pets whose level rose, in slot order", function()
	local ups = PetRules.levelUps({ a = 3, b = 4, c = 1 }, { a = 3, b = 5, c = 2 }, { "c", "a", "b" })
	t.eq(#ups, 2); t.eq(ups[1].uid, "c"); t.eq(ups[1].level, 2); t.eq(ups[2].uid, "b"); t.eq(ups[2].level, 5)
	t.eq(#PetRules.levelUps({ a = 1 }, { a = 1 }, { "a" }), 0)
	t.eq(#PetRules.levelUps({}, { a = 2 }, { "a" }), 0, "a pet with no earlier snapshot is not a level-up")
end)

------------------------------------------------------------------------ formation
t.test("offsets: right count, centred behind the owner, on the follow radius", function()
	for n = 1, 7 do
		t.eq(#Formation.offsets(n, 5, 3, 5), n)
	end
	local one = Formation.offsets(1, 5, 3, 5)
	t.near(one[1].x, 0, 1e-9); t.near(one[1].z, 5, 1e-9)
	local three = Formation.offsets(3, 5, 3, 5)
	for _, o in three do
		t.near(math.sqrt(o.x * o.x + o.z * o.z), 5, 1e-9)
		t.ok(o.z > 0, "behind")
	end
	t.near(three[1].x, -three[3].x, 1e-9, "mirror image left and right")
	t.near(three[2].x, 0, 1e-9)
end)

t.test("offsets: pets on an arc are about the spacing apart and never overlap", function()
	local five = Formation.offsets(5, 5, 3, 5)
	for i = 2, 5 do
		local a, b = five[i - 1], five[i]
		local d = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
		t.near(d, 3, 0.1)
	end
	local seven = Formation.offsets(7, 5, 3, 5)
	t.eq(#seven, 7)
	for i = 1, 7 do
		for j = i + 1, 7 do
			local d = math.sqrt((seven[i].x - seven[j].x) ^ 2 + (seven[i].z - seven[j].z) ^ 2)
			t.ok(d > 2.4, string.format("pets %d and %d are %.2f apart", i, j, d))
		end
	end
	local radius6 = math.sqrt(seven[6].x ^ 2 + seven[6].z ^ 2)
	t.near(radius6, 8, 1e-9, "the sixth pet starts the second row, one spacing further back")
end)

t.test("toWorld puts the formation behind whichever way the owner faces", function()
	local x, z = Formation.toWorld(0, 5, 0, 10, 10) -- facing -Z: behind is +Z
	t.near(x, 10, 1e-9); t.near(z, 15, 1e-9)
	x, z = Formation.toWorld(0, 5, math.pi / 2, 0, 0) -- facing -X: behind is +X
	t.near(x, 5, 1e-9); t.near(z, 0, 1e-9)
	x, z = Formation.toWorld(2, 0, 0, 0, 0) -- owner's right is +X when facing -Z
	t.near(x, 2, 1e-9); t.near(z, 0, 1e-9)
end)

t.test("yaw helpers agree with CFrame.Angles(0, yaw, 0) (looks along -sin, -cos)", function()
	t.near(Formation.yawTo(0, -1), 0, 1e-9)
	t.near(Formation.yawTo(-1, 0), math.pi / 2, 1e-9)
	t.near(Formation.angleDiff(0.1, 2 * math.pi - 0.1), -0.2, 1e-9, "shortest way round")
	t.near(Formation.turnToward(0, 1, 0.25), 0.25, 1e-9)
	t.near(Formation.turnToward(0, 0.1, 0.25), 0.1, 1e-9)
end)

t.test("heading follows the owner's travel and holds when they stand still", function()
	t.eq(Formation.stepHeading(1.0, 0.5, 0.5, 0.1), 1.0, "too slow to count")
	local h = 0
	for _ = 1, 100 do
		h = Formation.stepHeading(h, -10, 0, 0.1) -- running toward -X
	end
	t.near(h, math.pi / 2, 1e-9)
	t.ok(math.abs(Formation.stepHeading(0, -10, 0, 0.1)) <= Formation.HEADING_TURN_RATE * 0.1 + 1e-9, "turns gradually")
end)

t.test("follow eases toward the slot and teleports when too far behind", function()
	local x, z, jumped = Formation.follow(0, 0, 10, 0, 0.1)
	t.ok(x > 0 and x < 10 and not jumped); t.near(z, 0, 1e-9)
	x, z, jumped = Formation.follow(0, 0, Formation.TELEPORT_DISTANCE + 1, 0, 0.016)
	t.ok(jumped); t.eq(x, Formation.TELEPORT_DISTANCE + 1)
	_, _, jumped = Formation.follow(0, 0, Formation.TELEPORT_DISTANCE - 1, 0, 0.016)
	t.ok(not jumped)
	local a = Formation.follow(0, 0, 10, 0, 0.5)
	local b = 0
	for _ = 1, 50 do
		b = Formation.follow(b, 0, 10, 0, 0.01)
	end
	t.near(a, b, 0.05, "frame rate does not change where it ends up")
end)

t.test("walk or idle clip switches at Config.Pets.walkClipSpeed with a gap", function()
	local enter = Pets.walkClipSpeed
	t.eq(Formation.motionFor(0.5, "idle", enter), "idle")
	t.eq(Formation.motionFor(enter + 0.1, "idle", enter), "walk")
	t.eq(Formation.motionFor(enter - 0.1, "walk", enter), "walk", "no flicker just under the line")
	t.eq(Formation.motionFor(0.5, "walk", enter), "idle")
end)

t.test("pet size: wanted factor, held under the rarity's height cap", function()
	t.eq(Formation.fitScale(2, 0.6, 3.5), 0.6)
	t.near(Formation.fitScale(10, 0.6, 3.5), 0.35, 1e-9)
	t.near(10 * Formation.fitScale(10, 0.6, Pets.heightCap.Legendary), 4.5, 1e-9)
	t.eq(Formation.fitScale(0, 0.6, 3.5), 0.6)
	t.eq(Formation.lift("Walk", 1.4, Pets.floatHeight), 0)
	t.eq(Formation.lift("Hover", 0, Pets.floatHeight), 2)
	t.eq(Formation.lift("Fly", 3.1, Pets.floatHeight), 3.1, "never below the model's own hover")
end)

t.test("level-up ring grows, fades and ends", function()
	local s0, a0 = Formation.ring(0)
	local s1, a1, done1 = Formation.ring(Formation.RING_SECONDS * 0.5)
	local _, a2, done2 = Formation.ring(Formation.RING_SECONDS)
	t.ok(s1 > s0 and a1 > a0 and not done1)
	t.eq(a2, 1); t.ok(done2)
end)

------------------------------------------------------------------------ render budget
local function c(key: string, owner: number, mine: boolean, dist: number, rank: number, order: number): any
	return { key = key, owner = owner, mine = mine, dist = dist, rank = rank, order = order }
end

t.test("render caps: phone 12, tablet 20, desktop 32, lowEffects halves", function()
	t.eq(Budget.cap("phone", false, Pets.renderCap), 12)
	t.eq(Budget.cap("tablet", false, Pets.renderCap), 20)
	t.eq(Budget.cap("desktop", false, Pets.renderCap), 32)
	t.eq(Budget.cap("phone", true, Pets.renderCap), 6)
	t.eq(Budget.cap("desktop", true, Pets.renderCap), 16)
	t.eq(Budget.cap("unknown", false, Pets.renderCap), 12)
end)

t.test("render budget: own pets first, then nearest others, 3 per player, within the radius", function()
	local cands = {}
	for i = 1, 7 do
		table.insert(cands, c("1:" .. i, 1, true, 0, 1, i))
	end
	for i = 1, 7 do
		table.insert(cands, c("2:" .. i, 2, false, 20, i, i)) -- a close player with 7 pets
	end
	for i = 1, 3 do
		table.insert(cands, c("3:" .. i, 3, false, 60, 1, i))
		table.insert(cands, c("4:" .. i, 4, false, 100, 1, i)) -- out of range
	end
	local chosen = Budget.select(cands, 12, 3, Pets.renderRadius, {})
	local mineCount, p2, p3, p4 = 0, 0, 0, 0
	for key in chosen do
		if string.sub(key, 1, 2) == "1:" then mineCount += 1 end
		if string.sub(key, 1, 2) == "2:" then p2 += 1 end
		if string.sub(key, 1, 2) == "3:" then p3 += 1 end
		if string.sub(key, 1, 2) == "4:" then p4 += 1 end
	end
	t.eq(mineCount, 7); t.eq(p2, 3, "at most 3 of one other player"); t.eq(p3, 2, "the cap of 12 ends it"); t.eq(p4, 0)
	t.ok(chosen["2:7"] and chosen["2:6"] and chosen["2:5"], "a player's three best are the ones shown")
end)

t.test("render budget never exceeds the cap and keeps own pets when it is tiny", function()
	local cands = { c("1:1", 1, true, 0, 1, 1), c("1:2", 1, true, 0, 1, 2), c("2:1", 2, false, 5, 1, 1) }
	local chosen = Budget.select(cands, 1, 3, 80, {})
	local n = 0
	for _ in chosen do n += 1 end
	t.eq(n, 1); t.ok(chosen["1:1"])
end)

t.test("render radius has a margin so pets at the edge do not flicker", function()
	local cands = { c("2:1", 2, false, 85, 1, 1) }
	t.ok(Budget.select(cands, 12, 3, 80, {})["2:1"] == nil, "not drawn yet at 85")
	t.ok(Budget.select(cands, 12, 3, 80, { ["2:1"] = true })["2:1"] == true, "already drawn: kept at 85")
	t.ok(Budget.select({ c("2:1", 2, false, 95, 1, 1) }, 12, 3, 80, { ["2:1"] = true })["2:1"] == nil, "dropped past the margin")
end)

t.test("level of detail: own pets and near others every frame, far others at 10 Hz", function()
	t.eq(Budget.lod(100, true), "full")
	t.eq(Budget.lod(10, false), "full")
	t.eq(Budget.lod(60, false), "slow")
end)

------------------------------------------------------------------------ files
local function read(path: string): string
	return fs.readFile(path)
end

t.test("client and server copies of PetMathLocal are byte-identical", function()
	t.ok(read("src/Server/Pets/PetMathLocal.luau") == read("src/Client/Pets/PetMathLocal.luau"), "PetMathLocal drifted")
end)

-- The server now writes "id:rarity:finish:level:star:uid". The client's copy of PetAttr belongs to the pets
-- UI builder: until it is updated it is the pre-pass-4 file (4 fields only); once it knows about the star
-- field it must be this exact file again, so the two parsers can never disagree.
t.test("the client copy of PetAttr is either the pre-pass-4 file or byte-identical to the server's", function()
	local client = read("src/Client/Pets/PetAttr.luau")
	if string.find(client, "star", 1, true) then
		t.ok(client == read("src/Server/Pets/PetAttr.luau"), "PetAttr drifted")
	end
end)

local PURE = {
	"src/Server/Pets/PetMathLocal.luau", "src/Server/Pets/PetAttr.luau", "src/Server/Pets/PetRules.luau",
	"src/Server/Pets/PetOps.luau", "src/Server/Pets/PetAttack.luau", "src/Shared/Logic/PetMath.luau",
	"src/Client/Pets/PetMathLocal.luau", "src/Client/Pets/PetAttr.luau", "src/Client/Pets/FormationMath.luau", "src/Client/Pets/RenderBudget.luau",
}
local FORBIDDEN = { "require%(", "game:", "game%.", "workspace", "task%.", "Instance%.", "Enum%.", "script%.", "Vector3", "CFrame" }
for _, file in PURE do
	t.test("pure module has no requires or Roblox globals: " .. file, function()
		for _, line in string.split(read(file), "\n") do
			local code = string.gsub(line, "%-%-.*$", "")
			for _, pat in FORBIDDEN do
				t.ok(not string.find(code, pat), file .. " uses " .. pat .. ": " .. line)
			end
		end
	end)
end

for _, dir in { "src/Server/Pets", "src/Client/Pets" } do
	for _, name in fs.readDir(dir) do
		if string.match(name, "%.luau$") then
			t.test("compiles, is strict, no emoji: " .. dir .. "/" .. name, function()
				local source = read(dir .. "/" .. name)
				luau.compile(source)
				t.ok(string.sub(source, 1, 9) == "--!strict")
				t.ok(not string.find(source, "[\240-\244]"), "four-byte characters (emoji) are not allowed")
			end)
		end
	end
end

t.test("one entry script per side, and no ModuleScript shares its name", function()
	local server, client = {}, {}
	for _, name in fs.readDir("src/Server/Pets") do server[name] = true end
	for _, name in fs.readDir("src/Client/Pets") do client[name] = true end
	t.ok(server["Pets.server.luau"]); t.ok(not server["Pets.luau"])
	t.ok(client["Pets.client.luau"]); t.ok(not client["Pets.luau"])
end)

return t.finish()
