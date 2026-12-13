# Splat and Tame: UI and VFX spec (v1)

Owner: UI and VFX art direction. Written 10 Dec 2026. UK English in this doc; game text in plain English.
Audience: four builder agents working in parallel (A to D, section 7), the art lead (asset list, section 7.3) and the independent tester (section 8).

Goal: take the game from "functional but flat" to top-tier Roblox simulator polish (Pet Simulator 99, Grow a Garden, Adopt Me class) without breaking the mobile-first layout, the Lune tests or the ownership rules in `AGENTS.md`.

Hard rules that apply to every section:
- No emojis, anywhere: not in labels, not as icons, not as "decorative" Unicode (no stars, crosses, arrows, hearts, ticks). Icons are uploaded PNGs or are built from Frames.
- Every number in this spec is in design px (the HUD root carries `UIScale = Layout.scale`), seconds, studs or 0xRRGGBB, unless stated.
- Rarity base colours stay in `Config.Rarities`. This spec adds gradient pairs and glow colours as extras in `Theme` (they are presentation, not tuning).
- Mobile first: everything is checked at iPhone 14 portrait (390x844), iPhone 14 landscape (844x390), iPad portrait (820x1180), iPad landscape (1180x820) and desktop 1280x720, the sizes `tests/ui_layout.spec.luau` already uses.
- Never tween `TextSize`, `AbsoluteSize`-driven layout or `UIListLayout` children's `Size` during a render. Animate `UIScale`, `Position`, transparency and `UIGradient` properties only.

---

## 0. What I saw in Studio (10 Dec 2026, one Play run, 1199x655 viewport)

Captured: HUD at spawn, Shop, Index, a forced Halo Ram Mythic reveal, and the Golden Flock start.

1. HUD: every block is the same flat navy rectangle (0x2B2457, 4 px ink stroke). No depth, no icons, no gradients. Side buttons are text-only squares ("Index", "Daily"...). The coin is two flat circles. The goal card's empty progress bar reads as a black line.
2. Panels: a flat window with a red square X. Cards are flat panelLight slabs. Shop "Coming soon" buttons are grey slabs with no price emphasis. Index silhouettes are good, but the cells are plain and rarity is not shown. Panels appear instantly: no open motion, no stagger, no blur.
3. Mythic reveal: the reveal played on top of an open Index panel. The silhouette drew over the panel, the HUD stayed fully visible, and the tier card (18 percent transparent) let the panel text show through. Bug for Builder C: a cinematic must close panels and hide the HUD (section 5.2). The camera also framed scenery at close range (QA test 2 issue 6: no collision check).
4. Golden Flock: the chip turns gold, and that is all. No sky change, no screen glow, no sparkle, and the flock creatures read as small dots with thin white trails, not gold (QA test 2 issue 2).
5. There are no ambient particles on any island.

The structure (Layout maths, timelines, queues, models) is solid and Lune-tested. This spec keeps it and replaces the look and the motion.

---

## 1. Visual language

### 1.1 Palette tokens (`Theme.colours`, all 0xRRGGBB)

Existing keys keep their names so nothing breaks. New keys are marked NEW.

Surfaces

| Token | Hex | Use |
| --- | --- | --- |
| `surfaceTop` NEW | 0x40368A | top stop of the panel and pill gradient |
| `panel` | 0x2B2457 | bottom stop of the panel gradient, flat fallback |
| `panelLight` | 0x3A3173 | raised cards inside panels (bottom stop) |
| `cardTop` NEW | 0x4A3F98 | raised cards (top stop) |
| `sunk` NEW | 0x1F1A45 | wells, bar tracks, inactive tabs, empty cells |
| `sunkDeep` NEW | 0x161233 | undiscovered Index cells |
| `ink` | 0x1B1B2F | all strokes |
| `shadow` NEW | 0x0F0D22 | hard drop-shadow layer under every surface |
| `scrim` NEW | 0x0E0B24 | modal backdrop and letterbox bars |

Ink and text

| Token | Hex | Use |
| --- | --- | --- |
| `text` / `white` | 0xFFFFFF | primary text |
| `muted` | 0xB9B4DD | secondary text |
| `faint` NEW | 0x8A84B8 | captions, disabled text, scrollbars |
| `inkText` NEW | 0x1B1B2F | text on light fills (gold, light grey); never stroked |

Accents. Every accent is a gradient pair (top, bottom); the flat token is the mid value used where a gradient is impossible.

| Token | Flat | Top | Bottom | Shadow (darker) | Use |
| --- | --- | --- | --- | --- | --- |
| `button` (primary) | 0x6B5BFF | 0x8E81FF | 0x5242E6 | 0x3A2DB0 | default action |
| `good` | 0x5BD46B | 0x86EE92 | 0x32B048 | 0x217A32 | buy, claim, confirm |
| `gold` NEW | 0xFFC93C | 0xFFE680 | 0xFFAE1A | 0xC27A00 | premium, rebirth ready, daily today |
| `coin` | 0xFFC93C | 0xFFF0A8 | 0xFFC93C | 0xC28A10 | coin numbers (text gradient) |
| `bad` | 0xFF5C6C | 0xFF8592 | 0xE0364A | 0x9E1F30 | close, denied, pen full |
| `warn` | 0xFFB31A | 0xFFD060 | 0xF09000 | 0xA85F00 | warnings |
| `buttonAlt` (teal) | 0x2FC4B2 | 0x5BE3D2 | 0x1DA393 | 0x12706A | Daily, pen bar |
| `pink` NEW | 0xFF8FC7 | 0xFFB4DA | 0xF266AE | 0xB23F7E | Shop |
| `neutral` NEW | 0x7A7FA8 | 0x989DC6 | 0x5D628C | 0x3E4266 | Settings, skip, disabled-but-tappable |
| `disabled` NEW | 0x4A4670 | 0x57527F | 0x3D3960 | 0x2A2747 | non-actionable buttons |
| `flock` | 0xFFB31A | 0xFFE98A | 0xFFB31A | 0xB87A00 | Golden Flock |

`Theme.grad[token] = { top, bottom, shadow }` holds the table above; `Theme.colours[token]` keeps the flat value.

Rarity gradients (`Theme.rarity[id]`). `base` must equal `Config.Rarities[id].colour`; a Lune test checks this.

| Rarity | base (Config) | top | bottom | glow | text colour for the tier word | Frame treatment |
| --- | --- | --- | --- | --- | --- | --- |
| Common | 0xC9CED6 | 0xEEF1F5 | 0x9AA2AF | 0xFFFFFF | 0xE6E9EE | flat gradient |
| Uncommon | 0x5BD46B | 0x93F29F | 0x2C9E40 | 0x7EF08C | 0x86EE92 | flat gradient |
| Rare | 0x3DA5FF | 0x86CCFF | 0x1C6BDB | 0x6CC0FF | 0x7CC6FF | gradient + 1 shine pass on reveal |
| Epic | 0xB45CFF | 0xD9A3FF | 0x7629DB | 0xC98BFF | 0xD49BFF | gradient + shine every 4 s |
| Legendary | 0xFFB31A | 0xFFE36B | 0xFF8400 | 0xFFD25C | 0xFFD84D | gradient + shine every 3 s + glow |
| Mythic | 0xFF4FA3 | 0xFF9AD5 | 0xDB1F78 | 0xFF7CC0 | 0xFF8FD0 | 3-stop gradient 0xFF9AD5 / 0xFF4FA3 / 0xA23CFF rotating 360 deg per 4 s + glow |
| Secret | 0x1B1B2F | 0x2A1F5C | 0x0F0D22 | 0xC9B6FF | 0xE6DCFF | aurora 4-stop 0x7A3CFF / 0x3FE0D0 / 0xFF4FA3 / 0x7A3CFF, Offset X sweeps -1 to 1 per 3 s, plus glow |

Rule: Secret's base colour is near black, so the tier word, borders and particles for Secret never use `base`. They use `text` and the aurora stops. (`Hud.luau` paints the meter fill and name with `rarityColour`; for Secret that is unreadable today. Builder A fixes it with `Theme.rarityText(id)`.)

### 1.2 Shape: radii, strokes, elevation

Radii (`Theme.radius`): `xs = 6`, `small = 10`, `normal = 14`, `large = 20`, `xl = 26`, `pill = 999` (use `UDim.new(1, 0)` for pills).
- Side buttons and chips `normal`; cards `large`; panel window `xl`; bars and toggles `pill`; Index cells `large`.

Strokes (`Theme.stroke`): `thin = 2`, `normal = 3`, `thick = 4`, `heavy = 5`. Always ink 0x1B1B2F, `LineJoinMode.Round`.
- Surfaces: `thick` (HUD pills, buttons), `heavy` (panel window, tier card), `normal` (cards inside panels, cells).
- On a Frame or TextButton with a label, set `ApplyStrokeMode = Border` so the stroke never smears the glyphs.
- Text strokes by size: up to 18 px `thin`; 19 to 32 px `normal`; 33 px and up `thick`. Dark text (`inkText`) gets no stroke.

Elevation: drop shadows are made with layered frames, never a blur image under a UI element (the soft shadow image is only for e3).

Every surface is built as:
```
Holder (Frame, transparent, the given size; owns Position/AnchorPoint/UIScale)
 |- Shadow (Frame, same size and corner, fill = shadow colour, Position = (0, 0, 0, elev))
 |- Face   (Frame or TextButton, same size, UICorner, UIStroke ink, UIGradient top->bottom)
     |- Gloss (inner highlight, see below)
     |- content
```

| Level | Shadow offset Y | Shadow fill | Extra | Use |
| --- | --- | --- | --- | --- |
| e0 | none | none | none | text rows, flat rows |
| e1 | 3 | `Theme.grad[x].shadow`, or `shadow` for surfaces | none | cells, chips, small buttons |
| e2 | 5 | as e1 | none | HUD pills, side buttons, action buttons |
| e3 | 8 | `shadow` | plus a soft shadow ImageLabel (`shadow_soft_9s`, SliceCenter 48,48,80,80) at 0.55 transparency, 24 px larger on every side, offset y +10 | panel window, tier card, banners |

Pressed state: Face Position y moves +3 (e2) or +2 (e1) while the Shadow stays put, so the button sinks into its shadow. This is part of `Motion.press`.

Inner highlight (gloss), on every e1 to e3 face: a child Frame `Gloss`.
- Position (0, 3, 0, 3), Size (1, -6, 0.46, 0), corner = face radius minus 3, fill 0xFFFFFF, `BackgroundTransparency` 0.
- UIGradient: Rotation 90, Transparency NumberSequence (0, 0.72), (0.6, 0.9), (1, 1).
- ZIndex is face + 1 and the gloss is under the text, so it never washes out the label.
- No gloss on `sunk` wells.

### 1.3 UIGradient recipes (`Ui.gradient*` helpers, section 7.1)

| Name | Rotation | Colour | Transparency | Animated |
| --- | --- | --- | --- | --- |
| `vertical(top, bottom)` | 90 | top to bottom | none | no |
| `surface` | 90 | `surfaceTop` to `panel` | none | no |
| `gloss` | 90 | white | (0, 0.72), (0.6, 0.9), (1, 1) | no |
| `textCoin` (on TextLabel) | 90 | 0xFFF0A8 to 0xFFC93C | none | no |
| `textRarity(id)` | 90 | rarity top to bottom | none | Mythic and Secret as in the frame column |
| `shine` | 20 | white | (0, 1), (0.40, 1), (0.48, 0.45), (0.50, 0.25), (0.52, 0.45), (0.60, 1), (1, 1) | Offset X from -1.2 to 1.2 |
| `mythicSpin` | 0 rising to 360 | 3-stop Mythic | none | Rotation, Linear, 4 s, repeat -1 |
| `auroraSweep` | 0 | Secret aurora 4-stop | none | Offset X -1 to 1, Sine InOut, 3 s, repeat -1, reverses |
| `fadeEdge` (scroll masks) | 90 | `panel` | (0, 0), (1, 1), or the reverse | no |
| `barStripes` | n/a | uses the `stripes_tile` image, ScaleType Tile, TileSize 24x24, 0.75 transparency | n/a | Position X scrolls -24 to 0 over 0.6 s, Linear loop |

Shine needs a clipping container: `Ui.shineLayer(face)` adds a transparent Frame (`ClipsDescendants = true`, same corner; rounded clipping only works inside a CanvasGroup, so on non-CanvasGroup faces accept square clipping and inset it by the radius/2) holding a white Frame with the `shine` gradient.

### 1.4 Typography

Fonts (`Theme.fonts` becomes FontFace tokens; build with `Font.new(family, weight)`):

| Token | Family | Weight | Fallback | Use |
| --- | --- | --- | --- | --- |
| `display` | `rbxasset://fonts/families/FredokaOne.json` | Regular (the face is already heavy) | GothamSSm Black | numbers, titles, tier words, buttons |
| `bodyBold` | `rbxasset://fonts/families/BuilderSans.json` | Bold | GothamSSm Bold | goal text, blurbs, toasts |
| `body` | BuilderSans | SemiBold | GothamSSm Medium | descriptions, captions |
| `heavy` | BuilderSans | ExtraBold | GothamSSm Black | labels under icons, chips |

Size scale (design px). The root UIScale already maps design px to the screen, so the columns differ only where the device class needs a different emphasis. `Theme.type(token, form)` returns the size.

| Token | Phone | Tablet | Desktop | Font | Use |
| --- | --- | --- | --- | --- | --- |
| `hero` | 64 | 72 | 76 | display | tier word in reveals, rebirth multiplier |
| `display` | 40 | 44 | 46 | display | coin amount |
| `title` | 28 | 30 | 32 | display | panel titles, card names |
| `heading` | 22 | 24 | 24 | display | section heads, button labels |
| `bodyL` | 18 | 19 | 20 | bodyBold | goal card, toasts |
| `body` | 16 | 16 | 17 | body | blurbs, settings rows |
| `label` | 14 | 14 | 15 | heavy | icon labels, chips, badges |
| `micro` | 12 | 12 | 13 | heavy | counts in cells |

Readability floor: on screen nothing goes below 11 px. `Theme.type` returns `max(size, ceil(11 / layout.scale))`. Any `TextScaled` label also gets a `UITextSizeConstraint` with MinTextSize = that floor.

### 1.5 Iconography

- Icons are uploaded PNGs (the atlas `ui_icons`, section 7.3) or are built from Frames (the existing Index lock is fine). Never emojis or Unicode symbols. The panel close "X" text label is replaced by two rotated Frames (each 60 x 12 percent, Rotation +45 and -45, white, ink stroke 2).
- Atlas glyphs are white with a baked 6 px ink outline. Tint them with `ImageColor3`: multiplying leaves the ink outline dark.
- Sizes: 34 in side buttons, 28 in chips, 40 in panel headers, 24 inline with text. The icon sits on the left of text with a 6 px gap.
- With an asset id of 0 (not uploaded yet), `Ui.icon` draws a shape fallback: a filled circle in the tint colour with a 2 px ink stroke. It never draws text. That way builders ship before the art lands.
- Creature icons keep using `CreatureIcon` (silhouette 0x000000 for undiscovered).

---

## 2. Motion system

### 2.1 Named easing curves (`Motion.ease`)

| Name | Roblox EasingStyle / Direction | Use |
| --- | --- | --- |
| `snap` | Quad / Out | press down, tiny state flips |
| `standard` | Quad / Out | general moves, fades in |
| `decel` | Quint / Out | panel slide, list items arriving, bar fills |
| `exit` | Quad / In | anything leaving |
| `back` | Back / Out | pops, panel scale-in, toasts in (overshoot is Roblox's fixed 1.70158) |
| `backIn` | Back / In | slam-ins (stamp, tier word) |
| `elastic` | Elastic / Out | badge count change only |
| `sine` | Sine / InOut | idle loops (breathe, bob) |
| `linear` | Linear / InOut | rotations, stripe scroll, shine travel |

Springs: `Motion.spring` is driven by Motion's single RenderStepped loop. It is a semi-implicit damped spring with frequency `f` (Hz) and damping ratio `z`.

| Preset | f | z | Use |
| --- | --- | --- | --- |
| `press` | 6.0 | 0.55 | button release overshoot when the tween path is busy |
| `soft` | 3.0 | 0.85 | goal card and chip re-layout |
| `wobble` | 4.5 | 0.32 | stamp landings, coin icon on arrival |

Integration per frame: `w = 2*pi*f`, `v += (-(w^2)*(x - target) - 2*z*w*v) * dt`, then `x += v*dt`. Clamp dt to 1/30.

### 2.2 Duration tokens (`Motion.dur`)

`instant = 0.06`, `xfast = 0.09`, `fast = 0.14`, `base = 0.20`, `medium = 0.28`, `slow = 0.40`, `slower = 0.60`, `stagger = 0.04`. Cinematic timings stay in `CinematicTimeline`.

### 2.3 Standard motions (exact values)

| Motion | Spec |
| --- | --- |
| Button press | Down: UIScale to 0.92, 0.07 s `snap`; Face y +3. Up: UIScale to 1.04, 0.09 s `standard`, then to 1.00, 0.12 s `sine`; Face y back to 0 in 0.12 s `back`. Leaving while held releases the same way. Play `uiClick` on Activated, not on down. |
| Hover lift (mouse only: `UserInputService.MouseEnabled and not TouchEnabled`) | UIScale 1.00 to 1.05, 0.12 s `standard`; Face y -2; Gloss transparency base +0 to -0.1 (brighter). Leave: back in 0.14 s `standard`. |
| Panel open | Blur: a `BlurEffect` in Lighting named `SplatUiBlur`, Size 0 to 12 (tablet and desktop), 8 (phone), 0 (lowEffects), 0.20 s `standard`. Backdrop: `scrim`, BackgroundTransparency 1 to 0.40, 0.20 s `standard`. Window (a CanvasGroup): GroupTransparency 1 to 0, 0.16 s `standard`; UIScale 0.85 to 1.00, 0.32 s `back`; Position y offset +24 to 0, 0.32 s `decel`. Content list staggers in from 0.10 s (below). |
| Panel close | Window UIScale 1.00 to 0.90 and GroupTransparency 0 to 1, both 0.14 s `exit`. Backdrop to 1 and blur to 0, 0.16 s `exit`. Callback at 0.16 s. A close during an open reverses from the current values. |
| List stagger | Each item: GroupTransparency 1 to 0 (or, when not a CanvasGroup, a UIScale 0.94 to 1 plus Position y +12 to 0), 0.22 s `decel`, delay `(i-1) * 0.04`. Items past the 12th share the 12th's delay (max 0.44 s). Only on the first render after open or a tab switch, never on a watched-state re-render. |
| Number roll-up (`countTo`) | Value `from + (to-from) * quintOut(t)`. Duration: `dur` if given, else `clamp(0.35 + 0.12 * log10(abs(to-from)+1), 0.35, 1.2)`. Text is set only when the formatted string changes. On finish: punch UIScale 1 to 1.12 to 1 (0.06 `snap` + 0.14 `back`). Counting down (spend) uses 0.35 s, and the text flashes `bad` top colour for 0.15 s. |
| Coin fly-to-counter (`flyTo`) | Count capped (phone 12, tablet 16, desktop 20, lowEffects 5, reduced 3). Each icon (32 px coin) spawns at the source, scale 0 to 1 over 0.18 s `back`, bursting out to a random radius of 30 to 80 px over 0.22 s `standard`. It holds a random 0.04 to 0.12 s, then flies a quadratic Bezier to the target centre. The control point is the midpoint plus a perpendicular offset of 80 to 160 px (random side). The flight takes 0.45 to 0.60 s `exit`, with scale 1 to 0.55. Launches are 30 ms apart. Each arrival punches the target (UIScale 1 to 1.15 to 1, 0.06 + 0.12 s) and plays `coinTick`, at most one per 50 ms. `onArrive(i)` and `onDone()` are optional callbacks. Icons are pooled (24). |
| Badge pop | Appear: UIScale 0 to 1.25, 0.12 s `snap`, then to 1, 0.16 s `back`. Count change: number UIScale 1 to 1.3 to 1 with `elastic` 0.4 s. Idle: Rotation 0 to 8 to -8 to 0 over 0.36 s every 3.0 s (skipped in reduced motion). |
| Notification slide | In: from y -16 and GroupTransparency 1 to y 0 and transparency 0, 0.24 s `back`. Out: y -10 and transparency 1, 0.18 s `exit`. Reflow of the other rows: 0.18 s `decel`. |
| Shake (denied) | Position X offsets +10, -9, +7, -5, +3, 0, each 0.035 s Linear (0.21 s total). Face fill flashes `bad` top for 0.08 s, then back over 0.20 s. Plays `denied`. In reduced motion: no movement, flash only. |
| Idle breathing (call to action) | UIScale 1.00 to 1.06, 0.9 s `sine`, repeat -1, reverses. Plus a glow ring (`glow_ring`, 140 percent of the button, rarity or accent tint) whose ImageTransparency goes 0.65 to 0.35 in sync. Paused while the button is not visible on screen (checked every 0.5 s). |
| Shine sweep (premium) | The `shine` gradient Offset X goes -1.2 to 1.2 in 0.7 s `sine`, then waits for `period` (default 3.3 s), repeating. The first delay is random 0 to 1.2 s so a grid never syncs. |
| Float text | "+120" or "Lv 2" rises 28 px and fades over 0.7 s (`decel` for position; transparency holds 0.35 s, then `exit`). |
| Confetti | Pieces from the `confetti` atlas, 10 to 16 px, palette given. Velocity: random angle in the upper 140 deg cone, speed 380 to 620 px/s. Gravity 1400 px/s^2, Rotation speed +-360 deg/s, life 0.9 to 1.3 s, fading over the last 0.3 s. Simulated in Motion's loop and pooled (phone 40, tablet 60, desktop 80). |
| Rays | The `rays_12` image behind the object, 2.2 times its size, Rotation +24 deg/s Linear, ImageTransparency 1 to 0.35 (0.25 s) and back to 1 on stop (0.3 s). |

### 2.4 Motion.luau API (Builder A implements; B and C code against this today)

File: `src/Client/UI/Motion.luau` (Roblox runtime). Pure maths in `src/Client/UI/MotionCurves.luau` (no requires, no Roblox globals; Lune-tested): easing functions, the `countTo` value curve and auto duration, quadratic Bezier, stagger delays with cap, shake offsets, spring step, confetti step.

```lua
--!strict
export type Handle = {
	cancel: (self: Handle, snapToEnd: boolean?) -> (), -- stops it; snapToEnd sets the final values
	done: boolean,
	finished: RBXScriptSignal, -- fires once, also on cancel
}
export type Ease = "snap" | "standard" | "decel" | "exit" | "back" | "backIn" | "elastic" | "sine" | "linear"

Motion.dur: { instant: number, xfast: number, fast: number, base: number, medium: number, slow: number, slower: number, stagger: number }

-- setup and settings
Motion.init(opts: { fxLayer: GuiObject, getLayout: () -> any }) -- fxLayer: top-most full-screen Frame for flyTo, confetti, floaters
Motion.setReduced(on: boolean)        -- the Settings toggle calls this
Motion.isReduced(): boolean           -- reduced setting OR GuiService.ReducedMotionEnabled
Motion.setLowEffects(on: boolean)     -- caps counts (confetti, flyTo)

-- primitives
Motion.tween(inst: Instance, dur: number, ease: Ease, goal: { [string]: any }, delay: number?): Handle -- capped and tracked
Motion.spring(inst: Instance, prop: string, target: number, preset: "press" | "soft" | "wobble"): Handle -- number props only (UIScale.Scale, Rotation...)
Motion.cancelAll(inst: Instance)      -- cancels every motion on inst and its descendants (call before Kit.clear)

-- standard motions
Motion.press(btn: GuiButton, opts: { face: GuiObject?, sound: string? }?) -- wires press and hover once (idempotent)
Motion.open(frame: GuiObject, opts: { backdrop: GuiObject?, blur: boolean? }?): Handle
Motion.close(frame: GuiObject, cb: (() -> ())?, opts: { backdrop: GuiObject?, blur: boolean? }?): Handle
Motion.pop(inst: GuiObject, opts: { peak: number?, delay: number?, rotate: number? }?): Handle -- 0 -> peak(1.18) -> 1
Motion.punch(inst: GuiObject, amount: number?): Handle -- 1 -> 1+amount(0.12) -> 1
Motion.fade(inst: GuiObject, to: number, dur: number?): Handle -- picks the right property (GroupTransparency, Text, Image, Background)
Motion.slideIn(inst: GuiObject, from: "top" | "bottom" | "left" | "right", opts: { distance: number?, dur: number? }?): Handle
Motion.slideOut(inst: GuiObject, to: "top" | "bottom" | "left" | "right", cb: (() -> ())?, opts: { distance: number? }?): Handle
Motion.countTo(label: TextLabel, from: number, to: number, dur: number?, format: ((number) -> string)?): Handle -- default format Format.coins
Motion.flyTo(fromScreenPos: Vector2, toGuiObject: GuiObject, icon: string, count: number, opts: { onArrive: ((number) -> ())?, onDone: (() -> ())?, size: number? }?): Handle
-- icon: an Assets key ("coin", "luck", "pod") or an "rbxassetid://" string. fromScreenPos is in screen px (AbsolutePosition space).
Motion.shine(frame: GuiObject, opts: { period: number?, angle: number?, once: boolean? }?): Handle
Motion.shake(inst: GuiObject, opts: { amplitude: number?, flash: boolean? }?): Handle
Motion.stagger(children: { GuiObject }, fn: ((GuiObject, number) -> ())?, opts: { step: number?, cap: number? }?): Handle -- fn defaults to the list-item entrance
Motion.breathe(inst: GuiObject, opts: { peak: number?, period: number?, glow: number? }?): Handle -- glow: tint hex for the ring
Motion.badge(dot: GuiObject, count: number?) -- appear, count change and idle wobble; count nil = plain dot
Motion.floatText(at: Vector2, text: string, colour: number, opts: { size: number? }?) -- screen px
Motion.confetti(at: Vector2, count: number, palette: { number }, opts: { spread: number? }?)
Motion.rays(behind: GuiObject, colour: number): Handle -- stops on cancel
Motion.flash(colour: number, peak: number, dur: number) -- full-screen flash on fxLayer; peak is capped at 0.35 in reduced motion
```

Rules:
- Every function returns at once and never yields. Callers never `task.wait` on a motion; they use `finished` or callbacks.
- Motions on the same instance and property replace each other (the newer wins, the older is cancelled without snapping).
- Motion owns exactly one `RenderStepped` connection (springs, countTo, flyTo, confetti, visibility checks). No other UI file adds per-motion connections.

Pass 4 (13 Dec) additions: springs by preset or `{ stiffness, damping }`, squash and stretch on press, `popIn`, `entrance`, `swap`, `flyFrom`, `flyFromWorld`, `effects`, plus the lock component (`Locks`), the notification stack (`Notify`) and the first-time collect rule (`CollectRule`). The builder-facing reference is `docs/ui_motion_api.md`.

### 2.5 Performance rules

- Concurrent tween cap (TweenService tweens plus driver motions): phone 48, tablet 64, desktop 96. When the cap is hit, cosmetic loops (`breathe`, `shine`, badge idle) are skipped first. A new one-shot motion snaps to its end values instead of animating. `Motion.activeCount()` exposes the count for tests and DevChecks.
- Pooling: flyTo icons 24, confetti pieces up to 80, float texts 8, toast rows (Builder C) 4. Nothing created per frame.
- CanvasGroups only for the panel window, the tier card, the banner and toast rows. At most 4 visible at once (their texture memory is not free on phones).
- Loops pause when the target or any ancestor is invisible or has zero size. The check runs every 0.5 s, not per frame.
- `Ui.text` sets `TextScaled = false` by default. Use `TextScaled` only with a size constraint.
- Re-render safety: `Panels` calls `Motion.cancelAll(content)` before `Kit.clear`. Loops started inside a panel are cancelled on close.
- Reduced motion (Settings row "Reduce motion"; also on when `GuiService.ReducedMotionEnabled` is true):
  - panel open/close becomes a fade only (0.15 s);
  - no overshoot (`back` becomes `standard`), no breathe, no shine, no badge wobble, no shake movement;
  - flyTo is 3 icons on straight lines; confetti is 0; flashes are capped at 0.35; camera shake and slow motion are off in cinematics;
  - countTo still runs, because it carries information.
- Contract request (orchestrator): add `settings.reducedMotion: boolean` (default false) to `PlayerData` and `toClientState`, and allow it in `SetSetting`. Until it lands, Motion reads `GuiService.ReducedMotionEnabled` only, and the Settings row is built but hidden.

---

## 3. HUD redesign (Builder A: Hud, HudModel, Layout)

Layout stays in `Layout.hud` (pure, tested). The changes are size constants plus new rects. The existing structure (landscape goal top-left, coins top-centre, chips top-right, side buttons left; portrait one centred column) stays. Every rect must keep passing the overlap and inside tests at the five device sizes, plus iPhone SE landscape 667x375.

### 3.1 Sizes per device class (design px)

| Block | Phone portrait | Phone landscape | Tablet | Desktop |
| --- | --- | --- | --- | --- |
| Coins pill | 236 x 64 | 236 x 60 | 280 x 72 | 300 x 76 |
| Income sub-pill (hangs below coins, overlaps by 10) | 104 x 28 | 96 x 26 | 112 x 30 | 116 x 30 |
| Goal card | min(W - margins, 340) x 72 | 280 x 68 | 320 x 76 | 320 x 76 |
| Chips (pen, flock) | 176 x 46 | 168 x 44 | 188 x 48 | 196 x 48 |
| Side button | max(minTouch, 60) | max(minTouch, 56) | 68 | 68 |
| Side gap | 10 | 8 | 10 | 10 |
| Paint meter (removed, see 3.6; rects kept for the hidden instance) | 260 x 56 | 240 x 52 | 300 x 60 | 300 x 60 |

`coins.h` grows by the sub-pill overhang (+18) for overlap purposes, so toasts stay clear.

### 3.2 Coins pill

- Surface e2, radius pill. Face gradient 0x2A2360 to 0x1C1745, `thick` stroke.
- Coin icon (`coin` image, 52 px; 44 on phone) is anchored at the pill's left edge, centre x = 18, so it overhangs by about 8 px (the PS99 look). It carries a `glow_soft` gold behind it at 0.7 transparency.
- Amount: `display` font, `textCoin` gradient, `thick` ink stroke, centred in the space right of the icon.
- Income sub-pill: `good` gradient, `heavy` 14-16, "+32/s", `thin` stroke, centred under the pill. When income rises, the sub-pill punches (0.12) and a `good` float text "+N/s" rises from it.
- Behaviour:
  - Passive income keeps `HudModel.stepCoins` (smooth ticking). On any discrete gain of 1 percent or more of the balance (tame, daily, sell), the HUD switches to `Motion.countTo` for that delta, then hands back to ticking.
  - On a spend, it counts down 0.35 s with the `bad` flash, and a float text "-120" in `bad` top colour drifts down 20 px.
  - Each flyTo arrival punches the coin icon (spring `wobble` on its UIScale, impulse to 1.25).
- Tapping the pill does nothing (no coin products exist).

### 3.3 Goal card

- Surface e2, radius large, face `surface` gradient with a 4 px left accent strip in the goal-type colour (tame `good`, buy `button`, unlock `buttonAlt`, rebirth `gold`).
- Icon tile on the left: a 48 px `sunk` rounded square with the goal-type icon (34 px, tinted).
- Text: `bodyL`, up to 2 lines, left-aligned.
- Progress bar: 10 px pill on `sunk`, fill gradient `good`, with `barStripes` scrolling while the fill is between 0 and 1. The fill animates with `decel` 0.3 s.
- Goal complete:
  - the fill flashes white (0.08 s), a check icon pops over the icon tile, and 14 confetti pieces (palette `good`, `gold`, white) burst from the card;
  - after 0.6 s the card slides out to the left (0.22 s `exit`) and the new goal slides in (0.32 s `back`);
  - `Hud.pulseGoal` becomes three `Motion.punch(0.1)` calls 0.45 s apart, with the glow ring at 0.5 transparency.
- Tapping the card triggers `Guide` (existing behaviour).

### 3.4 Side buttons

- Square, radius normal, e2, gradient by role: Index `button`, Daily `buttonAlt`, Shop `pink`, Settings `neutral`, Rebirth `disabled` until affordable, then `gold`.
- Content: icon 34 px centred at 40 percent height, label below in `label` (14) `heavy` with a `thin` stroke, centred at 80 percent height.
- `Motion.press` on all of them.
- Badges: a 22 px `bad`-gradient circle with a 2 px ink stroke, top-right at (-6, -6) outside the corner, with an optional count in `micro`. They use `Motion.badge`.
- Daily claimable: badge plus `Motion.breathe` with a `buttonAlt` glow.
- Rebirth affordable: `gold` gradient, `inkText` label, `Motion.breathe` with a `gold` glow, and `Motion.shine` every 3.3 s. The switch is animated: `Motion.pop`, then the colour crossfades over 0.3 s.
- Shop: a permanent slow `Motion.shine` every 5 s (premium entry point). It never breathes, so it does not compete with Daily.

### 3.5 Pen chip and flock chip

- Chip: e1, radius pill, icon 28 left (pen fence; flock bird), text `label` 15-16, bar 6 px along the bottom inset (pen).
- Pen chip: the bar fill is a `buttonAlt` gradient. When full, the fill and chip go `bad`, the existing colour pulse stays, and the icon shakes (`Motion.shake`, amplitude 4) once every 4 s. Gaining a slot: punch plus float text "+1".
- Flock chip:
  - Idle: dark face, gold icon, `flock` text "Golden Flock in 9:47".
  - Warning (the last 10 s; `HudModel` mode "Warning"): `bad` to `gold` gradient alternating at 2 Hz (replacing the sine scale pulse), plus `Motion.shake` amplitude 3 every 1 s, plus a tick sound each second.
  - Active: `flock` gradient, `inkText`, shine every 2 s, plus a draining bar (6 px, white at 0.3 transparency) showing the time left.
- On the switch to Active: `Motion.pop` plus 20 gold confetti from the chip.

### 3.6 Paint indicator (the world billboard; the HUD paint meter is removed)

Changed 11 Dec 2026, after the play-test: the HUD paint meter is removed (`Hud.PAINT_METER = false` keeps the old `PaintMeter` instance hidden and nothing draws to it). The billboard above the creature's head is the one paint indicator. Do not restore the HUD bar or add a second meter.

- The billboard is built by `BlasterController` (`ensureMeter`/`refreshMeter`). It follows the creature and shows its fill as the creature is hit. It hides once the creature is tamed, revealed or fleeing, so no bar lingers.
- The creature also shows its fill in the world (section 6.1: highlight, outline, drips).
- Look to keep: a name row (creature name `heading` white), a rarity chip to its left (pill, rarity gradient, tier word `label` in `Theme.rarityText`), and below them a bar of 18 px, radius pill, track `sunk`, ink `thick` stroke, split into `hitsToTame` segments by 2 px ink dividers (Common 1, Uncommon 2, Rare 3, Epic 4, Legendary 6, Mythic/Secret 8), filled with the rarity gradient.
- Each confirmed hit: the newly filled segment flashes white (0.08 s, then 0.12 s back) and the bar punches (0.06). At 100 percent the bar flashes white and stays until the cinematic takes over.
- Appear and hide follow the existing `HudModel.stepMeter` timing (hide after 0.6 s without an aim target).

### 3.7 HUD during cinematics, panels and banners

- `Hud.setHidden(hidden: boolean, instant: boolean?)`, NEW: fades every HUD block (CanvasGroup per block, or per-element transparency) over 0.2 s, and side buttons slide out to the left by 24 px.
- Cinematics (Mythic, Secret, Reveal) call it (Builder C); panels do not.
- Coming back: blocks return staggered 40 ms in this order: coins, goal, chips, side buttons top to bottom.

---

## 4. Panels redesign (Builder B: Panels/*, PanelModels)

### 4.1 Shared panel frame (`Panels/init.luau`, `Panels/Kit.luau`)

ScreenGui: the backdrop and window move to their own ScreenGui `SplatPanels`. It has `IgnoreGuiInset = true` (fixes QA test 2 issue 12, the undimmed top strip), `DisplayOrder = 20`, and a root UIScale from `Layout`. The window is still positioned inside the safe area using `Layout.margins` with the real insets.

Window sizes (design px):

| Device | Width | Height |
| --- | --- | --- |
| Phone portrait | viewW - margins - 8 | min(640, viewH - margins - 24) |
| Phone landscape | min(620, viewW - margins - 2*sideW - 24) | viewH - margins - 8 |
| Tablet | 620 | min(600, viewH - margins - 40) |
| Desktop | 640 | min(540, viewH - margins - 40) |

`Layout.panelContentHeight` must change to match (Builder A owns Layout: B sends A the final numbers on day 1; until then A implements this table).

Anatomy:
- Window: CanvasGroup, e3, radius xl, `heavy` ink stroke, face `surface` gradient.
- Header band: height `minTouch + 18`, accent gradient per panel (Index `button`, Daily `buttonAlt`, Shop `pink`, Rebirth `gold`, Settings `neutral`). The corners are rounded on top only: the header Frame has radius xl, and a square filler Frame covers its bottom half. The header also carries the `panel_header_pattern` image tiled at 0.88 transparency, plus gloss.
- Title: 40 px icon plus `title` text, left at x 18. The text is white with a `normal` stroke; on the gold header it is `inkText` with no stroke.
- Close button: 52 px (at least `minTouch`), radius 16, `bad` gradient, e2, X built from two Frames. It sits over the window's top-right corner: centre at (W - 14, 14) relative to the window, so it overhangs by 12 px. `Layout.panelBands` must still keep the title clear of it, and `Layout.inside` must hold for the overhang (A adds the 12 px to the check). It uses `Motion.press`. A backdrop tap still closes the panel.
- Tabs (Index and Shop): a row under the header, height `minTouch`, as segmented pills inside a `sunk` track (radius pill, 4 px inner padding).
  - Active tab: white face, `inkText`, e1. Inactive: transparent, `muted` text.
  - On switch, the active face slides to the new tab (0.2 s `decel`, a single moving Frame, not a re-colour). The content fades out (0.08 s), re-renders, and staggers in.
- Content: a ScrollingFrame with ScrollBarThickness 5, ScrollBarImageColor3 `faint`, and `ScrollingDirection` Y.
  - `fadeEdge` masks (16 px Frames at the top and bottom of the scroll area, `panel` colour gradient to transparent) show while there is more content in that direction, checked on `CanvasPosition` change.
  - Inner padding 14; list padding 10.
- Open and close use `Motion.open` / `Motion.close` (section 2.3). Opening while another panel is open crossfades the content and header colour (0.18 s) without re-scaling.
- `api.firstRender: boolean` is NEW. It is true for the render right after open or a tab switch. Panels run stagger and entrance pops only when it is true.
- `Kit` becomes the shared builder on top of `UiKit`: `Kit.card` (e1, large radius, card gradient, gloss), `Kit.action` (now `Ui.button` with a variant; a disabled tap calls `Motion.shake` and plays `denied`), `Kit.bar` (`Ui.progress`), `Kit.section(title, right?)` (a heading row with an optional right-aligned chip).

### 4.2 Index

- Tabs: Puffmeadow, Sugar Shelf, Glassreach, Thunderhead, Rares (Mythic and Secret). Tabs for locked islands still show; their cells are all undiscovered.
- Set progress card at the top of each tab: e1, height 88.
  - Left: island name `heading` plus "3 / 4 found" `body` `muted`.
  - Below: a 14 px progress bar with an island-palette gradient (palette[1] to palette[2] from `Config.Islands`) and stripes while incomplete.
  - Right: a reward pill "+10% income" (`good`), and the claim button:
    - locked: shape lock plus "Find all 4" in `faint`;
    - claimable: `gold` button, breathe, shine;
    - claimed: a `good` chip with a check icon.
- Grid: `UIGridLayout` with cells of 104 x 124 (phone 92 x 112), padding 10, centred. Cell anatomy:
  - Base: `rarity_frame_9s` ImageLabel, SliceCenter 32,32,96,96, tinted by the rarity gradient through a UIGradient (Mythic: `rarity_frame_mythic` with `mythicSpin`; Secret: `rarity_frame_secret` with `auroraSweep`).
  - Inside: a `sunk` fill with a `cell_bg_radial` tinted with the rarity glow at 0.55 transparency behind the icon.
  - Icon 84 (phone 74), centred 6 px above the middle.
  - Name strip: bottom 24 px, ink at 0.25 transparency, `label` text.
  - Count chip "x3": top-right, `micro`, `sunk` pill.
  - Rarity pip: a 10 px dot top-left in the rarity colour.
  - Undiscovered: a `sunkDeep` cell, a plain 2 px `faint` frame (no rarity tint), the silhouette icon at 0.2 transparency, and "???".
  - Newly found since the last open: a "NEW" pill (`bad` gradient, `micro`) at the top-left that pops on open. The client keeps the last-seen set in memory per session.
- Entrance: cells stagger at 40 ms; Legendary and above also get `Motion.shine` once.
- Tapping a found cell opens a detail popover (`Motion.pop` from the cell, 280 x 220): big icon 140, tier word in the rarity gradient, income per second, times tamed. A tap anywhere closes it. (Optional for v1; build it only once everything else in 4.x passes.)
- Claim celebration: the button turns into the claimed chip with `Motion.pop`; 30 confetti (island palette) burst from the card; float text "+10% income"; the `IndexRewardClaimed` toast.

### 4.3 Shop

- Tabs: Passes (kind Pass) and Boosts (kind Product).
- Card grid: 2 columns on tablet, desktop and phone landscape; 1 column on phone portrait. Cards are 100 percent x 140 (1 column) or 48 percent x 196 (2 columns). Card anatomy:
  - Illustration tile: 104 px square on the left (2-col: top, centred), `sunk` with a `glow_soft` behind it, holding the product art (`Assets.shop[productId]`; fallback is the matching atlas icon at 64 px).
  - Name `title` (24-28) and a blurb in `body` `muted`, 2 lines max.
  - Price button: `good` gradient, a Robux icon (atlas) plus the price `heading`, e2, width 140 x minTouch.
  - Passes are premium: the card border becomes a `gold` gradient stroke (a UIGradient on the UIStroke), plus `Motion.shine(card, { period = 3.3 })`.
- Best-value badge: a ribbon (`badge_ribbon` image, 128 x 40, `bad` to Mythic pink gradient) at the card's top-right, rotated 10 deg, overhanging by 10 px, with "BEST VALUE" in `label` white. It pops on first render (0.25 s delay) and wobbles every 3 s. Which product gets it: `PanelModels.SHOP_BEST_VALUE = "VIP"` (a presentation choice, not tuning; Cameron can change it). "MOST POPULAR" on "DoubleCoins" uses the same ribbon in `button`.
- States:
  - Owned: the price button becomes a `good` chip with a check icon plus "Owned", the card desaturates (a GroupTransparency 0.15 overlay of `panel`), and there is no shine.
  - Coming soon (robloxId 0): the price button is `disabled`, "Coming soon", with the price as a `faint` caption above it; no shine, no badge animation.
- Purchase success (`PromptPurchaseFinished` true): the card pops, 40 gold confetti, a `gold` flash at 0.25, and the "Owned" chip stamps in (scale 2 to 1, 0.18 s `backIn`, then spring `wobble`).

### 4.4 Daily

- Track: 7 tiles on a path. Landscape, tablet and desktop: one row (days 1 to 6 at 76 x 100, day 7 at 100 x 124). Phone portrait: 4 + 3 rows as today, day 7 bigger.
- A dotted path (4 px `sunk` dots, 10 px apart) links the tiles behind them; the claimed part of the path is filled `good`.
- Tile anatomy: e1, radius large; "Day N" `label` on top; reward icon 44 (coin stack, luck clover, pod); amount `heading` underneath ("250").
- States:
  - claimed: `good` tint at 0.4 over the tile, a big check icon on top, everything at 0.35 transparency;
  - today: `gold` gradient face, lifted y -6 with its shadow at 8, `Motion.breathe` with a gold glow, and `rays` behind it at 0.75 transparency;
  - future: `sunk` face, `faint` text.
  - Day 7 always has a `gold` border and the chest image (`chest_daily`).
- Claim button: 300 x 64, `gold` gradient, `inkText` `heading` "Claim day 3", breathe. When nothing is claimable, a `disabled` button with the countdown "Next gift in 12:34:56" (updated every second, `Format.clock`).
- Claim celebration (about 1.6 s; input is ignored on the tile while it plays):
  1. 0.00: the tile pops (1 to 1.25 to 1, `back`), rays at full (0.35), and the `bannerRare` sting at 0.6.
  2. 0.15: the reward icon lifts out of the tile (y -30, 0.2 s `decel`).
  3. 0.35: coins: `Motion.flyTo(tile centre, coins pill, "coin", 12)`; luck boost: flyTo with "luck" to the boost chip if one exists, else the goal card; pod: `Motion.pop` of the pod icon plus the Eggs flow (existing).
  4. 0.40: 36 confetti (gold, `good`, white).
  5. 0.55: a check stamp slams onto the tile (scale 2.2 to 1, 0.18 s `backIn`), then a 4 px shake and the spring `wobble`.
  6. 0.80: the path segment fills to the next tile (0.4 s `decel`); the button becomes the countdown.
  7. The toast goes through `Toasts` (existing key). The QA truncation issue is fixed by Builder C's two-line rows.

### 4.5 Rebirth

- Before and after hero (height `rr.card`, at least 120 in the full tier):
  - two cards side by side, "Now" (`surface`, white `x1.5` in `hero` size scaled to fit) and "After" (`gold` gradient, `inkText` `x2`);
  - between them an arrow icon (atlas, 40 px, white) that nudges right 6 px and back every 1.2 s (`sine`);
  - the After card has rays behind it at 0.8 and shines every 3 s.
- Keep / lose lists: two short columns. "You keep": check icons in `good`, "Creatures", "Index", "Rebirth bonus". "Resets": icons in `bad`, "Coins", "Upgrades", "Pen space". `body` text. (Strings from Copy, added by A.)
- Cost row: coin icon plus cost `heading`, coloured `good` or `bad`. Progress bar 16 px with `gold` gradient and stripes until affordable.
- Confirm: a big 320 x 68 button.
  - Disabled (grey `disabled`, label "Need 2.4M more"): a tap shakes it.
  - Affordable (`gold`, breathe): "Hold to rebirth". A press-and-hold of 1.2 s fills a white overlay left to right (Size X 0 to 1, Linear), with a rising tick sound every 0.2 s. Releasing early drains it in 0.2 s. Completion fires the remote.
  - This replaces "tap again to confirm" (fixes QA test 2 issue 13). The panel closes and the rebirth celebration plays (section 5.3).
- Uses `Layout.rebirthRows` tiers. In the tight tier, the keep/lose lists collapse to one line: "Keeps creatures and Index. Resets coins and upgrades."

### 4.6 Settings

- Rows: e1 cards, height max(64, minTouch + 8). Each row has an icon (28 px) on the left, the label `bodyL`, and a toggle on the right.
- Toggle: track 64 x 34, pill. On: `good` gradient; off: `sunk` with an ink stroke `thin`. Knob: 28 px white circle, e1, slides 0.16 s `decel` (x 3 to 33), and squashes UIScale X 1.2 for 0.08 s mid-move. The track colour crossfades over 0.16 s. The whole row is the hit area.
- Rows: Low effects, Reduce motion (hidden until the contract lands), Music, Sound effects, Skip reveals.
- Footer: build version in `micro` `faint`, centred.

### 4.7 Other panels (Eggs, Offline, Unlock)

The same frame and Kit. Eggs and Offline use `Kit.card` plus `Ui.button` variants. Offline's coin amount uses `Motion.countTo` from 0 on open, plus a flyTo of 12 coins on collect. Unlock (island) uses the island palette for the header gradient (palette[1] to palette[2]).

---

## 5. Celebrations and cinematics (Builder C)

Shared screen layers (one ScreenGui `SplatFx`, `IgnoreGuiInset = true`, DisplayOrder 40, above panels and the cinematic card):
- `Flash`: a full-screen Frame.
- `Vignette`: the `vignette` image, full screen, ImageColor3 per use.
- `Letterbox`: top and bottom `scrim` bars, height 9 percent of the screen each, off-screen when unused.
- `EdgeGlow`: the `vignette` image tinted with a colour at the given transparency (screen-edge colour glow).
- `Motion.init`'s `fxLayer` lives here too. Builder A creates `SplatFx` in `UI.client.luau` and passes it to Motion, Cinematics, Banners and Toasts.

### 5.1 Tame pop: Common to Legendary (each tier escalates)

The tier card is the same component for every tier. A CanvasGroup, e3, radius xl, with a rarity-gradient UIStroke `heavy`, face `surface` at 0.05 transparency (not 0.18), and contents:
- icon 120 (Rare and up), with rays behind it for Epic and up;
- tier word in `textRarity`, `heading` (Common to Rare) or `title` (Epic, Legendary);
- name `title`;
- finish line, odds, meta (existing rows).

| Tier | Card | Screen | World (Builder D, triggered from `Effects.pop` / the TameResult) | Coins | Sound |
| --- | --- | --- | --- | --- | --- |
| Common | slides down from top 30 percent: y -40 to 0, 0.24 s `back`; 1.0 s hold; exits 0.18 s `exit` | none | splat burst 16 droplets in the paint colour + 4 sparkles | flyTo 5 | tameCommon |
| Uncommon | as Common, plus 8 confetti from the card (`good`, white) | none | burst 20 + 1 ground shockwave ring (`vfx_ring`, 0.5 s, scale 2 to 8 studs) | flyTo 6 | as now |
| Rare | as Uncommon, plus a card shine pass at 0.3 s, icon pop, 12 confetti (`Rare` stops) | edge glow `Rare` glow at 0.7 transparency, 0.5 s in/out | burst 28 + ring + a rising sparkle column (12 sparkles over 0.8 s) | flyTo 8 | as now |
| Epic (Flash) | the card scales 0.6 to 1 `back` 0.3 s with rays at 0.5; tier word pops 0.1 s later | timeline FOV punch (existing) + flash `Epic` glow at peak 0.5 (Timeline already multiplies by 0.7) + edge glow 0.8 s + vignette 0.6 | burst 40 + 2 rings 0.12 s apart + 20 sparkles | flyTo 10 | as now |
| Legendary (Reveal) | the card enters at `cardStart`: scale 0.6 to 1 `back`, rays full, tier word slam (scale 2 to 1, 0.18 s `backIn`, 4 px shake), shine every 1.5 s while held, 40 confetti (gold, white, `Legendary` top) | HUD hidden; letterbox in 0.3 s `decel`; vignette 0.5; timeline slow-mo; flash gold | burst 60 + 3 rings + gold sparkle shower 1.2 s; the aura flares (rate x3 for 1 s) | flyTo 16 | as now |

Server banners for Legendary are unchanged (`Banners`, restyled in 5.4).

### 5.2 Mythic and Secret reveals, shot by shot

Timings come from `CinematicTimeline` (Mythic total 7.0 s; Secret 9.0 s). The phase names are the existing ones. Builder C adds the new tracks to the Timeline as data (vignette, letterbox, edgeGlow, titleSlam, rays, raysTransparency, timeScale) so they stay Lune-tested.

Before shot 1 (t = 0): `Panels.close()` (instant, no animation) and `Hud.setHidden(true)`. Toasts are paused (queued, not shown). The blaster is locked (existing). The camera collision fix (QA test 2 issue 6) applies to every Orbit frame:
- raycast from the look point to the wanted camera position, excluding characters, creatures, `BlasterEffects` and transparent parts;
- on a hit, the camera goes to the hit point minus 1.5 studs along the ray, and never closer than 4 studs. If even that is blocked, keep yaw 0 and raise the height by 4 studs.

Mythic (Halo Ram):

| Shot | t (s) | Camera | Screen | Particles and world | Audio |
| --- | --- | --- | --- | --- | --- |
| 1 Freeze | 0.0 to 1.0 | blends in over 0.4 s to a 3/4 front framing; dolly 1.0 to 0.9; FOV -4 | letterbox in (0.3 s `decel`); vignette 0 to 0.55 black; Lighting ColorCorrection saturation -0.35 (restored at the flash); silhouette icon centre with a 3 px tremble | creature time scale 0.2 (section 6.6); 24 paint droplets converge on the creature (screen-space sprites, radius 300 to 0 px, 1.0 s `exit`) | low rumble, rising |
| 2 Fake-out | 1.0 to 3.0 | dolly 0.9 to 0.7; FOV to -14; shake rising to 1.0 | the splat cycles Common, Rare, Epic (existing `colourPos`). At each colour change: flash at 0.15 in that colour (0.06 in, 0.12 out), the edge glow switches to that colour at 0.6, and a tick sound. The silhouette pulses (existing). | the creature's Highlight fill cycles the same colours at 0.5 | three ascending ticks |
| 3 Flash | 3.0 to 4.0 | kick FOV +6 at 3.0 to 3.25 then settle to -6; shake 1.0 to 0 | full flash white 0 to 1.0 in 0.06 s, held 0.06 s, then fading to the `Mythic` colour and out by 3.6 (the existing flash curve, white to tier). At 3.05: 28 `splat_ui` blobs burst from the centre (replacing the round Frames; random of 4 cells, size 40 to 90 px, rotation random, rarity colours). At 3.1: the tier word "MYTHIC" slams in (`hero` size, `textRarity` with `mythicSpin`, scale 2.4 to 1, 0.18 s `backIn`, then 6 px shake 0.2 s), sitting 22 percent from the top until the card arrives. The edge glow goes Mythic at 0.4 and the saturation returns. | world burst 60 + 3 rings + the Mythic aura flares x3 | stinger + boom |
| 4 Orbit | 4.0 to 6.6 | half orbit (existing), dolly to 0.55 | rays (2.6 times the creature's screen extent, Mythic glow at 0.55) centred on the creature's screen position (`WorldToViewportPoint` every frame), rotating 12 deg/s; sparkles twinkle around it (16 `sparkle_4pt`, random 0.3 to 0.6 s life). At 4.6 the card enters (scale 0.7 to 1 `back` 0.32 s), the tier word moves into the card's top row (tween 0.25 s `decel`), and the rows stagger at 60 ms. The odds row counts from 1 to 5,000 in 0.6 s (`Motion.countTo` with `Format.odds`). The card shines at 5.3. Confetti 50 (Mythic stops, white) at 4.7. | sparkle shower around the creature | choir pad |
| 5 Out | 6.6 to 7.0 | blends back (existing) | the card exits (scale 1 to 0.9 and fade 0.25 s); letterbox out; vignette out; `Hud.setHidden(false)` with the stagger; coin flyTo 20 from the creature's screen position to the coins pill; toasts resume | none | coin sweep |

Skip (existing rules) at any point jumps straight to shot 5's cleanup in 0.25 s.

Secret (Tempest Whale, Aurora Ray): as Mythic, with these differences:
- Shot 1 runs 0.0 to 1.0 with saturation -0.6 and a vignette of 0.7. The sky takeover pre-darkens: Sky brightness -0.05 from 0.5 s.
- Shot 2 runs 1.0 to 3.4 through 5 colours (Common to Mythic). From the 4th colour, the screen edge crackles: 2 `lightning_bolt_ui` sprites at random screen edges, 0.12 s each.
- Shot 3 at 3.4 is a double flash: white 1.0 (0.06 in, 0.06 hold), black 0.6 for 0.08 s, then a full aurora flash (an `auroraSweep` UIGradient on the flash frame) fading over 0.6 s. The tier word "SECRET" uses `auroraSweep`, with a glitch for 0.6 s: two copies offset +-3 px, tinted 0x3FE0D0 and 0xFF4FA3 at 0.5, jumping randomly every 0.05 s, then merging.
- Shot 4 runs 4.4 to 8.6. The sky takeover is at full strength (existing `Sky.set`), plus aurora ribbons in the sky (Builder D's SkyTakeover, triggered by the same Announcement). The card arrives at 5.4; the odds count 1 to 250,000 in 0.8 s; 70 confetti (aurora stops).
- The card border uses `auroraSweep`; the card face is 0x161233 at 0.05.

Reduced motion:
- no shake, no slow motion, no tremble;
- flashes capped at 0.35 (the white-black double flash becomes one 0.35 aurora flash);
- the tier word fades in instead of slamming; the rays do not rotate;
- the confetti count is 0. The letterbox and card stay.

Low effects: half the screen particles, 30 world particles, no rays.

### 5.3 Other celebrations

| Event | Trigger | Spec |
| --- | --- | --- |
| Coin burst | `Hud.coinBurst(count, fromFraction)` | Becomes a wrapper over `Motion.flyTo`, keeping its signature. The source is the screen point, or the tamed creature's screen position when the caller knows it. |
| Upgrade bought (stand) | Stands `buy` success | Board: `Motion.punch(0.18)` (existing) plus a level text "Lv 3" that stamps in (scale 1.8 to 1, `backIn` 0.16 s). The board shines once. World: Builder C adds a one-shot ParticleEmitter under the stand anchor (16 `sparkle_4pt` in the stand's accent colour, speed 4 to 8, upward cone 30 deg, 0.6 s) plus a `vfx_ring` ground ring. HUD: coins count down; the float text "-25" drifts. Can't afford: the board shakes (amplitude 6), its price text flashes `bad`, and `denied` plays. |
| Island unlocked | Notify / unlock result | A full-width ribbon banner (`banner_ribbon_9s`, island palette gradient palette[1] to palette[2], height 96) at 28 percent from the top. It drops in from y -120 (0.4 s `back`); the island name in `title` white; "New island unlocked" in `body` above; the island icon pops at 0.15 s. Rays behind the name at 0.6; 50 confetti in the island palette; edge glow palette[1] at 0.6 for 1 s. Hold 2.6 s, then slide up 0.25 s `exit`. Plays the unlock sting. HUD stays. |
| Rebirth | Rebirth success (panel closes first) | 0.0: white flash 0.8 (cap 0.35 in reduced), vignette gold 0.5, HUD hidden. 0.2: centre stack, "REBIRTH" `hero` in the `gold` gradient slams in; below it, "x1.5" then a 0.4 s crossfade to "x2" (`countTo` with `Format.value` from old to new), rays gold behind. 0.5: 60 confetti gold and white, from both lower corners upwards. 1.6: the stack shrinks into the coins pill area (0.3 s `exit`); the HUD returns with the stagger; the coin counter rolls down to the new balance over 0.6 s. Toast after. Total 2.2 s, not skippable (short). |
| Golden Flock start | `FlockStarted` | The banner (5.4) uses the `flock` gradient plus a shine every 1.2 s. Edge glow gold at 0.45, pulsing 0.45 to 0.7 at 1 Hz for 3 s, then off. The chip goes Active (3.5). A one-off 30 gold confetti from the chip. World (D): flock sparkle and sky tint (6.2). Warning at T-10 s: the chip's warning mode plus the `FlockWarning` toast. |
| Golden Flock end | `FlockEnded` | Toast "You tagged 3 golden creatures" (Copy key exists or A adds). The chip punches and goes idle. Edge glow off. |
| Daily claim | section 4.4 | as specified there |
| Index set claimed | section 4.2 | as specified there |
| First tame (onboarding) | `isFirst` | The Common card gets the Rare-tier extras (shine, 12 confetti), and flyTo 18 (existing count). The goal card pulse follows at +0.6 s. |

### 5.4 Toasts and banners (restyle)

Toasts (`Toasts`, `ToastQueue`):
- Row height 52, 2 lines allowed (wrap; MinTextSize 12). This fixes the QA truncation.
- Each row is a CanvasGroup, e1, radius pill, tone gradient:
  - good: 0x3FC45A to 0x248A3D
  - bad: 0xE0485A to 0xA82536
  - info: 0x5A52B0 to 0x3E3787
  - warn: 0xF0A020 to 0xC07400
- Icon slot 40 (creature icon, or the atlas icon per tone: check, cross, info, warning), white text `bodyL`.
- The count "x3" sits in a `sunk` pill on the right; on increment, the pill uses `Motion.badge`.
- In and out use the notification slide. Up to 3 rows (`Layout.toastRows`).

Banners (`Banners`):
- Width min(560, viewW - 32), height 80, radius large, e3. The face is the colour's gradient, from the `Theme.grad` / rarity table by announcement kind.
- Icon 64 overhanging the left edge by 12, with a glow behind it. Text `heading` white, 2 lines.
- In: from the bottom margin + 40 to its rest position, 0.36 s `back`, plus a pop of the icon at 0.1 s. Out: 0.22 s `exit`.
- Rare tames from other players: the tier word in the rarity gradient, plus a shine at 0.3 s. Secret banners use `auroraSweep`.

Stands (`Stands`, `StandBoard`): billboards keep their maths. The board face gets the `surface` gradient, an e1 shadow, gloss, and a coin icon image. The "affordable" state is a `good` price with a slow breathe (UIScale 1 to 1.04); the "goal stand" state is a `gold` stroke with a bouncing arrow above it (atlas arrow-down, 0.6 s `sine` bob, 8 px).

Interact, Guide, Offers: prompts and the guide arrow use atlas icons and the `gold` accent. The Guide's path arrow bobs (0.6 s `sine`). Offers cards use the Shop card style, plus a pop entrance and a 20 s countdown bar.

---

## 6. World VFX (Builder D: src/Client/Blaster/* and the new src/Client/Ambient/*)

All world FX are client-side and cosmetic, pooled, and respect `lowEffects` and the budgets in 6.4. Image ids live in `src/Client/Blaster/FxAssets.luau` and `src/Client/Ambient/AmbientAssets.luau` (D owns both). An id of 0 means fall back to the current simple look.

### 6.1 Blaster

- Muzzle flash, on every local shot and every `ShotFx` (at the muzzle position from `muzzlePosition()`):
  - 1 `vfx_muzzle_star` particle: Size 1.8 to 0 over 0.08 s, LightEmission 1, Color = paint colour lerped 30 percent to white, Rotation random, ZOffset 1;
  - 5 droplets (`vfx_paint_droplet`): speed 10 to 16, SpreadAngle 25, Acceleration (0, -30, 0), life 0.2 to 0.3, Size 0.35 to 0;
  - desktop and tablet only: a PointLight (Brightness 2, Range 7, paint colour) for 0.06 s, from a pool of 2.
  - If the character has a blaster Tool handle: it kicks back (Grip rotation -6 deg, then back over 0.1 s, spring `press`).
- Projectile: keep hit-scan timing (260 studs/s).
  - The ball becomes a 0.55-stud Neon core (paint colour) with a Trail between two attachments at +-0.22 studs: Lifetime 0.12, WidthScale 1 to 0, Transparency 0.15 to 1, Texture `vfx_paint_streak`, LightEmission 0.4, FaceCamera true.
  - The core wobbles laterally 0.12 studs at 18 Hz so it reads as liquid.
  - Pool 40 (existing cap).
- Splat on hit:
  - Impact: 1 `vfx_splat_burst` flipbook particle (FlipbookLayout Grid4x4, FlipbookFramerate 60, OneShot, size 2.2 studs, paint colour) plus 10 droplets (speed 8 to 18, gravity -40) plus the existing puff.
  - Sticker on the creature: a stuck paint splat at the hit point. This is a 0.05-stud-thick Part (Transparency 1, CanCollide/Query/Touch false, Massless) welded to the hit part, oriented to the ray normal, carrying a Decal on its Front face with one of the 4 `vfx_splat_decal_*` images (random), in the paint colour.
    - Size 0.8 to 1.6 studs, scaled by 1 + 0.25 x creature scale.
    - It appears with a size pop: 0.4 to 1.15 to 1 over 0.12 s.
    - At most 6 per creature, the oldest recycled. They fade (Decal Transparency 0 to 1 over 0.6 s) 2.5 s after the last hit, and are cleared when the creature is tamed or flees.
  - Ground sticker: when a shot hits terrain or world parts (not a creature), a flat sticker (Size 1.4 to 2.4) is laid on the surface along the normal. It lasts 6 s, then fades over 1 s.
  - Global sticker cap: phone 30, tablet 50, desktop 80, lowEffects 12. Pooled.
- Paint fill read on the creature (replaces the plain Highlight ramp):
  - Highlight FillColor = paint colour; FillTransparency = 1 - 0.6 x paint.
  - From paint 0.5, the outline appears: OutlineColor white, OutlineTransparency goes 1 to 0.2 across paint 0.5 to 1.
  - Each confirmed hit: FillTransparency dips by 0.25 for 0.08 s (a white hit flash: FillColor lerps 50 percent to white for that frame window).
  - From paint 0.6: a drip emitter on the creature's primary part (`vfx_paint_droplet`, Rate 4 x paint, Acceleration (0, -35, 0), life 0.6, size 0.3 to 0.1).
  - Hit wobble: if the model has a root Motor6D (the `CreatureFx` joint lookup), offset its C0 by 0.2 studs along the shot direction and spring back (`wobble`). Never move the server-owned pivot.
  - Keep the billboard paint meter (`ensureMeter`, `refreshMeter`) as the paint indicator; the HUD meter is removed (3.6, changed 11 Dec).
- Tame bubble (server `TameBubble` part):
  - Client look: set the local Material to Glass, Transparency 0.5, Color = paint colour lerped 40 percent to white. Add a Highlight (outline only, white, 0.3) and a `vfx_bubble_swirl` particle (Rate 3, LockedToPart, size 1.2 x bubble, RotSpeed 90, transparency 0.6 to 1).
  - Rim sparkle: `sparkle_4pt`, Rate 20 (lowEffects 8).
  - Spawn pop: the local Size goes 0.2 to 1.15 to 1 of the server size over 0.25 s. Then it wobbles at 2 Hz (+-6 percent), alternating X and Y.
  - Launch (the server starts moving it): a Trail on the bubble (Lifetime 0.4, white to paint colour, width 1.2 to 0) plus a rising sparkle stream (Rate 30) plus the `bubbleLaunch` sfx (existing).
  - Arrival in the pen (the bubble is removed near the pen): a pop burst of 20 droplets and 8 sparkles, a `vfx_ring` on the pen floor, and a chime.
- Flee puff (`Fleeing` true):
  - 12 `vfx_smoke_puff` particles (0xF4F1FF, Size 1.2 to 2.4, life 0.4 to 0.6, speed 4 to 8, drag 4);
  - 3 `vfx_sweat_drop` above the head (speed 6 up and out, gravity -25, life 0.5);
  - a speed-lines Beam (`vfx_speed_lines`, 0.3 s) trailing behind the flee direction.
  - At most once per creature per 3 s (the existing cooldown).

### 6.2 Rare auras, trails, Golden Flock, sky

Auras use `Config.Rarities.aura`. They are built in `CreatureFx` inside the existing budget (at most 6 active auras, nearest first, live particles per FxTier Legendary 60, Mythic 200, Secret 200).

| Aura | Spec |
| --- | --- |
| Ring (Epic) | `RingPulse`: replace the ring part with a ground `vfx_ring` ImageLabel on a SurfaceGui under the creature (or a flat Part with a Decal), Epic glow colour. Every 1.6 s: scale 1 to 1.7, transparency 0.3 to 1, `exit` 1.0 s. Two rings offset 0.8 s. |
| Haze (Legendary) | `glow_soft` particles: Rate 12, Size 1.5 to 3.0, LightEmission 0.6, transparency 0.5 to 1, Legendary glow, speed 0.5, life 1.6 to 2.4. Gold Trail (existing, lifetime 0.7). Plus 4 orbiting sparkles (`sparkle_4pt`, 0.6 studs, orbit radius = extent x 0.6, 0.5 rev/s). |
| Full (Mythic) | As Haze in Mythic colours, plus rising sparkle motes (Rate 10, speed 2 to 3 up, life 1.5), plus a Highlight rim (outline Mythic glow, OutlineTransparency 0.25, Fill 1), plus a PointLight (1.5, range 14), plus a double ground ring. |
| Weather (Secret) | As Full in aurora stops, plus 2 aurora Beams (`vfx_aurora_ribbon`, TextureSpeed 0.3, width 3 x extent, CurveSize 4) circling the body, plus a slow motes cloud (Rate 6, size 0.2 to 0.5, LightEmission 1). |

- Golden Flock (`FlockFx`; QA test 2 issue 2: "it isn't golden"):
  - every flock creature gets a Highlight with FillColor 0xFFD54A, FillTransparency 0.45, OutlineColor 0xFFF3B0, OutlineTransparency 0;
  - a gold Trail (0xFFF3B0 to 0xFFB31A, width 1.2 to 0, lifetime 0.5, LightEmission 0.8);
  - a coin-glint emitter (`sparkle_4pt` gold, Rate 8, life 0.6, size 0.6 to 0);
  - a PointLight (1.2, range 10, gold) on desktop and tablet.
  - Flock sky tint for its whole duration: ColorCorrection `SplatFlockTint` TintColor 0xFFF1D0, Brightness +0.03, Saturation +0.12, eased in and out over 1.2 s (`sine`).
  - Gold air motes around the camera: an Ambient-style emitter box 40x20x40 studs, Rate 10 (lowEffects 4), `glow_soft` gold tiny, life 3. They belong to FlockFx, not Ambient, so the owner stays D.
  - A Secret sky takeover overrides the flock tint while it runs.
- Sky takeover (`SkyTakeover`, Secret):
  - the existing Atmosphere and ColorCorrection sequence stays;
  - add 3 aurora ribbons: Beams between attachments on anchored invisible parts 500 to 700 studs up, spanning 1,200 studs, `vfx_aurora_ribbon`, palette stops, TextureSpeed 0.15, Transparency 0.2 to 0.6;
  - the pillar Beam gets a rising sparkle emitter (Rate 20, speed 30 up).
  - Fades with the rest.

### 6.3 Ambient island particles (NEW: `src/Client/Ambient`)

Files (all D):
- `Ambient.client.luau`: the entry script (one per role folder, same pattern as `Blaster.client.luau`).
- `AmbientController.luau`: runtime.
- `AmbientModel.luau`: pure, Lune-tested. Which island the camera is in, the rates per device and lowEffects, crossfade weights, and the lightning schedule.
- `AmbientAssets.luau`: image ids.
- Test: `tests/creatures_ambient.spec.luau` (named for the owning role).

Runtime:
- One invisible anchored Part `AmbientBox` (60 x 30 x 48 studs, depth along the camera's flat heading) follows the camera every 0.1 s, 12 studs up and centred 30 studs ahead along the heading, so its nearest face is 6 studs from the camera and no particle spawns on the lens (`AmbientModel.spawnCentre`). Its emitters use `Shape = Box` and `ShapeStyle = Volume`.
- Island detection: the camera is inside the expanded bounding box (+40 studs) of `Workspace.Islands.<Id>`, checked every 0.5 s. Outside every island means Home.
- Changing island crossfades the rates: the old emitters go to 0 and the new ones to target over 2.0 s.

| Island | Emitters | Rates phone / tablet / desktop (lowEffects x0.4) |
| --- | --- | --- |
| Home | pollen: `glow_soft` 0xFFF3B0, size 0.15 to 0.3, life 5 to 8, speed 0.3, LightEmission 0.5 | 4 / 6 / 8 |
| Meadow | petals: `amb_petal`, colours 0xFFC09A, 0xFFE9A0, 0xFFFFFF (ColorSequence picks per particle via 3 emitters or a stepped sequence), size 0.35 to 0.6, life 6 to 9, speed 1 to 2, Acceleration (0.6, -0.5, 0.3), Rotation 0 to 360, RotSpeed -90 to 90, plus Meadow pollen as Home | petals 6 / 10 / 14; pollen 4 / 6 / 8 |
| Candy | sprinkles: `amb_sprinkle`, colours 0xFF8FC7, 0x8FF0D0, 0xFFF1A8, 0x9AD8FF, size 0.25 to 0.4, life 4 to 6, Acceleration (0, -3, 0), RotSpeed -180 to 180; twinkles: `sparkle_4pt` white, size 0.3 to 0, life 0.6, LightEmission 1 | sprinkles 10 / 16 / 22; twinkles 2 / 3 / 4 |
| Crystal | snow: `amb_snowflake` 0x8FBFF5 (cool blue, so it shows on Crystal's pale floor), LightEmission 0, size 0.25 to 0.5, life 6 to 9, speed 1.5, Acceleration (0.3, -1.2, 0), RotSpeed -45 to 45; ice glints: `sparkle_4pt` 0xC9B6FF, LightEmission 1, size 0.5 to 0, life 0.5 | snow 14 / 22 / 30; glints 2 / 3 / 4 |
| Storm | rain: `amb_rain_streak` 0x9CB6D0, Transparency 0.1, size 0.35, colour 0xE1EBFA, LightEmission 0.3 (Orientation VelocityParallel, Squash -3: measured in Studio on 11 Dec, +3 drew flat horizontal hairlines and -3 stretches the drop into a vertical streak), speed 60 to 70 down with a slight wind (Acceleration (4, 0, 0)), life 0.55; lightning (below) | rain 60 / 100 / 160 (lowEffects 25) |

Storm lightning:
- The interval is random 6 to 14 s while the camera is on Storm (`AmbientModel.nextStrike(rng)`).
- Strike: ColorCorrection `SplatLightning` Brightness 0 to +0.35 in 0.03 s, back to 0 by 0.09 s; a second flicker +0.2 at 0.14 s to 0.20 s.
- Desktop and tablet: a bolt Beam (`amb_lightning_bolt`, width 18, between two random sky points 300 to 450 studs from the camera, visible 0.15 s).
- Thunder (Sfx, existing system) 0.4 to 1.2 s later.
- Photosensitivity: never more than one strike per 4 s. In reduced motion the brightness is capped at +0.12, with no second flicker. lowEffects: no bolt.

### 6.4 Particle budgets per device (live particles, client total)

| Device | Total | Blaster (muzzle, splats, drips) | Creature auras | Ambient | Celebrations (world bursts) |
| --- | --- | --- | --- | --- | --- |
| Phone | 350 | 80 | 110 | 70 | 90 |
| Tablet | 600 | 130 | 200 | 120 | 150 |
| Desktop | 1000 | 200 | 360 | 200 | 240 |
| lowEffects | x0.4 of the device | | | | |

- Rates are set from `budget / average lifetime`, the existing CreatureFx approach.
- Device class comes from `Layout.classify` (pure; D may require `Client/UI/Layout` read-only, or copy the 3-line classify into `FxMath` to stay inside its folder; prefer the copy).
- Sticker parts count separately (caps in 6.1). Trails at most 12 active (phone 6).

### 6.5 Sounds for world FX

All world FX use the existing `Sfx` and `SoundLimit` patterns. New cue names for the art lead to source (Roblox-owned or licensed libraries only, per DECISIONS): `muzzlePop`, `splatHit` (already `paintHit`), `bubblePop`, `fleePuff`, `thunder`, `rainLoop` (Storm ambient, volume 0.25), `flockSparkle` (loop 0.2).

### 6.6 Slow motion hook (C to D interface, client-local)

During Freeze and SlowMo, Cinematics sets a client-local attribute `CineTimeScale` (number) on the tamed creature model, and clears it at the end. `CreatureFx` multiplies its animation clock and its particle `TimeScale` by it. No server involvement. Contract request: document `CineTimeScale` in `World.luau` as a client-local model attribute.

---

## 7. Work split, interfaces and assets

### 7.1 Builders and files (nobody touches another builder's files)

| Builder | Owns (writes) | New files | Tests (own) |
| --- | --- | --- | --- |
| A. UI foundation | `Theme`, `UiKit`, `Layout`, `Hud`, `HudModel`, `Format`, `Copy`, `CreatureIcon`, `Goals`, `UI.client.luau` | `Motion.luau`, `MotionCurves.luau`, `Assets.luau` (UI image ids) | `ui_layout`, `ui_hud`, `ui_format`, `ui_icons`, new `ui_motion.spec.luau`, new `ui_theme.spec.luau` |
| B. Panels | `Panels/*` (init, Kit, Index, Shop, Daily, Rebirth, Settings, Eggs, Offline, Unlock), `PanelModels` | none | `ui_panels` |
| C. Celebrations | `Cinematics`, `CinematicTimeline`, `CinematicStyle`, `CinematicQueue`, `Toasts`, `ToastQueue`, `Banners`, `AnnounceModel`, `NotifyPrep`, `Stands`, `StandBoard`, `StandInfo`, `Interact`, `Guide`, `Offers`, `Sky`, `Sounds` | none | `ui_cinematic`, `ui_notify`, `ui_standboard`, `ui_audio` |
| D. World VFX | `src/Client/Blaster/*` | `src/Client/Ambient/*`, `Blaster/FxAssets.luau` | `creatures_fx`, `creatures_sfx`, new `creatures_ambient.spec.luau` |

Frozen for this pass (request changes through A): `ClientState`, `StateStore`, `Deps`, `ClientEvents`, `BlasterLink`, `AnchorTrack`, `Anchoring`, `IslandPick`, `Music`, `MusicCurve`, `SoundLimit`, `Audio`, `DevChecks`.

Copy: A adds every new player-facing string in its first commit (the list is in 7.4), so B and C never edit `Copy.luau`. A string B or C finds missing later goes to A as a one-line request; until it lands, use the nearest existing key, not a literal.

Ordering:
1. A ships the foundation commit first: Theme tokens, MotionCurves plus tests, Motion with the full API (simple internals are fine at first, but every function must exist with its final signature and must not error), the UiKit builders below, `Assets.luau` with every key at id 0 and shape fallbacks, the Copy keys, the `SplatFx` ScreenGui plus `Motion.init` in `UI.client.luau`, and `Hud.setHidden`. Target: within the first half day.
2. B and C start at once against the signatures in this doc. Before A lands, they code against them with a local shim of the API: a no-op table with the same names, deleted when A merges.
3. D is independent of A (world FX), except `Assets` keys, which D does not use (D has `FxAssets`).

UiKit additions (A). Existing functions keep their signatures and behaviour so current callers never break.

```lua
Ui.surface(props: {
	Name: string?, Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?,
	radius: number?,              -- Theme.radius token value
	elevation: number?,           -- 0..3 (section 1.2)
	fill: string | number | nil,  -- Theme.grad key ("good"), rarity id prefixed "rarity:" ("rarity:Epic"), or a flat hex
	stroke: number?,              -- Theme.stroke value; 0 = none
	gloss: boolean?,              -- default true when elevation >= 1
	canvas: boolean?,             -- Face is a CanvasGroup (needed for GroupTransparency fades)
}, parent: Instance?): (Frame, GuiObject) -- returns holder, face
Ui.button(props) -- same props as today plus: variant: string? (Theme.grad key; overrides fill), icon: string? (Assets key),
                 -- iconSize: number?, elevation: number? (default 2), label: string? (alias of text). Wires Motion.press.
                 -- Returns the TextButton (the face); the holder is its Parent. Existing callers keep working.
Ui.icon(key: string, size: number, tint: number?, parent: Instance?): ImageLabel -- atlas or single image; shape fallback at id 0
Ui.gradient(parent: Instance, top: number, bottom: number, rotation: number?): UIGradient
Ui.gradientFor(parent: Instance, key: string): UIGradient       -- Theme.grad key or "rarity:<id>" (Mythic and Secret animate via Motion)
Ui.textGradient(label: TextLabel, key: string): UIGradient      -- "coin" or "rarity:<id>"
Ui.gloss(face: GuiObject, radius: number): Frame
Ui.shineLayer(face: GuiObject): Frame                           -- used by Motion.shine
Ui.chip(props: { text: string, icon: string?, variant: string?, width: number?, height: number? }, parent: Instance?): (Frame, TextLabel)
Ui.progress(parent: Instance, props: { ratio: number, variant: string?, height: number?, stripes: boolean?, segments: number? })
	: { frame: Frame, set: (ratio: number, animate: boolean?) -> (), flashSegment: (i: number) -> () }
Ui.badge(parent: GuiObject, count: number?): { frame: Frame, set: (count: number?) -> (), show: (on: boolean) -> () }
Ui.toggle(parent: Instance, props: { on: boolean, onChange: (boolean) -> () }): { frame: Frame, set: (on: boolean, animate: boolean?) -> () }
Ui.tabs(parent: Instance, labels: { string }, onSelect: (i: number) -> ()): { frame: Frame, select: (i: number, animate: boolean?) -> () }
Ui.closeButton(parent: Instance, onClick: () -> ()): TextButton -- the X built from Frames
Ui.coin(size: number, parent: Instance?): ImageLabel | Frame     -- the "coin" image, with the current shape fallback
Ui.text(props)  -- adds props.font: "display" | "bodyBold" | "body" | "heavy" (default "display") and props.type: Theme.type token
```

Theme additions (A): `Theme.colours` (new keys above), `Theme.grad`, `Theme.rarity`, `Theme.rarityText(id)`, `Theme.radius` (new keys), `Theme.stroke.heavy`, `Theme.elevation`, `Theme.fontFaces`, `Theme.type(token, form)`, `Theme.darken(hex, k)`. Pure, so Lune tests them.

Assets (A): `src/Client/UI/Assets.luau` maps keys to `{ id: string, rect: Vector2?, size: Vector2?, slice: Rect? }`. Atlas icons give `ImageRectOffset`/`Size`. Keys are the asset names below.

Contract requests to the orchestrator (A files them on day 1):
1. `settings.reducedMotion` in `PlayerData` / `toClientState` / `SetSetting` validation.
2. `CineTimeScale` documented as a client-local model attribute in `World.luau`.
3. `default.project.json` needs nothing: `src/Client` is already mapped, so `src/Client/Ambient` syncs as `StarterPlayerScripts.Client.Ambient`. The orchestrator should confirm `Ambient.client.luau` runs.

### 7.2 Interfaces between builders (summary)

- B and C use only `Motion.*`, `Ui.*`, `Theme.*`, `Assets`, `Layout.*` from A.
- C calls `Panels.close()` (B; existing) and `Hud.setHidden` (A; new) at the start of Reveal, Mythic and Secret.
- C sets `CineTimeScale` (6.6); D reads it.
- D's world bursts for tames stay triggered by `BlasterController.onTameResult` (D) using rank. C does not create world particles, except the stand sparkle (5.3), which lives in `Stands` (C's file).
- `Hud.coinBurst(count, fromFraction)` keeps its signature (C and B call it).

### 7.3 New image assets (art lead renders the PNGs; the orchestrator uploads them and fills the ids)

All PNG with an alpha channel, sRGB, no text baked in, no emojis. "White" means pure white shapes for runtime tinting. "Ink" is 0x1B1B2F. Put the UI ones in `assets/ui/` and the VFX ones in `assets/vfx/`.

UI (`assets/ui/`, keys in `Assets.luau`):

| # | File | Size (px) | Content | Used by |
| --- | --- | --- | --- | --- |
| 1 | `ui_icons_atlas.png` | 1024 x 1024 | 8 x 8 grid of 128 px cells. Each glyph is white with a 6 px ink outline, centred, with 10 px padding. Row 1: index (open book), daily (gift box), shop (bag), settings (cog), rebirth (two circular arrows), pen (fence), flock (bird with wings up), paint (paint drop). Row 2: blaster, lock, check, close cross, star 5-point, sparkle 4-point, arrow up, arrow right. Row 3: arrow down, clock, clover (luck), pod/egg, island, crown, lightning, robux (drawn to Roblox's official Robux icon guidance). Row 4: info "i" disc, warning triangle, minus, plus, coin outline, trophy, heart, music note. Rows 5 to 8 are spare. | all UI |
| 2 | `coin.png` | 128 x 128 | Full-colour gold coin: 0xFFC93C face, 0xFFE79A rim highlight, 0xC28A10 lower edge, a paint-splat emboss in the middle, 6 px ink outline | HUD, flyTo, prices |
| 3 | `coin_stack.png` | 256 x 256 | 3 stacked coins plus 2 loose, same style | Daily, Offline, Shop |
| 4 | `shadow_soft_9s.png` | 128 x 128 | Black rounded rect (radius 32) blurred 16 px; alpha 0.6 in the centre, 0 at the edges. 9-slice 48,48,80,80 | e3 surfaces |
| 5 | `glow_soft.png` | 256 x 256 | White radial Gaussian: alpha 1 in the centre to 0 at radius 128 | glows behind icons, cells; also world haze and pollen |
| 6 | `glow_ring.png` | 256 x 256 | White soft ring: radius 100, thickness 24, Gaussian edges | breathe ring |
| 7 | `rays_12.png` | 512 x 512 | 12 white rays from the centre, alternating, each 15 deg wide at the rim with soft edges, fading to 0 alpha at the rim; a transparent hole of radius 40 in the centre | reveals, daily, rebirth |
| 8 | `vignette.png` | 512 x 512 | Black, alpha 0 inside an ellipse at 55 percent radius, rising smoothly to 0.9 at the corners | vignette and edge glow (tinted) |
| 9 | `rarity_frame_9s.png` | 128 x 128 | White rounded square frame: radius 22, border 10, a 3 px lighter bevel along the top inner edge (alpha 1), a centre that is fully transparent. 9-slice 32,32,96,96 | Index cells, rarity chips |
| 10 | `rarity_frame_mythic.png` | 128 x 128 | Like 9, plus small wing flourishes on the top corners, white | Mythic cells |
| 11 | `rarity_frame_secret.png` | 128 x 128 | Like 9, plus 4-point stars on all 4 corners and a thin inner second line, white | Secret cells |
| 12 | `cell_bg_radial.png` | 128 x 128 | White radial: alpha 0.9 in the centre to 0 at the edge, slightly top-weighted | cell backgrounds |
| 13 | `confetti_atlas.png` | 256 x 256 | 4 x 4 grid of 64 px white shapes: rectangle, ribbon curl, circle, triangle, star, squiggle, diamond, half-moon, and 8 rotations or variants of those | confetti |
| 14 | `splat_ui_atlas.png` | 512 x 512 | 2 x 2 grid of 256 px white paint-splat blobs with droplets, each different, soft inner shading at 85 percent alpha | reveal bursts, title backers |
| 15 | `stripes_tile.png` | 64 x 64 | Tileable white diagonal 45 deg stripes, 12 px wide, 50 percent alpha | progress bars |
| 16 | `lightning_bolt_ui.png` | 256 x 512 | A white zig-zag bolt with a soft glow halo | Secret reveal edges |
| 17 | `badge_ribbon.png` | 256 x 80 | A white ribbon banner with V-notched ends and a slight fold shading | Best value, Most popular |
| 18 | `banner_ribbon_9s.png` | 512 x 128 | A wide white ribbon with folded ends hanging below; 9-slice 120,0,392,128 | island unlock, flock banner |
| 19 | `chest_daily.png` | 256 x 256 | Full-colour voxel-style treasure chest, closed: gold trim 0xFFC93C, wood 0x6B4B3A, ink outline, matching the in-world Daily Gift chest | Daily day 7, Daily header |
| 20 | `chest_daily_open.png` | 256 x 256 | The same chest open, with a light glow and coins visible | claim celebration |
| 21 | `sparkle_4pt.png` | 128 x 128 | White 4-point star with a soft glow, long thin points | UI and world sparkles |
| 22 | `panel_header_pattern.png` | 256 x 64 | Tileable subtle white paint drips and dots at 100 percent alpha (shown at 0.88 transparency) | panel headers |
| 23 | `shop_DoubleCoins.png` ... `shop_LuckBoost30.png` (6 files) | 256 x 256 each | Product art, voxel style on a transparent background: 2x Coins (two coins with an x2 shape, no text, so use two overlapping coin stacks), Auto Tag (blaster with a small gear), Bigger Pen (fence with a plus shape), VIP (crown on a coin), Lucky Lure (lure with a clover), Luck Boost (clover with a clock ring) | Shop cards |

UI count: 22 single entries + 6 shop images = 28 files.

VFX (`assets/vfx/`, keys in `Blaster/FxAssets.luau`):

| # | File | Size | Content |
| --- | --- | --- | --- |
| 24 | `vfx_paint_droplet.png` | 64 x 64 | White teardrop/blob, soft 2 px edge, slight inner highlight |
| 25 to 28 | `vfx_splat_decal_1.png` ... `_4.png` (4 files) | 512 x 512 each | White paint splats (decals cannot use atlases): a main blob with 6 to 12 droplets, each a different shape, a 4 percent darker edge rim for depth, everything else pure white at full alpha |
| 29 | `vfx_splat_burst.png` | 1024 x 1024 | 4 x 4 flipbook of 16 frames: a white paint splash expanding from a dot to a crown splash to scattered droplets, fading out in the last 4 frames |
| 30 | `vfx_muzzle_star.png` | 128 x 128 | White 6-point burst with a soft core |
| 31 | `vfx_paint_streak.png` | 256 x 64 | Horizontal white streak, alpha 1 at the left to 0 at the right, ragged top and bottom edges (Trail texture) |
| 32 | `vfx_smoke_puff.png` | 128 x 128 | Cartoon puff cloud, white, with a 15 percent grey lower shading |
| 33 | `vfx_sweat_drop.png` | 64 x 64 | Cartoon sweat drop, white with an ink outline |
| 34 | `vfx_ring.png` | 256 x 256 | White ring, radius 110, thickness 10, soft edges |
| 35 | `vfx_speed_lines.png` | 128 x 64 | 3 horizontal white lines of different lengths, alpha fading to the right |
| 36 | `vfx_bubble_swirl.png` | 256 x 256 | White spiral swirl at 60 percent alpha, transparent centre |
| 37 | `vfx_aurora_ribbon.png` | 512 x 128 | Wavy vertical curtain bands, white with alpha variation (tinted by the Beam colour), tileable horizontally |

Shared with UI (not new files): `glow_soft`, `sparkle_4pt` (the orchestrator uploads them once; D copies the ids into `FxAssets`).

Ambient (`assets/vfx/`, keys in `Ambient/AmbientAssets.luau`):

| # | File | Size | Content |
| --- | --- | --- | --- |
| 38 | `amb_petal.png` | 64 x 64 | White petal with a soft centre crease |
| 39 | `amb_sprinkle.png` | 64 x 32 | White capsule sprinkle with a highlight |
| 40 | `amb_snowflake.png` | 64 x 64 | White 6-arm snowflake, chunky voxel-ish arms |
| 41 | `amb_rain_streak.png` | 16 x 128 | Vertical white streak, alpha 0 to 0.8 to 0 along its length |
| 42 | `amb_lightning_bolt.png` | 256 x 1024 | Tall white branching bolt with a glow (Beam texture) |

Total: 47 new image files: 28 UI, 14 VFX and 5 Ambient. Table rows are numbered 1 to 42 because rows 23 and 25 to 28 each cover several files.

### 7.4 Copy keys A adds on day 1 (plain English)

`hud.incomeShort` "+{rate}/s"; `panels.tabPasses` "Passes"; `panels.tabBoosts` "Boosts"; `panels.bestValue` "BEST VALUE"; `panels.mostPopular` "MOST POPULAR"; `panels.indexTabRares` "Rares"; `panels.indexNew` "NEW"; `panels.dailyClaimDay` "Claim day {day}"; `panels.dailyNext` "Next gift in {time}"; `panels.rebirthHold` "Hold to rebirth"; `panels.rebirthNeed` "Need {coins} more"; `panels.rebirthKeepTitle` "You keep"; `panels.rebirthLoseTitle` "Resets"; `panels.rebirthKeep` { "Creatures", "Index", "Rebirth bonus" }; `panels.rebirthLose` { "Coins", "Upgrades", "Pen space" }; `panels.rebirthTight` "Keeps creatures and Index. Resets coins and upgrades."; `panels.settingsReducedMotion` "Reduce motion"; `panels.shopOwned` (exists); `celebrate.rebirth` "REBIRTH"; `celebrate.islandUnlocked` "New island unlocked"; `celebrate.levelUp` "Lv {level}"; `celebrate.flockEnded` "You tagged {count} golden creatures".

---

## 8. Acceptance checklist (tester)

Run on `main` after all four merges. Studio Play at 1199x655 (PC) plus the device emulator at iPhone 14 portrait and landscape, iPad landscape and iPhone SE landscape. Use the DevHooks: `grant`, `forceRare`, `flock`.

Foundation and rules
- [ ] `lune run tests/run.luau` passes, including the new `ui_motion`, `ui_theme` and `creatures_ambient` specs.
- [ ] No emojis or decorative Unicode symbols anywhere: grep `src/` for characters above U+2000 in strings; the panel close is not a letter "X".
- [ ] `Theme.rarity[id].base == Config.Rarities[id].colour` for all 7 (test).
- [ ] Every image id 0 renders a shape fallback, not a blank or a broken image.
- [ ] `Motion.activeCount()` never exceeds the device cap during a Mythic reveal on phone emulation (log it from DevChecks).

HUD
- [ ] Coins pill: the coin icon overhangs the left edge, the amount has the gold gradient, and the income sub-pill sits under it. The amount rolls up on a tame and rolls down with a red flash on a purchase.
- [ ] Coins fly from the creature or source to the pill; each arrival punches the coin icon; at most 12 icons on phone.
- [ ] Side buttons show icon plus label, gradients, shadows and gloss. Press sinks the face 3 px and squashes to 0.92, then overshoots to 1.04. Mouse hover lifts (PC only).
- [ ] Rebirth button is grey until affordable, then gold, breathing and shining. Daily breathes and shows a badge when claimable.
- [ ] Flock chip: idle, warning (alternating red/gold plus a shake each second) and active (gold, shine, draining bar).
- [ ] Paint indicator: the billboard above the creature has the rarity chip and a segmented bar (Legendary shows 6 segments), each hit flashes one segment. No HUD paint meter (3.6).
- [ ] No HUD rect overlaps any other at the five device sizes and iPhone SE landscape (Lune probe of `Layout.hud`).

Panels
- [ ] Open: blur plus dim (full screen, including the top inset strip), window scales from 0.85 with overshoot, and content staggers in at about 40 ms per item. Close: shrinks and fades in about 0.16 s.
- [ ] A watched-state re-render (for example coins ticking with Rebirth open) does not replay the stagger, flicker, or reset the scroll position.
- [ ] Close button overhangs the corner, is at least 56 screen px, and never covers the title or content.
- [ ] Index: tabs per island plus Rares, a set progress card with a gradient bar, rarity frames on found cells (Mythic frame visibly rotates, Secret sweeps), undiscovered cells dark with "???". Claiming a set bonus plays confetti and turns the button into a claimed chip.
- [ ] Shop: 2 columns on PC and tablet, 1 on phone portrait; pass cards have a gold border and shine at different times; the VIP card has a "BEST VALUE" ribbon; "Coming soon" cards do not shine.
- [ ] Daily: today's tile lifted, gold and breathing with rays. Claim plays the full sequence (pop, coin fly to the counter, confetti, stamp, path fill), and the toast text is complete on 2 lines.
- [ ] Rebirth: before/after cards with an animated arrow; keep/lose lists; hold-to-confirm fills over 1.2 s and drains if released early; nothing is clipped at the bottom on phone landscape.
- [ ] Settings: toggles slide with a knob squash; Low effects changes particle counts at once.

Celebrations
- [ ] Common, Uncommon, Rare, Epic and Legendary tames each look clearly bigger than the tier below (card, screen and world columns of 5.1). Record a clip of each.
- [ ] Mythic (`forceRare` Mythic, then tame): opening a panel first, the reveal closes it and hides the HUD. Letterbox, vignette and desaturated freeze; three colour fake-outs with matching flashes; white flash to pink; "MYTHIC" slams in; rays rotate around the creature; the card arrives at about 4.6 s with the odds counting to 1 in 5,000; the HUD returns staggered and coins fly in. Total 7.0 s plus or minus 0.1.
- [ ] Secret: five-colour fake-out with edge lightning, the white-black-aurora double flash, the glitch tier word, sky takeover with aurora ribbons, and the card at about 5.4 s. Total 9.0 s plus or minus 0.1.
- [ ] Camera never ends up inside a building during the Orbit: test next to the Egg Shop and the stands.
- [ ] Skip works from `skipFrom`, and the camera, HUD, blur, letterbox, saturation and sky are fully restored after skip and after the watchdog.
- [ ] With Reduce motion on (or `GuiService.ReducedMotionEnabled`): no shake, no slow motion, no overshoot, flashes at most 0.35 alpha, no confetti; countTo still counts.
- [ ] Island unlock ribbon, the rebirth sequence (2.2 s, multiplier crossfade, HUD rolls to 0) and Golden Flock start (gold banner with shine, gold edge pulse, chip pop) all play as specified.

World VFX
- [ ] Each shot shows a muzzle star and droplets, the projectile has a paint trail, and a hit shows the flipbook splash plus a stuck paint splat on the creature (at most 6) that fades 2.5 s after the last hit. A missed shot leaves a ground splat that fades after 6 s.
- [ ] Creature fill: the colour builds with paint, a white outline appears from half, and drips from 60 percent; each hit flashes.
- [ ] Tame bubble pops in, wobbles, sparkles, trails on launch and bursts with a ring in the pen.
- [ ] Flee shows a puff, sweat drops and speed lines.
- [ ] Epic double ground ring, Legendary haze with orbiting sparkles, Mythic rim, Secret aurora ribbons. At most 6 auras are active.
- [ ] Golden Flock creatures are visibly gold (fill plus outline plus gold trail plus glints), and the sky warms for the flock duration.
- [ ] Ambient: petals on Puffmeadow, sprinkles on Sugar Shelf, snow on Glassreach, rain plus lightning on Thunderhead (no more than one strike per 4 s; thunder after the flash); pollen at Home. Moving between islands crossfades over about 2 s.
- [ ] Live particle count (sampled with a DevChecks counter) stays under the device budget in 6.4 during a Golden Flock on Storm with a Mythic in the pen; lowEffects cuts it to 40 percent or less.

Performance
- [ ] Phone emulation: no frame below 30 FPS during a Mythic reveal or a Daily claim (Studio MicroProfiler, or `workspace:GetRealPhysicsFPS` / the render FPS stat).
- [ ] No growing instance count after 20 tames and 10 panel opens (pools hold steady; check the `BlasterEffects` and `SplatFx` child counts).
