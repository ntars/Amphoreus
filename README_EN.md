[简体中文](README.md) | [English](README_EN.md)

# Amphoreus

**A browser recreation of the "Tarot Book" interface from *Honkai: Star Rail*: ten screens, 2983 nodes and 802 animation curves compiled from unpacked game data, with 0.06px geometry error.**

> **Repository Description**
>
> `翁法罗斯 Amphoreus：「如我所书」的浏览器复刻，以及种子决定历史的世界模拟——十态界面、2983 个节点、802 条动画曲线全部来自解包数据，同种子必得同一结局。 | Amphoreus: a browser recreation of the Tarot Book UI from unpacked game data, plus a seed-driven world simulation.`
>
> **Topics** (20, English only)
>
> `dart`, `javascript`, `flutter`, `flutter-web`, `spine`, `canvas`, `honkai-star-rail`, `tarot-book`, `game-recreation`, `fan-project`, `worldbuilding`, `web-app`, `pwa`, `pixel-perfect`, `pixel-comparison`, `deterministic-simulation`, `seed-based`, `world-simulation`, `procedural-generation`, `local-first`

![Status](https://img.shields.io/badge/status-JS%20reference%20runnable%20%2F%20Dart%20rewrite%20at%20M0-yellow?style=flat-square)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](./LICENSE)
[![Platform](https://img.shields.io/badge/platform-Web%20%2B%20PWA-4A90D9?style=flat-square)](#14-compatibility)

> **Fan-work notice**: This is an unofficial fan project based on *Honkai: Star Rail*. **Not for commercial use.** No affiliation, sponsorship or endorsement from miHoYo / HoYoverse. Game assets are not committed to the repository — see [NOTICE](./NOTICE).
>
> **Current state (must read)**: the repository contains **two implementations**. Do not confuse them.
>
> | Implementation | Location | Status | Notes |
> |---|---|---|---|
> | **JS reference** | `app/` | **Runnable**, all ten states pass, 0.06px geometry | Hand-written CSS absolute positioning + Canvas 2D. Frozen; bug fixes only |
> | **Flutter Web mainline** | `lib/` (to be created) | **Not started** (M0) | Full Dart rewrite, intended to replace the JS version |
>
> Throughout this README, "implemented" refers to the JS reference; "planned" refers to the Dart mainline. Both share the same acceptance baseline — the JS version's 0.06px is the Dart version's bar.

---

## 1. Project Name and Positioning

**What it is**: a browser recreation of the Tarot Book. Open the link → a 1920×1080 entrance page → click in → ten fully interactive screens → installable as a PWA → works offline. On top of that sits a world simulation: give it a seed, get a segment of Amphoreus history.

**One-sentence positioning**: a web-UI recreation tool that compiles Unity unpacked data — prefab transform chains, animation curves and material parameters — into statically renderable browser data.

**What it is not** (equally important):

- Not the game itself — no combat, gacha, progression or quests.
- Not an emulator — it does not run the Unity runtime; it reimplements from source data.
- Not a server product — pure static hosting or a local one-command launcher.
- Not an asset host — assets are not committed; see [NOTICE](./NOTICE).

| Item | Value |
|---|---|
| Version | `0.0.1` (Dart mainline start); JS reference frozen as `js-2026-11` |
| Maintenance | Active, single maintainer |
| Default branch | `main` |
| License | MIT (code and original docs) |

---

## 2. Introduction

### 2.1 Background

The Tarot Book in *Honkai: Star Rail* is a bound-volume interface: entrance, catalog, booklet cover and inner pages, character dialogue, wiki dialog, mail, star panel, quest reward — ten interlinked screens sharing one visual language. The implementation details live inside Unity prefabs: every control's coordinates come out of a three-level transform chain, every motion is an `.anim` curve, every effect is a shader material.

Porting it to the browser by redrawing from screenshots gives you something that "looks about right" with completely wrong dimensions. Hand-tuning CSS coordinates stalls at 1–3px error and breaks three things for every one you fix.

### 2.2 Problems addressed

| Problem | Common approach | This project |
|---|---|---|
| Where do coordinates come from | Measure from screenshots, tune CSS by hand | **Compute AABBs from the Unity `localPosition` transform chain**; never hand-tuned |
| How to reproduce animation | Guess durations from recordings, hand-write `@keyframes` | Sample and compile from source `.anim`: 802 curves / 1841 keyframes, **none hand-written** |
| How to approximate materials | Just claim "done" | 34 materials graded A/B/C, **each level documents where it differs** (see [docs/FIDELITY.md](docs/FIDELITY.md)) |
| Skeletal animation | Pull in a third-party Spine runtime | Read `.skel.asset` binaries, implement the Spine 4.1 subset in-house, cross-validate against official 4.1.56 sampling |
| How to stop drift | Eyeball it | 13 automated gates + three-scenario pixel policy (§5.2) |

### 2.3 Core approach

```text
Unpacked source (not in repo)   Build time                 Runtime
┌──────────────┐      ┌──────────────────┐      ┌─────────────────┐
│ prefab dump  │─────▶│ build_layout.mjs │─────▶│ states/*.json   │
│ *.anim       │─────▶│ build_clips.mjs  │─────▶│ clips/*.json    │
│ *.mat        │─────▶│ build_materials  │─────▶│ materials.json  │
│ sprite/atlas │─────▶│ build_sprites.mjs│─────▶│ assets/sprites/ │
│ *.skel.asset │─────▶│ build_spine.py   │─────▶│ spine.json      │
└──────────────┘      └──────────────────┘      └────────┬────────┘
                                                          │
                              ┌───────────────────────────▼──────────┐
                              │ render.js  layoutOf()  per-node abs   │
                              │ anim.js    CSS @keyframes playback    │
                              │ spine_render.js  Canvas 2D mesh       │
                              │ fsm.js     21 edges, each cited       │
                              └──────────────────────────────────────┘
```

**Key design**: at build time every complex Unity transform collapses into "one absolute box + one z-index per node". At runtime there is no parent-child transform math — only `position:absolute; left/top/width/height`. That is what makes 0.06px possible across 2983 nodes.

### 2.4 When to use it

- Researching Unity UI prefab → web data migration;
- Needing a reference implementation where coordinates are source-derived, never hand-tuned;
- Needing reproducible seed-driven simulation (same seed → same ending);
- Learning how to design pixel-comparison gates (S1/S2/S3 scenario split).

### 2.5 When not to use it

| Not suitable | Reason |
|---|---|
| To actually play *Star Rail* | No combat, gacha, progression or quests — UI only |
| For responsive mobile layouts | Fixed 1920×1080 stage; touch only guarantees "tappable", no reflow |
| As a production component library | This is a recreation, not a general UI framework |
| As a commercial product | Asset copyright belongs to miHoYo; fan work, non-commercial |

### 2.6 Strengths

1. **Geometry precision is measured**: max AABB error across the ten states is 0.06px, `offsetWidth/Height` error 0.00px. Numbers come from `tools/verify_geometry.mjs --all --strict` and are reproducible.
2. **Animation fully source-compiled**: 802 curves / 1841 keyframes from source `.anim`; 405 `@keyframes` totalling 862,699 bytes. Browser computed-transform sampling over 5,640 frames shows max error 0.0742px.
3. **Spine implemented in-house and cross-validated**: `app/js/spine.js` reads `.skel.asset` binaries and implements Bezier LUTs, setup-pose blending, bone world matrices, interleaved weight meshes and source atlas UVs; the left page passes 2e-3 tolerance against official 4.1.56 runtime sampling.
4. **Nothing is faked**: hit nodes without state sprites do not get a fake brightness change; page body text that is a `DevUI_Page0`–`DevUI_Page7` placeholder is marked `BLOCKED`, never invented.
5. **13 automated gates**: geometry, animation, masks, assets, PWA, render coverage, subset integrity, navigation, no-screenshot-input — each with a runnable command.

### 2.7 Limitations (with impact and workaround)

| Limitation | Impact | Workaround |
|---|---|---|
| **P0 materials only reach B/C grade** | Dissolve / OneChannel are not shader-identical | Grades and differences documented ([docs/FIDELITY.md](docs/FIDELITY.md)); A-grade requires shader-source reconstruction |
| **99 `wikiDialog` Image/Graphic components have empty material refs** | No node-level effect evidence for wikiDialog | Do not claim per-node replication; the material table itself is source-derived, only node binding lacks evidence |
| **Booklet body text missing** | 8 pages in `bookletPage` cannot render text | Static prefabs hold placeholders; runtime narrative text is outside the unpack scope → `BLOCKED`, not invented |
| **M1 capture environment unreproducible** | Game client deleted; T1.1–T1.9 permanently `blocked` | Dump retained as historical source of truth; new capture requests cannot be satisfied |
| **`star` state has only 147 nodes** | Panel-closed state; `StarContent` never instantiated | Documented gap, see [docs/STATES.md](docs/STATES.md) |
| **`supportRoots` not rendered** | Template-captured nodes without instance coordinates do not appear | Per manual §9.3; rendering them yields a pile of fragments overlapping at (0,0) |
| **E3 manual sign-off incomplete** | "Pixel-identical to official" has no human conclusion | Green gates ≠ manual acceptance; see [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) |
| **Local Chromium smoke only** | Firefox / Safari unverified | Cross-browser is an S3 scenario: only "opens, no broken images" |
| **No responsive mobile layout** | On phones the UI scales down from 1920, text is small | Touch only guarantees "tappable"; reflow explicitly out of scope |

---

## 3. Core Features

### 3.1 Ten-state rendering

| State | Nodes | Actual prefab path (`assets/asbres/ui/tarotbook/`) | Trigger |
|---|---:|---|---|
| `entrance` | 342 | `tarotbookmainentrancepage.prefab` | Default entry, `?state=entrance` |
| `catalog` | 457 | `tarotbookrealmainpage.prefab` | Click entrance button |
| `bookletCover` | 410 | `booklet/tbbookletcoverpagecontent.prefab` | Click booklet in catalog |
| `bookletPage` | 410 | `booklet/tbbookletbasicpagecontent.prefab` + `tbbooklettemplate{1..6}page{l,r}content` | Page-flip from cover |
| `talk` | 271 | `tarotbookmimitalkpage.prefab` | Click character in catalog |
| `wikiDialog` | 246 | `tarotbookwikidialog.prefab` (Normal) | Click wiki in catalog |
| `wikiError` | 246 | **the same** `tarotbookwikidialog.prefab` (Error) | Wiki error branch |
| `mail` | 118 | `tarotbookmaildialog.prefab` | Click mail in catalog |
| `star` | 147 | `tarotbookstarpanelpage.prefab` | Click star panel in catalog |
| `reward` | 336 | `tarotbookquestrewardpage.prefab` | Quest reward |
| **Total** | **2983** | — | — |

Result: every state renders on a 1920×1080 stage with absolute positioning from source AABBs, error ≤0.06px.

**`wikiDialog` and `wikiError` are two states of one prefab**, not two pages. The transition between them is a state switch, not a route change — which directly determines how the FSM in §3.2 is built.

#### 3.1.1 Full asset scale (and how it relates to the table above)

The 2,983 nodes above cover **10 main-page prefabs**. The game's `assets/asbres/ui/tarotbook/` directory actually holds **124 `.prefab` files**; this project currently covers 10 of them:

| Directory | Prefabs | Content | Status |
|---|---:|---|---|
| `ui/tarotbook/` (root) | 26 | 10 main pages + 14 dialogs (card detail / level-up / energy / sign / guide hints) | main pages done; 14 dialogs not started |
| `ui/tarotbook/booklet/` | 26 | booklet content templates `tbbooklettemplate{1..6}page{l,r}content` + element components | only `basic` and `cover` included |
| `ui/tarotbook/card/` | 14 | `tarotbookcard01element` … `14element` (14 path cards) | card symbols approximated with static art from `sprites/` |
| `ui/tarotbook/widget/` | 58 | buttons / icons / list items / tab panels | partially approximated with CSS components |

**Asset index**: `hsr_all_assets.sqlite3` (5.0G, 7,978,550 rows, 5 indexes) resolves any asset to its container path, source `.block`, PathID and offset. Assets whose container contains `tarotbook` total **10,407** (Sprite 787 / Texture2D 704 / AnimationClip 371 / Material 281 / Animator 139 / Mesh 11 / Shader 8 / MonoBehaviour 8,106).

### 3.2 State machine navigation

- **21 edges**, each annotated in `app/js/fsm.js` with its source origin (Lua binder path).
- **Esc walks back level by level**: `bookletPage → bookletCover → catalog → entrance`.
- **Hit surface = subtree union**: `addHitPlanes` in `app/js/render.js` builds a hitplane per clickable node rather than guessing rectangles.

Two edges are "declared but unreachable in the DOM", recorded honestly:

| Edge | Origin | Status |
|---|---|---|
| `catalog → wikiDialog` | Lua `TarotBookNewMainPageBinder` maps `BtnWiki → btn_wiki → _on_btn_wiki_click` | Reachable |
| `catalog → talk` | Lua `FunctionList/BtnMem → btn_mem → MimiButton:GetDefaultInteraction` | Reachable |
| `bookletPage → wikiDialog` | Declared in manual §13.1, **prefab has no wiki button node** | `declaredButUnreachable` |
| `bookletPage → talk` | Same | `declaredButUnreachable` |

### 3.3 Animation playback

| Item | Value | Note |
|---|---:|---|
| Clips | 37 (`_index.json`) / 38 files (`clips/`) | **the translated set** |
| Curves | 802 | same |
| Keyframes | 1841 | |
| Bound to existing prefab root nodes | **678 / 802 (84.5%)** | denominator is 802, not the game total |
| Unbound (listed in `app/data/unbound.json`) | 124 (15.5%) | |
| Distribution | catalog 528 / bookletCover 72 / bookletPage 72 / star 6 / other six states 0 | |

Trigger: on entering a state, clips matching that node's name play via CSS `@keyframes`.

**Six states have zero animation curves** (entrance / mail / reward / talk / wikiDialog / wikiError) — the source data has no node animations there. This is not missing work.

> **Scope note**: the game's `assets/asbres/ui/animation/tarotbook/` directory holds **158 `.anim` files** and **371 `AnimationClip`s**. The 38 / 802 above is the "currently translated" scope — roughly 24% coverage. **Do not read 84.5% as "animation is 84.5% done"**: it means 678 of the 802 already-translated curves bind to existing prefab root nodes; the denominator is not the game total. The 120 untranslated `.anim` files cover card level-up (15), dialogs (~20), guides and buttons (~25), and looping animations (6).

### 3.4 Material effects

34 materials in 8 categories, graded by traceability:

| Category | Count | Grade | Notes |
|---|---:|---|---|
| Glitch | 6 | B | Parameter trajectory traceable; pseudo-element RGB split is not the original shader's exact UV noise |
| Scanline | — | B | Parameters traceable |
| UVMove | — | B | Parameters traceable |
| Glow | — | B | Parameters traceable |
| Ring | — | B | Parameters traceable |
| Flow | — | B | Parameters traceable |
| Dissolve | 2 | **C** | Shader not rebuilt in WebGL; avoids fabricating noise |
| OneChannel | — | **C** | Same |

Grade B: every parameter (`_MainSpeed` / `_MaskSpeed` / `_NoiseSpeed` / texture scale-offset) comes from the source material JSON, but the noise texture is not the original. Grade C: colour and blend mode only, no shader-source-level reconstruction.

> **Coverage**: assets whose container contains `tarotbook` include **281 Material entries**; the 34 here cover about **12%**. The table grades the existing 34 one by one — it does not mean the material layer is complete. The remaining ~247 are concentrated in dialogs, card level-up and guide layers.

### 3.5 PWA and offline

| Item | Status |
|---|---|
| Service Worker | Implemented (`app/sw.js`) |
| Manifest | `app/manifest.webmanifest` |
| Icons | `icon-192.png` / `icon-512.png` |
| Precache manifest | `app/sw-manifest.json`, 179 entries (generated by `tools/gen_sw_manifest.mjs`) |
| Offline verification | All ten states render under CDP `Network.emulateNetworkConditions offline` |
| Gate | `tools/verify_pwa.mjs` |

### 3.6 Save data

`app/js/save.js` writes exactly two `localStorage` keys: `unlocked` (unlocked states) and `lastState` (last position), plus `v` / `at` version and timestamp. No original asset ID mappings are stored.

### 3.7 World simulation (seed-driven)

Give it a seed, get a segment of Amphoreus history: `(seed, cycle, tick) → state` is a pure function, so the same seed and parameters always yield the same ending.

**Note**: the simulation layer continues the early `main.py` / `amphoreus/` work and is independent of the UI recreation. The UI recreation does not depend on it, and it does not depend on the UI.

### 3.8 Debug switches

| Parameter | Effect |
|---|---|
| `?state=<name>` | Jump straight to a state |
| `?debug=1` | Show node borders and ids |
| `?only=<id>` | Render one subtree only |
| `?freeze=1` | Freeze animation at time t |
| `?t=<seconds>` | Set animation time |
| `?perf=1` | Show frame timing |
| `?fx=gl` / `?fx=css` | Switch WebGL / CSS effect path |
| `?flip=1` | Trigger page flip |

Frame-by-frame inspection never relies on screenshot overlays — a precondition for the no-screenshot-input gate (`tools/audit_no_screenshots.mjs`).

---

## 4. Core Characteristics

Format: **name / value / implementation / differentiation / evidence**.

### 4.1 0.06px geometry across ten states

- **Value**: control position is the first determinant of whether a UI "looks right". 1px error is visible; 0.06px is not.
- **Implementation**: `tools/build_layout.mjs` reads `stage.aabb` from the dump (already computed from the Unity `localPosition` transform chain) and writes it directly as a CSS absolute box. At runtime `layoutOf()` in `app/js/render.js` only recomputes when rotation is non-zero. Verification in `tools/verify_geometry.mjs`.
- **Differentiation**: most recreations hand-tune CSS coordinates, capped at 1–3px and unmaintainable. Here coordinates are **never hand-written** — all come from the dump.
- **Evidence**: `node tools/verify_geometry.mjs --all --strict` → 10/10 states within 1px, worst 0.06px.

### 4.2 In-house Spine 4.1 subset runtime

- **Value**: booklet page-flip is skeletal mesh animation; CSS 3D can only approximate it.
- **Implementation**: `app/js/spine.js` (9,014 bytes) reads `.skel.asset` binaries directly: Bezier LUTs, first-play setup blending, bone world matrices, interleaved weight meshes, source atlas UVs. `app/js/spine_render.js` draws the source triangle mesh on Canvas 2D, with affine translation derived from UV origins.
- **Differentiation**: no third-party Spine runtime (which drags in unused features and version coupling); only the used subset is implemented and validated against official sampling.
- **Evidence**: `tools/verify_spine_runtime.mjs` compares the left page `UI_TaroBook_Page` setup / `FadeIn@0` / `FadeIn@0.2` vertices and UVs against official 4.1.56 runtime sampling, passing 2e-3 tolerance.

### 4.3 802 curves fully source-compiled

- **Value**: durations, easing and keyframe positions all come from source data, not from guessing at recordings.
- **Implementation**: `tools/build_clips.mjs` samples and compiles `.anim` into CSS `@keyframes` (405 rules / 862,699 bytes); runtime uses a `.n > .a > .art` three-layer structure.
- **Differentiation**: hand-written `@keyframes` cannot be guaranteed to match source curves; sampling and compiling is reproducible and diffable.
- **Evidence**: `node tools/check_anim.mjs` → 10/10 states PASS; browser computed-transform sampling over 5,640 frames, max error 0.0742px.

### 4.4 21 transitions, each with a source citation

- **Value**: the state machine is traceable, not "I think it should go here".
- **Implementation**: every edge in `app/js/fsm.js` is annotated with its source path, e.g. `TarotBookNewMainPageBinder maps BtnWiki -> btn_wiki -> _on_btn_wiki_click`.
- **Differentiation**: most recreations navigate by UI intuition. Edges declared but unreachable in the DOM are explicitly marked `declaredButUnreachable`.
- **Evidence**: `node tools/probe_nav.mjs` drives real DOM clicks through the five-step main chain plus Esc return from all ten states.

### 4.5 Seed determines history, reproducibly

- **Value**: simulation results can be independently recomputed by a third party, not "run it once and look".
- **Implementation**: `(seed, cycle, tick) → state` is a pure function; the PRNG is split into two 32-bit integer operations on the web platform (see §5.12).
- **Differentiation**: turns "random" into a verifiable deterministic function.
- **Evidence**: two runs with the same seed and parameters produce field-identical results.

### 4.6 Assets not committed

- **Value**: the repository can be public with clear legal boundaries.
- **Implementation**: `app/assets/`, `dump/` and `app/css/clips/` are all `.gitignore`d; the repository contains only MIT code and original docs.
- **Differentiation**: missing assets **hard-fail** instead of degrading to grey blocks (R-AMP-04).
- **Evidence**: `node tools/audit_no_screenshots.mjs`; `sprites: 235 / spriteRefs: 235 / missing: 0`.

---

## 5. Design Details and Engineering Trade-offs

Format: **scenario → approach → reason**. Ten mandatory categories covered.

### 5.1 AABBs instead of parent-child transform chains

- **Scenario**: Unity prefabs are trees with parent-relative positioning; the DOM is also a tree.
- **Approach**: flatten at build time — each node stores one absolute `stage.aabb`; all runtime DOM uses `position:absolute`.
- **Reason**: keeping the chain means per-frame matrix multiplication through 2983 nodes, which cannot hit 60fps; float error also accumulates along the chain, making 0.06px impossible. Flattening computes error once, at build time.

### 5.2 Three-scenario pixel policy (the easiest thing in the project to get wrong)

- **Scenario**: "pixel difference rate = 0" read literally becomes "0 across devices too", which is physically impossible.
- **Approach**:

| Scenario | Pixel judgement? | Standard |
|---|---|---|
| **S1** Dart vs JS reference, same machine / browser / DPR / font stack | **Yes** | Difference rate **must be 0** |
| **S2** Before vs after a code change, same machine and browser | **Yes** | Difference rate **must be 0** |
| **S3** Different machine / browser / DPR | **No** | Only "opens, no broken images, layout intact" |

- **Reason**: this does not relax the threshold from 0 to 0.1%; it removes "compare pixels across devices" from the acceptance scope entirely. S1/S2 remain exactly 0. Different GPU antialiasing, Canvas sampling and WebGL float precision inevitably produce 1–3 value differences — that is environment, not a bug.

### 5.3 The old JS version must be kept as a golden baseline

- **Scenario**: the Dart rewrite must prove "visuals unchanged" while the original implementation is being replaced.
- **Approach**: move `app/js/` and `app/css/` wholesale to `attic/js-2026-11/`, **read-only, immutable, never deleted**.
- **Reason**: losing it makes S1 unexecutable and turns "difference rate = 0" into an unverifiable slogan. Its current 0.06px is a ready-made golden baseline.

### 5.4 AABBs and rotation: no double scaling

- **Scenario**: for rotated nodes, `stage.aabb` is already the post-transform bounding box.
- **Approach**: in `layoutOf()`, when `rot.abs() < 0.0001`, use `n.box` directly without applying scale again.
- **Reason**: the AABB is the final shape, not a unit shape; scaling again doubles the size. This trap is documented in the `layoutOf()` comments.

### 5.5 45° singularity: `det = c² - s² = 0`

- **Scenario**: solving back from AABB + rotation to original width/height degenerates at 45°.
- **Approach**: switch to solving "aspect ratio + scale ratio" as two equations.
- **Reason**: direct matrix inversion divides by zero, yielding `Infinity` and a vanished node.

### 5.6 Pivot y-axis flip

- **Scenario**: Unity pivots originate bottom-left; Flutter/CSS originate top-left.
- **Approach**: `py = (1 - pivot[1]) * h`; rotation is negated, `rad = -rad`.
- **Reason**: without the flip, every rotation and scale anchored at the pivot appears upside down.

### 5.7 Setup pose and `StandbyR`

- **Scenario**: right-page sampling needs an initial pose.
- **Approach**: apply `FadeInR` directly onto the setup pose; do **not** pre-apply `StandbyR`.
- **Reason**: `StandbyR` contains a timeline at t=0 that clears slot attachments — it is not a usable initial pose. Unconditionally pre-applying it blanks the right page.

### 5.8 Texture triangles not landing on canvas

- **Scenario**: drawing the Spine mesh on Canvas 2D produced geometry but misaligned textures.
- **Approach**: derive affine translation from the UV origin.
- **Reason**: mesh vertices are stage coordinates while UVs are texture coordinates with different origins. Without deriving the translation, the texture shifts as a whole.
- **Evidence**: `tools/probe_spine.mjs` confirms actual painted pixels on canvas in bookletCover / bookletPage / talk.

### 5.9 Why `supportRoots` are not rendered

- **Scenario**: some nodes are captured as prefab **templates**; multiple instances share one AABB with no instance coordinates.
- **Approach**: do not render, per manual §9.3.
- **Reason**: rendering them yields fragments stacked at the origin (0,0) — worse than omitting them.

### 5.10 Hard-fail on missing assets rather than degrade

- **Scenario**: assets are not committed, so a fresh clone necessarily lacks files.
- **Approach**: `app/js/loader.js` preloads and throws immediately if anything is missing.
- **Reason**: degrading to grey blocks disguises "missing assets" as "rendering bug", raising debugging cost by an order of magnitude.

### 5.11 No fabricated highlighting

- **Scenario**: buttons need visual feedback on hover/press.
- **Approach**: use only the sprites and colours of existing `Highlight` / `Press` / `Selected` / `Disable` subtrees in the dump; hit nodes **without** state sprites get no fake brightness change (no `filter: brightness(1.1)`).
- **Reason**: fabricated brightness is not the same as the original — it makes things "look right" in the wrong direction.

### 5.12 Web platform 64-bit integer trap

- **Scenario**: the simulation PRNG uses 64-bit XOR and shifts.
- **Approach**: split into two 32-bit integers with `& 0xFFFFFFFF` after every operation.
- **Reason**: when Dart compiles to JS, `int` is a 53-bit double (`Number.MAX_SAFE_INTEGER = 2^53-1`); 64-bit arithmetic loses precision and the same seed yields different results — destroying the core "reproducible" promise. Likewise `PathID` stays a 64-bit literal in jsonl because JS-side parsing loses precision.

---

## 6. Tech Stack and Dependencies

### 6.1 Runtime

| Layer | Current (JS reference) | Target (Dart mainline) |
|---|---|---|
| Rendering | Native CSS absolute positioning + Canvas 2D | Flutter Web (CanvasKit) |
| Layout | `layoutOf()` in `app/js/render.js` | Same algorithm in Dart, type-safe |
| Animation | CSS `@keyframes` (405 rules) | `AnimationController` + `Tween`, generated from the same source data |
| State machine | `app/js/fsm.js` object literals | Dart `enum` + `Map`, compile-time checked |
| Skeletal | `app/js/spine.js`, in-house Spine 4.1 subset | Equivalent Dart rewrite |
| Effects | CSS approximation + single WebGL layer (`?fx=gl`) | `CustomPainter` + `ImageFilter` |
| Storage | `localStorage` (2 keys) | Same |
| Offline | Service Worker (179 precached entries) | Same |

### 6.2 Version constraints

| Tool | Requirement | Purpose |
|---|---|---|
| Node.js | ≥20 | Build scripts, gates |
| Python | ≥3.10 | `build_spine.py`, unpack tooling |
| Flutter SDK | ≥3.24 (Dart ≥3.5) | Dart mainline (not started) |
| Chromium | Latest stable | CDP smoke, pixel comparison |
| `python3 -m http.server` | Any | Local static server |

### 6.3 Dependency details

- **No third-party runtime packages**: the web pages load no external scripts, fonts or images, and no CDN.
- **Build time**: Node built-in modules + Python standard library; no `npm install` step.
- **Full list**: [NOTICE](./NOTICE).

### 6.4 Artifact sizes

| Item | Size |
|---|---|
| Assets (textures + fonts + atlases) | ~50MB (96% of total) |
| Flutter Web artifacts (CanvasKit, target) | ~2MB (~1MB gzipped) |
| Data JSON (2983 nodes + 38 clips) | ~8MB (~1.5MB gzipped) |
| Unpacked subset (not in repo) | 29,412 files / 413MB |

---

## 7. Installation and Deployment

### 7.1 Requirements

- Node.js ≥20
- Python ≥3.10
- A game unpack (required; the repository contains no assets)

### 7.2 Install

```bash
git clone https://github.com/ntars/Amphoreus.git
cd Amphoreus
```

No `npm install`, no `pip install`. Build scripts use the standard library only.

### 7.3 Asset preparation (critical step)

Assets are not committed. Unpack them from your own game client into two locations:

| Path | Content | Committed |
|---|---|---|
| `dump/` | prefab / anim / mat JSON | No (`.gitignore`d) |
| `app/assets/sprites/` | 253 PNGs | No |
| `app/assets/fonts/` | `RPG_CN.ttf` etc. | No |
| `app/assets/spine/` | `.skel` / `.atlas` / textures | No |

If you already have a subset exported by `tools/export_subset.mjs` (29,412 files / 413MB), point `EXTRACT_DIR` at it. When unset and no original unpack exists, tools fall back to `raw/`.

### 7.4 Build

```bash
node tools/build.mjs              # Full build, ~0.15s
node tools/build.mjs --out DIR    # Custom output directory
```

**Idempotency check**: two consecutive builds `diff -r` clean.

### 7.5 Run

```bash
python3 -m http.server 8080 --directory app
# or: node tools/serve.mjs
```

Open `http://localhost:8080/?state=entrance&debug=1`.

### 7.6 Verify (13 gates)

```bash
node tools/run_all.mjs                              # All gates
node tools/verify_geometry.mjs --all --strict       # Geometry ≤1px
node tools/check_anim.mjs                           # Animation
node tools/verify_masks.mjs                         # Masks
node tools/verify_pwa.mjs                           # Offline
node tools/verify_render_coverage.mjs               # Component coverage
node tools/verify_subset.mjs                        # Unpacked subset integrity
node tools/probe_nav.mjs                            # Navigation clicks
node tools/audit_no_screenshots.mjs                 # No screenshot input
```

### 7.7 Upgrade

```bash
git pull
node tools/build.mjs    # Required whenever data changed
```

### 7.8 Uninstall

Delete the directory. No registry entries, no services, no system config changes.

### 7.9 Containerisation

No official image. As a pure static site it runs behind `nginx` or any static host — copy `app/` plus its build outputs.

---

## 8. Quick Start

Minimal runnable path (assuming assets are in place):

```bash
# 1. Start the server
python3 -m http.server 8080 --directory app
# Expected: Serving HTTP on 0.0.0.0 port 8080 ...

# 2. Open
open "http://localhost:8080/?state=entrance"
```

Expected result: a 1920×1080 entrance page, ten navigable screens, Esc walks back, no console errors and no 404s in DevTools.

**Grey blocks?** Assets are in the wrong place. Check that `app/assets/sprites/` holds 253 PNGs.

Verify the build:

```bash
node tools/verify_geometry.mjs --all --strict
# Expected: 10/10 states within 1px (worst=0.06px)
```

---

## 9. Configuration

| Key | Type | Default | Required | Range | Purpose | Example |
|---|---|---|---|---|---|---|
| `EXTRACT_DIR` | env var | empty | No | path | Unpacked subset root | `/Users/x/amphoreus-src` |
| `state` | URL param | `entrance` | No | one of ten | Jump to a state | `?state=catalog` |
| `debug` | URL param | empty | No | `1` | Node borders and ids | `?debug=1` |
| `only` | URL param | empty | No | node id | Render one subtree | `?only=n_123` |
| `freeze` | URL param | empty | No | `1` | Freeze animation | `?freeze=1` |
| `t` | URL param | empty | No | seconds (float) | Set animation time | `?t=0.5` |
| `perf` | URL param | empty | No | `1` | Show frame timing | `?perf=1` |
| `fx` | URL param | `css` | No | `gl` / `css` | Effect path | `?fx=gl` |
| `flip` | URL param | empty | No | `1` | Trigger page flip | `?flip=1` |
| `manualVersion` | JSON field | `v2.1` | Yes | string | Manual version recorded in `BUILD_INFO.json` | — |
| `version` | JSON field | `1` | Yes | integer | Data schema version in `app/data/manifest.json` | — |

**Precedence**: URL parameters > code defaults. **No hot reload**: config changes require a page refresh; `EXTRACT_DIR` changes require a rebuild.

---

## 10. API and Modules

No network API. The public interfaces are the build scripts and runtime modules.

### 10.1 Build scripts

| Script | Input | Output | On failure |
|---|---|---|---|
| `build_layout.mjs` | `dump/*.json` | `app/data/states/*.json` | Non-zero exit |
| `build_clips.mjs` | `.anim` | `app/css/clips.css` + `app/data/anim/clips/*.json` | Non-zero exit |
| `build_materials.mjs` | `*.mat` | `app/data/materials.json` | Non-zero exit |
| `build_sprites.mjs` | Atlases + textures | `app/data/manifest.json` + `app/assets/sprites/` | Non-zero exit |
| `build_spine.py` | `.skel.asset` | `app/data/spine.json` | Non-zero exit |
| `build_text.mjs` | `Text.text` | `content/text/<state>.json` | Missing body text marked TODO |
| `build_tint_index.py` | Material tints | `app/data/tint.json` | Non-zero exit |
| `build.mjs` | All of the above | Aggregate | Aborts on any failure |

### 10.2 Runtime modules

| Module | Responsibility | Key exports |
|---|---|---|
| `render.js` | Node rendering + hit surfaces | `layoutOf(node) → PlacedBox`, `addHitPlanes()` |
| `anim.js` | CSS animation playback | `playClip(clipName, nodeId)` |
| `spine.js` | Spine 4.1 subset runtime | `Skeleton`, `samplePose()` |
| `spine_render.js` | Canvas 2D mesh drawing | `drawMesh(ctx, skeleton)` |
| `image.js` | Image / Graphic rendering | `renderImage()`, `renderPlainGraphic()` |
| `mask.js` | Masks (rect / reverse / texture) | `applyMask()` |
| `fsm.js` | State machine (21 edges) | `transition(from, event) → to` |
| `router.js` | URL ↔ state | `parseRoute()`, `navigate()` |
| `save.js` | localStorage persistence | `load()`, `save()` |
| `loader.js` | Preload + hard-fail on missing | `preload(assets) → Promise` |
| `pwa.js` | SW registration | `registerSW()` |
| `fx.js` / `glitch.js` | Effect layer | `applyFx(kind, params)` |

### 10.3 Error behaviour

| Scenario | Behaviour |
|---|---|
| Missing asset | `loader.js` throws immediately, logs the missing list, **no degradation** |
| Corrupt data JSON | `JSON.parse` throws; blank page + console error |
| Unmapped interaction | Not executed; no guessing |
| Unknown state name | Falls back to `entrance` |
| Gate script failure | Non-zero exit code |

### 10.4 Rate limits and quotas

**None**. Pure static, no network requests, no quotas.

---

## 11. Directory Structure

```text
Amphoreus/
├── app/                        # Runtime (JS reference)
│   ├── index.html              # Single entry point
│   ├── js/                     # 18 modules
│   │   ├── render.js           #   layoutOf() core layout
│   │   ├── spine.js            #   Spine 4.1 subset runtime
│   │   ├── spine_render.js     #   Canvas 2D mesh drawing
│   │   ├── fsm.js              #   21-edge state machine
│   │   └── ...
│   ├── css/                    # Styles + clips.css (405 @keyframes)
│   ├── data/                   # Build outputs
│   │   ├── states/*.json       #   Ten states, 2983 nodes total
│   │   ├── anim/clips/*.json   #   38 clips
│   │   ├── materials/          #   34 material JSONs
│   │   ├── manifest.json       #   235 sprite references
│   │   └── unbound.json        #   124 unbound curve list
│   ├── assets/                 # Assets (gitignored, not committed)
│   ├── sw.js                   # Service Worker
│   └── sw-manifest.json        #   179 precache entries
├── tools/                      # 69 scripts
│   ├── build_*.mjs / .py       #   Build time
│   ├── verify_*.mjs            #   Gates
│   ├── check_*.mjs             #   Gates
│   └── run_all.mjs             #   Full gate entry point
├── docs/                       # 22 documents
│   ├── FIDELITY.md             #   Fidelity difference register (must read)
│   ├── STATES.md               #   Ten-state list and evidence status
│   ├── ACCEPTANCE.md           #   E3 manual acceptance checklist
│   ├── AUDIT_FULL.md           #   Full scan report
│   └── RENDER.md               #   Rendering details
├── dump/                       # Unpacked data (gitignored)
├── content/                    # Text data
├── attic/js-2026-11/           # [To be created] Old JS golden baseline, read-only
├── lib/                        # [To be created] Dart mainline
├── BUILD_INFO.json             # Build fact snapshot
├── LICENSE                     # MIT
└── NOTICE                      # Fan-work notice + copyright boundaries
```

**Layer responsibilities**:

| Layer | Responsibility | Excludes |
|---|---|---|
| `app/` | All browser-runnable code and data | Original assets, source prefabs |
| `tools/` | Build-time conversion + gate verification | Runtime logic |
| `docs/` | Fact records, difference registers, acceptance lists | Tutorials, marketing copy |
| `dump/` `app/assets/` | Assets (local) | Anything that could be committed |
| `attic/` | Old implementation (read-only baseline) | New code |

---

## 12. Performance

### 12.1 Test environment

- Machine: local macOS (Apple Silicon)
- Browser: latest stable Chromium (CDP-driven)
- Viewport: 1920×1080 and 1280×720
- Data: `catalog` (457 nodes, the largest state)

### 12.2 Method

`tools/perf.mjs` samples `requestAnimationFrame` intervals over 300 frames via CDP and reports p50 / p95.

### 12.3 Metrics

| Scenario | fps | p95 frame time | DOM nodes |
|---|---:|---:|---:|
| catalog @1920×1080 | 60 | **17.5ms** | 507 |
| catalog @1280×720 | 60 | **17.1ms** | 507 |

| Other metrics | Value |
|---|---|
| Full build | 0.15s |
| Build idempotency | Two builds `diff -r` clean |
| Geometry gate | All ten states < 1s |
| Time to interactive (local loopback) | < 3s |

### 12.4 Bottlenecks

1. **507 DOM nodes is the practical ceiling**: of 2983 logical nodes only 507 render actively (the rest have `alpha=0` or hidden parents). Above ~1000 active nodes, Chromium layout cost rises noticeably.
2. **`filter` / `mask-image` is the single largest cost**: 133 texture masks use `mask-image`, which doubles compositing time on low-end GPUs.
3. **50MB of assets dominates first load**: not CPU, but IO. ~12MB gzipped.

### 12.5 Tuning

| Symptom | Fix |
|---|---|
| Frame time > 20ms | `?perf=1` to locate the node; check for large-area `mask-image` |
| First load > 5s | Check for duplicate asset requests; confirm SW precache is active |
| Memory > 500MB | Switch to `?fx=css` (disable the WebGL layer) |
| Jank on scroll/drag | Out of scope; a fixed stage needs no scrolling |

---

## 13. Security and Privacy

### 13.1 Data collection

**None**. No network requests, no analytics, no cookies, no fingerprinting, no CDN.

### 13.2 Data storage

`localStorage` holds exactly two keys:

| Key | Content |
|---|---|
| `amphoreus.unlocked` | Array of unlocked state names |
| `amphoreus.lastState` | Last state name + `v` / `at` |

**Not stored**: original asset ID mappings, user identity, anything correlatable.

### 13.3 Transport encryption

No transport. Pure local static files.

### 13.4 Permission model

No permission requests. The Service Worker caches for offline use and does not read cross-origin content.

### 13.5 Known risks

| Risk | Impact | Mitigation |
|---|---|---|
| Assets come from an unpack | Copyright risk | Assets not committed; fan work, non-commercial; [NOTICE](./NOTICE) states this |
| `RPG_CN.ttf` is not MIT | Licence boundary | Font not committed; NOTICE declares the boundary separately |
| Loading third-party unpack scripts | Supply chain | Build scripts use the standard library only; no `npm install` |

### 13.6 Reporting vulnerabilities

See [SECURITY.md](./SECURITY.md) (if absent, contact the maintainer via an issue or email). **No claim of absolute security** — there is no server; the only attack surface is static file poisoning.

---

## 14. Compatibility

### 14.1 Browsers

| Browser | Status | Notes |
|---|---|---|
| Chromium ≥120 | ✅ Primary target | All gates verified here |
| Edge (Chromium) | ✅ Expected to work | Not separately verified |
| Firefox | ⚠️ Unverified | S3 scenario: only "opens, no broken images" |
| Safari | ⚠️ Unverified | Same; `mask-image` prefix behaviour may differ |

### 14.2 Platforms

| Platform | Status |
|---|---|
| Web (desktop browser) | ✅ |
| PWA (installable) | ✅ All ten states offline |
| Mobile browser | ⚠️ Opens, not responsive (scaled from 1920) |
| Desktop app / native app | ❌ Explicitly out of scope (web + PWA only) |

### 14.3 Runtime

| Item | Requirement |
|---|---|
| Node.js | ≥20 (build and gates) |
| Python | ≥3.10 (`build_spine.py`, unpack tooling) |
| Flutter SDK | ≥3.24 (Dart mainline, not started) |
| Resolution | 1920×1080 design baseline; 1280×720 verified |

### 14.4 Explicitly unsupported

- IE / any pre-Chromium engine
- Responsive mobile reflow
- Touch gestures (only "tappable" is guaranteed)
- Audio playback (no audio assets in scope)

---

## 15. Known Issues and Limitations

### 15.1 Known issues

| # | Issue | Impact | Workaround | Tracking |
|---|---|---|---|---|
| 1 | P0 materials only reach B/C grade | Dissolve / OneChannel not shader-identical | Grades documented; add shaders if needed | [FIDELITY.md](docs/FIDELITY.md) |
| 2 | 99 `wikiDialog` components have empty material refs | No node-level effect evidence | Do not claim replication | [FIDELITY.md](docs/FIDELITY.md) |
| 3 | Booklet body text missing | 8 pages in `bookletPage` cannot render text | Marked `BLOCKED`, not invented | [STATES.md](docs/STATES.md) |
| 4 | `talk`'s `MimiDeco` lacks skeleton `2396551397568449043` | That decoration cannot be drawn | Only two spine sets exist in source; node skipped | BUILD_INFO `knownGaps` |
| 5 | `ComCircle30` / `RoundCornerFrame` mask textures absent | Two masks missing | Confirmed absent from the unpack | BUILD_INFO `knownGaps` |
| 6 | `star` state has only 147 nodes | Panel-closed state | Known; `StarContent` never instantiated | [STATES.md](docs/STATES.md) |
| 7 | 18 orphan PNGs | `sprites/` has 253 vs 235 referenced | To determine: atlas slices or true redundancy | §15.3 |
| 8 | Gates cover only local Chromium | Firefox/Safari unverified | S3 scenario does not judge pixels | §14.1 |
| 9 | **124 prefabs, only 10 covered** | 14 dialogs + 26 booklet templates + 58 widgets not included | Do not claim replication; see §3.1.1 | §15.4 |
| 10 | **158 `.anim`, only 38 translated** | ~24% animation coverage | Do not read 84.5% binding as completion | §3.3 |
| 11 | **281 Materials, only 34 graded** | ~12% material coverage | same | §3.4 |
| 12 | **tarot block export effectively failed** | old script missed 10 blocks; `source-dump/*` empty | see §15.4; logs are not proof | §15.4 |

### 15.2 Unimplemented features

| Feature | Reason | Status |
|---|---|---|
| Flutter Web rewrite | Mainline not started (M0) | Planned, no date commitment |
| `attic/js-2026-11/` archival | Same; it is the first M0 card | Planned |
| Responsive mobile layout | Conflicts with a fixed 1920×1080 stage | Not planned |
| Audio | No assets in scope | Not planned |
| Accounts / cloud saves / networking | Conflicts with pure-static design | Not planned |
| Combat / gacha / progression / quests | Separate game systems; UI recreation only | Not planned |
| Booklet narrative body text | Runtime text outside the unpack scope (**verified**: assets with `type='TextAsset'` whose container or name contains `tarot` = **0**) | `BLOCKED`, not planned |
| 14 tarotbook dialogs | Outside the ten-state scope and missing interaction sources | Undecided, no schedule |
| 14 path cards (`tarotbookcard01..14element`) | Currently approximated with static art from `sprites/` | Undecided, no schedule |

### 15.3 To be determined

- **18 orphan PNGs**: the gitignored `app/assets/sprites/` holds 253 PNGs while `manifest.json` references 235. Determine whether the remaining 18 are atlas slices (delete) or reserved (keep).

### 15.4 tarot asset export gap (read this or you will repeat the mistake)

The full unpacked dataset is in place (`hsr_all_assets.sqlite3` 7.98M rows / 9,901 `.block` files / 105G), but **"data in hand" is not "assets exported"**. Current state:

| Item | Status | Evidence |
|---|---|---|
| Asset index | ✅ complete and usable | `SELECT COUNT(*) FROM assets` = 7,978,550 |
| Paths of 124 prefabs | ✅ all resolved | `container_l LIKE 'assets/asbres/ui/tarotbook/%' AND container_l LIKE '%.prefab'` |
| Paths of 158 `.anim` | ✅ all resolved | same, under `ui/animation/tarotbook/%` |
| **Prefab bodies (node-tree JSON)** | ❌ **not exported** | `source-dump/{probe-prefab,tarot-main-dump,tarot-main-dump2,tarot-main-names,tarot-prefabs}` and `tarot-dump/` hold **0 files** |
| **Old script output** | ❌ **only 7 generic component JSONs** | `exports/tarot-ui-all-blocks/`; the log says `Finished exporting 107 assets` / `FILES=4350`, which the output contradicts |

**Root cause**: `export_tarot_ui_all_blocks.ps1` hardcodes 21 block hashes, which against the real distribution in sqlite covers only **10 of the 20** relevant blocks. The omitted ones are the largest:

| Omitted block | tarot assets |
|---|---:|
| `c7b2f65d4c4cf68f6019a10f5c535d2f` | 1,335 |
| `5fa305fde9c53665a4caceadb445129d` | 1,023 |
| `0c3c1fe882be95d337ffbb2c81fa43ac` | 1,004 |
| `a2457e8800b4d2fe5565b1bb630eb82b` | 283 |
| `a70f268126513a242ba88114eb240110` | 143 |
| `26c347d519581601daffbfd03c60be6a` | 132 |
| `09cae973350acd1061df72ee6b8e13f1` | 86 |
| `f816d4b66c62210d86bc8c0833838f06` | 74 |
| `16779d3492d72f6bb739bfbd95c437dd` | 66 |
| `c523f37e2a138ead734d3509a0ee1339` | 62 |
| **Total** | **4,208** |

**The one environment constraint**: `AnimeStudio.CLI` is a .NET program but depends on `Texture2DDecoderNative.dll` / `AnimeStudio.FBXNative.dll` / the Windows `libSkiaSharp.dll` / `glfw3.dll`, so it **runs only on Windows x86-64**. On macOS arm64 it throws immediately:

```
System.IO.FileLoadException: The assembly architecture is not compatible
                          with the current process architecture.
```

**The working invocation** (Windows VM with a mapped `Z:` drive):

```powershell
& $cli (Join-Path $root "$hash.block") $out --game SR --export_type Dump `
       --group_assets ByContainer `
       --types GameObject,RectTransform,Transform,Image,Text,MonoBehaviour,Animator,AnimationClip --silent
```

The point is `--export_type Dump` (not `Convert`) plus `GameObject,RectTransform,Transform` in `--types` — only `Dump` produces a node tree; `Convert` only produces renderable assets. That is the difference between "7 JSONs" and "124 prefabs".

**Pass/fail rule**: **never trust the log, only the output.** `Finished exporting N assets` must equal `find <out> -type f | wc -l`; when they disagree, the output wins and the run must not be recorded as exported.

### 15.5 E3 manual acceptance — not passed

| # | Scenario | Verdict |
|---|---|---|
| 1 | No tearing during booklet page-flip frames | No, unsigned |
| 2 | Layout consistent at 1920×1080 and 2560×1440 | No; automated matrix 4/4 but unsigned |
| 3 | Ten states pixel-identical to the official UI | **No** |
| 4 | `?fx=gl` vs `?fx=css` shader difference matches official materials | No |
| 5 | Long-run stability and cross-browser compatibility | No |

**Explicit statement**: green automated gates ≠ manual acceptance. This project **does not claim pixel-perfect 1:1 parity**.

---

## 16. Changelog

Follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning follows [Semantic Versioning](https://semver.org/).

### [Unreleased]

#### Planned
- M0: scaffold the Flutter project; move the old JS to `attic/js-2026-11/`
- M0: all five gate commands green

### [0.9.0] — 2026-11-29

#### Added
- Full PWA implementation: Service Worker + manifest + 179 precached entries; all ten states offline
- `tools/verify_pwa.mjs` offline gate
- `tools/verify_render_coverage.mjs` component coverage gate (Image / Graphic / Text / Spine / Button all mapped to build fields)
- `tools/verify_subset.mjs` subset integrity verification (29,412 files / 241 textures / 39 animations / 37 clips)
- `tools/inventory_extract.mjs` extract inventory generation
- `tools/project_indexes.mjs` index projection (12,547 SQLite rows)
- tarot-cards experiment

#### Fixed
- Hit hotspot root cause: `MonoInControlButton` / `IntroButton` / `UINavigationButton` were not recognised as buttons → entrance hit nodes restored from 4 to 8
- Texture triangles not landing on canvas: affine translation now derived from UV origins
- Blank right page: `StandbyR` no longer pre-applied unconditionally

#### Changed
- Full scan rerun: BLOCKED 19 / GAP 2 / DEAD 11 / NOTE 42
- Node total corrected to 2983 (the manual had previously recorded 2573 in error)

### [0.8.0] — 2026-11-26

#### Added
- Spine 4.1 subset runtime (`app/js/spine.js`), passing 2e-3 tolerance against official 4.1.56 sampling
- 405 `@keyframes` compiled from source `.anim` (862,699 bytes)
- Material parameter table for 34 materials (`app/data/materials.json`), 8 categories graded
- `app/css/booklet3d.css` CSS 3D page flip (1.333333s duration from source Spine)

#### Fixed
- Three traps in `layoutOf()` (`app/js/render.js`): no double scaling / 45° singularity / pivot y flip

### [0.7.0] — 2026-11-25

#### Added
- Static geometry for all ten states compiled; max AABB error 0.06px, `offsetWidth/Height` error 0.00px
- 21-edge state machine, each edge citing its source
- Mask gate: 145 records (Texture 133 / Rectangle 12 / reverse 7)

#### Changed
- E3 manual acceptance documented as incomplete; no pixel-perfect claim

### [0.1.0] — 2026-11-20

#### Added
- Initial version: entrance page skeleton, unpack import toolchain, bilingual docs

---

## 17. Roadmap

**Non-committal plan. No delivery dates.**

| # | Item | Status | Target version |
|---|---|---|---|
| 1 | M0: Flutter project scaffold | Not started | 0.1.0 |
| 2 | M0: archive `attic/js-2026-11/` as a read-only baseline | Not started | 0.1.0 |
| 3 | M1: 146 JSON files into `assets/data/`, fully parsed by Dart (2983 nodes, zero exceptions) | Not started | 0.2.0 |
| 4 | M2: asset layer + hard-fail on missing | Not started | 0.3.0 |
| 5 | M3: `CustomPainter` render layer with an equivalent `layoutOf()` | Not started | 0.4.0 |
| 6 | M4: Spine runtime rewrite in Dart | Not started | 0.5.0 |
| 7 | M5: replay 678 curves to ≤0.1px; document why the other 124 cannot bind | Not started | 0.6.0 |
| 8 | M6: graded material replication | Not started | 0.7.0 |
| 9 | M7: state machine + save + PWA | Not started | 0.8.0 |
| 10 | **S1 regression: Dart vs JS reference difference rate = 0** | Not started | 1.0.0 |
| 11 | Classify the 18 orphan PNGs | To determine | TBD |
| 12 | E3 frame-by-frame manual sign-off | Incomplete | TBD |

---

## 18. Contributing

### 18.1 Development setup

```bash
git clone https://github.com/ntars/Amphoreus.git
cd Amphoreus
# Assets must be unpacked yourself, see §7.3
node tools/run_all.mjs    # Confirm the baseline is green before changing anything
```

### 18.2 Branching model

- `main` — stable and runnable
- `feat/<topic>` — features
- `fix/<topic>` — fixes
- `node tools/run_all.mjs` must be green before merging

### 18.3 Commit convention

[Conventional Commits](https://www.conventionalcommits.org/):

```text
feat(spine): implement interleaved weight mesh sampling
fix(layout): use aspect ratio at 45 degrees
docs(fidelity): register wikiDialog material evidence gap
```

### 18.4 Pull request requirements

1. `node tools/run_all.mjs` is green;
2. Rendering or layout changes must include before/after numbers from `verify_geometry.mjs --strict`;
3. Animation changes must include `check_anim.mjs` results;
4. **Screenshots must not be introduced as render sources** (`audit_no_screenshots.mjs` enforces this);
5. **Do not fabricate highlights** or fill gaps with fake data;
6. New gaps must be registered in [docs/FIDELITY.md](docs/FIDELITY.md).

### 18.5 Code of conduct

- Discuss the work, not the person;
- Write "no evidence" when evidence is missing — do not guess;
- Copyright questions follow [NOTICE](./NOTICE).

### 18.6 Issue templates

| Type | Must include |
|---|---|
| Bug | Reproduction steps, `?state=` parameter, console output, `perf=1` data |
| Fidelity difference | Which state, which node id, source-data origin, expected vs actual |
| Feature request | Why existing approaches fall short, whether it conflicts with the "no fabrication" principle |

---

## 19. Copyright and Licence

```text
Copyright © 2026 Amphoreus contributors. Licensed under MIT.
```

- **Licence**: MIT, full text in [LICENSE](./LICENSE).
- **SPDX identifier**: `MIT`
- **Scope**: all original code, documentation and data build scripts in the repository; no Apache-2.0 or other licence partitions.
- **Out of scope**: assets from *Honkai: Star Rail* (textures, fonts, atlases, prefabs, animations, materials) remain the copyright of miHoYo / HoYoverse and are **not committed**. `RPG_CN.ttf` is not covered by MIT.

---

## 20. NOTICE Compliance

### 20.1 Third-party dependencies

| Category | Dependency | Licence |
|---|---|---|
| Runtime | **None** | — |
| Build | Node.js built-in modules | MIT (Node.js itself) |
| Build | Python standard library | PSF |
| Data format | Spine 4.1 (`.skel` parsing, in-house) | Spine Runtimes License (format reference only; its code is not included) |

The web pages load **no** external scripts, fonts or images, and have no CDN dependency.

### 20.2 Fan-work notice

This is a fan implementation based on *Honkai: Star Rail*, not for commercial use. The game and its place names, characters, settings, art and audio assets are the property of miHoYo. No affiliation, sponsorship or endorsement is claimed.

### 20.3 Full statement

The third-party dependency summary, copyright boundaries and asset usage restrictions are in [NOTICE](./NOTICE). **This chapter does not replace the NOTICE file.**

---

## Appendix: Document index

| Document | Content |
|---|---|
| [docs/FIDELITY.md](docs/FIDELITY.md) | Fidelity difference register (**read before changing anything**) |
| [docs/STATES.md](docs/STATES.md) | Ten-state list, component coverage, supportRoots policy |
| [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) | E3 manual acceptance checklist (including failures) |
| [docs/AUDIT_FULL.md](docs/AUDIT_FULL.md) | Full scan report (10 metrics, script-recomputed) |
| [docs/RENDER.md](docs/RENDER.md) | Rendering details |
| [docs/ANIM.md](docs/ANIM.md) | Animation compilation details |
| [docs/ASSET_EXTRACTION.md](docs/ASSET_EXTRACTION.md) | Asset extraction workflow |
| [docs/BASELINE.md](docs/BASELINE.md) | Baseline snapshot |
| [NOTICE](./NOTICE) | Third-party dependencies and copyright boundaries |

---

## Related Files

- Licence full text: [`LICENSE`](./LICENSE)
- Third-party dependencies and copyright boundaries: [`THIRD-PARTY.md`](./NOTICE)
- How to contribute: [`CONTRIBUTING.md`](./CONTRIBUTING.md)
- Vulnerability reporting: [`SECURITY.md`](./SECURITY.md)
- Community code of conduct: [`CODE_OF_CONDUCT.md`](./CODE_OF_CONDUCT.md)
- Handover notes and current state: [`HANDOFF.md`](./HANDOFF.md), [`PROGRESS.md`](./PROGRESS.md)
- Development conventions: [`AGENTS.md`](./AGENTS.md)
- Chinese version: [`README.md`](./README.md)
