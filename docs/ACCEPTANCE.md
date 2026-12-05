# 验收清单（§16.3）

> 手册 §0.4 的 12 条判据 + 第 13 条（覆盖率）。每条都对应一个可跑的退出码，
> 不是勾选框。数字全部来自 `dart run tool/gate_all.dart` 现场输出。

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_all.dart 2>&1 | tail -1
# ALL PASS gates=37 failed=0
```

## 12 条判据

| # | 判据 | 门禁 | 实测 |
|---|---|---|---|
| 1 | 十态能开、能互跳、能回退 | `gate_nav` | `states=10 edges=22 reachable=20 declaredUnreachable=2 sourcedMissing=0` |
| 2 | 十态几何 AABB ≤1px，逐态有数字 | `gate_geometry` | `states=10 maxError=0.0000`（阈值 1.0） |
| 3 | 贴图全原名原图，无占位无替代无截图 | `gate_screenshots` + `gate_sprites` | `spriteRefs=1186 traced=235 violations=0 trackedAssets=0`；`verified=181 identical=147 visualIdentical=34 unresolved=54` |
| 4 | 字体 `RPG_CN.ttf`，字形 ±1px | `gate_font_glyphs` | `charsNeeded=173 cmapSize=41024 missingGlyphs=0` |
| 5 | 动画 clip 全源采样，可播 | `gate_anim` + `gate_anim_curves` | `clips=83 maxError=0.0000 missingSource=0`；重采样 39 clip / 6818 点 / 最大误差 0.0000 |
| 6 | 34 材质逐一分级 + 差异说明 | `gate_materials` | `materials=34 graded=34 docRows=34 failed=0` |
| 7 | 迁移边全有源码出处 | `gate_nav` | `sourcedMissing=0` |
| 8 | 同种子 100 次单哈希 | `gate_sim` | `seeds=10 runs=100 distinctEndings=10` 每种子单哈希 |
| 9 | 开始后只能改倍速 | `gate_sim` + `gate_seed --frozen` | `paramWritePaths=0 speedInvariant=true`；19 个源码文件零违规 |
| 10 | PWA 断网十态全开 | `gate_pwa` | `cached=450 offline=450 coveragePercent=100.00 states=10` |
| 11 | 同机同浏览器 `diff=0` | `gate_pixel` | `scene=s1 diff=0 total=2073600 tolerance=0 browserPin=match` |
| 12 | 三处声明六项事实一致 | `gate_notice` | `sources=3 facts=6 mismatches=0` |

## 第 13 条：覆盖率不低于声明值

| 阶段 | 下限 | 实测 | 门禁 |
|---|---|---|---|
| M2 素材（Sprite） | ≥30% | 241/787 = **30.6%** | `gate_coverage` |
| M2 素材（Texture2D） | — | 408/698 = **58.5%**（差集 290） | `gate_coverage` |
| M5 动画 | ≥24% | 361/371 = **97.3%** | `gate_coverage` |
| M6 材质 | ≥12% | 34/281 = **12.1%** | `gate_coverage` |

M6 的 12.1% 贴着下限。这不是「达标就完事」——手册 §0.6.2 明确说
「门禁全绿而覆盖率 12%，是这套判据体系最大的盲区」，分母修正在 T-M1-06。

## 34 个门禁脚本（37 项调用）

| 门禁 | 手册条目 | 关键指标 |
|---|---|---|
| `gate_acceptance` | 0A.6 防改门禁 | `files=66 gateScripts=26 problems=0` |
| `gate_assets` | R-AMP-04 | `manifests=250 missing=0` |
| `gate_screenshots` | R-AMP-14 / R-AMP-03 | `traced=235 violations=0 trackedAssets=0` |
| `gate_version` | R-AMP-02 | `version=0.0.1 checkedFiles=3 problems=0` |
| `gate_canon` | R-AMP-22 | `collections=18 canon=5 wiki=7 design=6 sources=10` |
| `gate_handoff` | R-AMP-20 | `sections=4 commands=2 quantified=true` |
| `gate_lint` | §16.1 | `prints=0 todoUnregistered=0 analyze=clean` |
| `gate_blocked` | R-AMP-15 | `rows=7 topics=5 columns=4` |
| `gate_evidence` | R-AMP-01 / R-AMP-19 | `phases=8 evidenceRows=10 banned=0` |
| `gate_frame` | R-AMP-16 | `states=10 budgetMs=16 worstMs=3.95 overBudget=0` |
| `gate_sprites` | 判据 3 | `verified=181/235 coverage=77.0%` |
| `gate_bundle` | 运行时镜像 | `declared=5 mirrored=372 drift=0 fontBytes=12125028` |
| `gate_notice` | R-AMP-13 | `sources=3 facts=6 mismatches=0` |
| `gate_seed` | R-AMP-09 | `seeds=10 invalid=0 hash=56c320b8…` |
| `gate_seed --frozen` | R-AMP-10 | `scanned=19 violations=0` |
| `gate_save` | R-AMP-11 | `roundtrips=5 bytes=4338 drift=0` |
| `gate_geometry` | R-AMP-06 | `states=10 maxError=0.0000` |
| `gate_anim` | R-AMP-17 | `clips=83 maxError=0.0000` |
| `gate_anim_curves` | R-AMP-18 | `comparedClips=39 samplePoints=6818 worstError=0.0` |
| `gate_nav` | R-AMP-07 | `edges=22 sourcedMissing=0` |
| `gate_pixel` | R-AMP-05 | `diff=0 tolerance=0` |
| `gate_pwa` | R-AMP-21 | `cached=450 coveragePercent=100.00` |
| `gate_coverage` | §0.4 #13 | 四项覆盖率见上 |
| `gate_font_glyphs` | 判据 4 | `charsNeeded=173 missingGlyphs=0` |
| `gate_sim` | 判据 8/9 | `runs=100 distinctEndings=10 paramWritePaths=0` |
| `gate_materials` | 判据 6 | `graded=34 docRows=34` |

## 未达标项

| 项 | 现状 | 记在哪 |
|---|---|---|
| 290 个 Texture2D | 加密 bundle，源侧限制 | `docs/BLOCKED.md`、`docs/COVERAGE.md` |
| 54 个 sprite 像素未验证 | `unresolved=54`（77.0% 已验） | `docs/BLOCKED.md` |
| 214 个 ACL-only clip | 需解 `m_ACLClip` | `docs/BLOCKED.md` |
| wikiDialog prefab | 不可降级 CAB | `docs/BLOCKED.md` |
| `bookletPage → wikiDialog/talk` 两条边 | 出处缺失 | `docs/BLOCKED.md` |
| 18 孤儿 PNG | 解包有、十态用不到 | `docs/ORPHANS.md` |
| 124 条未精确解析曲线 | 宿主不在主 prefab 内 | `docs/UNBOUND.md` |

**这些不阻碍判据 1–13 通过**：它们影响的是「分母」（游戏全域 787 Sprite / 704
Texture2D / 281 Material），而不是「十态是否与官方一致」。

## 关于 `gate_pixel diff=0` 的口径

`diff=0` 是**同机同浏览器现场重渲染 vs 自身基线**逐像素一致（手册 §0.7 S1）。
它证明的是渲染确定性，**不是**与官方客户端逐像素相同——后者需要官方运行时的
渲染产物，本项目没有，也不声称有。`render_official_ref.py --compare` 是两个
独立实现的交叉验证（catalog 97.96% / entrance 99.67% / mail 97.84% /
reward 97.73% / star 97.85% / talk 97.73% / wikiDialog 与 wikiError 99.1%），
不是官方对拍。

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_all.dart 2>&1 | tail -1
flutter test 2>&1 | tail -1
dart analyze 2>&1 | tail -1
dart run tool/acceptance.dart --verify
```
