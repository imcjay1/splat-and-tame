# icons12: the icon set as our own world (22 Dec 2026)

Owner: icons agent. Files: `assets/ui7/icons/` (512 px masters), `assets/store/store12_*.png` (pass and product
pictures), `tools/ui7/` (everything that makes them), `assets/ui7/icons/changed12.json` (what to upload).
Contact sheets: `python3 tools/ui7/contact12.py OUTDIR`.

## 1. What was wrong

Judged at 96, 48 and 32 px on navy, paper, green, gold, blue and purple. The old set was neat, but it was pixel art of
stock objects beside a game made of solid voxels, with a different outline on every icon, soft glows that turned to
haze at 32 px, and little of ours in it. The blasters were not our blasters, the gate not our gate, the eggs not our
pods, the podium and chest not ours. Because the look itself was the problem, keeping half of it would have left two
styles side by side: 136 of 137 are redrawn. `robux` stays as it is.

## 2. The recipe

- **Our real models first.** Coin, blasters, gate, all 22 pods, the store animals and the simple symbols are local
  renders of voxel models (free, exact). The rest is generated to match those renders.
- **Look:** solid voxels, crisp stepped edges, three-quarter camera, key light upper left, saturated toy colours.
- **Finish (cut_icons.py, same for every icon):** firm alpha, edge colour taken from inside the art (no fringe), optical
  centring, art plus outline fills 88 percent of 512 px, one 10 px ink outline `#1B1D42`, 256 colours by k-means.
- **The puff:** the round sky-blue creature with short ears and stubby white wings is our own invention for icons. It is
  no animal of the licensed pack. Never prompt with, upload or copy an animal from that pack.
- **Paint is the magic:** hot pink `#FF4F9A` wherever an icon needs our signature. The coin is gold with a pink splat.
- **No two alike:** one silhouette and one main colour per idea. Paws are pet power, puffs are pets, crowns are only
  `crown`, coins alone are money, blasters are told apart by using a different tier of our line for each skill.

## 3. Audit of the 137

K keep, I same idea redrawn better, R new idea.

| Key | | Now |
| --- | --- | --- |
| alert, info, warning, check, close, plus, skip, heart, star, sparkle, lightning, lock, unlock, music, level_up, arrow_right | I | same symbol as a solid voxel toy; tick, cross and star are our own models, thick enough for 20 px |
| guide_arrow | I | our own model: wide head, thick shaft, reads as an arrow at 16 px |
| robux | K | Roblox's own mark |
| coin | R | our coin with a pink splat, no longer gold on gold |
| stat_coins | I | a stack of that coin, one leaning on it |
| collect | R | puff wings catching coins (was a human hand) |
| chest, chest_open | R | our wooden paint chest, paint leaking; open, full of splat coins |
| clock | I | a clock with puff wings |
| rush, weekly | I | gold stopwatch with a bolt; calendar with a splat |
| crown | I | plain jewelled crown, the only crown on its own |
| daily | I | turquoise present whose bow is wet paint |
| goals, medal | I | trophy overflowing with paint; medal of our coin |
| leaderboard | I | podium with a crowned puff on top |
| streak | I | voxel flame |
| tame | I | the puff splashed with paint, a heart: the picture of the game |
| pets, pet_level | R | two puffs cuddled; a puff and an up arrow (were stock paws) |
| golden, shiny | R | the same puff in solid gold, and in pearl rainbow |
| flock | R | three golden puffs in flight (were chicks) |
| alpha | R | the giant purple boss puff with crown and horns (was a demon wolf) |
| rare | I | violet gem on a splat, no longer the same diamond as Glint |
| fuse | R | our fusion forge: a pink and a blue stream into one cauldron |
| gate | R | render of our Puffmeadow gate with its pink paint door |
| map | R | parchment with our four islands and a route |
| index | R | open album: the puff, a splat, a paw print |
| quests | R | the hub notice board with three paint ticks |
| rebirth | R | teal paint arrows round a small island |
| skills | R | a tree whose four crowns are blobs of paint |
| skillpoint | I | violet hexagon with a star, the only star token |
| settings, sound | I | cog with a splat hub; blue horn with sound arcs |
| shop | R | market stall with the coin on its counter |
| shop_egg | R | basket of three eggs (was one egg like the other twenty) |
| egg | R | an egg hit by a paint splat, for "pods in general" |
| egg_meadow_1..4, egg_candy_1..4, egg_crystal_1..4, egg_storm_1..4 | R | renders of the 16 real stage pods |
| pod_meadow, pod_candy, pod_crystal, pod_storm, pod_prism | R | renders of the 5 real hub pods |
| pod_candy_locked, pod_crystal_locked, pod_storm_locked | R | the same renders at 18 percent saturation |
| island | R | small island with a signpost, for "go to a stage" |
| island_hub, island_meadow, island_candy, island_crystal, island_storm | R | an island carrying its real landmark: fountain, Great Puff Tree, Sugarloaf Spire, Glass Crown, storm cloud and bolt |
| pen, pen_full | I | our fence with a paw plaque; the same crammed with puffs |
| upgrade | R | our Splat Pistol with an up arrow (was a red pistol) |
| branch_blaster | R | Splat Pistol, render |
| branch_taming | R | a lasso made of paint |
| branch_fortune | R | a jar of splat coins (was a chest) |
| branch_companion | R | the puff hugging a heart |
| node_quicktrigger, stat_firerate, node_rapidfire, node_overcharge, node_longbarrel | R | Sprinkler with a bolt; Rainbow Repeater firing; Bubble Blaster with bubbles; Storm Cannon with bolts; Splat Pistol with a silly long barrel |
| stat_paint | I | our own model of wet paint on a wall: uneven arms, long drips |
| node_bigsplat, node_splash, stat_crit, node_splatcrit | R | a paint ball landing; one splat throwing off three; a burst with a splat in it; a drop in gold sights |
| node_heavypaint, node_thickpaint | I | paint bucket; paint tube |
| node_stickypaint | R | green goo stretching from a blue foot |
| stat_range | I | target with a splat for a bullseye (was an arrow) |
| node_firmgrip | R | orange work glove squeezing paint |
| node_alphahunter | R | the Alpha in gold sights (was a second crown) |
| node_tracker | R | magnifying glass over paint paw prints (was binoculars) |
| node_patience | I | hourglass running with paint |
| node_scholar | R | field guide with a paw and a brush (was a graduation cap) |
| node_mastertamer | R | a blue puff and its golden twin: two rolls (were dice) |
| node_coinsense | R | a magnet pulling coins |
| node_luckystreak | R | clover with a rainbow trail (was a horseshoe) |
| node_nightshift, node_longnap | I, R | moon in a nightcap holding a coin; puff asleep on a cloud |
| node_deeppockets | R | a puff with a pouch full of coins |
| node_glint | R | rainbow paint bubble |
| node_treasurenose | R | a digger puff holding up a coin (was a spade) |
| node_goldentouch | R | gold paint that lands as coins (was a hand) |
| node_packbond | R | collar with a heart tag |
| node_fetch | R | a puff running with a paint ball (was a bone and a tennis ball) |
| node_trainer | R | a puff lifting a dumbbell |
| node_frenzy | R | a charging red puff with bolts (was a tooth) |
| node_thrifty | I | price tag with a paw and a down arrow |
| node_whistle | I | teal whistle with a paw |
| node_forgemaster | R | sky-blue anvil, two paint drops melting into one |
| node_alphapack | R | the Alpha with a puff on each side (was a wolf) |
| stat_luck, stat_speed, stat_petpower, stat_xp | I | clover; winged trainer with paint streaks; violet paw with a bolt; tall cyan crystal |
| shop_autotag, shop_biggerpen, shop_doublecoins, shop_petslots, shop_vip | R | the new store pictures, so one product has one picture |
| shop_luckboost, shop_luckylure | I | bottle of clover paint; golden clover on a hook |

New keys (44): `branch_luck` and `node_luckycharm, _fourleaf, _goldrush, _rainboweye, _clover, _jackpot` (the Luck branch
borrowed four icons for its six nodes), and 37 `store_*`. `store_ribbon` is the shared bow of the seven gifts.

## 4. Making more

1. Our model exists: `python3 tools/ui7/render_kit_icon.py out.png KitId@palette ...` (build the piece first). Pods:
   `render_pods.py`. Store animals: `render_animal.py GEN_DIR module out.png`. Simple props: a function in
   `icon_models.py`, used as `V/name`.
2. Otherwise generate a 3 by 3 sheet: model `nano-banana-3`, `2K`, `1:1`, `transparentBackground: true`, 6 credits
   (9 icons, 0.67 each). References: task `93f0b534-e121-4267-95a2-e6ef587401f8` tagged `set` (the creature sheet, the
   style anchor) and a board of our own renders tagged `style`. The coin and blaster board is Runway asset
   `6a4682bd-5c08-42e6-b8d4-207e80107a9b`, the hub buildings `fab2d994-7849-4340-9854-15b8b4b1aaa5`, the landmarks
   `7e836383-fa3b-4831-91bb-9d731320de3e`, the four gates `e73d6944-9875-4253-bd26-196f6dfc3061`. Prompt:

   > A new game icon sheet that continues @set: 9 separate icons in an even 3 by 3 grid with wide empty gaps, transparent
   > background, no text, no letters, no numbers, no grid lines, no ground shadows. Exactly the same look as @set: solid
   > 3D voxel models built from chunky cubes with crisp stepped edges, soft studio light from the upper left, bright
   > saturated toy colours, same three-quarter camera. The coin is the gold coin with the pink paint splat from @style.
   > Row 1: (1) ... (2) ... (3) ... Row 2: ... Row 3: ... Each icon is one compact chunky silhouette that fills its cell,
   > readable when tiny.

   One object per icon, its colours named, and "compact, about as tall as it is wide". Say what it must not look like.
3. Add the sheet to `tools/ui7/icons12.json` (file, task, grid, names in reading order), put the PNG in the source
   folder, run `python3 tools/ui7/make12.py SRC key ...`. One sheet by hand:
   `python3 tools/ui7/cut_icons.py sheet SHEET.png 3x3 assets/ui7/icons name1 name2 ...`
4. Dark things on navy: `"lift": 0.6` in `perKey`. Look at `contact12.py`, at 32 px first.
5. Add the keys to `changed12.json` and to `pending` in `manifest.json`.

Sources (sheets and renders, 150 MB) are not in git: `/home/claude/shared/out/icons12_src`. The sheets can be fetched again by
task id. A full rebuild takes about 6 minutes from there.

If a pod or store animal changes its model: render it again into `SRC/pods` or `SRC/renders/_<name>.png`, then `make12.py SRC`
with its keys (`_dribbles` feeds `store_startersplash`; `_swatchtail`, `_blendle`, `_astrotter` and the pod feed
`store_masterpieceset`; the animals also feed their `store_gift_*`).

## 5. After upload

`python3 tools/ui7/gen_icons7.py --ids ids.json --assets`, where ids.json is `{key: id}`. It keeps the ids that are not in
the file, moves new keys out of `pending`, fills the Luck branch and the `storeItem` section (product id to icon key), gives
the `shop_*` names that `StoreModel.ART` asks for the same id as their `store_*` picture (`aliases`), writes
`Icons7.luau` and, with `--assets`, the `UI7_KEYS` list in `src/Client/UI/Assets.luau` that a test compares with the manifest.
Batches are fine. Icons7.luau is untouched until then.

## 6. Credits

Cap 200, raised to 260 for the store batch. Spent: **96** (506 to 410 on the account). Every call `nano-banana-3`, 2K, 6 credits by `estimate_cost`.

| Batch | Sheets | Credits | Running |
| --- | --- | --- | --- |
| Creatures, places, islands, coins, paint | M1 C2 PL IS FO PA | 36 | 36 |
| Shop, taming, stats, symbols | SH TA SY UI | 24 | 60 |
| Second tries, Luck branch | MI LU | 12 | 72 |
| Store | S1 S2 S3 S4 | 24 | 96 |

