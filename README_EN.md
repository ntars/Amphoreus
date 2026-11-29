[简体中文](README.md) | [English](README_EN.md)

# Amphoreus · Tarot Book Web Recreation

> An unofficial fan project: a **local research recreation** of the "As I Have Written" / TarotBook interface from *Honkai: Star Rail*. Not for commercial use; no affiliation, sponsorship, or endorsement by miHoYo.

**Final goal**: run directly in the browser and install as a PWA; recreate the in-game interface 1:1 from extracted assets and source, with L1–L4 parity (geometry ≤1px, textures 100% original same-name assets, animation within per-frame thresholds, 100% core interaction paths); no placeholders or arbitrary substitutes; ship complete, runnable frontend source. Implementation is open (CSS / Canvas / WebGL, etc.) — acceptance judges the result, not the technique.

**Current status**: 10 P0 states runnable; E1 automated gates pass; **PWA not yet implemented**; E3 manual frame-by-frame sign-off and some capture/sign-off tasks are incomplete. **No pixel-perfect 1:1 claim is made.** See [docs/FIDELITY.md](docs/FIDELITY.md) for the itemized gap list.

## Run

```bash
python3 -m http.server 8080 --directory app
# or node tools/serve.mjs
# open http://localhost:8080/?state=entrance&debug=1
```

Ten states: `entrance`, `catalog`, `bookletCover`, `bookletPage`, `talk`, `wikiDialog`, `wikiError`, `mail`, `star`, `reward`.

## Assets and data

Layout, animation, and materials come from a locally installed game client and are **not distributed with this repository**. `app/assets/`, `dump/`, and `app/css/clips/` are generated locally and gitignored; the repo contains no in-game images, audio, or text tables. UI elements use extracted sprites directly whenever available; CSS handles only positioning, motion, and masking. Screen captures are never used as a render source.

## Verify

`node tools/run_all.mjs` (all gates); `node tools/verify_geometry.mjs --state wikiDialog --strict` (geometry ≤1px).

## Out of scope

Accounts, networking, combat, gacha, character progression, quest systems, production APIs; dedicated mobile touch layout is not supported yet. Root-level `main.py` / `amphoreus/` / `web/` are the earlier world simulator and are not part of this recreation's deliverables.

## Docs

[Fidelity gaps](docs/FIDELITY.md) · [Acceptance checklist](docs/ACCEPTANCE.md) · [States](docs/STATES.md) · [Baseline](docs/BASELINE.md) · [Asset extraction](docs/ASSET_EXTRACTION.md)

## License

Code and original docs are MIT-licensed; see [LICENSE](./LICENSE). Game assets and fonts remain the property of miHoYo; `RPG_CN.ttf` is not covered by MIT — see [NOTICE](./NOTICE).
