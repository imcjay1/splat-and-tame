# Pass 11: the first ten minutes (W1) and hidden-until-unlocked UI (W2)

Branch `ftue/nolook11`. Cameron, 21 Dec 2026: a 7-year-old with the sound off and no reading must know what to do next and must feel lucky.

## Reward timeline (game seconds, the session model's typical player)
| When | Beat | Where it comes from |
| --- | --- | --- |
| 0 s | Arrival drop and splash; first creature 10 to 13 studs from the spawn pad on all 8 plots | FirstSessionArrival, `tests/ftue11_spawn.spec.luau` |
| ~10 s | First tame lands Shiny, full reveal | `Config.FirstSession.firstTameFinish` |
| ~65 s | Jackpot: the 6th tame is forced to the Rainbow luck tier (W3's `forceTier`), Legendary-sized reveal with Mythic confetti and flash, the Jackpot stinger, plus W3's LuckSpin | `Config.FirstSession.jackpot`, Engine, Cinematics |
| ~2.5 min | First upgrade, gate to Clover Steps opens: the tutorial ends | `Config.Onboarding.tutorialEnd`, `FeatureGate.tutorialDone` |
| ~2.6 min | First egg: entering Clover Steps hatches a free pod floored at Epic with the full hatch sequence | `Config.FirstSession.firstHatch` |
| ~2.6 min on | Queued cards released one at a time; reveal cards for what opened (Quests, Index, Shop, Goals, Paint stand, away earnings) | FirstSession, RevealCard |
| ~4.5 to 5 min | Level 3: the skill tree appears with its reveal; the pointer lands on the first buyable radial node | FeatureGate StatTree / skilltree, RadialView OnboardingKey SkillStart |
| ~5 to 8 min | Pets (stage 3), pet upgrade, pen stand (stage 4) | Config.Unlocks |
| ~3 + 10 min | Starter nest egg hatches (pass 10) | Config.FirstSession.starterNest |

## Wordless tutorial
- No onboarding cards at all (`popup = false` everywhere). The coach bubble shows an icon and numbers only ("2/5", "3"); the done flash is a tick and confetti.
- The HUD goal card shows numbers only until the tutorial ends.
- Until `FeatureGate.tutorialDone` (stage 2 open or the flow skipped), FirstSessionModel holds every Present item (no toast downgrades) and Toasts are paused (owner "tutorial"). Reveals (tame cinematics, the jackpot, the hatch, LuckSpin) are not queue items and still play. World-anchored pet popups (PetPopup: luck spin, jackpot, shiny, new pet, hatch) sit above the animal and also play: the hold covers centre-screen items only.

## Hidden until unlocked
- `src/Shared/Logic/FeatureGate.luau` is the single list: rule, reveal (Icons7 icon, demo kind, at most four words), surfaces, and `FeatureGate.hud` for every HUD slot.
- HudSlots leaves gated slots out of the rail (it closes up) and hides them; Locks hides a locked button instead of padlocking it (`keepPadlock` to opt out); StandGate hides upgrade, egg, rebirth and Luck stands for locked features (parts transparent, no query or touch, board off, no buy panel).
- RevealCard: big icon on rays, a demo (pulse, spin, grow, coins, fly, tap with a ghost hand), the words, confetti, the Reveal sound; no buttons; the icon flies to its HUD button. Gate cards take reveals as wordless beats instead.

## Session model (tests/lib/session_model.luau)
| | median | p25 | D1 |
| --- | --- | --- | --- |
| main a83a350b (before) | 30.0 min | 10.2 min | 33.2% |
| this branch | 30.6 min | 10.7 min | 33.4% |

## QA1 fixes (fix/pass11-qa1)
- Skill tree blank: RadialView read `T7.colour` (Theme7 has `colours`); swallowed pcalls in Panels/TreeController/RadialView now `warn`. `tests/qa11_theme_keys` checks every Theme7 field read in src/Client.
- The tutorial hold covers every centre/top-centre producer: Present (FirstSessionModel), Toasts (paused), and `UI/TutorialHold` for the rest (Retention level-up banner, Banners, old-stage banner). `tests/qa11_hold` lists them.
- Tutorial-phase text is icons and numbers only (`UI/TutorialText`): goal card next-unlock line and reward tail hidden, gate chip "640", stage title hidden, Continue is an arrow, nest sign is a pod, a bobbing arrow, a ring of dots and a clock. `tests/qa11_tutorial_text`.
- Jackpot camera: occlusion is checked from the camera side and for a camera inside scenery; higher spots (`CameraRig.LIFTS`) are tried when every angle is occluded.
- Players tile on every device; Stage Map icon-led with a reliable close (stale windows and cancelled closes end with no blur); plot signs move to the first spot clear of HUD blocks (`Hud.blockRects`, `HubSignLogic.pickSpot`).
- Pen models carry `LuckTier` (World.CreatureAttributes); LuckAura finds pen copies by `PenUid`.
- DevHooks (Studio only): `luck <mult>`, `tutorial_done`, `forcetier <tier>`. EconBudget `FirstHatch` source.

## Pet popups above the animal (ui/petpop11)
- `UI/PetPopup` (runtime) + `UI/PetPopupModel` (pure, `tests/petpop11`): one BillboardGui above the pet's head, AlwaysOnTop, a pixel size plus a small part in studs (72 px to 45% of the screen height, phone to PC). Pop-in overshoot, tier rim glow, rotating rays, sparkle burst, multiplier count-up, bob, then shrink into the pet or fly to the HUD Pets button. Gold < Rainbow < Cosmic < jackpot (Rainbow cycles a rainbow gradient, Cosmic adds a starfield); rarer pets a step bigger. New pets carry a gold star badge, shinies a sparkle.
- Plays at the tame. Anchor: following pet, then the caught creature kept alive as a client clone, a pen copy on screen within 140 studs, a clone where it was last seen, a clone beside the player (hatches), else the character. One visible per pet (best waiting first), 3 at most, never the same twice; a repeat catch's "+1" never waits. Only the hatch screen makes it wait.
- Producers: LuckSpin (luck, jackpot), UI.client (new, shiny at the reveal; "+1" for repeat catches instead of the top toast), Hatch.onLanded (hatch). The reveal's screen card is hidden (letterbox, flash, rays, confetti and camera stay); the hatch screen puts its card above the pod; TameMoment's worded NEW SPECIES stamp is gone (stinger only).
## QA2 fixes (fix/pass11-qa2)
- Present: an item may hide the HUD for at most `hudHideMax` (20 s) and warns the cause; `external` items (Roblox prompts such as the favourite prompt) never hide it; an item whose `drawnProbe` stays false is skipped after 4 s.
- Stage Map: `Blocks7.button` returns two values, so `table.insert(findHolders, Blocks7.button(...))` threw once the pins opened (stage 5) and every tab rendered blank. `tests/lib/rbxmock.luau` renders client UI headless under Lune (reflection-checked property writes); `tests/qa11b_fixes` renders every island tab.
- Home start (`Config.FirstSession.home`, `Logic/HomeStart`): starters stay in the plot start zone until Clover Steps opens; the bridge step is skipped after the first tame; the tutorial gate opens from within 40 studs of the player's own pad through the HUD goal card (`OpenGate` guide `Hud:Goal`). Worst tutorial guide distance: 24 studs.
- Wordless: gated stage signs are a padlock plus icon and number per requirement; the barrier shows the padlock picture; Hold to open is a press-and-hold ring; the New blaster body is `x1.5`; a toast that cannot fit one line at 11 px wraps.
- Every FeatureGate feature that opens is revealed from the client (`FeatureGate.newlyOpen`), server ones included; the small LEVEL banner is a Present item.
- RevealCard stops counting as drawn as it leaves, so the HUD slides back and the icon flies to its slot (`FeatureGate.hud`).
- A Luck stand (P_PlotTrophy_A, tag LuckStand, clover picture) on every plot about 18 studs from the pad, hidden until `luck_odds`, no collision slab.

## One unlock summary (ui/summary11)
- Cameron, 18:18: "hundreds of pop-ups one after the other". Every centre reward or unlock is now a tile on ONE panel (`UI/UnlockSummary` runtime, `UI/UnlockSummaryModel` pure, `tests/ui_summary11`). Producers give their Present item `summary` tiles; `Present.setCollector` takes them (behind the first-session budget, so tutorial-held items come out together; FirstSession `releaseHeld` lets them all go the moment the tutorial ends). The producers' own cards are only the fallback.
- Routed: RevealCard and UnlockCards (feature, icon flies home on close), RewardCard batches (level, skill point, pod, boost, stamp, badge, achievement, quest, milestone, pet slot, coins), Retention LEVEL banner, Notify pet level-up, StageBanner gate and first-entry moments (stage tile with the island picture and number, plus coins), Celebrations island ribbon, BlasterReveal (tap the tile for the shop), Coach READY. Not routed (the player must act, or a reset): offers, server-hop choice, favourite prompt, rush offer and claim, offline panel, rebirth. Audit: `tests/qa11_hold` (summary11 tests).
- Panel: dim at 22% (the world shows through), dark card at 82%, a sparkle and the tile count, a grid of tiles (icon plus a number or at most two words), grouped by kind and highest value first, staggered pop-in; late tiles pop in live. Closes on the X (44 px or more), a tap outside (after 0.5 s), B on a gamepad, or 6 s with nothing new. Batching window 1.5 s, capped at 4 s.
- Keeps clear of the walk-up BuyPanel (`BuyPanel.rect`): above it, else beside it, else it waits out of sight.
- rbxmock: signals keep handlers (`env.fire`), ContextActionService actions are kept (`env.actions`), `env.runDelays` runs `task.delay` at once, TextBounds reads 0.

## QA4 fixes (fix/pass11-qa4)
- Stand art never hides the player: `UI/CameraClear` (+ pure `CameraClearLogic`) fades tagged stand, altar, pod shop, portal, nest and board models whose box sits between the camera and the head (or holds the camera) to 0.75; WorldHide-hidden parts are never shown. Root cause: the popper ignores non-colliding art and its invisible collision boxes.
- Nothing auto-opens the skill tree: `UI/OpenGuard` (deliberate tap only, never over a panel or the BuyPanel, never within 0.75 s of BuyPanel activity) on every opener (XP bar, HUD button, shrine, SpendPoints goal); a stray XP-bar tap before Skills does nothing.
- Docked cards clear the level badge: `PromptModel.xpClearTop` (44 pt badge over the thin bar, outlines) for BuyPanel, PromptUi and PortalPanel.
- Tame camera: FOV-based radius (`CineTarget.distanceFor`), the silhouette at 45-55% of the screen height through the punch-in, look point between centre and head, camera slightly below the face.
- First gate: Meadow_01 is stage 1 (open from the start; HighestStage 1 is right). Crossing into it during the tutorial now flies its coins to the counter; the stage tile waits for the summary, released with the Clover Steps gate (which records stage 2 and ends the tutorial).
- Island portals: no leftover glider pad art (Meadow_20, Candy_20, Crystal_20, Storm_01); the beacon is world-vertical (attachment set after parenting; the client re-sets old builds); level-gated gates give a "Reach level N" goal and never guide to the locked portal.
- Goal card centre-anchored (it sat half a card right and was cut off). Summary tiles shorten big numbers (370K).
- DevHooks: `tame`, `tamen`, `setlevel`, `setindex`, `fire` (Server/Data/DevCommands header).

## Spawn, prompt and panel gates (fix/spawn11)
- Spawning is the server's: `World/SpawnHold.server` turns `CharacterAutoLoads` off before anything yields and makes every character (first spawn, death, a character lost to the void). The first one waits for the player's own `RespawnLocation` (set from the plot, never the save), 6 s at most; a character made before the pad was known is moved to it. Rules in `Logic/SpawnHold`, tests in `tests/spawn11`.
- `FeatureGate.prompts` lists every world prompt kind and `FeatureGate.panels` every panel. `PromptUi.style(prompt, gateId)` keeps a locked prompt away; `Panels.open` refuses a locked panel whoever asks, and every panel but Settings and More until the tutorial ends. The server refuses the same actions (`Locked`).
- The Skills button, shrine and tree also wait for the tutorial (level 3 can come first).
- A HUD slot shows only when FeatureGate says so (Locks showed Index after the first tame, before the layout had a place for it).
