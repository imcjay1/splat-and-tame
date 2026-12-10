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

## 10 Dec 2026 (rares round 4)
- Cameron: Tempest Whale and Halo Ram go in-game; Aurora Ray and Ribbon Kite get a new concept pass.
- Built in Studio as CreatureModels templates (rebuilt from pack Orca and Camel). Image ids: TempestWhale 80928314645064 (decal 119701314167532), HaloRam 138822898054853 (decal 119971441990272).
- Add-on offsets in the art lead's JSON are studs at scaleVsBlender. Studio templates differ (Orca 12.14 vs 6.0, Camel 1.36 vs 2.4), so the build multiplies offsets and sizes by templateScale / scaleVsBlender. Future build scripts must do the same.
- Template sizes: Tempest Whale scaled to 12.5 studs long (about 50 in-world at Secret x4); Halo Ram 6 studs tall (about 15 at Mythic x2.5).

## 10 Dec 2026 (rares round 5)
- Cameron left the rare art call to the orchestrator ("if you're happy with the models, so am I, as long as they look good").
- Aurora Ray approved after round 3 (lavender-to-teal back, flat Neon tail, aurora fins); goes in-game, source rebuilt:MantaRay.
- Ribbon Kite held for a post-launch update after three failed passes (pale, weak at 40 px). Removed from Config.Creatures so it cannot roll. Launch rares: Halo Ram (Mythic), Tempest Whale and Aurora Ray (Secret).
- Aurora Ray built in Studio from pack MantaRay (template scale 5.5, matches scaleVsBlender), pack Tail1/Tail2 removed, scaled to 13-stud wingspan (about 52 in-world at Secret x4). Image id 72353871948269 (decal 81216910594701).
- Tempest Whale texture re-uploaded (first image never loaded): image id 87145255601643 (decal 140300580748594).

## 10 Dec 2026 (Test 1 findings, orchestrator fixes in Studio)
- Root cause of grey creatures: the Rojo-synced pack rbxm drops MeshContent for 56 of 81 animals, so 10 templates had empty MeshIds (rendered as boxes). Fixed in the place: MeshPart:ApplyMesh from pack parts, and for Orca/MantaRay from mesh ids parsed out of the species rbxm (AssetService:CreateMeshPartAsync). Every template MeshPart also gets a SurfaceAppearance with ColorMap = our atlas. Never rebuild templates from the Rojo-synced pack without checking MeshId.
- World art built on the grey-box with tools/studio/world/BuildWorld.luau (10,398 parts). Grey-box functional parts are kept (Transparency 1, attribute GreyBoxHidden).
- Plots and islands use ModelStreamingMode.Persistent so client anchors never read an unstreamed model.
- Meadow Gate moved from (63,0,0), which sat on Plot1's bridge, to (48,0,20).
- StartSpawnZone on every plot rotated 30 degrees about the plot Spawn so the first creature is not hidden behind the avatar.
- Lighting: Atmosphere tuned for a blue horizon.
- Island floor scatter (Meadow 400, Candy 399, Crystal 400, Storm 202 boxes, walk-through) and the treasure-chest Daily Gift built in Studio via BuildWorld.floorsAndChests().
- Sky Ladder pad moved on every plot to the midpoint between the Rebirth and Daily Gift bases (12 studs from the nearest stand), so it no longer sits in front of the Rebirth stand.
- Audio: Roblox-owned sounds plus Roblox's licensed libraries (APMOfficial music, ProSoundEffects SFX) are allowed; nothing from other creators. Ear check pending.
- Test 2 early run fixes in Studio: HaloRam template had no Body>Head joint (the Neck that held it was removed), so a Head Motor6D was added; all 19 templates checked for loose parts. Index boards rotated 180 on all plots (painted face is the prop's +Z); BuildWorld updated.

## 10 Dec 2026 (UI/VFX overhaul)
- Cameron asked for much higher-quality UI animation and VFX; spec in docs/ui_vfx_spec.md (art director). Four builders split by file: A foundation (Theme, UiKit, Motion, Layout, HUD), B panels, C celebrations/cinematics/toasts/banners/stands, D world VFX (Blaster) + new src/Client/Ambient owner.
- Orchestrator calls on the spec's open questions (Cameron may override): VIP carries "BEST VALUE", 2x Coins "MOST POPULAR"; Rebirth confirm is hold-to-confirm (1.2 s); the floating paint meter above creatures is removed in favour of the HUD bar.
- Contracts: settings.reducedMotion added (PlayerData, SetSetting keys); World.ClientModelAttributes.CineTimeScale documented.
