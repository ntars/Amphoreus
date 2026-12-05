# 覆盖率报告（COVERAGE）

> 本节写明每一项的分母、分子与差集清单。禁止把百分比单独写在文档里而不写分母（R-AMP-13）。

## 十态主页面覆盖率

| 状态 | prefab 名 | 导出？ | 说明 |
|---|---|---|---|
| entrance | `tarotbookmainentrancepage` | 是 |  |
| catalog | `tarotbookrealmainpage` | 是 |  |
| bookletCover | `tbbookletcoverpagecontent` | 是 |  |
| bookletPage | `tbbookletbasicpagecontent` | 是 |  |
| talk | `tarotbookmimitalkpage` | 是 |  |
| wikiDialog | `tarotbookwikidialog` | prefab 否（BLOCKED） | prefab CAB 不可降级（`read_str out of bounds`）；状态 JSON 另有 246 节点，不是 prefab 直出，见 BLOCKED.md |
| wikiError | `tarotbookwikierrordialog` | 是 | 246 节点，与 wikiDialog 数据不同（nodes hash `9f1f18e36339` vs `37140a38fc9d`），不是副本 |
| mail | `tarotbookmaildialog` | 是 |  |
| star | `tarotbookstarpanelpage` | 是 |  |
| reward | `tarotbookquestrewardpage` | 是 |  |

- **十态覆盖：9/10 状态 JSON 齐备**（wikiDialog / wikiError 均在 `app/data/states/`）；
  **prefab 直出 9/10**——`wikiDialog` 的 prefab 因不可降级 CAB 缺失，
  状态 JSON 由其余解包数据重建，见 `docs/BLOCKED.md`。
  旧版写「8/10」漏计了 wikiError，已按现场数据修正。

## 全量资产覆盖率（分母 = sqlite `container_l LIKE '%tarotbook/%'`）

| 维度 | 全量（分母） | 导出/已转译（分子） | 覆盖率 | 差集说明 |
|---|---:|---:|---:|---|
| `.prefab` | **124**（手册 §0.6.2） | **123/123 导出** | **94.4%**（对 124 口径） | 4 个不可降级 CAB |
| `.anim` / `AnimationClip` | **158** / **371**（§0.6.2） | **361 已登记** | **97.3%**（对 371 clip） | 详见 `docs/FIDELITY.md` §3 与 `docs/UNBOUND.md`|
| `Sprite` | **787**（`asset_index.json`） | 241 已导出 | **30.6%** | 见 T-M2-01 |
| `Texture2D` | **698**（`asset_index.json` 唯一名） | **408 已导出 PNG** | **58.5%** | 差集 290 个在加密 bundle（read_str out of bounds）；见 `app/data/texture_coverage.json` |
| `Material` | **281**（`asset_index.json`） | 34 个已分级（M1-05） | **12.1%** | 见 T-M6 |
| `Animator` | **139**（`asset_index.json`） | 待 M5 读 controller 状态机 | — | 见 T-M5 |
| `Mesh` | **11**（`asset_index.json`） | 待导出 | — | 见 T-M3 |
| **合计条目** | **10407**（`asset_index.json`） | — | — | — |

### 覆盖率提醒（§0.6.2）

- M2 素材：全量 Sprite + Texture2D = 787 + 704 = **1491**，当前 Sprite 导出 241、Texture2D 原始 PNG 未导出。M2 完成后分子 = 787 Sprite + 704 Texture2D。
- M5 动画：全量 .anim = **158**，AnimationClip = **371**。当前已登记 361 条（97.3%）。
- M6 材质：全量 Material = **281**。当前已分级 34 个（12.1%）。

## 差集清单（T-M1-06 未导出的 4 个 prefab）

- `tarotbookwikidialog`（状态：wikiDialog）— 不可降级 CAB，需 Windows VM / SRStudio / CAB 逆向

### 导出但不在十态映射中的 prefab（115 个）
- `tarotbookbtnauto`
- `tarotbookbtnclose`
- `tarotbookbtngotoread`
- `tarotbookcard06element`
- `tarotbookcard08element`
- `tarotbookcardlevelupdialog`
- `tarotbookenergyhintdialog`
- `tarotbookmainentrancebtnswitch`
- `tarotbookrewardtoptabarea`
- `tarotbooksptalkpage`
- `tarotbooktalkinfoitem`
- `tbbookbtnarrowright`
- `tbbookletcharacterpagecontent`
- `tbbookletmaincatalogcontent_1`
- `tbbookletsubcatalogcontent`
- `tbbooklettemplate2pagercontent`
- `tbbooklettemplate4pagercontent`
- `tbbooklettemplate5pagelcontent`
- `tbmainbookstorypagepanel`
- `tbmimitalkbtnchoose`

## 机器判定（`gate_coverage`，判据 13）

分母一律取 `assets/data/asset_index.json.byType`，不取本文手写的数字；分子取自
运行时数据文件，本文只做解释。本文数字若与索引不一致，以索引为准并视为文档缺陷。

| 维度 | 分子来源 | 分母来源 | 阈值 | 实测 |
|---|---|---|---:|---:|
| M2 Sprite | `app/data/asset_manifest.json.totalSprites` | `asset_index.json.byType.Sprite` | ≥30% | 241/787 = 30.6% PASS |
| M5 AnimationClip | `app/data/asset_map.json.anims.length` | `asset_index.json.byType.AnimationClip` | ≥24% | 361/371 = 97.3% PASS |
| M6 Material | `app/data/materials.json.length` | `asset_index.json.byType.Material` | ≥12% | 34/281 = 12.1% PASS |

Texture2D 原始 PNG 尚未单独导出，记 0/704 = 0.0%，作为差集如实列出；sprite PNG
是运行时切片，不能顶替原始贴图计入分子。该维度没有阈值，不参与 PASS/FAIL 判定，
但必须留在报告里，否则「30% 达标」会掩盖另一半素材完全没做的事实。

## PWA 预缓存引用闭包（判据 10 / R-AMP-21）

> 更新 2026-12-05。此前记录的「54 个 unresolved sprite」是**命名规范化不完整**
> 造成的假缺口，不是源缺失。

**真实分母**：十态 JSON 节点里 `img.sprite/texture` 非空的引用共 **1186** 个节点、
**235** 个唯一 sprite key、**239** 个唯一实际文件。

**分子**：`img.file` 直接给出的真实文件 1186/1186 命中；按官方命名规则
（小写 + `@`→`-` + `_`→`-` + `.TGA`→`-tga`）由 key 反推 235/235 命中。

| 口径 | 分母 | 命中 | 覆盖率 |
|---|---:|---:|---:|
| 节点级引用（`img.file`） | 1186 | 1186 | **100.00%** |
| 唯一 sprite key | 235 | 235 | **100.00%** |
| 唯一实际文件 | 239 | 239 | **100.00%** |

**旧 46/52/54 缺失的根因**：`Outline2px@3x` 在文件名里是 `outline2px-3x`、
`UI_FrameGlow_03` 是 `ui-frameglow-03`、`UI_Noise_10_Withmask.TGA` 是
`ui-noise-10-withmask-tga`。用原始 key 直接比对必然全部落空。

**预缓存清单**：`web/precache-manifest.json` 由 `tool/gen_precache_manifest.py`
生成，含 450 条 URL（239 sprite + 10 态 JSON + 字体 + clips + 入口）。


## Texture2D 原始 PNG 导出（判据 13 / M2 收官）

> 更新 2026-12-05。此前 `gate_coverage` 把 `texturePct` **硬编码为 0.0**
> （注释「尚未单独导出」），文档抄了同一个 0。实际 `build/mhy_textures/`
> 已有官方导出的 Texture2D PNG，覆盖率不是 0。

**分母**：`asset_index.json` 里 `type=Texture2D` 的 **698** 个唯一名（704 条记录，
6 条重名）。

**分子与导出方式**：`tool/export_mhy_texture.py` 从官方 CAB 直读
（手写 `Texture2D.Read` 布局，支持 RGBA32/DXT1/DXT5/BC6H/BC7），
再用 `tool/gen_texture_coverage.py` 与分母对照：

| 口径 | 分母 | 已导出 | 覆盖率 |
|---|---:|---:|---:|
| Texture2D 唯一名 | 698 | **408** | **58.5%** |

**差集（290 个）**：全部位于加密 bundle，UnityPy 与手写解析器均报
`read_str out of bounds` / `字符串长度非法`，无法降级读取。这是源侧限制，
不是导出脚本缺陷。逐条清单见 `app/data/texture_coverage.json.missingList`。

**复现**：
```
python3 tool/export_mhy_texture.py --dir <block 目录> --out build/mhy_textures
python3 tool/gen_texture_coverage.py
dart run tool/gate_coverage.dart
```

**防手改**：`gate_coverage` 校验 `numerator <= denominator`、
`exported 条数 == numerator`、`numerator + missing == denominator`——
把数字改成 999 会让门禁报 `textureNum 999 > denominator 698` 并退出 1。

