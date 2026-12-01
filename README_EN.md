# Amphoreus · "As I Have Written"

![version](https://img.shields.io/badge/version-0.0.1-blue)
![platform](https://img.shields.io/badge/platform-Web%20(Flutter)-blue)

A Web recreation of the "As I Have Written" interface (the "ten states"), plus a seedable,
replayable, lockable world-simulation layer.

## Notice

- This is an **unofficial fan work**.
- This is a **research recreation** for studying Flutter Web rendering and game UI structure.
- This project is **not for commercial use**.
- This project has **no affiliation, sponsorship, or endorsement** relationship with miHoYo / HoYoverse.
- Game assets are **copyright miHoYo**; the repository contains no asset binaries. See [NOTICE](NOTICE).
- `RPG_CN.ttf` is **not MIT-licensed**; see [NOTICE](NOTICE).

## Status

See [PROGRESS.md](PROGRESS.md) for the current milestone and breakpoint, [TODO.md](TODO.md) for the task tree.

**Nothing is claimed "done" before M1 passes** (manual chapter 0 hard rule).

## Quick start

```bash
flutter pub get
dart run tool/build_assets.dart --src "$AMPHOREUS_SRC" --out assets   # assets are extracted locally, never committed
dart run tool/gate_all.dart
flutter run -d chrome
flutter build web --release --pwa-strategy offline-first
```

## License

| Layer | License | File |
|---|---|---|
| Code (`lib/` `tool/` `test/`) | Apache-2.0 | [LICENSE](LICENSE) |
| Original docs | MIT | [LICENSE-MIT](LICENSE-MIT) |
| Game assets, `RPG_CN.ttf` | © miHoYo, not covered above | [NOTICE](NOTICE) |
