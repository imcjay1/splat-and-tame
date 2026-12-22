# robux12: the Robux store, rebuilt (research and plan, 22 Dec 2026)

Status: **plan only, no code changed.** Owner: Robux agent, branch `premium12/robux`. The orchestrator reviews this, then the build starts.

How to read the evidence tags: **[R]** Roblox's own documentation or staff post. **[L]** live price list read from Roblox's public API on 22 Dec 2026 (it proves what is on sale and at what price, not what sells). **[D]** a developer's or site's claim. **[I]** our inference. **[C]** read in our own code.

---

## A. The findings that matter

1. **Double coins, cheap luck throws and exclusive eggs are the whole genre.** [L] The four live leaders nearest to us sell the same shape:

   | Game (players online when read) | Permanent | Repeatable, cheap | Exclusive eggs and animals | Newcomer offer |
   | --- | --- | --- | --- | --- |
   | [Snipe For Animals](https://www.roblox.com/games/134649509355224) (200k) | x2 Money 149, x2 Range 149 | Super Lucky Snipe 14, 3 for 39, 10 for 119; money 24, 59, 79, 199; x2 offline 39 | Eggs 79 to 99, 3 for 199 to 249, 10 for 599 to 799 | New Player Deal 49 |
   | [Steal An Egg](https://www.roblox.com/games/107778070777162) (758k) | x2 Money 299, x2 Growth 467 | Cash 39 to 599, luck 49, 99, 199; instant hatch 9 to 299 | Limited Egg 99, 3 for 249, 10 for 799 | none seen |
   | [Throw Food For Animals](https://www.roblox.com/games/120219252362013) (20k) | x2 Cash 99, x2 Training 149 | Lucky Throw 9; server luck 19, 39, 79, 159 for 15 min; offline x2 49 | Eggs 60 to 99; named animals 40 to 12,000 | none seen |
   | [Steal a Brainrot](https://www.roblox.com/games/109983668079237) (65k) | 2x Money 299, VIP 375 | Cash 59 to 2,499; server luck 249, 999, 2,999 | Lucky blocks 175 to 1,499 | StarterPack 189 |

   Method: `apis.roblox.com/game-passes/v1/universes/<id>/game-passes` and `developer-products/v2/universes/<id>/developerproducts`. A second source lists the same Steal a Brainrot prices on [10 Nov 2026](https://buffget.com/news/steal-a-brainrot-game-pass-prices-robux-2026) [D].
2. **Our prices are high for the genre and our cheapest item is 49.** [L][C] In all five games checked (those four and [Throw An Egg Into Space](https://www.roblox.com/games/128516664027669)), 35 to 46% of items cost 99 or less. Prices used by at least four of the five: 19, 29, 39, 49, 59, 69, 79, 99, 149, 199, 249, 299, 399, 499, 599, 799. We use these points.
3. **Selling coins turns every coin pod into a paid random item.** [R] A random item bought with currency that Robux can buy counts as [paid](https://create.roblox.com/docs/production/monetization/paid-random-items); one whose currency cannot be bought [does not](https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183). It needs full numeric odds before purchase and a check on `ArePaidRandomItemsRestricted`.
4. **That restriction covers UK players under 18.** [R] In force since [13 Aug 2024](https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183), by account birthday. Luck boosts, pity and drop boosts are on Roblox's list of paid random item types too. Our code never calls PolicyService [C], so Lucky Lure, Luck Boost and VIP's luck are not compliant today.
5. **Roblox sells our items outside our own shop.** [R] The platform [Shop](https://create.roblox.com/docs/production/monetization/shop) shows all passes (they cannot be unlisted) and any listed product, where our odds card never appears. So a pass must hold nothing random, and random products must be **unlisted**. VIP loses its luck.
6. **Prices differ by player.** [R] New items join [Managed pricing](https://create.roblox.com/docs/production/monetization/managed-pricing) by default (30 to 100% of the set price) and [Plus members](https://create.roblox.com/docs/production/monetization/roblox-plus) get 10 to 20% off, paid by Roblox. Our shop and offer card print the number from Config [C], so they would show the wrong price. Roblox reports a [4 to 10% average rise in Robux spend](https://devforum.roblox.com/t/managed-pricing-one-system-for-better-pricing-and-earnings-growth/4684738) with regional pricing. Automatic price tests need about [60,000 sales in 30 days](https://create.roblox.com/docs/production/monetization/price-optimization), so early on we choose prices ourselves.
7. **Free pass trials went live on 2 Dec 2026.** [R] One session per pass per player. A trial start [fires the purchase-finished event as a success](https://create.roblox.com/docs/production/monetization/passes#free-trials), so today's code would log a sale that never happened [C]. `GetPassOwnershipAsync().Owned` tells the two apart.
8. **Spending is a ranking signal, but a second-tier one.** [R] [Discovery](https://create.roblox.com/docs/discovery) puts play-through, early bounce, play days and playtime first; spend days and Robux per user come below. An offer that causes one early exit costs more than it earns [I]. Spend *days* reward small repeat purchases over one big one [I].
9. **Right item, right time, and only one at a time.** [R] Roblox's guidance on [contextual purchases](https://create.roblox.com/docs/production/game-design/contextual-purchases) warns against stacked prompts and against a starter pack on the first loading screen. Its [monetisation page](https://create.roblox.com/docs/production/analytics/monetization) suggests welcome offers, varied price points, consumables and seasonal items. None of this comes with conversion figures.
10. **Purchases can vanish silently in our code.** [R][C] `ProcessReceipt` has [no timed retry](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService#ProcessReceipt): it runs again only on another purchase or a rejoin. Our Lucky Lure answers "not yet" when the buyer has no character, and the handler ignores a failed `saveNow` and still tells Roblox the item was granted.

**Two problems in our own build that no price can fix** [C]
- **Auto Tag is worth almost nothing on a phone.** Touch players already get free auto-fire (`settings.autoFire`, on by default). The 299 Robux pass fires once every 3.5 s and only while standing still.
- **`boosts.doubleCoinsUntil` does nothing.** It is saved and shown, but `Engine.multipliers` never reads it.

**Benchmarks, honestly.** No trustworthy public figure for payer conversion in new simulators was found. [GameAnalytics](https://www.gameanalytics.com/cn/reports/2025-roblox-report) gives 2025 median revenue per paying user by session length: $0.77 (7 to 12 min), $1.21 (13 to 18), $1.71 (19 to 24) [D]. Our 1% payers target is our own launch gate, not an industry number. Scale: 2,000 players x 1.5% x 200 Robux is 6,000 Robux, 4,200 after the 30% fee, about $16 at the [$0.0038 rate](https://create.roblox.com/docs/production/monetization/developer-exchange). At launch size the store is there to learn from; retention is what earns.

**Robux packs.** Web packs start at [500 for £4.99 and 1,000 for £9.99](https://progameguides.com/roblox/roblox-price-guide-how-much-do-robux-cost) [D, May 2026]. Our prices are set so whole baskets fit [I]: Starter 49 + 2x Coins 149 + Rollodillo 299 = 497; Full Paintbox 749 + Sledgehog 249 = 998.

### Tactics that work elsewhere and that we will not copy

| Seen in the genre | Why not | Our honest version |
| --- | --- | --- |
| "First time" countdowns and flash deals | A clock that resets is a lie | One real season end date. The starter pack has no clock, only "one per player" |
| Crossed-out prices | Must have really been charged | "Bought one by one: N", added up live from items on sale now |
| x100 luck for 9 Robux with no numbers | Breaks the odds rule | Lucky Splat with a guaranteed floor and three printed percentages |
| Eggs in packs of 50 for 3,499 | Unlimited spend by children on chance | A pod with no repeats: at most 3 buys completes it |
| Paying to steal from or fling others | Pay to ruin someone's game | Server boosts that help everyone |
| Paid shop reroll, nest or timer skips | Reroll is a paid random item; skips sell relief from a wait we made | Not sold. `retention9.md` already rules out nest skips |
| Luck offer after a losing streak | Sells hope at the low point | The current `LuckDry` pop-up is removed |
| 20-second draining bar on the offer card | False urgency, and it is in our game today | Removed; the card waits for an answer |

---

## B. The line-up

### B1. Rules that hold for everything

- **Bank first.** A purchase only ever writes to the save. Using it is a second step, so a full pen, a dead character or a closing server can never lose it.
- **Exclusive animals grow with you.** Coins = `k` x your best ordinary pen animal, so they never go stale. All exclusives together add at most **+60%** to what the rest of the pen earns, and the item page says so.
- **They take no pen slot** and are never replaced, released or fused away. They have their own Index page and never count toward gates, stamps, sets or milestones, so the free collection can always be completed.
- **They cannot be caught, rolled or hatched.** They live in `Config/StoreAnimals`, outside `Config.Creatures`, so no spawn or egg pool can see them.
- **Luck still stops at the caps** (`Economy.luck.cap` 10, `LuckTiers.luckCap` 10, island `rareLuckCap`). No paid item raises a cap.
- **Repeat spending has a soft stop:** 1,000 Robux of repeatables per player per UTC day, then "That is plenty of boosts for today". Permanent items and gifts are not counted.

### B2. Permanent (passes)

| Id | Name | R$ | What it does | Who and when | Why this price |
| --- | --- | --- | --- | --- | --- |
| `StarterSplash` (new) | Starter Splash | **49** | Dribbles the paint pup (k 1.0), **+3 pen slots** for good, 30 min of double coins | First full pen, about minute 8 to 10 | Snipe's New Player Deal is 49. Contents are fixed, so everyone may buy |
| `BiggerPen` | Bigger Pen | **99** (was 149) | +10 pen slots | Second full pen | The first wall players feel. [Throw a Snack](https://www.roblox.com/games/136731976944449), a very small game, charges 79 for +10 |
| `DoubleCoins` | 2x Coins | **149** (was 199) | Pen income x2, live and offline. Trial on | At a gate they are short for | Snipe 149; range seen 99 to 299 |
| `AutoTag` | Auto Tag | **199** (was 299) | Reworked: fires while you walk or stand, at half your blaster's rate (never faster than once a second), any direction in range. Never Alphas or flocks. Trial on | Session 2 on, long tagging runs | Auto Throw is 179 to 199 elsewhere |
| `PetSlots` | +2 Pet Slots | **199** (was 249) | +2 pets at your side | Tapping a full pet slot | Between our coin and VIP passes |
| `VIP` | VIP | **299** (was 399) | +15% coins (adds in the bonus bracket), +2 h offline cap (12 h ceiling stays), gold name and chat tag, gold paint. **No luck** | Regulars, session 3 on | VIP is 99 to 480 in the games read (Adopt Me 480, Pet Simulator 99 400) |
| `Rollodillo` (new) | Rollodillo | **299** | Exclusive animal, k 1.5 | The hub podium, any time | Completes a 500 pack with Starter and 2x Coins |
| `Sledgehog` (new) | Sledgehog | **249** | Winter exclusive, k 1.5. **Leaves the shop 31 Jan 2027, 23:59 UTC** | Launch to end of January | Below the permanent one, because it is seasonal |
| `FullPaintbox` (new) | The Full Paintbox | **749** | The five boost passes together: Bigger Pen, 2x Coins, Auto Tag, Pet Slots, VIP | Committed players; the top anchor | One by one they cost 945. Hidden once a player owns enough that it no longer saves money |

One-off items are passes on purpose: Roblox stops a second purchase, and ownership is re-read on every join, so refunds and trials sort themselves out.

### B3. The premium pod (products, unlisted)

**`MasterpiecePod`, 149. `MasterpieceSet`, 399** (all three animals, no chance involved; shown only while you own none).

| Pull | Blendle (k 1.25) | Swatchtail (k 1.75) | Astrotter (k 2.5) |
| --- | --- | --- | --- |
| First | 60% | 30% | 10% |
| Second, if you have Blendle | - | 75% | 25% |
| Second, if you have Swatchtail | 85.7143% | - | 14.2857% |
| Second, if you have Astrotter | 66.6667% | 33.3333% | - |
| Third | whichever is left, 100% | | |

- **No repeats, ever.** That is the pity rule: Astrotter is certain by the third pod. The server keeps it from the save.
- The card says it plainly: "3 pods complete this set. No repeats." It speaks of the round on screen only. After the set is complete, the Gold round is its own separate card ("This is extra"), never the big card and never pushed.
- **Round two** (pods 4 to 6, same odds, no repeats) turns each into its Gold version, k +0.5. After that the pod is complete and cannot be bought.
- k values and the +60% cap apply to all of them.

### B4. Boosts and repeatables (products)

| Id | Name | R$ | What it does | Random? |
| --- | --- | --- | --- | --- |
| `LuckySplat1`, `LuckySplat5` | Lucky Splat | **15**, **59** | Your next tag always gets a Gold aura or better, with aura luck x5. At luck 1: Gold 96.3444%, Rainbow 3.3222%, Cosmic 0.3333%. Species and rarity are untouched | Yes |
| `LuckBoost30`, `LuckBoost120` | Luck Boost | **39** (was 79), **119** | Luck x2; time stacks, never the multiplier | Yes |
| `PaintStorm15` | Paint Storm for everyone | **99** | Luck x2 for the whole server, 15 min, "Thank Cam!" banner. Uses the built, unused `paintStorm` switch | Yes |
| `CoinRush15` | Coin Rush for everyone | **79** | Coins x1.5 for the whole server, 15 min. Does not multiply with the free Coin Rush: it extends it | No |
| `GateTicketMeadow`, `Candy`, `Crystal`, `Storm` | Open this gate | **29, 39, 49, 79** | Pays the coin part of the next gate. Level, tame, species and rebirth needs still apply. **One per island, ever** (`Store.gateTicketsPerIsland`): three a day put a buyer on Storm_20 in 5 hours | No |
| `CoinHaulS`, `M`, `L` | Coin Haul | **19, 49, 149** | Scales with progress, table below. L: 3 a day | Makes coin pods paid |
| `OfflineDouble` | Double it | **39** | Doubles the welcome-back coins once, only after 30+ min away, at most 4.2 gates | Same as coins |

Server boosts stack time to 60 minutes. If a server closes with time left, the buyer gets the unused time back as a saved token.

**Coin Haul = the smaller of a time and a gate limit**, using `EconBudget.progressRate`: S 10 min or 0.45 gate, M 30 min or 1.3 gates, L 100 min or 4.2 gates. Checked against the real `Stages.luau`:

| At | Next gate | S | M | L | Robux per gate, S / M / L | Ticket |
| --- | --- | --- | --- | --- | --- | --- |
| Meadow_10 | 320K | 0.45 | 1.30 | 4.20 | 42 / 38 / 35 | 29 |
| Candy_14 | 420M | 0.45 | 1.30 | 4.20 | 42 / 38 / 35 | 39 |
| Crystal_15 | 1.6T | 0.32 | 0.97 | 3.25 | 59 / 50 / 46 | 49 |
| Storm_15 | 1.2Q | 0.21 | 0.63 | 2.09 | 91 / 78 / 71 | 79 |

The button always shows the exact coins. These exceed the free-reward limits in `EconBudget`, which is right: that budget governs what the game gives away, and paid coins never enter it.

**Coins ship behind `Store.coinsForSale`, default off.** It turns on only when the hub pod, altar and nest pages show every outcome with its percentage (finding 3). `PodOdds` already gives rarity chances and species lists; per-species, finish and aura percentages are missing.

### B5. Gifts

A "Gift" button on Bigger Pen, 2x Coins, Auto Tag, Pet Slots, VIP, Rollodillo and Sledgehog, for a player in the same server, at the same set price. Each is its own product (`Gift_<id>`), as Steal a Brainrot and Snipe do [L]. Never giftable: anything random, coins, tickets. No "ask for a gift" button. Gift products opt out of managed pricing, so nobody can buy in a cheap region for an expensive one.

### B6. Does free play still work?

- Free progress does not change: no gate, price, odds or timer moves. Nothing in the free game is slowed to sell a fix.
- The most a buyer can hold for good is about x4 pen income (2 x 1.75 x roughly 1.15), and non-coin gate needs still pace them.
- **To prove in the build:** a buyer profile in `tests/lib/pacing.luau`. Pass: Storm_20 in 12 hours or more, and the free player's numbers identical to today. If a buyer is faster, lower the 75% cap first.
- **Measured (22 Dec 2026, 16 seeds, everything owned at once):** 11.6 hours with a 75% cap, 12.1 with 60%, 12.4 with 50%. The cap is 60%. The free player is unchanged at 22 to 28 hours.

### B7. Dropped, and what waits

- **Lucky Lure:** dropped. Random, needs a character, fails silently. Lucky Splat replaces it.
- **VIP luck, LuckDry offer, offer countdown:** dropped (above).
- **"Refill":** we have no energy or ammo limit, and will not invent one to sell the cure.
- **More pen slot steps:** wait. Eight fuller pens are a phone performance risk.
- **Season track:** not at launch. It clearly has a place (Snipe's Christmas Pass 499 and 1,299, Throw Food's 499) but needs weeks of rewards and proven return visits. First candidate: early February, only if day-7 return is 3% or more.
- **Subscription:** no. It is a promise of monthly content we cannot yet keep.
- **Private servers:** on, free. Intentional co-play ranks above Robux spent. Revisit at 2,000 players, because Plus payouts need a paid one.
- **Rewarded video:** later. Needs [2,000 monthly visitors](https://create.roblox.com/docs/production/promotion/rewarded-video-ads), and rewards may not be random. Coin Rush would fit.

---

## C. The store

### C1. Page order

One scrolling page with a chip rail that jumps to each part (tabs hide things on a phone).

1. **Hero** (one item)
2. **Exclusive animals:** Rollodillo, Sledgehog, Masterpiece Pod
3. **Boosts:** Lucky Splat, Luck Boost, Paint Storm, Coin Rush, Coin Haul
4. **For good:** Bigger Pen, 2x Coins, Auto Tag, Pet Slots, VIP, Full Paintbox
5. **Coin pods** and **Blasters** (as today, paid with coins)

**Hero rule, first that applies:** Starter Splash if not owned; Sledgehog until its end date; Masterpiece Pod until complete; Rollodillo; Full Paintbox while it saves money; otherwise the newest item. It changes between sessions, never while you look.

### C2. Sizes

| | Phone 844 x 390 | PC and tablet |
| --- | --- | --- |
| Panel | full safe area, 12 px margin | 1,080 x 640, centred |
| Chip rail | left, 92 px wide, 5 chips of 52 px | top row |
| Hero | 300 px wide, full height, at the start of the strip | full width, 220 px tall |
| Cards | 158 px wide, sideways scroll, next one peeking | 4 across, 220 px wide, scrolls down |
| Price button | at least 48 px tall, whole card width | 44 px |
| Close | 48 px, top right, away from any price button | same |

### C3. Card anatomy, top to bottom

Art on its colour tile; name; one benefit line of six words or fewer; a small **Details** word-button (odds for random items, exact contents for the rest); the gold price button with the live price. Ribbons are facts only: "One per player", "Until 31 Jan", "Saves 196" (worked out live). The current "popular" and "best" ribbons go: we have no sales to back them.

- **Owned:** the price becomes a green "Yours" well, the art stays bright, and the card moves to the end of its section. Animals show "Equip".
- **Trial running:** "Trying it: this visit", with the price still shown.
- **Price not loaded:** a grey "Loading price" that cannot be pressed. We never guess a price.
- **Random items:** the first press opens the odds page; the buy button is there, with the price.

### C4. Showing an animal in 3D

The hero and the item page use one `ViewportFrame` (one alive at a time): the animal turns slowly, stops facing you, does its signature trick, then rests. Drag to spin. Behind it, a silhouette of your own character for scale. Low effects or reduced motion: a still picture. Copy states coins as "Earns 1.5x your best animal", with today's figure.

### C5. The spot in the hub

- `M_Podium_Store_A` (hero) and two `M_Podium_Store_B`, on the south-east of the plaza between the fountain and the fusion forge, near (30, 0, 40), facing the fountain. **Position to be confirmed in Studio:** taken from `hub.json`, which may be behind the live place. It must stay off the tutorial line from any plot to the bridge.
- A shows the hero animal at true size; B shows Sledgehog and the closed Masterpiece Pod. Tag `StorePodium`, attribute `StoreItem`. The client places the model, so it can differ per player.
- "Look closer" opens the **item page**, never a purchase prompt. Hidden until the first pen has been full.

### C6. Where the store can be reached

HUD Shop button; hub podiums; the "+" tile in the pen panel; the locked slot tile in the Pets panel; a small second button on a gate board; the welcome-back card; the odds pages; the Exclusives page of the Index. The [global Roblox Shop button](https://create.roblox.com/docs/production/monetization/shop) is also switched on: trials and Roblox-funded discounts appear there. Our own Shop button stays the main door.

---

## D. The offer engine

Two kinds of offer. **Placed** offers sit quietly where the need is (a tile, a button on a board) and have no limits. **Pop-ups** follow the rules below.

### D1. Moments

| Moment | Offer | Kind |
| --- | --- | --- |
| First full pen, after 8 min of play | Starter Splash | Pop-up |
| Pen full again, a later session | Bigger Pen | Pop-up |
| A Rare or better could not fit | Bigger Pen, with that animal named | Pop-up |
| 60 s at a gate with under half the coins | 2x Coins | Pop-up |
| At a gate, everything met but the coins | Open this gate | Placed on the board |
| Welcome-back card, away 30+ min | Double it | Placed, beside an equal "Collect" |
| Tapping a full pet slot | +2 Pet Slots | Placed |
| Free Paint Storm or Coin Rush ends | the server version | Placed line in the store |
| Session 3, once | VIP | Pop-up |
| 7 days before a real end date, once | Sledgehog | Pop-up |

### D2. Limits (server-kept, saved)

- **Nothing before 8 minutes of play and the first full pen.** Nothing in the tutorial. This now covers `GateStuck` on the client too, which today skips the pen rule.
- First session: **1** pop-up. Later sessions: **2**. Any day: **3**. At least **12 minutes** apart.
- "No thanks" once: that item rests 3 days. Twice: 14 days. Three times: never again as a pop-up.
- After any purchase: no pop-up for 20 minutes. After a failed purchase: none for the rest of the session.

### D3. Never interrupted

A reveal, a jackpot, a flock, an Alpha, a rush quest, a gate opening, an open panel, a firing blaster, a carried or flying player, the first 60 seconds after joining. Pop-ups go through `Present` at low priority and drop after 60 s.

### D4. The card

Buy and "No thanks" are the same size, both show plainly what they do, and neither sits under the thumbstick, jump or fire areas. Buttons wake 0.6 s after the card lands, so a tap meant for the game buys nothing. It opens the item page for anything random. Copy states the benefit; it never pleads, warns or shames.

---

## E. Server design

### E1. Receipts

1. Find the product. Unknown id: warn, `NotProcessedYet`.
2. Already in `receipts`: answer granted.
3. In **one** `DataService.act`: write the grant to the save and record the purchase id together.
4. `saveNow` and **wait for a real success** (retry through the save gate for up to 30 s). Only then answer `PurchaseGranted`. If it never saves, answer `NotProcessedYet`; the recorded id stops a double grant.
5. Then, separately, use it (start the storm, open the gate, play the reveal).

`receipts` grows from 100 to 300 entries. A purchase that cannot be used now is kept and the player is told: "Saved for you: Open this gate". Keep `ProcessReceipt`; do not mix it with the newer `BindReceiptHandler`.

### E2. Passes

`Owned` decides permanent grants and sale logging; `Active` decides benefits. On join, every pass is set to true **or false** (today only true is ever set). One-time contents, such as the starter's 30 minutes, are granted once by a saved flag. Pass animals appear while owned; their level and stars are remembered if ownership comes back.

### E3. Gifts

The server checks the friend is present and does not `Own` the item, saves a gift intent on the buyer, then prompts. The receipt writes to a mailbox DataStore keyed by the friend's user id with `UpdateAsync` and the purchase id, so it is safe to repeat and works if they have left. They collect it at once or on next join. If they came to own it meanwhile, it returns to the buyer as a gift token for another player. The friend sees who sent it; no free text.

### E4. Players who may not buy random items

`Policy.luau` reads PolicyService on join, 3 tries. **No answer counts as restricted.**

| Item | They see |
| --- | --- |
| Masterpiece Pod | Same price, fixed order shown beforehand: Blendle, Swatchtail, Astrotter. Roblox accepts a disclosed non-random order |
| Masterpiece Set | The same |
| Lucky Splat | "Gold Splat": always exactly the Gold floor, no extra luck |
| Luck Boost, Paint Storm | Not shown. Coin Rush takes their place |
| Coin Haul, Double it | Not shown, so their coin pods stay unpaid |
| Everything else | The same |

If a restricted player has ever bought coins (they moved country, say), coin pods show "Not available for your account". `needsOdds` stays the server's rule: a random product is prompted only after the odds page was opened that session.

### E5. Save fields (additive, no version bump; `fillMissing` plus a `normaliseStore`)

```
store = {
  animals: { [id]: { source, gold, petLevel, petXp, star } },
  pod: { pulls: { string } },             -- order drawn; decides odds and what is left
  tokens: { [productId]: number },        -- banked, unused
  gifted: { [passId]: true },             -- counts as owned
  giftIntent: { productId, toUserId, at }?,
  onceGranted: { [passId]: true },
  coinsBought: boolean,
  day: { utc, robux, counts: { [productId]: number } },
  offers: { day, shown, lastAt, items: { [id]: { no, restUntil } } },
}
```

Pen entries gain `exclusive: boolean?`, ignored by capacity, `weakestIndex`, release, fusion and `earningSet`.

### E6. Contract changes requested (orchestrator)

- **PlayerData:** `store`, `receipts` to 300, client state gets `store` without `giftIntent`.
- **Types and PlayerData `OwnedCreature`:** `exclusive`.
- **Remotes:** `StorePrompt(itemId, giftTo?)` client to server, 1 a second; `StoreUse(tokenId, targetId?)`; `StoreOdds(itemId)`; `StoreGrant` and `ServerBoost` server to client. `OfferTrigger` keeps its shape with new reasons.
- **Events:** `StoreGranted`, `ServerBoostStarted`, `GiftReceived`; coin reasons `CoinHaul`, `OfflineDouble`; `LureRequested` retired.
- **Analytics:** section H.
- **World:** tag `StorePodium`.
- **Services:** `DataService.storeGrant`, `openGateWithTicket`, `saveConfirmed`.

**Needed from other owners:** Engine (exclusive income and cap, `doubleCoinsUntil`, VIP coins and no luck, ticket gates); CreatureService (Auto Tag, Lucky Splat); pod pages (full odds); PetService (exclusive power, at the player's own stage).

### E7. Files

Server: `Commerce/{CommerceService, StoreGrants, PassService, GiftService, ServerBoosts, Policy}.luau` with pure `{ReceiptLogic, OfferLogic, PodLogic, StoreLimits, HaulLogic, GiftLogic}.luau`. Shared: `Config/Products`, `Config/Store`, `Config/StoreAnimals`. Client: `UI/Store/{StoreModel, StorePage, StoreCard, StoreHero, ItemPage, OddsPage, GiftPicker, Prices, Podiums}.luau`, `Offers.luau`.

### E8. Tests (`tests/robux12_*.spec.luau`)

- **Receipts:** same id twice grants once; failed save never answers granted; grant with full pen, no character or gate already open is banked.
- **Pod:** odds sum to 100% at every state; never a repeat; 100,000 draws match the table; third pull completes; restricted order fixed; no seventh pull.
- **Limits:** offers per session and day, rests, the 8-minute and full-pen rule, daily soft stop, UTC rollover.
- **Passes:** a trial grants no permanent item and logs no sale; its end removes benefits; a refund removes the animal.
- **Gifts:** repeat receipt, friend left, friend already owns, gift token.
- **Economy:** +60% cap; exclusives absent from every pool, gate count, stamp and set; Coin Haul table; buyer pacing.
- **Truth checks:** no price text comes from Config; savings are positive or hidden; every random product is flagged unlisted; the season end is a fixed date; no pass has a random effect.

### E9. Dashboard list (orchestrator or Cameron)

- **Passes:** 4 new (`StarterSplash`, `Rollodillo`, `Sledgehog`, `FullPaintbox`); reprice 5.
- **Products:** 22 new (2 pod, 2 Splat, 1 Luck Boost, 2 server, 4 tickets, 3 hauls, 1 offline, 7 gifts); reprice `LuckBoost30`; take Lucky Lure off sale.
- **Listed:** passes and `CoinRush15` only.
- **Managed pricing:** on, except gifts. **Trials:** 2x Coins and Auto Tag.
- **Questionnaire:** say yes to digital purchases and to random items, and that PolicyService is used.
- **31 Jan 2027:** take the Sledgehog pass and its gift off sale. The game refuses new prompts by itself, but the pass page is outside its control.

---

## F. Models needed

All: original, voxel, 24 to 35 voxels tall, head about half the height, big dark navy eyes with a white highlight, 3 to 4 main colours, a paint dab. 5 to 16 parts, under 6,000 triangles (Astrotter under 8,000). Clips: Idle, Walk, Run, Eat, Celebrate, Spawn, plus Trick. Cameron approves each turntable before it goes in.

| Animal | Idea | Height, studs | Colours | Signature | Trick | Unlock moment |
| --- | --- | --- | --- | --- | --- | --- |
| **Dribbles** (starter) | A pup whose ears are two loaded paintbrushes | 4 | cream, tan, teal bristles | Bristle ears that drip | Shakes dry and spatters a neat ring, looks proud | Runs in, skids, paints its own name ribbon with an ear |
| **Rollodillo** (299) | An armadillo that curls up into a paint roller | 5 | slate, coral, cream | Banded shell is the roller sleeve | Curls, rolls a figure of eight leaving a fading coral stripe, pops open dizzy | Rolls across the stage and paints the backdrop |
| **Sledgehog** (winter) | A hedgehog with icicle spines who never gets off his sledge | 5 | brown, ice blue, red sledge, cream scarf | He slides, never walks | Belly-flops the sledge over a bump, scarf flying, lands facing you | Shoots down a snow ramp, stops with a spray of snow |
| **Blendle** (pod) | A chameleon that takes the colour of whatever it stands on | 5 | leaf green, plum, cream; body tint changes | Curled tail is a paint-tube twist | Vanishes but for its eyes and grin, returns in **your** paint colour | Only eyes at first; colour floods in from the tail |
| **Swatchtail** (pod) | A peacock whose tail is a fan of paint swatches | 6 | navy, teal, cream, seven swatches | The fan opens one card at a time | Snaps the fan shut, bows, flicks it open | Fan closed in the dark; seven cards light in turn |
| **Astrotter** (pod, top) | An otter astronaut floating on his back, juggling a tiny planet | 7 | white suit, brown, orange trim, glass bubble | Planet and two moons orbit him; drops of paint float in the helmet | Tosses the planet, spins, catches it on his nose | Planet arrives first and lights the stage; he drifts in and catches it |

**Pod: `E_Pod_Masterpiece`.** A round pod in an ornate picture frame, canvas shut across the front. A brush hand signs it, then the canvas tears and the animal steps out of the painting. 4 studs; walnut, gold paint, cream canvas. Parts: `_Frame`, `_Canvas_L`, `_Canvas_R`, `_Brush`. Shut, ready, sign, tear and empty states. The painted silhouette must not hint at the result. One pod only at launch.

Order if time is short: Dribbles, Rollodillo, pod, Astrotter, Sledgehog, Blendle, Swatchtail. **No item goes on sale before its model is approved and in the place;** the store hides it. If the pod's three are not all ready, the pod waits.

---

## G. Icons and art

Readable at 64 px and inside the circle Roblox crops passes to; no words, prices or logos.

| Item | Picture |
| --- | --- |
| Starter Splash | Dribbles bursting out of a paint tin, a coin and a fence post beside him |
| Bigger Pen | Our fence stretched wide by three squashed, happy animals |
| 2x Coins | Two of our splat coins, one stamping the other out of wet gold paint |
| Auto Tag | The blaster on a little tripod, painting a Puff Bun by itself |
| +2 Pet Slots | Two paw-shaped paint prints glowing beside a walking pet |
| VIP | A Puff Bun in a gold paint crown, dripping |
| Full Paintbox | An open wooden paintbox, one well for each of the five passes |
| Rollodillo, Sledgehog | The animal mid-trick, three-quarter view |
| Masterpiece Pod, Set | The framed pod; the frame with three silhouettes |
| Lucky Splat 1, 5 | One gold splat with a clover shape in it; five in a jar |
| Luck Boost 30, 120 | A small, then a large, bottle of green clover paint |
| Paint Storm | A cloud raining paint over the hub |
| Coin Rush | Splat coins pouring from the fountain |
| Gate tickets (4) | A torn ticket shaped like that island's gate |
| Coin Haul S, M, L | A cup, a bucket, a cart of splat coins |
| Double it | A sleeping animal on a coin pile, its reflection doubling it |
| Gifts (7) | The item's own picture with one shared ribbon corner |

Icon keys: `StoreModel.ART` (`src/Client/UI/Store/StoreModel.luau`), the same as `iconKey` in `tools/store/products12.json`. Until a key exists today's art is drawn.

Also: "Yours" stamp, trial badge, gift icon, Details icon with its word.

---

## H. Measuring it

### H1. Events (three fields at most)

| Event | Value | Fields |
| --- | --- | --- |
| `StoreOpened` | minutes played | source, session number band |
| `StoreItemSeen` | position | item, source |
| `StoreItemOpened` | minutes played | item, source |
| `StorePromptShown` | live price | item, source |
| `StorePromptClosed` | live price | item, bought or not |
| `PurchaseCompleted` (exists) | Robux paid | item, kind, source |
| `StoreGrantFailed` | 1 | item, reason |
| `OfferShown`, `OfferAnswered` | minutes played | item, moment, answer |
| `PassTrial` | 1 | item, started or bought |
| `PodPull` | pull number | animal, restricted or not |

**Store funnel** (repeats per visit): opened, item opened, prompt, bought. **First purchase funnel** (once per player): pen full, first offer, store opened, prompt, bought.

### H2. What to look at

| Players | What it can tell you | Look at |
| --- | --- | --- |
| **100** | Not conversion: 1 buyer in 100 could mean anything from 0.2% to 5.4% | Failed grants (must be 0), wrong prices, players leaving within 60 s of a pop-up, share who open the store |
| **500** | Only a rough yes or no: 5 buyers means 0.4% to 2.3% | Each funnel step; which door leads to the store; day-1 return of players who saw an offer against those who did not |
| **2,000** | Something to act on: 40 buyers means 1.5% to 2.7% | Conversion, Robux per buyer, first item bought, second purchase within 7 days, trial to purchase |

### H3. If a number is low

The thresholds are our own starting points, to be replaced by our data.

| Signal | Change, one at a time, a week each |
| --- | --- |
| Under 25% open the store by day 2 | The door: podium position, HUD button. Not more pop-ups |
| Opened but under 15% open an item | Hero choice and art |
| Item opened, under 10% reach a prompt | The benefit line, then the price |
| Prompted, under 25% buy | Price: try 99 for 2x Coins. Many simply have no Robux |
| Starter Splash under 1% of those who see it | Contents first (+5 slots), then 29 |
| Exits within 60 s of a pop-up over 3% above normal | Remove that moment the same day |
| Day-1 return lower after an offer | Move the first offer to session 2 |
| Sales but no second purchase | Add one new exclusive a month before adding boosts |
| No sales after 500 players | Fix offers and placement; this does not decide whether the game continues |

---

## Open points

- Nothing here has been played or run. Prices are the genre's, not proven for us.
- Public price lists show what is for sale, not what sells. "Players online" is one reading.
- Three readings of policy are ours and should be checked in Roblox's documents before launch: that a 2x Coins pass is not "selling currency"; that a restricted player may enjoy a Paint Storm someone else bought; that "Gold Splat" is a fixed outcome.
- Gift behaviour during free trials is, in Roblox's words, not yet settled.

---

## As built (22 Dec 2026): what differs from the plan above

- **The Full Paintbox** works out "Saves N" from what this player still lacks at live prices, hides when that is nothing, and lists the passes they would be paying for again.
- **Gate tickets:** one per island, not three a day (see F4).
- **VIP:** the gold paint, gold name and chat tag were sold before but nothing in the game did them. `Commerce/VipLook` and `UI/Store/VipTag` now do.
- **A pass Roblox cannot explain** (the ownership call fails and only the old yes/no call answers): benefits run, nothing permanent is given or taken, no sale is logged, and it is asked again on the next join.
- **Trials** are never "owned" anywhere. The end is told once.
- **Studio:** `DevHooks` `store open` shows items that have no id or model yet and simulates the receipt.
- **The gate ticket's button** (`UI/Store/GateButton`) sits beside the gate card in the prompt dock, over it on a phone, with its live price (G on a keyboard, D-pad up on a gamepad). `GateOffer.get(stageId)` decides whether there is one.
- **The Index** lists the shop animals on its Rares tab, dark until owned; no reward needs them.
- **The premium pod's model** is `ReplicatedStorage.EggTemplates.MasterpiecePod` (`Store.pod.modelKey`).
- **Tricks and Blendle's veil:** `UI/Store/Performer` plays a shop animal's Idle and Trick with `Fx/RareSetClip` on the podiums
  (every 12 to 20 s while the player is within 40 studs) and in the shop's 3D view (once as its page opens, and on a tap). In the pen
  the nearest bought animal of the player's own does it as its plinth turn, 45 to 90 s apart, never with Low effects or Reduce motion.
  Timing: `Fx/TrickLogic`. `Fx/Veil` (sums: `Fx/VeilLogic`) fades Blendle and changes his coat to the player's paint colour wherever
  his Trick plays; he keeps his own coat until his first Trick (the colour of the ground under him is not read).
  Store animals are never multiplied by `Rarities.scale` (podium, reveal, follower); the pen sizes every pet to its step as before.
- **For other agents:** a hub podium is any Model tagged `StorePodium` with attribute `StoreItem` (a product id) and, for the big one, `Hero = true`.
