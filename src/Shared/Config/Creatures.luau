--!strict
-- Every creature. Weekly content = new rows here + art. Pure data.
--
-- Names are PROVISIONAL until Cameron approves the art lead's style sheet. Display names are our
-- own: never the pack's names, never "Catching Animals" wording.
-- source: "pack:<PackId>" = recoloured from the licensed voxel pack (git-ignored, never pushed);
--         "original" = built by us with the splat-voxel-creatures skill.
-- modelKey: name of the Model under ReplicatedStorage.CreatureModels (the orchestrator uploads them).
-- incomePerSecond: coins per second in the pen at Finish None, before rebirth and boosts.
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
	artBrief: string,
}

local Creatures: { Creature } = {
	-------------------------------------------------- Meadow (island 1, warm greens)
	{ id = "PuffBun", displayName = "Puff Bun", rarity = "Common", island = "Meadow", incomePerSecond = 1,
		source = "pack:Bunny", modelKey = "PuffBun", movement = "Walk", walkSpeed = 4, fleeSpeed = 0, fleeRadius = 0,
		artBrief = "First creature every player tames. Cream and peach, round, slow. Must read cute at 15 studs." },
	{ id = "Mudlet", displayName = "Mudlet", rarity = "Uncommon", island = "Meadow", incomePerSecond = 2.5,
		source = "pack:Piglet", modelKey = "Mudlet", movement = "Walk", walkSpeed = 5, fleeSpeed = 7, fleeRadius = 10,
		artBrief = "Patterned (Uncommon = pattern). Moss-green patches on pink." },
	{ id = "Emberbrush", displayName = "Emberbrush", rarity = "Rare", island = "Meadow", incomePerSecond = 6,
		source = "pack:Fox", modelKey = "Emberbrush", movement = "Walk", walkSpeed = 6, fleeSpeed = 10, fleeRadius = 14,
		artBrief = "Glowing trim on tail tip and ears (Rare = glowing trim)." },
	{ id = "Glimmerhorn", displayName = "Glimmerhorn", rarity = "Epic", island = "Meadow", incomePerSecond = 15,
		source = "pack:Stag", modelKey = "Glimmerhorn", movement = "Walk", walkSpeed = 6, fleeSpeed = 12, fleeRadius = 16,
		artBrief = "Animated part (Epic): antlers shed slow drifting paint motes." },

	-------------------------------------------------- Candy (island 2, pinks and mint)
	{ id = "Sherbet", displayName = "Sherbet", rarity = "Common", island = "Candy", incomePerSecond = 5,
		source = "pack:Chick", modelKey = "Sherbet", movement = "Hover", walkSpeed = 4, fleeSpeed = 6, fleeRadius = 8,
		artBrief = "Tiny round bird in sherbet orange, hovers with a bob." },
	{ id = "Gumdrop", displayName = "Gumdrop", rarity = "Uncommon", island = "Candy", incomePerSecond = 12,
		source = "pack:Capuchin", modelKey = "Gumdrop", movement = "Walk", walkSpeed = 6, fleeSpeed = 9, fleeRadius = 12,
		artBrief = "Mint and pink stripes." },
	{ id = "Sugarflick", displayName = "Sugarflick", rarity = "Rare", island = "Candy", incomePerSecond = 30,
		source = "pack:FennecFox", modelKey = "Sugarflick", movement = "Walk", walkSpeed = 7, fleeSpeed = 12, fleeRadius = 16,
		artBrief = "Huge ears with glowing candy-pink trim." },
	{ id = "Taffycat", displayName = "Taffycat", rarity = "Epic", island = "Candy", incomePerSecond = 75,
		source = "pack:Caracal", modelKey = "Taffycat", movement = "Walk", walkSpeed = 7, fleeSpeed = 14, fleeRadius = 18,
		artBrief = "Ear tufts stretch and snap like taffy (animated part)." },

	-------------------------------------------------- Crystal (island 3, ice blues and lilac)
	{ id = "Frostnip", displayName = "Frostnip", rarity = "Uncommon", island = "Crystal", incomePerSecond = 60,
		source = "pack:ArcticFox", modelKey = "Frostnip", movement = "Walk", walkSpeed = 6, fleeSpeed = 10, fleeRadius = 14,
		artBrief = "White with lilac frost pattern." },
	{ id = "Shardhorn", displayName = "Shardhorn", rarity = "Rare", island = "Crystal", incomePerSecond = 150,
		source = "pack:Rhino", modelKey = "Shardhorn", movement = "Walk", walkSpeed = 4, fleeSpeed = 8, fleeRadius = 14,
		artBrief = "Crystal horn with glowing trim; slow and heavy." },
	{ id = "Glacier", displayName = "Glacier", rarity = "Epic", island = "Crystal", incomePerSecond = 375,
		source = "pack:PolarBear", modelKey = "Glacier", movement = "Walk", walkSpeed = 5, fleeSpeed = 10, fleeRadius = 16,
		artBrief = "Ice shards on the back that pulse (animated part)." },
	{ id = "Tundrabell", displayName = "Tundrabell", rarity = "Legendary", island = "Crystal", incomePerSecond = 1250,
		source = "pack:Mammoth", modelKey = "Tundrabell", movement = "Walk", walkSpeed = 4, fleeSpeed = 9, fleeRadius = 20,
		artBrief = "Legendary: aura plus trail. Bells of ice on the tusks chime as it walks." },

	-------------------------------------------------- Storm (island 4, slate, teal, electric yellow)
	{ id = "Voltstripe", displayName = "Voltstripe", rarity = "Uncommon", island = "Storm", incomePerSecond = 300,
		source = "pack:Zebra", modelKey = "Voltstripe", movement = "Walk", walkSpeed = 8, fleeSpeed = 14, fleeRadius = 16,
		artBrief = "Stripes in electric yellow on slate." },
	{ id = "Nimbusneck", displayName = "Nimbusneck", rarity = "Rare", island = "Storm", incomePerSecond = 720,
		source = "pack:Giraffe", modelKey = "Nimbusneck", movement = "Hover", walkSpeed = 5, fleeSpeed = 10, fleeRadius = 18,
		artBrief = "Head in a small cloud; glowing trim on the spots." },
	{ id = "Thunderpaw", displayName = "Thunderpaw", rarity = "Epic", island = "Storm", incomePerSecond = 1800,
		source = "pack:ShadowPanther", modelKey = "Thunderpaw", movement = "Walk", walkSpeed = 8, fleeSpeed = 16, fleeRadius = 20,
		artBrief = "Sparks jump between paws (animated part)." },
	{ id = "Stormmane", displayName = "Stormmane", rarity = "Legendary", island = "Storm", incomePerSecond = 6000,
		source = "pack:Lion", modelKey = "Stormmane", movement = "Walk", walkSpeed = 7, fleeSpeed = 14, fleeRadius = 22,
		artBrief = "Mane is a rolling storm cloud with lightning; aura plus trail." },

	-------------------------------------------------- Mythic and Secret (original, bespoke voxel)
	{ id = "RibbonKite", displayName = "Ribbon Kite", rarity = "Mythic", island = nil, incomePerSecond = 25000,
		source = "original", modelKey = "RibbonKite", movement = "Fly", walkSpeed = 8, fleeSpeed = 0, fleeRadius = 0,
		artBrief = "Origami kite-bird, 4 long ribbon-tail Beams, orbiting paint moons, halo. Reads at 40 px." },
	{ id = "HaloRam", displayName = "Halo Ram", rarity = "Mythic", island = nil, incomePerSecond = 25000,
		source = "rebuilt:Camel", modelKey = "HaloRam", movement = "Hover", walkSpeed = 6, fleeSpeed = 0, fleeRadius = 0,
		artBrief = "Cloud-wool ram with a turning paint-halo ring and drip trail; Wet Paint drips by default." },
	{ id = "TempestWhale", displayName = "Tempest Whale", rarity = "Secret", island = nil, incomePerSecond = 400000,
		source = "rebuilt:Orca", modelKey = "TempestWhale", movement = "Fly", walkSpeed = 6, fleeSpeed = 0, fleeRadius = 0,
		artBrief = "Cloud whale, Stormglass body with lightning inside, cloud wake, brings a lightning front." },
	{ id = "AuroraRay", displayName = "Aurora Ray", rarity = "Secret", island = nil, incomePerSecond = 400000,
		source = "original", modelKey = "AuroraRay", movement = "Fly", walkSpeed = 7, fleeSpeed = 0, fleeRadius = 0,
		artBrief = "Sky manta whose wings trail an aurora sheet; tints the server sky green-violet." },
}

return Creatures
