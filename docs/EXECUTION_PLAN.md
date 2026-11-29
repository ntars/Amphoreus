# 执行计划（依据《Amphoreus-开发手册》v2.x，2026-11-29）

手册唯一事实来源：`/Users/ntars/Temp/开发手册/Amphoreus-开发手册.md`（4926 行）。
本文件是本轮执行的**目标树 + 阶段门禁**，状态实时写入 `PROGRESS.md`。

## 0. 目标树

总目标（手册 1.0 成品契约）
├─ G1 可直接浏览器运行、10 个 state 可访问、PWA 可安装（23.4 / 23.4A）
├─ G2 L1 几何 ≤1px、L2 贴图 100% 官方同名同图、L3 动画逐帧达标、L4 主流程 100%（1.1）
├─ G3 无占位、无随意替代，差异逐项登记 `docs/FIDELITY.md`（R-AMP-07）
├─ G4 门禁全部 E1 化：命令 + 退出码 + 输出（17.15 / 17.16）
└─ G5 交接齐备：`PROGRESS.md` / `HANDOFF.md` / `.workbuddy/ops/{STATE.json,RUNLOG.md}` / `docs/ACCEPTANCE.md`（17.14）

## 1. 开工前实测基线（2026-11-29 20:4x，本机）

| 检查 | 实测 | 结论 |
|---|---|---|
| `node tools/run_all.mjs` | `PASS: 19/19` | 已覆盖的 19 项绿，但**未覆盖**几何/状态/矩阵/性能 |
| `node tools/env_check.mjs` | SyntaxError: `cdp.mjs` 无 `findChrome` 导出 → exit 1 | T0.5 实为坏 |
| `node tools/lib/cdp.test.mjs` | 未跑（`setViewport` 不存在） | T0.8 实为坏 |
| `node tools/verify_geometry.mjs --state wikiDialog --strict` | `ENV FAIL: dump/--state.json` | T4.9/T4.10 实为桩 |
| `node tools/verify_states.mjs` | `NOT IMPLEMENTED` exit 1 | T7.7 实为桩 |
| `node tools/smoke_matrix.mjs` | `browser.setViewport is not a function` exit 2 | T8 附属坏 |
| `node tools/verify_docs.mjs` | `FAIL 手册不可用`（指向已删的 `~/Downloads/...md`） | T8.4 实为坏 |
| `node tools/audit_gates.mjs` | FAIL：3 个脚本非门禁出口 | T8.5 实为坏 |
| `node tools/verify_materials.mjs` | `BLOCKED: materials/tarotbook …` exit 2（路径仍是已删除的 `exports/convert-all`） | T2.3/T6 坏 |
| `app/manifest.json` + `icons: []` | 手册 23.4A 要求 `manifest.webmanifest` + ≥1 真实 icon | PWA 未达标 |
| `serviceWorker.register` | 在 `app/js/pwa.js`，不在 `index.html` | 23.4A 未达标 |
| `.workbuddy/ops/` | 不存在 | 17.14 未达标 |
| `docs/MANUAL.md` | 不存在 | 17.17 未达标 |

> `tasks.json` 把上述卡片全标 `done`，但 E1 证据不成立。按 17.5「验证纪律」，一律 downgrade 为 `partial`/`broken` 后重修，不改断言凑绿。

## 2. 阶段顺序与门禁

| 阶段 | 入口条件 | 出口证据 | 主要卡 |
|---|---|---|---|
| M0 环境与基线 | 仓库可读、node≥22 | `env_check` exit 0；`cdp.test` 3/3 + 0 残留；`gate.test` 三态；`lint_tasks` exit 0 | T0.5 T0.8 T0.9 T0.6 T0.7 T0.10 |
| M1 数据 | — | **BLOCKED**（游戏本体已删，7.8）；现有 `dump/` 作为历史事实源，写入 `docs/BASELINE.md` | T1.x |
| M2 资产 | M0 | `build_sprites`/`build_fonts`/`build_materials` 可跑；`verify_assets`/`verify_materials` exit 0 | T2.1–T2.5 |
| M3 编译 | M2 | `build_layout --all` 10 产物；`check_layout` ≤1px | T3.1–T3.8 |
| M4 渲染 | M3 | `verify_geometry --all` 全 state ≤1px | T4.1–T4.10 |
| M5 动画 | M3 | `verify_clips` exit 0；`check_anim` 全绿；unbound 有登记 | T5.1–T5.9 |
| M6 特效 | M4 | `verify_materials` exit 0；`FIDELITY` 每 kind 一行 | T6.1–T6.8 |
| M7 交互 | M4 | `verify_states` PASS 10；`probe_interaction`/`probe_nav` exit 0 | T7.1–T7.7 |
| M8 验证 | M4–M7 | `run_all` 覆盖全部；`audit_gates`/`audit_no_screenshots`/`verify_docs` exit 0 | T8.1–T8.5 |
| M9 交付 | M8 | 23.4A PWA 6 条 + 23.5 文档 6 条 + `ACCEPTANCE.md` E3 表 + FIDELITY 交付行 | T9.1–T9.3 |
| M10 维护 | M9 | `build.mjs` 可重复、`perf.mjs` 达标、`diff_dump`/`migrate_dump` 有产出 | T10.1–T10.4 |

## 3. 规则 ID 冲突裁决（记入 `docs/DECISIONS.json`）

| 冲突 | 两侧原文 | 裁决 |
|---|---|---|
| 是否允许构建链 | 0.5「技术栈是 Vite + 纯前端」「`npm ci && npm run build`」 vs 3.2「构建：无」/ R-AMP-06 / 23.2「`test ! -e package.json`」 | 按 R-AMP-06 与 23.2 执行：**零依赖、零构建、原生 ESM**。0.5 的 Vite 表述为早期版本残留，登记为 `D-001` |
| M1 可否执行 | 第 7 章给 A/B 两条路径 vs 2.2/7.8「游戏本体与采集工具已删除」 | 按 7.8：`T1.1–T1.9` 保持 **BLOCKED**；已有 `dump/` 作为历史采集产物使用，`BASELINE.md` 记录采集时间与 schema 版本，`DECISIONS` 记 `D-002` |
| PWA 清单文件名 | 1.0 表「`manifest.webmanifest`」 vs 仓库现有 `app/manifest.json` | 以 23.4A 命令为准：产出 `app/manifest.webmanifest`，`index.html` 内 `rel="manifest"` 指向它，保留旧文件仅作兼容副本并登记 |

## 4. 每卡执行协议

A：目标 / 依据（规则 ID）/ 引用契约
B：改动清单 / 符号出处 / 预期影响
C：实际改动与决策记录
D：验证命令 / 预期退出码 / 实际输出 / 对账结论

D 段预期与实际不一致 → 本卡不算完成，不进下一阶段；同一规则 ID 连续违反 2 次 → 按 0A.4 熔断，重读唯一定义处换表达重做，并写入错误模式库。
