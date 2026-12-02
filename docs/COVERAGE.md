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
| wikiDialog | `tarotbookwikidialog` | 否（BLOCKED） | 不可降级 CAB（read_str out of bounds） |
| mail | `tarotbookmaildialog` | 是 |  |
| star | `tarotbookstarpanelpage` | 是 |  |
| reward | `tarotbookquestrewardpage` | 是 |  |

- **十态覆盖：8/10**（1 个缺失，全部属不可降级 CAB）

## 全量资产覆盖率（分母 = sqlite `container_l LIKE '%tarotbook/%'`）

| 维度 | 全量（分母） | 导出/已转译（分子） | 覆盖率 | 差集说明 |
|---|---:|---:|---:|---|
| `.prefab` | **124**（手册 §0.6.2） | **123/123 导出** | **94.4%**（对 124 口径） | 4 个不可降级 CAB |
| `.anim` / `AnimationClip` | **158** / **371**（§0.6.2） | **361 已登记** | — | 详见 `docs/ANIMATION_GAPS.md`（待 M5）|
| `Sprite` | **771**（§0.6.2） | 待 M2 导出原始 PNG | — | 见 T-M2-01 |
| `Texture2D` | **683**（§0.6.2） | 待 M2 导出原始 PNG | — | 见 T-M2-01 |
| `Material` | **279**（§0.6.2） | 34 个已分级（M1-05） | **~12%** | 见 T-M6 |
| `Animator` | **136**（§0.6.2） | 待 M5 读 controller 状态机 | — | 见 T-M5 |
| `Mesh` | **10**（§0.6.2） | 待导出 | — | 见 T-M3 |
| **合计条目** | **10324**（§0.6.2） | — | — | — |

### 覆盖率提醒（§0.6.2）

- M2 素材：全量 Sprite + Texture2D = 771 + 683 = **1454**，当前仅导出 123 个 prefab（不含贴图）。M2 完成后分子 = 771 Sprite + 683 Texture2D。
- M5 动画：全量 .anim = **158**，AnimationClip = **371**。当前已登记 361 条。
- M6 材质：全量 Material = **279**。当前已分级 34 个（~12%）。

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