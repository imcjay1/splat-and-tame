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
