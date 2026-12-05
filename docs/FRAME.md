# 帧耗时基线（R-AMP-16）

> 手册 §15：**任何 UI 帧超 16ms 必须定位到具体节点，不许「大概有点卡」。**
>
> 机器判定原文写作「Flutter DevTools 帧耗时」——那是人工操作，没有可跑的命令。
> 这里用 `test/frame_probe_test.dart` 包住真实 `NodePainter.paint()` 计时，
> 由 `tool/gate_frame.dart` 现场跑探针并校验。

## 测量口径

| 项 | 值 |
|---|---|
| 被测对象 | `NodePainter.paint()` 录制 `1920×1080` 一帧的 CPU 成本 |
| 预热 | 3 次（消掉首帧 JIT 噪声） |
| 采样 | 9 次，取**中位数**（均值会被偶发 GC 拉偏） |
| 预算 | 16.0 ms |
| **不覆盖** | GPU 光栅化与纹理上传——这部分需要真实浏览器 + DevTools，本机测试环境测不到 |

**这不是端到端帧耗时**，是单帧绘制命令录制的回归基线。它确定、可复现、
能定位到态与节点；GPU 侧的真实帧耗仍须在浏览器里用 DevTools Performance 复核。

## 实测（2026-12-05）

<!-- BEGIN:generated frame-table -->

> 本表由 `tool/gen_doc_tables.dart` 从 `build/frame_profile.json` 生成。
> 采样时间 2026-12-05T12:30:17（UTC）。节点/贴图/sliced/tiled/filled 是确定值；
> **耗时是测量值，重跑会变**，不要拿它当固定基线。

| 状态 | 节点 | 贴图 | tiled | sliced | 中位耗时 |
|---|---:|---:|---:|---:|---:|
| entrance | 342 | 57 | 2 | 31 | 2.23 ms |
| catalog | 457 | 82 | 12 | 56 | 3.79 ms |
| bookletCover | 410 | 53 | 0 | 53 | 0.81 ms |
| bookletPage | 410 | 53 | 0 | 53 | 0.77 ms |
| talk | 271 | 56 | 19 | 39 | 0.88 ms |
| mail | 118 | 16 | 0 | 9 | 0.45 ms |
| star | 147 | 35 | 1 | 20 | 0.21 ms |
| **reward** | 336 | 62 | 2 | 40 | **4.69 ms** |
| wikiDialog | 246 | 32 | 6 | 23 | 0.41 ms |
| wikiError | 246 | 32 | 6 | 23 | 0.43 ms |

<!-- END:generated frame-table -->
十态全部 ≤16ms，**当前无超预算态**，故不需要 §15.4 的逐节点归因。
下面记录最贵态的成因，作为回归参照。

## 最贵态成因：reward 4.02ms

| 项 | 内容 |
|---|---|
| 超时节点 | 无（未超预算）。最贵子树是 `n-0005`（`CommonBgPatternCross`，tiled）与 `n-0010`（`UI_Noise_10_Withmask.TGA`，simple，4137×900 超采样图） |
| 根因 | `n-0005` 的 tiled 背景按 11×11 分块逐块 `drawImageRect`，每块前 `saveLayer(rect)` 隔离 alpha（`0.0314`）——121 次 `saveLayer` 是主要成本；`n-0010` 是一张覆盖全屏的噪声图，`FilterQuality.medium` 缩放成本固定 |
| 处置 | 保留现状。tiled 分支曾试过 `ImageShader` 一次性铺满，实测使参考对比从 97.74% 掉到 75.34%——**像素正确性优先于这 4ms**，且 4.02ms 远低于预算 |
| 重跑门禁 | `gate_geometry` → `maxError=0.0000`（未变）；`gate_pixel --scene s1` → `diff=0`（未变） |

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_frame.dart --json
flutter test test/frame_probe_test.dart
```

## 回归约定

- 中位耗时超过 16ms 的态，必须在本文件按 §15.4 补齐「超时节点 / 根因 / 处置 / 重跑门禁」四要素，否则 `gate_frame` 直接 FAIL。
- 优化后必须重跑 `gate_geometry` 与 `gate_pixel`——性能改动最容易连带改视觉。
- 改 `frame_probe_test.dart` 的采样数或预算值属改基准，需在 `ACCEPTANCE.log` 记账。
