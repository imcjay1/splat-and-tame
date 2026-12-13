# Splat and Tame, pass 4: design contract

Design director, 13 Dec 2026. Branch `design/pass4`. Wave 2 builders implement this document; where it and a Config
file disagree, the Config file wins and the doc is the bug. UK English, no emojis, no "bot" wording.

How to read each system: **Player sees**, **Numbers** (always a Config path), **Data** (saved fields), **Remotes**,
**Events**, **Unlock**, **Owner**. Section 10 is the ownership map. All new maths that two builders share is in
`src/Shared/Logic/Design4.luau` (tested); use it, do not re-derive it.

Important rule for tonight: the design commit adds NEW tables and does not change any number the live game reads
(`Stages`, `Upgrades`, `Economy`, `Finishes`, `Rarities` are byte-identical). `Config/Rebalance.luau` is the
hand-over; the econ4 builder folds it into the live tables and re-pins the pacing tests. The one exception is
`Config/Combat.luau` (merged from combat/feel4): its `hp.hpMultiplier` is tuned here and is live at once, so a
Common takes 4 hits from this merge on. Until econ4 folds the new toughness in, later stages are softer than designed.

## 0. Why the game feels "really easy" (the numbers today)

| Thing | Today | Why it is easy |
| --- | --- | --- |
| Hits to tame, Meadow_01 | Common 1, Uncommon 2, Rare 3, Epic 4, Legendary 6 paint at 1 paint a hit | A Common dies to one shot: 0.4 s at 2.5 shots a second |
| Toughness growth | x1.05 a stage: x2.5 at Meadow_20, x47 at Storm_20 | Paint Power alone reaches x14.65 and pets x3: a Storm_20 Legendary (283 paint) is 7 hits, about 1 s |
| Longest fight in the game | About 1 to 2 s, Alphas x3 | There is never a chase or a reason to upgrade to win a fight |
| Flee | Flee speed 0 to 16 against WalkSpeed 16 and range 40 to 128 studs; Puff Bun never moves; paint never decays | Nothing can get away |
| Stand prices | Fire Rate 25 x 1.6^n (all 12 levels: 7,300 coins), Range 30 x 1.55^n (6,700), Paint Power 60 x 1.42^n over 40 levels | Fire Rate and Range are maxed for 14,000 coins, inside the first 10 minutes; Paint Power is linear and runs out while toughness keeps growing |
| Gate coins | Meadow_02 250, _03 700, _04 3,300, _05 10,000, _06 38,000 | Model reach times 1.4, 2.7, 4.8, 7.1, 9.7 min: five gates in under 10 minutes |
| Rewards against gates | First entry 15 to 30% of the next gate, chest 30 to 45%, each quest 8 to 15% (9 a day) | 45 to 75% of every gate is handed over on arrival, before a single tame |
| Rarity | The same weights on every island (Common 60 falling to 25, Legendary 0.8 to 4% from stage 6); Mythic 1 in 5,000 and Secret 1 in 250,000 on ANY tame, Meadow_01 included | A Legendary is routine 10 minutes in and a Mythic can drop on the first lawn |
| Finishes | Wet Paint 1 in 12, Prism 1 in 60 | A "special" every dozen tames stops being special |
| Collect UI | The cinematic plays on every tame | Noise, not reward |
| Progression systems | Coins, 4 stands, pets with one buff and XP-only levels | Nothing asks the player to build anything |
| Whole game | Storm_20 at 767 minutes (12.8 h) of active play | No reason to come back on day 3 |

Pass 4 answer in one line: creatures have health that needs a build (stands x skill tree x pets), gates need level
as well as coins, rarity is locked to progress, and every session ends with something half-finished.

## 1. Difficulty and combat curve

**Player sees.** Every creature has a paint bar. A Common takes a short burst, a Rare a proper fight, an Epic a
chase, a Legendary a boss moment. Higher rarities dodge, run and shake paint off if left alone. Equipped pets lunge
at the creature you are painting.

**Numbers** (`Config/Combat.luau`, `Config/Rebalance.luau`).

`Config/Combat.luau` (owned by combat/feel4, merged) is the single source for health and evasion; the design pass
tuned its numbers and adds nothing beside it.

- Health in hits at damage 1: `Rarities.hitsToTame x Combat.hp.hpMultiplier x Stage.toughness`, Alpha x3, flock
  x0.5 (`CombatMath.maxHp`). Tuned to Common 4, Uncommon 7, Rare 14, Epic 24, Legendary 45 on Meadow_01 (combat
  shipped 3 / 4 / 5 / 6 / 9, which made a Legendary three Commons). The reserved first Puff Bun takes 2.
- `toughness` per stage is in `Rebalance.gates` (Meadow_01 = 1), derived by the sim so the typical player holds the
  time to tame below. Samples: Meadow_05 x2.95, Meadow_10 x12.1, Meadow_20 x95, Candy_10 x728, Candy_20 x2,140,
  Crystal_20 x6,720, Storm_20 x12,100. (Today: x1.2, x1.55, x2.5, x4.1, x6.7, x17.8, x47.)
- Player damage per hit comes from `CombatService.getStats`: `(Paint Power stand + flat) x (1 + percent)`, where
  the percents of every stat provider ADD: tree PaintDamage (up to +110%) + pet Damage boost (up to +800%) +
  rebirth Paint perk. Crit 8% for x2 (tree adds chance and multiplier; caps 60% and x5).
- Shots a second = Fire Rate stand x (1 + tree FireRate), cap 10 (`Combat.blaster.caps`; FireShot allows 12).
- Pets (`PetPower.attack`): each equipped pet hits the creature its owner last hit, every 3.1 s, for 25% of the
  owner's damage (x rarity 1 to 3, +10% a star, + tree PetDamage). Combat's limits apply on top
  (`Combat.pets`): one pet hit per 0.35 s per owner, 25% of a bar per hit, 40 studs. Seven pets land a hit about
  every 0.44 s: roughly 20 to 30% extra damage, never a replacement for aiming.
- Evasion tiers (`Combat.evasion.tiers`, tier = rarity + island bonus + 1 for an Alpha, capped at 4):

| Tier | Who | Strafes | Dodges a shot | Sprint burst | Flee speed |
| --- | --- | --- | --- | --- | --- |
| 0 Calm | the first tame | no | never | never | x1 |
| 1 Skittish | Common, Uncommon (Meadow, Candy) | x0.7 walk speed for 3 s | never | never | x1 |
| 2 Nimble | Rare; Common and Uncommon on Glassreach and Thunderhead | x1.0 for 4 s | 20%, every 2.5 s | once at 75% paint, 1.2 s | x1.1 |
| 3 Slippery | Epic, Legendary; Rare on Glassreach and Thunderhead | x1.2 for 5 s | 30%, every 2 s | once at 70%, 1.5 s | x1.2 |
| 4 Elusive | Epic and Legendary on Glassreach and Thunderhead, Alphas of tier 3, Mythic, Secret | x1.4 for 6 s | 38%, every 1.6 s | once at 60%, 1.8 s | x1.35 |

  Paint fades after 4 s without a hit, 10% of the bar a second, so tag-and-walk-away never works. From Sugar Shelf
  on, a shot warns stage-mates within 14 / 20 / 26 studs and they scatter.

**Target time to tame** (seconds of sustained fire, typical player at the power the sim says they hold; flee time
is on top). From the sim, section 9:

| Island band | Common | Uncommon | Rare | Epic | Legendary |
| --- | --- | --- | --- | --- | --- |
| Meadow A | 1.4 | 2.5 | 5.5 | - | - |
| Meadow B | 1.6 | 2.8 | 7.0 | - | - |
| Meadow C | 1.8 | 3.2 | 7.7 | 15.0 | - |
| Meadow D | 2.0 | 3.6 | 8.8 | 17.4 | 35.1 |
| Candy A | 2.0 | 3.6 | 8.9 | 17.5 | 30.9 |
| Candy B | 2.2 | 3.9 | 9.6 | 18.6 | 38.7 |
| Candy C | 2.3 | 4.0 | 10.0 | 19.5 | 36.6 |
| Candy D | 2.3 | 4.1 | 10.2 | 20.1 | 38.0 |
| Crystal A | 2.5 | 4.4 | 10.8 | 21.0 | 39.7 |
| Crystal B | 2.7 | 4.7 | 11.8 | 23.1 | 43.3 |
| Crystal C | 2.9 | 5.1 | 12.7 | 24.7 | 46.6 |
| Crystal D | 3.1 | 5.4 | 13.6 | 26.7 | 50.0 |
| Storm A | 2.9 | 5.1 | 12.9 | 25.3 | 46.7 |
| Storm B | 3.2 | 5.6 | 14.1 | 27.7 | 51.8 |
| Storm C | 3.6 | 6.3 | 15.7 | 30.8 | 57.0 |
| Storm D | 4.0 | 6.9 | 17.3 | 33.9 | 64.4 |

Read it as: a Common is a 2 to 3 s burst everywhere, a Rare 6 to 14 s, an Epic 15 to 28 s, a Legendary 35 to 60 s.
An engaged player with a tuned tree and fused pets is about 35% faster.

**Gates** (`Rebalance.gates`, 79 rows: coins, toughness, reachMinutes, playerLevel). First-session curve:

| Gate | Today | Pass 4 | Reach target |
| --- | --- | --- | --- |
| Meadow_02 | 250 | 640 | 2.5 min |
| Meadow_03 | 700 + 3 tames | 1,900 + 3 tames | 5 min |
| Meadow_04 | 3,300 | 3,800 | 8 min |
| Meadow_05 | 10,000 + 10 tames | 6,100 + 10 tames + level 3 | 11.5 min |
| Meadow_06 (Meadow_05 done) | 38,000 | 11,000 | 15 min |
| Meadow_10 | 520,000 | 110,000 + 25 tames + level 5 | 32 min |
| Meadow_20 | 11,000,000 | 3,900,000 + 100 tames + level 9 | 89 min |
| Candy_01 (Meadow done) | 15,000,000 | 8,800,000 + Index + level 10 | 102 min |
| Candy_20 | 2.3e9 | 3.7e9 + level 19 | 7.4 h |
| Crystal_01 | 3.5e9 + rebirth 1 | 7.4e9 + rebirth 1 (3.2e9) + level 20 | 8.3 h |
| Storm_20 | 1.3e14 | 3.7e14 + level 41 | 31.8 h |

Some coin numbers fall and the game still gets harder: rewards no longer pay most of the gate (section 9.3), a tame
takes 4 to 5 times longer, and stands cost real money. New gate requirement kind `PlayerLevel` on every island gate and
every 5th stage, set at 80% of the level the typical player holds there: playing normally never notices it; a coin
gift, a 2x pass or a stack of offline coins cannot skip the island. Existing Tames, IndexSpecies, Upgrade and
Rebirths requirements stay.

**Data.** None saved. Live creature attributes `MaxHp`, `EvasionTier`, `Evade`, `DodgeAt` (World.CreatureAttributes).
**Remotes.** `FireShot` unchanged (12/s, burst 16). `ShotResult` (S2C, to the shooter: uid, result, drops, paint,
crit) and `PetShotFx` (S2C unreliable: ownerUserId, fromPos, uid, drops) move from `ReplicatedStorage.CombatNet`
into Contracts.
**Events.** `PetHit { player, petUid, targetUid, paint, tamed }`.
**Services.** `CombatService.applyDamage`, `getStats`, `registerStatProvider`, `onDamaged` (Contracts/Services).
Providers: `StatTree` (stat tree builder), `Pets` (pets server), `Perks` (econ4).
**Unlock.** From the first shot. **Owner.** combat (merged); econ4 folds toughness into `Stages`.

## 2. Rarity by island

**Player sees.** Better islands and later stages show better creatures, always. The stage sign shows that band's
odds. A Legendary is impossible on the first ten Puffmeadow stages and a Mythic is close to impossible anywhere in
Puffmeadow. Shiny and Gold versions exist of every creature.

**Numbers** (`Config/RarityTables.luau`). Bands: A = stages 1-5, B = 6-10, C = 11-15, D = 16-20. Weights are percent
of wild spawns. Ceiling = the best rarity that band can ever give from ANY source (spawn, pod, flock, lure, pity).

| Island band | Common | Uncommon | Rare | Epic | Legendary | Ceiling | Mythic, 1 in | Secret, 1 in |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Meadow A | 78 | 20 | 2 | 0 | 0 | Rare | never | never |
| Meadow B | 68 | 25 | 6 | 1 | 0 | Epic | never | never |
| Meadow C | 60 | 27 | 10 | 2.8 | 0.2 | Legendary | 50,000 | never |
| Meadow D | 54 | 28 | 13 | 4.5 | 0.5 | Legendary | 25,000 | never |
| Candy A | 50 | 29 | 15 | 5.4 | 0.6 | Mythic | 12,000 | never |
| Candy B | 46 | 29 | 17.2 | 7 | 0.8 | Secret | 8,000 | 2,000,000 |
| Candy C | 42 | 29 | 19 | 9 | 1.0 | Secret | 6,000 | 1,000,000 |
| Candy D | 38 | 29 | 21 | 10.7 | 1.3 | Secret | 5,000 | 600,000 |
| Crystal A | 34 | 29 | 23 | 12.4 | 1.6 | Secret | 4,000 | 400,000 |
| Crystal B | 31 | 28 | 25 | 14 | 2.0 | Secret | 3,200 | 300,000 |
| Crystal C | 28 | 27 | 27 | 15.6 | 2.4 | Secret | 2,600 | 220,000 |
| Crystal D | 25 | 26 | 29 | 17.2 | 2.8 | Secret | 2,200 | 160,000 |
| Storm A | 22 | 25 | 30 | 19.7 | 3.3 | Secret | 1,800 | 120,000 |
| Storm B | 19 | 24 | 31 | 22.2 | 3.8 | Secret | 1,500 | 90,000 |
| Storm C | 16 | 23 | 32 | 24.6 | 4.4 | Secret | 1,200 | 70,000 |
| Storm D | 13 | 22 | 33 | 27 | 5 | Secret | 1,000 | 50,000 |

Rules (Schema and tests pin them): every row sums to 100; from one band to the next Common never rises, Rare, Epic
and Legendary never fall, Mythic and Secret odds never get worse, the ceiling never falls. A rarity with no species
on a stage is dropped there and the rest keep their ratios. Luck reweights only rarities at or under the ceiling.
Luck on the Mythic and Secret rolls is capped per island: Meadow 1 (luck does nothing), Candy 3, Crystal 6, Storm 10.
Hub pods use the band of the stage they are priced from; stage pods use their own stage's band.

**Pity** (`RarityTables.pity`). Legendary pity: off in Meadow A and B; Meadow C and D every 400 tames, Candy 300,
Crystal 250, Storm 200. Mythic pity: off in Meadow and Candy, Crystal 6,000 tames, Storm 3,000. Pity never breaks
a ceiling. No Secret pity.

**Shiny and Gold** (`RarityTables.variants`). They are the finish ladder, renamed; one separate roll per tame,
rarest first. The saved finish ids do NOT change, so no save, art key or UI key moves tonight:
**`WetPaint` is Shiny, `Prism` is Gold** (`RarityTables.shinyFinishId`, `goldFinishId`). Player-facing text says
Shiny and Gold only.

| Variant | Saved id | Roll, 1 in (Meadow / Candy / Crystal / Storm) | Pet power | Pen income | Other way to get it |
| --- | --- | --- | --- | --- | --- |
| Shiny | WetPaint | 200 / 170 / 140 / 110 | x1.5 | x2 | Make Shiny (fusion) |
| Gold | Prism | 5,000 / 4,000 / 3,000 / 2,200 | x2.5 | x5 | Make Gold (fusion) |
| Aurora | Aurora | never / 40,000 / 25,000 / 15,000 | x4 | x12 | roll only |
| Stormglass | Stormglass | never / never / never / 150,000 | x6 | x30 | roll only, Thunderhead |

Today Wet Paint is 1 in 12 and Prism 1 in 60: econ4 replaces `Finishes.oneIn` and `incomeMultiplier` with these
and sets the display names. Variant luck is capped at x5. `Stage.finishLuck` (stages 13 to 20) still gives its
second roll.

**Data.** `pen[].finish` unchanged. `index[id].finishes` already records variants seen. `pity.sinceLegendary`
unchanged (the island's threshold is read at check time); Mythic pity uses a new `pity.sinceMythic` that econ4 adds
additively (no version bump: `fillMissing`).
**Remotes.** None new. `TameResult` gains optional `copies`, `copiesGained`, `playerXp`, `petHits` and
`isNewVariant` (same value as the `isNewFinish` Economy already sends).
**Unlock.** Always on. **Owner.** econ4 (Rolls, Stages.rarityWeights, Finishes); art/pets4 for Shiny and Gold looks;
vfx4 for the variant shimmer.

## 3. Pets: equip, upgrade, fuse

**Player sees.** A pet is any creature in the pen, equipped into a slot. It follows, shows one big number (Power),
boosts the player and attacks what the player is painting. Pets level up with XP from taming plus coins. Catching
the same species again gives Copies, shown on every toast and card, and copies turn a pet into a starred, then
Shiny, then Gold pet. A pet from a later island starts far stronger than the same rarity from an earlier one.

**Power** (`Config/PetPower.luau`, `Design4.petPower`):

`power = round(100 x rarityPower x variant x (1 + 0.06 x (level - 1)) x starMultiplier x islandPower x 1.02^(stage index - 1))`

| | Common | Uncommon | Rare | Epic | Legendary | Mythic | Secret |
| --- | --- | --- | --- | --- | --- | --- | --- |
| rarityPower | 1 | 1.6 | 2.6 | 4.2 | 7 | 14 | 30 |
| Level cap (+5 a star) | 10 | 15 | 20 | 25 | 30 | 40 | 50 |
| Upgrade and fuse cost multiplier | 1 | 2 | 3.5 | 6 | 15 | 60 | 250 |

Island power: Puffmeadow 1, Sugar Shelf 2.5, Glassreach 6, Thunderhead 15. So a Sugar Shelf Common (250) beats a
Puffmeadow Uncommon from the summit (233), and a Thunderhead Rare (3,900) beats a Puffmeadow Legendary (1,020).
Examples: first Puff Bun 100; Shiny 150; Gold 250; Epic level 10 from Meadow_10 = 773.

**Boosts** (`Design4.petBoosts`, `sumBoosts`). Each pet boosts its own trait (`Creatures.petTrait`; display names
Damage, Coins, Luck, Speed, Range): `boost = traitScale x (power / 100)^traitExponent`.

| Trait (saved id) | Scale | Exponent | Power 100 | Power 773 | Power 200,000 | Cap, all pets |
| --- | --- | --- | --- | --- | --- | --- |
| Damage (Paint) | 0.05 | 0.45 | +5% | +12.6% | +153% | +800% |
| Coins | 0.04 | 0.40 | +4% | +9.1% | +84% | +400% |
| Luck | 0.03 | 0.30 | +3% | +5.5% | +29% | +100% |
| Speed | 0.03 | 0.20 | +3% | +4.5% | +13.7% | +40% |
| Range (Reach) | 0.03 | 0.20 | +3% | +4.5% | +13.7% | +30% |

**Fusing boosts all stats**: from 1 star a pet also gives 10 / 20 / 30 / 40 / 50% of its boost to each of the other
four traits (`starAllTraitShare`), power x1.3 / 1.7 / 2.2 / 2.9 / 3.8, level cap +5 a star, attack +10% a star.
Tree `PetBoost` multiplies the summed boosts before the caps.

**Auto-attack**: section 1 (`PetPower.attack`, through `CombatService.applyDamage(owner, creature, amount, "pet")`).
A pet attacks only a creature its owner has hit in the last 6 s, within 40 studs of the owner, so pets never farm for an idle player (Auto Tag stays the pass that does).

**Upgrading** (`UpgradePet`). `petXp` banks from tames: rarity rank x island XP (1 / 2 / 4 / 8) x (1 + tree PetXp)
for every equipped pet. Level L to L + 1 needs the banked XP for L + 1 (curve unchanged: 6 + 4 x L) AND coins:
`cost = 40 x rarity multiplier x 1.22^(L - 1) x incomeScale of the stage it was tamed on`. Puff Bun 1 to 2 = 40
coins; an Epic from Meadow_10: 913 for level 2, about 88,000 for level 25 (the gate there is 110,000). The card shows
"XP ready" or "Needs 34 XP" and the price; hold to buy several (`levels` 1 to 10).

**Copies and fusion** (`FusePet`). Every tame adds copies of that species whether or not the creature reaches the
pen: 1, or 2 for a Shiny, 5 for a Gold or better. Releasing from the pen adds 1. Copies are per species, cap 9,999.
The pen never has to hold duplicates. Three actions on one pet, each spends that species' copies plus coins:

| Action | Common | Uncommon | Rare | Epic | Legendary | Mythic | Secret |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Star 1 / 2 / 3 / 4 / 5 | 5/10/20/40/80 | 4/8/16/32/64 | 3/6/12/24/48 | 2/4/8/16/32 | 1/2/4/8/16 | 1/1/2/3/4 | 1/1/1/2/2 |
| Make Shiny (normal pet) | 20 | 15 | 10 | 8 | 5 | 3 | 2 |
| Make Gold (Shiny pet with 2 stars) | 60 | 45 | 30 | 24 | 15 | 9 | 6 |

Coins: `25 x rarity multiplier x 4^tier x incomeScale`, tier = the star reached, 2 for Make Shiny, 5 for Make Gold.
Substitute toggle: copies of another species of the SAME rarity count 3 for 1. Gold from fusion on a Puff Bun is
5 + 10 + 20 + 60 = 95 copies; on a Legendary 1 + 2 + 5 + 15 = 23 Legendary tames. The duplicate value is made
obvious in four places: the collect toast ("Puff Bun collected. Copies 4/5"), a progress ring on the pet card, a
pulsing Fuse button when any action is affordable, and the Index entry.

**Slots.** Unchanged: +1 at Meadow_03, Meadow_08, Meadow_15, Candy_01, Candy_10 (5), and the +2 Pet Slots pass
(product id 2121176626, already sold) on top: 7. Nothing in the tree adds slots.

**Data** (v3). `pen[].petLevel`, `pen[].star`, `copies { [creatureId]: n }`. `pets.equipped`, `pets.slots` unchanged.
**Remotes.**

| Remote | Payload | Limit | Returns / codes |
| --- | --- | --- | --- |
| `EquipPet`, `EquipBestPets` | unchanged | 4/s burst 6; 1/s burst 2 | Best now ranks by power |
| `UpgradePet` | uid, levels (1-10) | 4/s burst 6 | `{ uid, petLevel, coins }`; Locked, Invalid, MaxLevel, NotEnoughXp, NotEnoughCoins |
| `FusePet` | uid, action Star/Shiny/Gold, substitute | 2/s burst 4 | `{ uid, star, finish, copies, coins, power }`; Locked, Invalid, MaxLevel, NotEnoughCopies, NotEnoughCoins |
| `PetShotFx` (S2C, unreliable, sent by combat) | ownerUserId, fromPos, uid, drops | none | cosmetic: lunge, blob, number |

**Events.** `PetUpgraded`, `PetFused`, `PetHit`, `CopiesChanged`; coin reasons `PetUpgrade`, `Fuse`.
**Unlock.** Pets Meadow_03; PetUpgrade Meadow_04; Fusion (stars) Meadow_08; Make Shiny Meadow_12; Make Gold Candy_01.
**Owner.** pets4-server and pets4-ui (section 10).

## 4. Player level and the stat tree

### 4.1 Player level (`Config/Progression.luau`)

XP to go from level L to L + 1 = `round(60 x L^1.6)`: 60, 182, 348, 551, 788... Level cap 100. Never resets.

| Source | XP (x island 1 / 2 / 4 / 8, x tree PlayerXp) |
| --- | --- |
| Tame | Common 5, Uncommon 9, Rare 16, Epic 30, Legendary 80, Mythic 400, Secret 2,000; first of a species x5 |
| Stage first entry | 40 x order^1.15 (no island multiplier) |
| Quest claim | easy 30, medium 60, hard 120; rush 90 |
| Chest 25, Alpha 150, daily gift 50 x streak day (1-7) | |

Sim: typical players hit level 3 at 4.4 min, 5 at 12 min, 10 at 54 min, 20 at 4.5 h, 30 at 11 h, 50 at 29 h.
Skill points: 1 a level, 2 a rebirth, 2 per island summit, 1 from each weekly chest.

### 4.2 The tree (`Config/StatTree.luau`)

36 nodes, 4 branches of 9, laid out in 6 rows. A rank costs 1 point in rows 1 to 3 (mostly), 2 in rows 3 to 5,
5 for a capstone. Buying needs every required node at rank 1 or more, the player level and, for capstones, island
progress. The whole tree costs 259 points; a level 50 player holds about 59, so a build is a choice.

| Row | Blaster | Taming | Fortune | Companion |
| --- | --- | --- | --- | --- |
| 1 | Heavy Paint: +4% damage x5 | Firm Grip: +5% damage to Rare and above x5 | Coin Sense: +4% coins x5 | Pack Bond: +4% all pet boosts x5 (needs Meadow_03) |
| 2 | Quick Trigger: +2% fire rate x5 / Long Barrel: +4% range x5 | Lasso: creatures flee 4% slower x5 / Sticky Paint: paint fades 10% slower x5 | Lucky Streak: +3% luck x5 / Night Shift: +4% away rate x5 | Fetch: +8% pet damage x5 / Trainer: +10% pet XP x5 |
| 3 | Splat Crit: +3% crit chance x5 (level 8) / Thick Paint: +8% damage x5 (level 12, 2 pts) | Quick Study: +4% XP x5 (level 8) / Alpha Hunter: +10% Alpha damage x5 (level 12, 2 pts) | Deep Pockets: +6% coins x5 (level 8, 2 pts) / Long Nap: +1 away hour x4 (level 12) | Frenzy: +5% pet attack speed x5 (level 8) / Thrifty: -3% pet upgrade cost x5 (level 12, 2 pts) |
| 4 | Big Splat: +15% crit damage x5 (level 16) / Splash: 8% of a hit also paints creatures within 8 studs x5 (level 20) | Tracker: +8% damage to Rare and above x5 (level 16) / Patience: creatures dodge 4% less x5 (level 20) | Glint: +10% Shiny chance x5 (level 16) / Treasure Nose: +5% reward coins x5 (level 20) | Whistle: +10% pet range x5 (level 16) / Forgemaster: -5% fuse cost x5 (level 20, Meadow_08) |
| 5 | Rapid Fire: +2% fire rate x5 (level 26) | Scholar: +4% XP x5 (level 26) | Fortune: +4% luck x5 (level 26) | Pack Hunter: +10% pet damage x5 (level 26) |
| 6 capstone (5 pts) | Overcharge: +50% damage (Candy_10) | Master Tamer: Legendary and above roll the variant twice, best kept (Candy_20) | Golden Touch: +25% coins (Crystal_01) | Alpha Pack: +25% all pet boosts (Candy_10) |

Rows 4 and 5 cost 2 points a rank. Maximum from the tree: damage +110%, fire rate +20%, coins +75%, luck +35%,
away earnings +20 points of rate and +4 hours.

**Respec** (`StatTree.respec`): refunds every point. First one free; after that 10% of the next gate's coins
(minimum 500), once per 10 minutes.

**Stands and the tree.** The walk-up stands stay as they are in the world. Stands are the coin sink and give the
base values; the tree is the point sink and multiplies them; pets multiply again. Nothing folds into anything, so
the stand boards, gate requirements and the first-upgrade onboarding step keep working. Rebirth never touches the
tree, the level or the points.

**Data** (v3). `level`, `xp`, `tree { ranks, respecs, lastRespecAt }`, `bonusPoints`.
**Remotes.**

| Remote | Payload | Limit | Returns / codes |
| --- | --- | --- | --- |
| `BuyNode` | nodeId | 4/s burst 8 | `{ nodeId, rank, pointsLeft }`; Locked (data.reason Feature/Requires/Level/Stage), MaxLevel, NotEnoughPoints, Invalid |
| `RespecTree` | none | 1 per 5 s, burst 1 | `{ pointsLeft, coins, respecs }`; NotEnoughCoins, Busy (data.readyAt), Invalid |
| `XpGained` (S2C) | amount, reason, level, xp, xpToNext | max 4/s, batched | |
| `LevelUp` (S2C) | level, points, rewards | | one per level |
| `TreeState` (S2C) | stats, pointsLeft | | on join and after every change |

**Events.** `PlayerXpGained`, `PlayerLevelUp`, `NodeBought`, `TreeRespec`, `TreeStatsChanged`.
**Feeding combat.** `CombatService.registerStatProvider("StatTree", fn)`: PaintDamage -> `damage.percent`, FireRate
-> `fireRate.percent`, Range -> `range.percent`, CritChance -> `critChance.flat`, CritDamage ->
`critMultiplier.flat`. The per-target stats go the same way since combat/feel4b (13 Dec): TamePower and AlphaDamage
as `tamePower.percent` and `alphaDamage.percent`, Splash, FleeSlow, PaintHold and DodgeDown as `splash`, `fleeSlow`,
`paintHold` and `dodgeDown` `.flat`, capped by `Combat.blaster.targetCaps`. `StatTree.pendingCombatStats` is empty,
so all 36 nodes can be bought; a stat listed there shows its nodes as "Coming soon" and the server refuses them.
Every other reader uses `StatTreeService.getStat(player, stat)`.
**Unlock.** XP from the first tame (the bar is on the HUD at once); the tree at level 3.
**Owner.** stattree4 (server and UI); econ4 awards XP inside `Engine.grantTame` and the other reward paths.

## 5. Retention and reward loop

Kept as they are: 3 rotating daily quests (`Config.Quests`), the 7-reward daily gift, the egg shop and stage
altars, Index first-catch coins and every-3-species milestones, the island set reward. Added:

**5.1 Offline earnings** (`Retention.offline`). Base 40% of income for up to 2 hours (today: 50% for 8 hours, with
nothing to upgrade). Night Shift adds up to +20 points of rate, Long Nap up to +4 hours, the streak up to +4 hours;
hard ceilings 60% and 12 hours. `Design4.offlineCoins`.
- New players are told it exists: a popup on first entry to Meadow_02 (onboarding step AwayEarnings, copy in
  section 7), a chip on the pen board "Earns for 2h while you are away", and one toast 10 minutes into the first
  session.
- On join after 2 minutes or more away: the welcome-back card (`OfflineSummary`, shown with ui/motion4's
  `Notify.offlineEarnings({ coins, body, onClaim })`): coins counted up, time away, a
  bar of the cap used, and when the cap cut the stay short the line "Your pen stopped after 2h. Night Shift and
  your streak make it longer." Collect pays through the existing `ClaimOfflineEarnings` (auto after 60 s).

**5.2 Daily streak** (`Retention.streak`). The gift cycle is unchanged, but the streak now survives one missed day
per 7 (grace), keeps counting past 7, and pays standing bonuses while alive: 3 days +5% coins and +1 away hour,
7 days +10% and +2 h, 14 days +15% and +3 h, 30 days +25% and +4 h. Every 7th day also grants a Shiny Pod (the next
pod tames a Shiny). The gift panel shows tomorrow's reward and the next tier.

**5.3 Milestones** (`Retention.milestones`, `ClaimMilestone`). One-off goals with a claim button: tames (10 to
50,000), species found (5 to 33), Shinies owned (1, 5, 10, 25), total stars (1, 5, 15, 40). Rewards are a share of
the next gate (10 to 20%) plus player XP. Each island summit adds 2 skill points and 30 minutes of luck.

**5.4 Index set bonuses** (`Retention.indexSets`, `ClaimIndexSet`). Per island: 25 / 50 / 75 / 100% of its species
found gives +2 / +4 / +6 / +10% coins (the 100% step is today's `ClaimIndexReward`). Every species caught Shiny:
+10% luck. Every species caught Gold: +25% damage. Claims are saved in `indexRewards` as `"<island>:<step>"`.

**5.5 Timed quests.** Rush (`Retention.rush`, `RushQuest`): from Meadow_06, every 20 minutes of play a rush is
offered for 45 s; accept and there are 5 minutes to tame 12, tame 3 Rare or better, or earn 25% of the next gate.
Pays 12% of the next gate and 90 XP. Weekly (`Retention.weekly`, `ClaimWeekly`): from Meadow_10, five objectives
that reset on Monday 00:00 UTC (300 tames, 15 quests, 5 stages, 3 fusions, 5 daily gifts), each 10% of a gate and
150 XP; all five opens a chest with a skill point and a pod that rolls Gold at 1 in 20.

**5.6 Next goal, always visible** (`Retention.nextGoal`). One chip under the coin counter, first rule that applies:
the onboarding step; something to claim; the next gate is ready; a missing gate requirement, named ("Reach level
5", "Find 2 more species"); unspent skill points; else coin progress to the next gate with percent and time left
at the current income. A second, smaller line names the next locked feature: "Fusion unlocks at Bramble Maze".
Tapping the chip points the guide beam at the goal.

**5.7 Level-up moments** (`Notify.levelUp({ level, big, rows })`). Every level: banner "LEVEL 6", "+1 skill point", the Skills button pulses, the bar
refills. Every 5th level the big celebration and a free pod of the current island; every 10th 15 minutes of luck
too. Unlock moments (section 6) use the same celebration queue: one big moment at a time
(`Events.client CelebrationQueued`), the rest wait.

**Data** (v3). `daily.best`, `daily.graceDay`, `milestones`, `rush`, `weekly`, `pods`, `bonusPoints`;
`offline` and `lastOnlineAt` unchanged.
**Remotes.** `ClaimMilestone` (2/s burst 4), `ClaimIndexSet` (2/s burst 3), `RushQuest` (1/s burst 2),
`ClaimWeekly` (1/s burst 3); S2C `OfflineSummary`, `RushOffer`, `LevelUp`. New Notify keys are listed on the
`Notify` remote.
**Events.** `MilestoneClaimed`, `StreakChanged`, `RushFinished`; coin reasons `Milestone`, `Rush`.
**Owner.** retention4; econ4 for the streak and offline maths inside Data.

## 6. Feature gating schedule (`Config/Unlocks.luau`)

Unlocked is derived from progress, never saved, so it cannot drift. The server publishes it as one player attribute
per feature, `Unlock_<featureId>` (ui/motion4's `Locks` reads exactly this): `true` when open, otherwise
`"Stage:Meadow_08"`, `"Level:3"` or `"Tames:1"` (`Design4.unlockAttribute`). The feature ids are the `Config.Unlocks`
ids: StandFireRate, StandPaint, OfflineEarnings, Quests, Index, StatTree, Pets, StandRange, PetUpgrade, StandPen,
DailyGift, EggShop, TravelMap, RushQuests, Fusion, WeeklyQuests, MakeShiny, MakeGold, Rebirth. Screens call
`Locks.bind(button, featureId)`. Until open, the button, tab, stand or machine shows a padlock and one line: **"Reach <stage name> to unlock"**, **"Reach level N to unlock"** or **"Tame N
creatures to unlock"**. Tapping a lock shakes it and shows the line as a toast. Server handlers answer `Locked`.
When a feature opens the player gets the unlock moment once (`FeatureUnlocked`, then `UnlockSeen`).

| When | What opens |
| --- | --- |
| Start | Blaster, pen, coins, XP bar, goal chip |
| First tame | Fire Rate stand, Index |
| Meadow_02 (Clover Steps), 2.5 min | Paint Power stand, quests, away earnings |
| Level 3, about 4.5 min | Skill tree |
| Meadow_03 (Mushroom Hollow), 5 min | Pets (first slot), Range stand, Companion branch |
| Meadow_04 (Pebble Brook), 8 min | Pet upgrades, Pen Space stand, daily gift |
| Meadow_05 (Windmill Rise), 11.5 min | Egg shop and altars, travel map |
| Meadow_06, 15 min | Rush quests |
| Meadow_08, 23 min | Fusion (stars), second pet slot |
| Meadow_10, 32 min | Weekly quests, first Alpha |
| Meadow_12, 42 min | Make Shiny |
| Candy_01, 102 min | Make Gold, fourth pet slot |
| Candy_10 / Candy_20 / Crystal_01 | Tree capstones |
| Stage 40 | Rebirth |

Old saves: everything at or under `unlockBaseline` (set by the migration) counts as already seen.

**Data.** `unlockSeen`, `unlockBaseline`. **Remotes.** `UnlockSeen` (2/s burst 6), `FeatureUnlocked` (S2C).
**Services.** `UnlockService.isUnlocked(player, featureId)`. **Owner.** retention4.

## 7. Onboarding: the first 10 minutes (`Config/Onboarding.luau`)

One step at a time. The server owns the step (`PlayerData.onboarding.step`), advances it on the step's `done`
event and sends `OnboardingStep`; the client only draws. Guide = a soft paint-coloured beam on the ground from the
player to the target, ending in a bouncing arrow 7 studs up (bob 1.2 studs, 0.9 s), fading within 10 studs. HUD
targets get a pulsing ring and a bouncing pointer instead. Popups are `Notify.popup` cards (spring pop-in, one
button). Hints are a single line in the goal chip; it pulses again after 8 s of nothing. Returning players skip any
step whose `skipIf` already holds; Settings has "Skip tutorial". Nothing paid is shown in this flow.

| # | Minute | Step id | Guide | What happens | Copy |
| --- | --- | --- | --- | --- | --- |
| 1 | 0:00 | Welcome | none | After the Kaizen intro, a card over the plot. | Title: **Welcome to Splat and Tame** Body: "Paint sky creatures to tame them. Tamed creatures live in your pen and earn coins." Button: "Let's go" |
| 2 | 0:10 | FirstShot | beam to the reserved Puff Bun (15 studs) | Reticle and fire button pulse. The Puff Bun has 2 hits and stands still. | Hint (touch): "Hold the paint button to fire" Hint (mouse): "Hold click to fire" |
| 3 | 0:20 | FirstTame | same | Health ring fills. On the tame: the full first-catch reveal, then the creature flies to the pen. | Hint: "Keep painting until the ring is full" |
| 4 | 0:35 | PenIntro | none; camera glances at the pen | Card. First coin ticks fly to the counter. | Title: **Your first creature** Body: "Puff Bun earns coins every second, even while you explore." Button: "Nice" |
| 5 | 0:50 | CrossBridge | beam across the Puff Bridge | Stage banner on arrival. | Hint: "Cross the bridge to Puffmeadow" |
| 6 | 1:10 | TameFive | arrows over the nearest creatures | Counter in the chip. The second Puff Bun shows the small toast for the first time, with a one-off tip under it. | Hint: "Tame 5 more creatures (2/5)" Tip: "Caught one before? You keep a copy. Copies power up pets later." |
| 7 | 2:00 | FirstUpgrade | beam to the Fire Rate stand | Card, then the stand pulses. The buy plays the upgrade burst. | Title: **Get stronger** Body: "Spend coins at stands to upgrade your blaster." Button: "Show me" Hint: "Buy Fire Rate at the stand" |
| 8 | 2:30 | OpenGate | beam to the Meadow_02 gate | Gate sign shows the price filling. Opening it: barrier splat-burst, level 2. | Hint: "Open the gate to Clover Steps" |
| 9 | 2:40 | AwayEarnings | none | Card on first entry to Clover Steps; the pen board chip appears. | Title: **Earn while you are away** Body: "Your pen keeps earning for 2 hours after you leave. Come back to collect." Button: "Got it" |
| 10 | 3:00 | QuestsIntro | HUD Quests button | Unlock moment on the button, then the card. Ends when the panel opens. | Title: **Quests unlocked** Body: "Finish quests for coins and XP. New ones every day." Button: "Open quests" |
| 11 | 4:30 | SkillsIntro | HUD Skills button | Fires at level 3 (level-up banner first). The tree opens with Heavy Paint, Firm Grip and Coin Sense glowing. Ends on the first node bought. | Title: **Skill tree unlocked** Body: "Every level gives you a skill point. Spend it to build your own style." Button: "Spend a point" Hint: "Pick your first skill" |
| 12 | 5:00 | OpenGate3 | beam to the Meadow_03 gate | Needs 3 tames and 1,900 coins. | Hint: "Open the gate to Mushroom Hollow" |
| 13 | 5:20 | PetsIntro | HUD Pets button | First entry gives the pet slot (unlock moment). Card, then the panel with Equip Best pulsing. | Title: **Pets unlocked** Body: "Equip a creature from your pen. It follows you, boosts you and helps you paint." Button: "Choose a pet" Hint: "Equip your first pet" |
| 14 | 5:50 | PetHelps | arrows over creatures | The pet's first hit gets a callout line over it. | Hint: "Paint a creature and watch your pet join in" Callout: "Your pet helps!" |
| 15 | 8:00 | OpenGate4 | beam to the Meadow_04 gate | | Hint: "Open the gate to Pebble Brook" |
| 16 | 8:20 | PetUpgradeIntro | HUD Pets button, then the Upgrade button | Ends on the first pet level bought. | Title: **Level up your pet** Body: "Pets earn XP when you tame. Spend coins to turn XP into levels." Button: "Upgrade" Hint: "Upgrade your pet" |
| 17 | 9:30 | GoalChip | none; the chip glows | Last card. The flow ends; the chip and the next-unlock line take over. | Title: **You are on your own now** Body: "Your next goal is always shown here. Fusion unlocks at Bramble Maze." Button: "Play" |

The last card names Fusion's stage by its real display name (`Stages[8].displayName`), not the text above.
Later unlock moments (daily gift at Meadow_04, pods and map at Meadow_05, rush at Meadow_06, Fusion at Meadow_08,
weekly at Meadow_10, Make Shiny at Meadow_12, Make Gold at Candy_01) each use one unlock card:

| Feature | Title | Body |
| --- | --- | --- |
| DailyGift | **Daily gift** | "Open the chest at home once a day. Keep your streak for bigger bonuses." |
| EggShop | **Pods unlocked** | "Buy pods for a chance at creatures you have not found yet." |
| TravelMap | **Map unlocked** | "Jump to any stage you have opened." |
| RushQuests | **Rush quests** | "A timed challenge appears as you play. Beat the clock for a big reward." |
| Fusion | **Fusion unlocked** | "Spend copies to add stars to a pet. Stars boost every stat." |
| WeeklyQuests | **Weekly quests** | "Five goals a week. Finish them all for a special pod." |
| MakeShiny | **Make Shiny** | "Enough copies turn a pet Shiny. Shiny pets are much stronger." |
| MakeGold | **Make Gold** | "A Shiny pet with 2 stars can become Gold." |
| Rebirth | **Rebirth unlocked** | "Start your coins again for double income and a permanent perk." |

Lock lines: "Reach {stage} to unlock", "Reach level {n} to unlock", "Tame {n} creatures to unlock". Welcome back:
title "Welcome back", body "Your pen earned {coins} coins in {away}.", capped line "Your pen stopped after {cap}.
Night Shift and your streak make it longer.", button "Collect". Level up: "LEVEL {n}", "+1 skill point". Collect
toast: "{name} collected", with copies "{name} collected. Copies {have}/{need}", Shiny "Shiny {name} collected".

**Data** (v3). `onboarding { step, done }`. **Remotes.** `OnboardingStep` (S2C), `OnboardingEvent` (C2S, 2/s burst
5: only PopupClosed and PanelOpened, and only for the current step), `SkipOnboarding` (C2S, 1 per 2 s).
**Events.** `OnboardingAdvanced`. **Unlock.** From join. **Owner.** onboarding4. The existing Guide/Goals UI and
`Economy.onboarding` first-creature spawn stay; onboarding4 drives them.

## 8. Collect presentation

Already built by ui/motion4 (`UI/CollectRule`, `Toasts.showCollect`); this section is the rule the server feeds.

- **Full reveal, once**: the first time a species enters the Index (`TameResult.isNewToIndex`), and the first time
  the player gets each variant of it (`isNewVariant`, the same value as `isNewFinish`: Shiny, Gold, Aurora,
  Stormglass). Scaled to rarity: Common and Uncommon short pop, Rare to Legendary the build-up, Mythic and Secret
  the full sequence. A first Shiny plays at least the Rare build-up, a first Gold the Legendary one.
- **Every later catch**: one small row at the top, "<Pet> collected", tinted `Rarities[rarity].colour`, 1.6 s,
  repeats merge into "x3", at most 3 rows, held while a panel or reveal is up. With Fusion unlocked the row adds
  the copies count (`TameResult.copies`).
- Mythic and Secret always get the full sequence and the server banner, first time or not.
- One big moment at a time: reveal, level-up, unlock and milestone cards share the celebration queue.

**Data.** None (the Index already records species and finishes). **Remotes.** `TameResult` fields `isNewVariant`,
`copies`, `copiesGained`, `playerXp`, `petHits`. **Owner.** ui/motion4 (done); econ4 fills the fields; pets4-ui
adds the copies count to the toast row.

## 9. Economy rebalance

### 9.1 Sim output (`python3 tools/sim/pass4_sim.py`)

```
Pass 4 pacing sim: active play time to each milestone (free player, no passes)
milestone                        target |    typical  day  lvl |    engaged  day  lvl
Meadow_02 open                  2.5 min |    2.5 min    1    2 |    1.5 min    1    2
Meadow_03 (first pet)           5.0 min |    5.2 min    1    3 |    2.7 min    1    3
Meadow_05 done                 15.0 min |   14.4 min    1    5 |    8.0 min    1    5
Meadow_08 (fusion)             23.0 min |   23.6 min    1    6 |   14.0 min    1    6
Meadow_10 done                 37.0 min |   38.1 min    2    8 |   28.2 min    1    8
Meadow_20 summit               89.0 min |   87.7 min    3   12 |   81.5 min    1   13
Candy_01 (Meadow done)        102.0 min |   97.4 min    4   13 |   91.6 min    1   13
Candy_10                        4.0 h   |    3.8 h      8   18 |    3.2 h      2   20
Candy_20 summit                 7.4 h   |    7.5 h     15   24 |    6.2 h      4   26
Crystal_01 (rebirth 1)          8.3 h   |    8.0 h     17   25 |    6.6 h      4   26
Crystal_20 summit              17.9 h   |   18.6 h     38   37 |   14.2 h      8   41
Storm_01 (rebirth 2)           19.3 h   |   19.4 h     39   38 |   14.7 h      8   41
Storm_20 summit                31.8 h   |   32.9 h     66   52 |   22.5 h     12   57
typical: 1 session of 30 min a day, 70% accuracy, takes what is nearest, finds 70% of chests, a quest every 14 min
engaged: 2 sessions of 60 min a day, 90% accuracy, chases the better of 2 targets, every chest, a quest every 7 min, fuses

Player level reached (active minutes)
  level   2: typical    1.9 min   engaged    1.0 min
  level   3: typical    4.4 min   engaged    2.3 min
  level   5: typical   11.8 min   engaged    6.3 min
  level  10: typical   53.6 min   engaged   40.4 min
  level  15: typical    2.1 h     engaged  101.2 min
  level  20: typical    4.5 h     engaged    3.2 h  
  level  30: typical   11.1 h     engaged    7.9 h  
  level  40: typical   20.3 h     engaged   13.3 h  
  level  50: typical   29.2 h     engaged   18.2 h  
  level  60: typical    -      engaged    -   

Time to tame, typical player at the power they hold there (seconds of sustained fire, median)
island band          Common   Uncommon       Rare       Epic  Legendary
Meadow A                1.4        2.5        5.5          -          -
Meadow B                1.6        2.8        7.0          -          -
Meadow C                1.8        3.2        7.7       15.0          -
Meadow D                2.0        3.6        8.8       17.4       35.1
Candy A                 2.0        3.6        8.9       17.5       30.9
Candy B                 2.2        3.9        9.6       18.6       38.7
Candy C                 2.3        4.0       10.0       19.5       36.6
Candy D                 2.3        4.1       10.2       20.1       38.0
Crystal A               2.5        4.4       10.8       21.0       39.7
Crystal B               2.7        4.7       11.8       23.1       43.3
Crystal C               2.9        5.1       12.7       24.7       46.6
Crystal D               3.1        5.4       13.6       26.7       50.0
Storm A                 2.9        5.1       12.9       25.3       46.7
Storm B                 3.2        5.6       14.1       27.7       51.8
Storm C                 3.6        6.3       15.7       30.8       57.0
Storm D                 4.0        6.9       17.3       33.9       64.4

Typical player on arrival: pen income, blaster and the gate ahead
stage         pen    coins/s  paint/hit  shots/s  next gate  min of income
Meadow_02       8       11.1       1.21      2.9    1.9e+03            2.8
Meadow_05      16         63       2.53      3.8    1.1e+04            2.9
Meadow_10      24        299       6.38      5.0    2.4e+05           13.4
Meadow_15      30    1.5e+03       17.9      6.0    1.1e+06           12.2
Meadow_20      30   4.86e+03       33.9      6.4    8.8e+06           30.2
Candy_01       30   7.91e+03       42.2      6.9    2.1e+07           44.2
Candy_10       30   1.55e+05        203      7.5    5.6e+08           60.1
Candy_20       30   1.03e+06        547      7.7    7.4e+09          119.7
Crystal_01     30   2.64e+06        668      7.8    1.8e+10          113.6
Crystal_10     30   4.61e+07   1.11e+03      8.0    2.4e+11           86.8
Crystal_20     30   2.17e+08   1.25e+03      8.2    2.3e+12          176.8
Storm_01       30   5.15e+08   1.27e+03      8.3    7.3e+12          236.2
Storm_10       30      1e+10    1.6e+03      8.3    7.3e+13          121.3
Storm_19       30   3.97e+10   1.72e+03      8.3    3.7e+14          155.2

Gate coins and toughness (first 10, then every 5th):
  Meadow_02: 640 coins, toughness x1.06
  Meadow_03: 1.9e+03 coins, toughness x1.61
  Meadow_04: 3.8e+03 coins, toughness x2.03
  Meadow_05: 6.1e+03 coins, toughness x2.95  level 3
  Meadow_06: 1.1e+04 coins, toughness x4.45
  Meadow_07: 2.3e+04 coins, toughness x5.29
  Meadow_08: 2.9e+04 coins, toughness x7.3
  Meadow_09: 5e+04 coins, toughness x8.81
  Meadow_10: 1.1e+05 coins, toughness x12.1  level 5
  Meadow_11: 2.4e+05 coins, toughness x17.3
  Meadow_15: 1e+06 coins, toughness x42  level 8
  Meadow_20: 3.9e+06 coins, toughness x95.1  level 9
  Candy_05: 6.3e+07 coins, toughness x300  level 12
  Candy_10: 3.9e+08 coins, toughness x728  level 14
  Candy_15: 1.3e+09 coins, toughness x1.34e+03  level 16
  Candy_20: 3.7e+09 coins, toughness x2.14e+03  level 19
  Crystal_05: 6.8e+10 coins, toughness x4.23e+03  level 22
  Crystal_10: 2.2e+11 coins, toughness x5e+03  level 24
  Crystal_15: 6.2e+11 coins, toughness x5.8e+03  level 27
  Crystal_20: 1.3e+12 coins, toughness x6.72e+03  level 29
  Storm_05: 2.6e+13 coins, toughness x7.79e+03  level 32
  Storm_10: 6.8e+13 coins, toughness x9.03e+03  level 36
  Storm_15: 1.6e+14 coins, toughness x1.05e+04  level 39
  Storm_20: 3.7e+14 coins, toughness x1.21e+04  level 41
Rebirth costs 1 and 2: 3.2e+09, 1.1e+12
```

The sim is a planning model with its constants mirrored from Config. Gate coins and toughness are DERIVED from the
reach targets for the typical player, so the typical column matching the target is by construction; the engaged
column is the real output: about 40% faster in the first 20 minutes, 30% faster overall, 12 days of play against 66. econ4 re-tunes with the
in-repo pacing model (which uses the real Logic) to within 15% of `reachMinutes`.

### 9.2 Coins per second

The "Typical player on arrival" block above is the table: pen slots, coins a second, damage per hit, shots a second,
the gate ahead and how many minutes of arrival income it is. The last column is larger than the real wait because
income keeps rising inside a stage (new tames, pet and stand upgrades), rewards pay about 30% of the gate and away
earnings add up to 0.8 hours of income a day.

Income per creature is unchanged: rarity rung (1 / 2.5 / 6 / 15 / 40 / 400 / 4,000) x `Stage.incomeScale` x variant
(Shiny x2, Gold x5, Aurora x12, Stormglass x30) x rebirth x2 each x (1 + pet Coins + tree Coins + streak + sets).

### 9.3 Costs

- **Gates**: `Rebalance.gates` (all 79). **Rebirth 1 and 2**: 3.2e9 and 1.1e12 (`rebirthCostSchedule`).
- **Rewards as a share of the next gate** (`Rebalance.rewards`): first entry 10 to 15% (was 15 to 30), chest 15
  to 20% (was 30 to 45), quests 4 / 6 / 9% (was 8 / 11 / 15), Index first catch halved. A player who finds the
  chest and claims a quest gets about 30% of each gate from rewards, not 45 to 75.
- **Stands** (`Rebalance.stands`):

| Stand | Today | Pass 4 |
| --- | --- | --- |
| Paint Power | 1 + 0.35 a level, 40 levels, 60 x 1.42^n | x1.06 a level (geometric), 100 levels, 60 x 1.20^n: level 30 costs 9,900, level 60 2.3 million, level 100 3.5 billion |
| Fire Rate | 12 levels, 25 x 1.6^n (level 12 for 2,750) | 12 levels, 40 x 3.0^n: level 5 costs 1,080, level 9 87,000, level 12 2.4 million |
| Range | 12 levels, 30 x 1.55^n | 12 levels, 50 x 2.6^n |
| Pen Space | 12 levels, 120 x 1.8^n | unchanged |

- **Pet upgrades**: `40 x rarity x 1.22^(L-1) x incomeScale`. Common from Meadow_01: 40, 49, 60 ... 196 for the last level.
  Epic from Meadow_10: 913 to 88,000. Legendary from Candy_10: 133,000 to 35 million for the last level.
- **Fusion**: `25 x rarity x 4^tier x incomeScale`. Common from Meadow_08 (incomeScale 2.83): stars cost 283, 1,130,
  4,520, 18,100, 72,400; Make Shiny 1,130; Make Gold 72,400. Epic from Meadow_10: star 1 is 2,280, Gold 584,000.
- **Pods**: unchanged rule (35% of the reference gate), so they follow the new gates by themselves.
- **Respec**: free once, then 10% of the next gate.

Sink split for a typical player: about 21% of coins earned go on stands, 14% on pets, fusion and pods, 65% on gates.

### 9.4 One decision for Cameron

Rebirth resets stand levels today. With geometric toughness a reset Paint Power means standing at a stand tapping
100 times with coins the pen earns in seconds: a chore, not a cost. Proposal (`Rebalance.rebirth.keepUpgradesProposed`):
rebirth keeps every stand; the coin wipe and the cost are the price, the doubling and the perk the prize. The sim
assumes this. If the answer is no, stands need a Buy Max button and econ4 re-tunes rebirth 1 and 2.

## 10. Builder split and ownership

Wave 1 (merged or running): **combat/feel4** `src/Client/Blaster`, `src/Server/Creatures`, `Config/Combat.luau`
shape; **ui/motion4** `src/Client/UI` motion system, Notify, Locks, CollectRule, celebrations; **world/bridges4**
bridges; **art/pets4** pet models.

Rules for wave 2: own folders only; new client features live in their OWN folder with their own copy table and are
started through the one registration point each owner below provides; nobody but the named owner edits `Hud.luau`,
`Copy.luau`, `Panels/init.luau`, `UI.client.luau`, `Engine.luau` or `Config/*`. Need a line in someone else's file:
report it. Every C2S handler checks `UnlockService.isUnlocked` first and answers `Locked`.

| Builder (branch) | Owns (write) | Delivers | Reads / calls |
| --- | --- | --- | --- |
| **econ4** economy tuning (`econ/pass4`) | `src/Shared/Config/*` (all tuning, incl. folding `Rebalance` into `Stages`, `Upgrades`, `Economy`, `Finishes`, `Quests`), `src/Shared/Logic/*` except the files named below, `src/Server/Data/*`, `tests/lib/pacing*.luau`, `tests/econ_*`, `tests/contracts_stages.spec.luau` | Gates, toughness, `PlayerLevel` gate kind (Logic/Gates), `Upgrade.valueGrowth` (Logic/Costs), rarity bands into `Stage.rarityWeights`, ceilings, per-island Mythic/Secret odds and luck caps (Logic/Rolls), Shiny/Gold odds and names, pity per island, player XP and level-ups inside every reward path, copies on tame and release, `isNewVariant`, offline rate and cap, streak grace and tiers, DataService APIs below, `Perks` stat provider | `Design4`, `StatTreeService.getStat`, `PetService.getBoosts` |
| **pets4-server** (`pets/server4`) | `src/Server/Pets/*`, `src/Shared/Logic/PetMath.luau`, `tests/pets_*` | `UpgradePet`, `FusePet`, power-based boosts and Equip Best, pet XP by island, auto-attack loop through `CombatService.applyDamage(owner, creature, amount, "pet", { fromPos })` with the target from `CombatService.onDamaged` (kind blaster), `Pets` stat provider (`damage.percent` = Damage boost), `PetHit`, `PetUpgraded`, `PetFused`, `EquippedPets` star and uid fields, `TeamPower` attribute, `PetService.teamPower/getBoosts` | `Config.PetPower`, `Config.Combat.pets`, DataService |
| **pets4-ui** (`ui/pets4`) | `src/Client/Pets/*`, `src/Client/UI/Panels/Pets.luau`, new `src/Client/UI/PetsUi/` (cards, Fuse tab, copies ring, copy table), `tests/ui_pets4*` | Pets panel v2: power, boosts, level and XP bar, Upgrade (hold to repeat), Fuse tab with the three actions and the substitute toggle, copies everywhere, follower lunge on `PetShotFx`, copies count on the collect toast row | `Design4.petPower/petBoosts/fuseCopies/fuseCost`, `Locks.bind`, `Motion`, `Notify` |
| **stattree4** (`tree/pass4`) | new `src/Server/StatTree/` (entry `StatTree.server.luau`), new `src/Client/StatTree/` (entry `StatTree.client.luau`, panel, copy table), `src/Client/UI/Panels/Skills.luau`, `tests/tree_*` | `BuyNode`, `RespecTree`, `TreeState`, `StatTreeService`, `StatTree` stat provider (PaintDamage, FireRate, Range as percent; CritChance, CritDamage as flat), the tree screen (4 branch tabs, connected swap, node pop, point counter), XP bar and level badge on the HUD through the HUD slot API | `Design4.treeStats/canBuyNode/pointsTotal`, DataService.spendPoints |
| **retention4** retention, offline, gating (`retain/pass4`) | new `src/Server/Retention/` (entry, `UnlockService`, milestones, rush, weekly, index sets), new `src/Client/Retention/` (goal chip, welcome-back card, milestone and weekly panels, copy table), `src/Client/UI/Hud.luau`, `HudFrame.luau`, `HudModel.luau`, `src/Client/UI/Goals.luau`, `Panels/Offline.luau`, `Panels/Daily.luau`, `Panels/Quests.luau`, `tests/retain_*` | `Unlock_<featureId>` player attributes for every `Config.Unlocks` id (`Design4.unlockAttribute`), `FeatureUnlocked`/`UnlockSeen`, `Locks.bind` on every existing HUD button and stand board, `ClaimMilestone`, `ClaimIndexSet`, `RushQuest`, `ClaimWeekly`, `OfflineSummary` and the welcome-back card (`Notify.offlineEarnings`), the away-earnings chip and reminder, the goal chip and next-unlock line, level-up moments (`Notify.levelUp`), **the HUD slot API** (first deliverable, see below) | DataService, `Design4.featureUnlocked/nextLocked/offlineCoins/streakTier` |
| **onboarding4** (`onboard/pass4`) | new `src/Server/Onboarding/` (entry, step machine), new `src/Client/Onboarding/` (guide beam, arrows, popups, copy table with section 7's text), `src/Client/UI/Guide.luau`, `GuideModel.luau`, `tests/onboard_*` | The 17 steps, `OnboardingStep`, `OnboardingEvent`, `SkipOnboarding`, `OnboardingTarget` lookups, unlock cards' copy | Events bus, `Notify.popup`, `Locks`, world tags |
| **vfx4** (`vfx/pass4`) | `src/Client/Ambient/*`, new `src/Client/Vfx/` (entry `Vfx.client.luau`): variant shimmer (Shiny sparkle, Gold sheen) on wild, pen and follower models, star pips over pets, fuse burst, level-up burst around the character, unlock beam, guide beam material; `tests/vfx_*` | Effects exposed as `Vfx.play(name, target, opts)`; particle caps and low-effects halving | `FollowerPet` tag, `Motion.effects()`, `RarityTables.variants` |
| **combat follow-up** (combat owner, small) | `src/Server/Creatures/*`, `src/Client/Blaster/*` | Read per-target stats from providers: `tamePower`, `alphaDamage`, `splash`, `fleeSlow`, `paintHold`, `dodgeDown` (unknown keys are ignored today, so the tree can ship first); switch CombatNet to `Net` for `ShotResult`/`PetShotFx`; `Stage.toughness` already feeds `CombatMath.maxHp` | `StatTree.pendingCombatStats` |
| **Orchestrator** | `src/Shared/Contracts/*`, `default.project.json`, `Config/init.luau`, `UI.client.luau`, `Panels/init.luau` (register `Skills`, the Fuse tab entry), `Copy.luau` merges, Studio: hub `FusionForge`, `SkillShrine`, `OnboardingTarget` parts | Wiring, merges | |
| **Tester** | `qa/` | First 15 minutes on a free account (`/passes none`): step timings against section 7, every lock line, a v2 save loaded on v3 | |

**HUD slot API** (retention4 writes `src/Client/UI/HudSlots.luau` in its first 30 minutes and hands it back early;
the others stub it until then): `HudSlots.register({ id, featureId?, icon, label, order, onActivated, badge = function(): number? })`
returns `{ button, setBadge, pulse, destroy }`. Slots: Quests 10, Pets 20, Skills 30, Index 40, Map 50. A slot with
a `featureId` is bound with `Locks.bind` by the API.

**DataService additions** (econ4 lands these first; signatures fixed here so nobody waits):
`addPlayerXp(player, amount, reason)`, `getLevel(player) -> level, xp, xpToNext`, `getPoints(player) -> total, spent, left`,
`setTreeRanks(player, ranks)` (stat tree only), `addCopies(player, creatureId, n) -> copies`,
`spendCopies(player, { [creatureId]: n }) -> boolean`, `setPetProgress(player, uid, { petLevel?, star?, finish? })`,
`trySpend(player, coins, reason) -> boolean`, `grantReward(player, { coins?, xp?, luckMinutes?, pod?, points? }, reason)`,
`markMilestone(player, id) -> boolean`, `getProfileView(player)` (read-only copy for services).

**Merge order**: econ4 (data APIs, then the fold) and retention4's `HudSlots` first; pets4-server and stattree4;
then pets4-ui, onboarding4, vfx4; combat follow-up any time.

## 11. Open items and known gaps

1. Rebirth keeping stands (9.4): needs Cameron's yes.
2. Resolved 13 Dec: combat/feel4b reads the per-target stats, `StatTree.pendingCombatStats` is empty and all 36
   nodes can be bought. Listing a stat there again holds its nodes back as "Coming soon" (server refuses them).
3. The sim is not the in-repo pacing model. Gate coins will move when econ4 re-tunes; `reachMinutes` and the time
   to tame targets are the contract, the coin numbers are the first cut.
4. `tests/combat_math.spec.luau` and `tests/combat_evasion.spec.luau` (combat's tests) had the old hit counts
   pinned; two assertions were updated to the tuned numbers.
5. Saved finish ids stay `WetPaint` and `Prism` for Shiny and Gold. A rename is a later, separate migration if
   wanted; nothing player-facing shows the old names once econ4 sets `Finishes.displayName`.
6. Analytics names for the new funnel (OnboardingStep n, FeatureUnlocked, NodeBought, PetFused, RushDone) are not
   in `Contracts/Analytics.luau` yet: the orchestrator adds them with the monetisation role.
7. Pets tuned with old numbers: `Config.Pets.traitBase`, `finishMultiplier`, `levelBonus`, `islandTier`, `caps` and
   `maxLevel` stay until pets4-server switches to `PetPower`; `econ_petmath` tests move with it.
