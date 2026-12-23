--!strict
-- Config/Pets.luau, the petTrait field, the PetSlots pass and the pet contracts (world spec 5, 8.4).
local t = require("./lib/t")
local Pets = require("../src/Shared/Config/Pets") :: any
local Creatures = require("../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../src/Shared/Config/Rarities") :: { any }
local Finishes = require("../src/Shared/Config/Finishes") :: { any }
local Products = require("../src/Shared/Config/Products") :: { any }
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local Events = require("../src/Shared/Contracts/Events") :: any
local World = require("../src/Shared/Contracts/World") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData")

-- Trait value of one pet, as section 5.1 defines it (PetMath in Logic must match this).
local function traitValue(rarity: string, finish: string, level: number): number
	return Pets.traitBase[rarity] * Pets.finishMultiplier[finish] * (1 + Pets.levelBonus * (level - 1))
end

t.test("trait base, finish multipliers and caps are the section 5.1 numbers", function()
	local base = { Common = 0.03, Uncommon = 0.05, Rare = 0.08, Epic = 0.12, Legendary = 0.18, Mythic = 0.30, Secret = 0.50 }
	for _, r in Rarities do
		t.eq(Pets.traitBase[r.id], base[r.id], r.id)
		t.ok(Pets.heightCap[r.id] ~= nil, "height cap for " .. r.id)
	end
	local finish = { None = 1, WetPaint = 1.25, Prism = 1.6, Aurora = 2.2, Stormglass = 3 }
	for _, f in Finishes do
		t.eq(Pets.finishMultiplier[f.id], finish[f.id], f.id)
	end
	local caps = { Paint = 2.0, Coins = 1.5, Luck = 1.0, Speed = 0.4, Reach = 0.3 }
	for trait, cap in caps do
		t.eq(Pets.caps[trait], cap, trait)
		t.ok(table.find(Pets.traits, trait) ~= nil, trait .. " listed")
	end
	t.eq(#Pets.traits, 5)
	t.eq(16 * (1 + Pets.caps.Speed), 22.4, "speed cap is WalkSpeed 22.4")
end)

t.test("worked example: 3 Epic Paint pets at level 10 give +49% paint", function()
	t.near(3 * traitValue("Epic", "None", 10), 0.4896, 1e-9)
	t.near(traitValue("Legendary", "Stormglass", 25), 0.18 * 3 * 1.96, 1e-9)
end)

t.test("levels: 1..25, xp to next = 6 + 4 x level, level 25 needs 1,344 xp", function()
	t.eq(Pets.maxLevel, 25)
	local total = 0
	for level = 1, Pets.maxLevel - 1 do
		total += Pets.xpBase + Pets.xpStep * level
	end
	t.eq(total, 1344)
	-- xp per tame = the tamed creature's rarity rank (1..7)
	for i, r in Rarities do
		t.eq(r.rank, i)
	end
end)

t.test("slots: 5 from stages (3, 8, 15, 21, 30), +2 from the pass, max 7", function()
	local orders = {}
	for _, st in Stages do
		for _, r in st.firstEntry do
			if r.kind == "PetSlot" then
				table.insert(orders, st.order)
			end
		end
	end
	t.eq(table.concat(orders, ","), "3,8,15,21,30")
	t.eq(Pets.slotsMax, #orders)
	t.eq(Pets.slotsMax + Pets.passSlots, 7)
	local pass: any = nil
	for _, p in Products do
		if p.id == Pets.passProductId then pass = p end
	end
	t.ok(pass ~= nil, "PetSlots product")
	t.eq(pass.kind, "Pass"); t.eq(pass.priceRobux, 199, "robux12, was 249"); t.ok(pass.robloxId > 0, "created on Roblox (12 Dec 2026)")
	t.eq(PlayerData.default(0).pets.slots, 0, "new players start with no slots")
end)

t.test("every creature has a pet trait, matching sections 4.3 and 5.4", function()
	local want = {
		PuffBun = "Coins", Mudlet = "Coins", Gumdrop = "Coins", Glacier = "Coins", TempestWhale = "Coins",
		Emberbrush = "Paint", Glimmerhorn = "Paint", Taffycat = "Paint", Shardhorn = "Paint", Thunderpaw = "Paint",
		Stormmane = "Paint", AuroraRay = "Paint",
		Sherbet = "Speed", Frostnip = "Speed", Voltstripe = "Speed", Sugarflick = "Reach",
		Tundrabell = "Luck", Nimbusneck = "Luck", HaloRam = "Luck",
		Hopsprout = "Speed", Pebblit = "Luck", Burrowpup = "Luck", Mossloth = "Coins", Bloomtrunk = "Coins",
		Jellybob = "Luck", Mallowseal = "Paint", Swirlpus = "Luck", Sugarsphinx = "Coins",
		Glintpip = "Coins", Spiralshell = "Luck", Lanternfin = "Reach", Geodeback = "Paint",
		Zapwing = "Speed", Rumblecrab = "Coins", Gustfin = "Reach", Thunderback = "Coins",
		-- pass 4 pets (assets/creatures/pass4_manifest.json)
		Clovertoe = "Speed", Dandywing = "Luck", Mushbelly = "Coins", Bonkle = "Paint", Frillbud = "Luck", Thistledome = "Coins", Bloomnewt = "Reach", Puddlepaw = "Coins", Puffling = "Coins", Hedgeback = "Paint", Islandback = "Coins", BurrowpupT2 = "Coins", BurrowpupT3 = "Coins", Puffram = "Coins", Gumguppy = "Speed", Mochipig = "Coins", Cupcrab = "Luck", Gummiboo = "Luck", Jamclaw = "Paint", Taffyhorse = "Reach", Shellcake = "Coins", Sprinkletops = "Paint", Gumdragon = "Paint", Sugarneck = "Luck", Gummigrizz = "Luck", Floeneck = "Luck", Frostflit = "Speed", Facetkit = "Reach", Glaciblade = "Reach", Glintclaw = "Speed", Rimewolf = "Paint", Frostfang = "Paint", Gemcloak = "Luck", Lumicoil = "Reach", Gemwing = "Luck", Lanterngator = "Coins", Facetfox = "Reach", Boltcub = "Paint", Duskfin = "Speed", Squallwing = "Reach", Boltclub = "Coins", Sparkfrill = "Paint", Thunderbeak = "Speed", Thunderhammer = "Reach", Stormsail = "Paint", Tempestacle = "Luck", Thunderjaw = "Coins", Voltjaw = "Paint", Boltking = "Paint", Fortunepaw = "Coins",
		-- rares and Set 3 (21 Dec, SET3_HANDOFF.md)
		Palettail = "Paint", Acornip = "Coins", Daisycalf = "Coins", Ladyblot = "Paint", Honeybumble = "Speed", Lilyhop = "Luck", Windmillow = "Reach", Kitewing = "Reach", Rootusk = "Coins", Crownbloom = "Luck", Cherrynip = "Coins", Cocoacalf = "Coins", Nightblot = "Paint", Rosebumble = "Speed", Sunsethop = "Luck", Duskmill = "Reach", Moonmoth = "Luck", Cosmolotl = "Reach", Huedra = "Paint", DawnPhoenix = "Coins", EclipseDrake = "Luck", Cloudmane = "Coins", Skyroot = "Luck", Macarousel = "Paint", Glasswyrm = "Reach", Zenithorn = "Luck",
	}
	local n = 0
	for _, c in Creatures do
		t.eq(c.petTrait, want[c.id], c.id)
		n += 1
	end
	t.eq(n, 112)
end)

t.test("render and follow numbers", function()
	t.eq(Pets.renderCap.phone, 12); t.eq(Pets.renderCap.tablet, 20); t.eq(Pets.renderCap.desktop, 32)
	t.eq(Pets.followRadius, 7); t.eq(Pets.followSpacing, 5) -- 23 Dec: spread out
	t.eq(Pets.heightCap.Epic, 3.5); t.eq(Pets.heightCap.Legendary, 4.5); t.eq(Pets.heightCap.Secret, 6)
end)

t.test("pet remotes, events, attributes and notify keys exist", function()
	for _, name in { "EquipPet", "EquipBestPets" } do
		local r = Remotes[name]
		t.ok(r ~= nil, name)
		t.eq(r.owner, "Pets"); t.eq(r.kind, "Function"); t.eq(r.dir, "C2S")
	end
	t.eq(Remotes.EquipPet.args[1].type, "string"); t.eq(Remotes.EquipPet.args[2].type, "boolean")
	t.eq(Events.Names.PetEquipped, "PetEquipped"); t.eq(Events.Names.PetLevelUp, "PetLevelUp")
	t.eq(World.PlayerAttributes.EquippedPets, "EquippedPets")
	t.ok(string.find(Remotes.Notify.notes, "PetSlotGained") ~= nil and string.find(Remotes.Notify.notes, "PetLevelUp") ~= nil)
end)

t.test("client state carries pets and capped buffs", function()
	local d = PlayerData.default(0)
	local cs = PlayerData.toClientState(d, 0, 8, {}, { Paint = 0.25, Luck = 1 }) :: any
	t.eq(cs.pets.slots, 0); t.eq(#cs.pets.equipped, 0)
	t.eq(cs.petBuffs.Paint, 0.25); t.eq(cs.petBuffs.Luck, 1); t.eq(cs.petBuffs.Coins, 0)
	local none = PlayerData.toClientState(d, 0, 8, {}) :: any
	t.eq(none.petBuffs.Speed, 0, "missing buffs read as 0")
end)

return t.finish()
