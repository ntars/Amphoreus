# 十态清单（§16.3）

> 数据源：`app/data/states/*.json`（由 `dart run tool/build_states.dart` 从解包 prefab 生成）。
> 本表所有数字由脚本从 JSON 现场统计，不是手写。

**合计 2983 个节点**，与手册 §5.3「2983 个节点全塞会撑爆」的分母一致。

<!-- BEGIN:generated states-table -->

> 本表由 `tool/gen_doc_tables.dart` 从 `build/frame_profile.json` 生成。
> 采样时间 2026-12-05T12:30:17（UTC）。节点/贴图/sliced/tiled/filled 是确定值；
> **耗时是测量值，重跑会变**，不要拿它当固定基线。

| 状态 | 节点 | 带图 | 带文本 | sliced | tiled | filled | rootId | 画布 |
|---|---:|---:|---:|---:|---:|---:|---|---|
| `catalog` | 457 | 204 | 15 | 56 | 12 | 2 | `n-0000` | 1920×1080 |
| `bookletCover` | 410 | 157 | 25 | 53 | 0 | 0 | `n-0000` | 1920×1080 |
| `bookletPage` | 410 | 157 | 25 | 53 | 0 | 0 | `n-0000` | 1920×1080 |
| `entrance` | 342 | 136 | 17 | 31 | 2 | 2 | `n-0000` | 1920×1080 |
| `reward` | 336 | 131 | 39 | 40 | 2 | 0 | `n-0000` | 1920×1080 |
| `talk` | 271 | 119 | 12 | 39 | 19 | 0 | `n-0000` | 1920×1080 |
| `wikiDialog` | 246 | 94 | 8 | 23 | 6 | 0 | `n-0000` | 1920×1080 |
| `wikiError` | 246 | 94 | 8 | 23 | 6 | 0 | `n-0000` | 1920×1080 |
| `star` | 147 | 67 | 6 | 20 | 1 | 0 | `n-0000` | 1920×1080 |
| `mail` | 118 | 27 | 11 | 9 | 0 | 0 | `n-0000` | 1920×1080 |
| **合计** | **2983** | **478** | — | — | — | — | — | — |

<!-- END:generated states-table -->

## 绘制顺序

Unity UGUI 的绘制顺序 = 层级 DFS 序，与 JSON 的 `order` 字段一致。
`layer` / `depth` **不参与排序**——这一点在 `lib/stage/stage.dart` 与
`test/render_probe_test.dart` 各有一处同源注释，防止后来者「按 depth 排一下更好看」。

## 图片模式（UGUI `Image.type`）

| 模式 | 语义 | 本项目实现 |
|---|---|---|
| `simple` | 直接拉伸到目标矩形 | `drawImageRect`，1:1 时 `FilterQuality.none` |
| `sliced` | 九宫格，边角不拉伸 | `_paintSliced`，按 Unity `RectOffset` 顺序 `l/b/r/t` 逐块绘制 |
| `tiled` | 平铺 | 逐块 `drawImageRect` + `saveLayer(rect)` 隔离 alpha |
| `filled` | 按 `fillAmount` 裁剪 | 裁剪后绘制 |

`tiled` 曾试 `ImageShader` 一次性铺满，实测参考对比从 97.74% 掉到 75.34%，
已回退——像素正确性优先。

## 导航

22 条迁移边（20 可达 + 2 声明不可达），其中 2 条不可达（`bookletPage → wikiDialog` /
`bookletPage → talk`）的出处缺失已登记在 `docs/BLOCKED.md`，不按节点名猜边（R-AMP-07）。

```bash
dart run tool/gate_nav.dart --json   # states=10 edges=22 reachable=20 declaredUnreachable=2
```

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_geometry.dart --json   # states=10 maxError=0.0000
dart run tool/gate_screenshots.dart --json # spriteRefs=1186 traced=235
python3 -c "
import json,glob
for f in sorted(glob.glob('app/data/states/*.json')):
    if '_trace' in f: continue
    d=json.load(open(f)); print(d['state'], len(d['nodes']))
"
```
