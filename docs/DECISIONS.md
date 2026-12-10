# Decisions log

Cameron's calls, newest first. Builders follow these over any earlier draft.

## 10 Dec 2026 (rare creatures)
- Two rounds of scratch-built Mythic/Secret voxels fell short of the pack's Legendaries. Cameron chose to rebuild the 2 Mythics and 2 Secrets from pack bodies, heavily reworked with our own features (source "rebuilt:<PackId>"); never a plain recolour. Studio now syncs the full Ultimate pack (81 animals).

## 10 Dec 2026 (Crystal and Storm approvals)
- Approved: Frostnip, Shardhorn, Glacier, Tundrabell (Crystal); Voltstripe, Nimbusneck, Thunderpaw, Stormmane (Storm). Legendary paint dabs glow (Neon). All 16 species now built as ReplicatedStorage.CreatureModels templates.
- Image ids: Frostnip 72185398246795, Shardhorn 140491847094102, Glacier 123976473477674, Tundrabell 74005115457143, Voltstripe 73715424051990, Nimbusneck 120595164444579, Thunderpaw 133207027413517, Stormmane 135456132640105.

## 10 Dec 2026 (creature approvals)
- Approved for the game: PuffBun, Mudlet, Emberbrush, Glimmerhorn (Meadow); Sherbet, Gumdrop, Sugarflick, Taffycat (Candy). Blue sky backdrop for every render. Gumdrop over the Uncommon triangle budget (pack mesh) accepted.
- In-world size: height = pack RestHeight x template authored scale x Rarities.scale (PuffBun about 3.2 studs).
- Server size set to 8 on Creator Hub (Place > Access, Maximum Visitor Count), 10 Dec. Studio still reports MaxPlayers 60 in play-tests; that is a known Studio display quirk.
- Atlas upload: done through Creator Hub (decals on Cameron's account), image ids in tools/studio/build_creature_templates.luau. Orchestrator originally planned to import the 8 recoloured atlases through Studio's Asset Manager on Cameron's Mac (Cameron approved screen control).

## 10 Dec 2026 (style sheet v1)
- Creature colours: BRIGHT creatures, not muted. The art lead raises the creature ramps to full island saturation (style sheet section 3 to be revised before renders).
- Rare names: Storm Leviathan renamed Tempest Whale (id TempestWhale). Halo Ram stays.
- Every creature gets the signature 2x2 paint dab in its island accent colour, growing with rarity.
- Mythic and Secret may exceed the 35-voxel rule (Tempest Whale about 56 long, Aurora Ray about 50 wingspan) with an 8,000-triangle budget.
- Licence: the pack creator's approval of AI look-alikes (10 Dec 2026) exists as a Discord screenshot. Cameron keeps it on the Mac at assets/creatures/_pack_docs/creator-approval-2026-12-10.png (git-ignored).

## 10 Dec 2026 (orchestrator, open to change)
- Common to Legendary rarity is fixed per species at spawn; Mythic and Secret are rolled at tame time.
- Offline earnings 50% of income, capped at 8 hours.
- Full pen: a better new tame replaces the weakest (sold for coins); otherwise the new tame is sold. The index always counts it.
