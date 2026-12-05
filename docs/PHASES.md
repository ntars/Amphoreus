# 阶段出口证据（R-AMP-01）

> 手册 §0.3：切换阶段的条件是「入口条件满足 + 出口证据齐全 + 交接写完」，
> 任一不满足就停在原阶段。本表逐阶段列出出口标准的**实测证据**。
>
> 证据只认三要素：**命令 → 退出码 → 关键行（含具体数字）**。
> 「已实现」「通过」「看着差不多」不算证据（R-AMP-19）。
> `gate_evidence` 校验本表结构与本文件的数字，缺失或退化即 FAIL。

| 阶段 | 出口标准 | 命令 | 退出码 | 关键行 |
|---|---|---|---|---|
| M0 | `flutter build web` 成功 + 门禁全绿 + `attic/` 已建 | `dart run tool/gate_all.dart` | 0 | `ALL PASS gates=24 failed=0` |
| M1 | 十态 prefab 节点树解析；124 prefab / 158 `.anim` 登记；COVERAGE 写明分母与差集 | `dart run tool/gate_coverage.dart` | 0 | `total=10407 sprite=241/787 clip=361/371 material=34/281` |
| M2 | 素材清单校验退出 0，`missing.json` 为空 | `dart run tool/gate_assets.dart` | 0 | `manifests=250 missing=0` |
| M3 | 十态几何 AABB 误差 ≤1px 且有具体数字 | `dart run tool/gate_geometry.dart` | 0 | `states=10 maxError=0.0000` |
| M4 | 十态导航全通 + Escape 回退全通 | `dart run tool/gate_nav.dart` | 0 | `states=10 edges=22 reachable=20 declaredUnreachable=2 sourcedMissing=0` |
| M5 | 采样帧误差 ≤0.1px，与参照版逐帧差异率 = 0 | `dart run tool/gate_anim.dart` | 0 | `clips=83 maxError=0.0000 missingSource=0` |
| M6 | 每个材质有 A/B/C 等级与差异说明，不许只写「已实现」 | `dart run tool/gate_materials.dart` | 0 | `materials=34 graded=34 docRows=34` |
| M7 | 同机同浏览器差异率 = 0；PWA 离线全量可用；模拟层同种子同结局 | `dart run tool/gate_pixel.dart --scene s1` | 0 | `diff=0 total=2073600 tolerance=0 browserPin=match` |
| M7 | PWA 缓存覆盖引用闭包 | `dart run tool/gate_pwa.dart` | 0 | `cached=450 offline=450 referencedSprites=235 resolvedSprites=235 coverage=100.00%` |
| M7 | 种子 → 结局确定性 | `dart run tool/gate_sim.dart` | 0 | `seeds=10 runs=100 distinctEndings=10 paramWritePaths=0` |

## 覆盖率声明（§0.4 第 13 条）

| 阶段 | 声明下限 | 实测 | 门禁 |
|---|---|---|---|
| M2 素材 | ≥30% | Sprite 241/787 = **30.6%**；Texture2D 408/698 = **58.5%** | `gate_coverage` |
| M5 动画 | ≥24% | AnimationClip 361/371 = **97.3%** | `gate_coverage` |
| M6 材质 | ≥12% | Material 34/281 = **12.1%** | `gate_coverage` |

## 未满足的出口标准（不得据此进入下一阶段）

见 `docs/BLOCKED.md`。当前阻塞不影响已通过项：290 个 Texture2D 与 wikiDialog prefab
属加密 bundle 源侧限制，已在覆盖率差集中如实计入，未以占位图或编造数据替代。

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_evidence.dart --json
dart run tool/gate_all.dart 2>&1 | tail -1
```
