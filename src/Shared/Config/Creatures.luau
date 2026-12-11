--!strict
-- Every creature. Weekly content = new rows here + art. Pure data.
--
-- Names are PROVISIONAL until Cameron approves the art lead's style sheet. Display names are our
-- own: never the pack's names, never "Catching Animals" wording.
-- source: "pack:<PackId>" = recoloured from the licensed voxel pack (git-ignored, never pushed);
--         "original" = built by us with the splat-voxel-creatures skill.
-- modelKey: name of the Model under ReplicatedStorage.CreatureModels (the orchestrator uploads them).
-- incomePerSecond: BASE coins per second at Finish None, before rebirth and boosts. Since the economy
--   rebase (world spec 4.5) it is the rarity rung, the same on every island: Common 1, Uncommon 2.5,
--   Rare 6, Epic 15, Legendary 40, Mythic 400, Secret 4000. An owned creature earns
--   incomePerSecond x Stages[stageOrder].incomeScale x finish x boosts, so later stages pay more.
-- petTrait: the one buff this creature gives when equipped as a pet (world spec 5.1, Config.Pets).
-- movement: "Walk" on island ground | "Hover" floats 2-4 studs up | "Fly" free in the sky above the island.

export type Creature = {
	id: string,
	displayName: string,
	rarity: string,
	island: string?, -- nil for Mythic and Secret (rolled at tame time on any island)
	incomePerSecond: number,
	source: string,
	modelKey: string,
	movement: "Walk" | "Hover" | "Fly",
	walkSpeed: number, -- studs/s when wandering
	fleeSpeed: number, -- studs/s when fleeing a painter
	fleeRadius: number, -- starts fleeing when a player with paint on it is this close (0 = never flees)
	petTrait: "Paint" | "Coins" | "Luck" | "Speed" | "Reach",
	artBrief: string,
}

local Creatures: { Creature } = {
	-------------------------------------------------- Meadow (island 1, warm greens)
	{ id = "PuffBun", displayName = "Puff Bun", rarity = "Common", island = "Meadow", incomePerSecond = 1,
		source = "pack:Bunny", modelKey = "PuffBun", movement = "Walk", walkSpeed = 4, fleeSpeed = 0, fleeRadius = 0, petTrait = "Coins",
		artBrief = "First creature every player tames. Cream and peach, round, slow. Must read cute at 15 studs." },
	{ id = "Mudlet", displayName = "Mudlet", rarity = "Uncommon", island = "Meadow", incomePerSecond = 2.5,
		source = "pack:Piglet", modelKey = "Mudlet", movement = "Walk", walkSpeed = 5, fleeSpeed = 7, fleeRadius = 10, petTrait = "Coins",
		artBrief = "Patterned (Uncommon = pattern). Moss-green patches on pink." },
	{ id = "Emberbrush", displayName = "Emberbrush", rarity = "Rare", island = "Meadow", incomePerSecond = 6,
		source = "pack:Fox", modelKey = "Emberbrush", movement = "Walk", walkSpeed = 6, fleeSpeed = 10, fleeRadius = 14, petTrait = "Paint",
		artBrief = "Glowing trim on tail tip and ears (Rare = glowing trim)." },
	{ id = "Glimmerhorn", displayName = "Glimmerhorn", rarity = "Epic", island = "Meadow", incomePerSecond = 15,
		source = "pack:Stag", modelKey = "Glimmerhorn", movement = "Walk", walkSpeed = 6, fleeSpeed = 12, fleeRadius = 16, petTrait = "Paint",
		artBrief = "Animated part (Epic): antlers shed slow drifting paint motes." },
	-- New for the 80-stage world (world spec 4.3); turntable approval pending.
	{ id = "Hopsprout", displayName = "Hopsprout", rarity = "Common", island = "Meadow", incomePerSecond = 1,
		source = "pack:TreeFrog", modelKey = "Hopsprout", movement = "Walk", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Speed",
		artBrief = "Hopper: moves in short hops. Leaf-green with a sprout on its head." },
	{ id = "Pebblit", displayName = "Pebblit", rarity = "Common", island = "Meadow", incomePerSecond = 1,
		source = "pack:Gecko", modelKey = "Pebblit", movement = "Walk", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Luck",
		artBrief = "Small pebble-grey gecko with moss-green speckles." },
	{ id = "Burrowpup", displayName = "Burrowpup", rarity = "Uncommon", island = "Meadow", incomePerSecond = 2.5,
		source = "pack:GuardDog", modelKey = "Burrowpup", movement = "Walk", walkSpeed = 5, fleeSpeed = 8, fleeRadius = 12, petTrait = "Luck",
		artBrief = "Patterned (Uncommon): earthy brown patches, digs at the ground when idle." },
	{ id = "Mossloth", displayName = "Mossloth", rarity = "Rare", island = "Meadow", incomePerSecond = 6,
		source = "pack:Sloth", modelKey = "Mossloth", movement = "Walk", walkSpeed = 3, fleeSpeed = 7, fleeRadius = 14, petTrait = "Coins",
		artBrief = "Slow, moss-covered fur with glowing trim on the claws (Rare)." },
	{ id = "Bloomtrunk", displayName = "Bloomtrunk", rarity = "Legendary", island = "Meadow", incomePerSecond = 40,
		source = "pack:Elephant", modelKey = "Bloomtrunk", movement = "Walk", walkSpeed = 4, fleeSpeed = 9, fleeRadius = 20, petTrait = "Coins",
		artBrief = "Legendary: blossoms grow along the trunk and ears; aura plus petal trail." },

	-------------------------------------------------- Candy (island 2, pinks and mint)
	{ id = "Sherbet", displayName = "Sherbet", rarity = "Common", island = "Candy", incomePerSecond = 1,
		source = "pack:Chick", modelKey = "Sherbet", movement = "Hover", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Speed",
		artBrief = "Tiny round bird in sherbet orange, hovers with a bob." },
	{ id = "Gumdrop", displayName = "Gumdrop", rarity = "Uncommon", island = "Candy", incomePerSecond = 2.5,
		source = "pack:Capuchin", modelKey = "Gumdrop", movement = "Walk", walkSpeed = 6, fleeSpeed = 9, fleeRadius = 12, petTrait = "Coins",
		artBrief = "Mint and pink stripes." },
	{ id = "Sugarflick", displayName = "Sugarflick", rarity = "Rare", island = "Candy", incomePerSecond = 6,
		source = "pack:FennecFox", modelKey = "Sugarflick", movement = "Walk", walkSpeed = 7, fleeSpeed = 12, fleeRadius = 16, petTrait = "Reach",
		artBrief = "Huge ears with glowing candy-pink trim." },
	{ id = "Taffycat", displayName = "Taffycat", rarity = "Epic", island = "Candy", incomePerSecond = 15,
		source = "pack:Caracal", modelKey = "Taffycat", movement = "Walk", walkSpeed = 7, fleeSpeed = 14, fleeRadius = 18, petTrait = "Paint",
		artBrief = "Ear tufts stretch and snap like taffy (animated part)." },
	-- New for the 80-stage world (world spec 4.3); turntable approval pending.
	{ id = "Jellybob", displayName = "Jellybob", rarity = "Common", island = "Candy", incomePerSecond = 1,
		source = "pack:Jellyfish", modelKey = "Jellybob", movement = "Hover", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Luck",
		artBrief = "Restyled Deep Blue jellyfish as a sky floater: pink jelly bell, bobs as it hovers." },
	{ id = "Mallowseal", displayName = "Mallowseal", rarity = "Uncommon", island = "Candy", incomePerSecond = 2.5,
		source = "pack:Seal", modelKey = "Mallowseal", movement = "Walk", walkSpeed = 5, fleeSpeed = 8, fleeRadius = 12, petTrait = "Paint",
		artBrief = "Marshmallow-white seal with pastel swirl pattern (Uncommon)." },
	{ id = "Swirlpus", displayName = "Swirlpus", rarity = "Rare", island = "Candy", incomePerSecond = 6,
		source = "pack:Octopus", modelKey = "Swirlpus", movement = "Hover", walkSpeed = 6, fleeSpeed = 10, fleeRadius = 14, petTrait = "Luck",
		artBrief = "Restyled Deep Blue octopus as a sky floater: candy-swirl tentacles with glowing trim." },
	{ id = "Sugarsphinx", displayName = "Sugarsphinx", rarity = "Legendary", island = "Candy", incomePerSecond = 40,
		source = "pack:SandSphinx", modelKey = "Sugarsphinx", movement = "Walk", walkSpeed = 4, fleeSpeed = 9, fleeRadius = 20, petTrait = "Coins",
		artBrief = "Legendary: caramel and icing sphinx; aura plus sugar-sparkle trail." },

	-------------------------------------------------- Crystal (island 3, ice blues and lilac)
	{ id = "Frostnip", displayName = "Frostnip", rarity = "Uncommon", island = "Crystal", incomePerSecond = 2.5,
		source = "pack:ArcticFox", modelKey = "Frostnip", movement = "Walk", walkSpeed = 6, fleeSpeed = 10, fleeRadius = 14, petTrait = "Speed",
		artBrief = "White with lilac frost pattern." },
	{ id = "Shardhorn", displayName = "Shardhorn", rarity = "Rare", island = "Crystal", incomePerSecond = 6,
		source = "pack:Rhino", modelKey = "Shardhorn", movement = "Walk", walkSpeed = 4, fleeSpeed = 8, fleeRadius = 14, petTrait = "Paint",
		artBrief = "Crystal horn with glowing trim; slow and heavy." },
	{ id = "Glacier", displayName = "Glacier", rarity = "Epic", island = "Crystal", incomePerSecond = 15,
		source = "pack:PolarBear", modelKey = "Glacier", movement = "Walk", walkSpeed = 5, fleeSpeed = 10, fleeRadius = 16, petTrait = "Coins",
		artBrief = "Ice shards on the back that pulse (animated part)." },
	{ id = "Tundrabell", displayName = "Tundrabell", rarity = "Legendary", island = "Crystal", incomePerSecond = 40,
		source = "pack:Mammoth", modelKey = "Tundrabell", movement = "Walk", walkSpeed = 4, fleeSpeed = 9, fleeRadius = 20, petTrait = "Luck",
		artBrief = "Legendary: aura plus trail. Bells of ice on the tusks chime as it walks." },
	-- New for the 80-stage world (world spec 4.3); turntable approval pending.
	{ id = "Glintpip", displayName = "Glintpip", rarity = "Common", island = "Crystal", incomePerSecond = 1,
		source = "pack:Penguin", modelKey = "Glintpip", movement = "Walk", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Coins",
		artBrief = "Small ice-blue penguin with a glint on its chest. Glassreach's first Common." },
	{ id = "Spiralshell", displayName = "Spiralshell", rarity = "Common", island = "Crystal", incomePerSecond = 1,
		source = "pack:Nautilus", modelKey = "Spiralshell", movement = "Hover", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Luck",
		artBrief = "Restyled Deep Blue nautilus as a sky floater: lilac ice shell." },
	{ id = "Lanternfin", displayName = "Lanternfin", rarity = "Rare", island = "Crystal", incomePerSecond = 6,
		source = "pack:Anglerfish", modelKey = "Lanternfin", movement = "Hover", walkSpeed = 6, fleeSpeed = 10, fleeRadius = 14, petTrait = "Reach",
		artBrief = "Restyled Deep Blue anglerfish as a sky floater: glowing lantern lure (Rare trim)." },
	{ id = "Geodeback", displayName = "Geodeback", rarity = "Epic", island = "Crystal", incomePerSecond = 15,
		source = "pack:GiantIsopod", modelKey = "Geodeback", movement = "Walk", walkSpeed = 6, fleeSpeed = 12, fleeRadius = 16, petTrait = "Paint",
		artBrief = "Restyled Dino Valley isopod: crystal geode plates that pulse (animated part)." },

	-------------------------------------------------- Storm (island 4, slate, teal, electric yellow)
	{ id = "Voltstripe", displayName = "Voltstripe", rarity = "Uncommon", island = "Storm", incomePerSecond = 2.5,
		source = "pack:Zebra", modelKey = "Voltstripe", movement = "Walk", walkSpeed = 8, fleeSpeed = 14, fleeRadius = 16, petTrait = "Speed",
		artBrief = "Stripes in electric yellow on slate." },
	{ id = "Nimbusneck", displayName = "Nimbusneck", rarity = "Rare", island = "Storm", incomePerSecond = 6,
		source = "pack:Giraffe", modelKey = "Nimbusneck", movement = "Hover", walkSpeed = 5, fleeSpeed = 10, fleeRadius = 18, petTrait = "Luck",
		artBrief = "Head in a small cloud; glowing trim on the spots." },
	{ id = "Thunderpaw", displayName = "Thunderpaw", rarity = "Epic", island = "Storm", incomePerSecond = 15,
		source = "pack:ShadowPanther", modelKey = "Thunderpaw", movement = "Walk", walkSpeed = 8, fleeSpeed = 16, fleeRadius = 20, petTrait = "Paint",
		artBrief = "Sparks jump between paws (animated part)." },
	{ id = "Stormmane", displayName = "Stormmane", rarity = "Legendary", island = "Storm", incomePerSecond = 40,
		source = "pack:Lion", modelKey = "Stormmane", movement = "Walk", walkSpeed = 7, fleeSpeed = 14, fleeRadius = 22, petTrait = "Paint",
		artBrief = "Mane is a rolling storm cloud with lightning; aura plus trail." },
	-- New for the 80-stage world (world spec 4.3); turntable approval pending.
	{ id = "Zapwing", displayName = "Zapwing", rarity = "Common", island = "Storm", incomePerSecond = 1,
		source = "pack:Meganeura", modelKey = "Zapwing", movement = "Fly", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Speed",
		artBrief = "Dino Valley dragonfly restyled for the storm: slate wings with yellow veins." },
	{ id = "Rumblecrab", displayName = "Rumblecrab", rarity = "Common", island = "Storm", incomePerSecond = 1,
		source = "pack:Crab", modelKey = "Rumblecrab", movement = "Walk", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8, petTrait = "Coins",
		artBrief = "Restyled Deep Blue crab: slate shell, teal claws that spark." },
	{ id = "Gustfin", displayName = "Gustfin", rarity = "Uncommon", island = "Storm", incomePerSecond = 2.5,
		source = "pack:Barracuda", modelKey = "Gustfin", movement = "Fly", walkSpeed = 5, fleeSpeed = 8, fleeRadius = 12, petTrait = "Reach",
		artBrief = "Restyled Deep Blue barracuda as a sky flyer: wind-streak pattern (Uncommon)." },
	{ id = "Thunderback", displayName = "Thunderback", rarity = "Epic", island = "Storm", incomePerSecond = 15,
		source = "pack:Silverback", modelKey = "Thunderback", movement = "Walk", walkSpeed = 6, fleeSpeed = 12, fleeRadius = 16, petTrait = "Coins",
		artBrief = "Storm-grey silverback whose back crackles with lightning (animated part)." },

	-------------------------------------------------- Mythic and Secret (original, bespoke voxel)
	-- Ribbon Kite (Mythic) is held for a post-launch update (DECISIONS 10 Dec, rares round 5).
	{ id = "HaloRam", displayName = "Halo Ram", rarity = "Mythic", island = nil, incomePerSecond = 400,
		source = "rebuilt:Camel", modelKey = "HaloRam", movement = "Hover", walkSpeed = 6, fleeSpeed = 0, fleeRadius = 0, petTrait = "Luck",
		artBrief = "Cloud-wool ram with a turning paint-halo ring and drip trail; Wet Paint drips by default." },
	{ id = "TempestWhale", displayName = "Tempest Whale", rarity = "Secret", island = nil, incomePerSecond = 4000,
		source = "rebuilt:Orca", modelKey = "TempestWhale", movement = "Fly", walkSpeed = 6, fleeSpeed = 0, fleeRadius = 0, petTrait = "Coins",
		artBrief = "Cloud whale, Stormglass body with lightning inside, cloud wake, brings a lightning front." },
	{ id = "AuroraRay", displayName = "Aurora Ray", rarity = "Secret", island = nil, incomePerSecond = 4000,
		source = "rebuilt:MantaRay", modelKey = "AuroraRay", movement = "Fly", walkSpeed = 7, fleeSpeed = 0, fleeRadius = 0, petTrait = "Paint",
		artBrief = "Sky manta whose wings trail an aurora sheet; tints the server sky green-violet." },
}

return Creatures
