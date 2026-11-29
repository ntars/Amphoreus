# 第 9 轮：全量扫描结论

脚本：`tools/scan_all.mjs`（`--strict` 时 BLOCKED/GAP 也返回 1）
产物：`docs/AUDIT_FULL.md`（人读）、`docs/AUDIT_FULL.json`（机读）
生成时间随每次重跑刷新，本文只记录**判定理由和结论**，数字以重跑为准。

## 现状一句话

10 个状态、2983 个节点全部有几何证据（`verify_geometry` 逐态 1px 内通过），
书页/纸张/金框/图标/文字都能画出来；剩下的缺口集中在**游戏内网格与材质**（Spine、Graphic、material）
和**运行时数据**（本地化正文），不是布局。

## 已消费的组件（有渲染分支）

| 组件 | 节点数 | 落点 |
|---|---|---|
| Image | 1186 | `app/js/image.js`，含 Simple/Sliced/Tiled/Filled 四档 |
| Text | 166 | `app/js/text.js`，字体 `app/fonts` 的 RPG_CN |
| Mask | 160 | `app/js/mask.js`，rect / rect-round / sprite 三形态 |
| CanvasGroup | 850 | `app/js/canvasgroup.js`，alpha / interactable / blocksRaycasts |
| Layout | 715 | 编译期烘焙成绝对坐标（`baked`），运行时不做二次排版 |
| Button | 72 | 编译期记录 targetGraphic 与 transition，交互未接（见 GAP） |

## BLOCKED（19 条）：解包内没有可还原的数据

1. **material 全空**（361 处 Image 的 `material` 是空字符串，`dump/` 无 `_materials.json`）
   → 磨砂玻璃、模糊、描边这类 Shader 效果无法还原。这是硬证据，不是没做。
2. **本地化正文拿不到**。`dump/_textmap.json` 是 `textmap/1`，373708 条，**键是数字 hash**；
   而 Text 组件的 `localizationKey` 是名字（`UIText_TarotBook_...`）。
   两者之间没有映射表，130 个带键文本命中 0。只有 15 个 Text 自带正文，能显示。
3. **Spine 7 个节点**（`bookletCover`/`bookletPage` 的 `Left|Right/SpinePge`、`talk` 的 `Fill/Spine`）
   是 `SkeletonGraphic`：`app/data/spine.json` 里确实有 bones/slots/attachments/animations，
   但它是**顶点网格动画**，DOM + CSS 无法表达；渲染需要 canvas/WebGL 的 mesh 管线。
   视觉影响可控：其 attachment 引用的就是书页纸张贴图（`TarotBookChartBookPaperBgLeft`），
   这层纸我们在 `image.js` 里已经画了。
4. **Graphic 35 个节点**（`BookPro/Page0-7`、`NextPageClip`、`TurnPageClip`、`Bg/InnerOutline`、
   `Bg/ScanEff`、`Scanline`、`BgGlow`）是自绘网格，`sprite`/`texture` 全空，没有贴图可贴。
5. **6 个状态没有动画源**：`entrance/mail/reward/talk/wikiDialog/wikiError` 的 bindings 里 0 个 clip。
   全库 37 个 clip 只落在 bookletCover(3)/bookletPage(3)/catalog(14)/star(2)。
   这不是「有资源没绑上」，是解包里这些 prefab 就没有 `.anim`。
6. **两张遮罩贴图不存在**：`ComCircle30`、`RoundCornerFrame` 在 65G 解包内 `find` 零命中。
7. **star 态只有 147 节点**：`StarContent` 未实例化，`StarPanel` 19 条曲线只绑上 3 条。

## GAP（2 条）：能力缺口，未开工

- `img.raycast` 52 处：没有命中测试。
- `hit` 124 处：可点区域没接事件。

两者同属交互层。当前只做静态构图复刻，所以留空并记账，不用假 hover 掩盖。

## DEAD（13 个）：从入口 import 图不可达

JS：`effects/fsm/fx/glitch/input/save/spine/spine_render`；
CSS：`app.css/booklet.css/booklet3d.css/clips.css/spine.css`。
其中 `app.css` 的 `@font-face` 与 `#devnav` 已迁到 `app/css/base.css` 并接入入口，
其余文件是历史产物，保留但不加载（AGENTS 禁止改旧 `web/codex*`，没禁止留档）。

## 引导层常显（NOTE，21 条）

`GoToPanel/HintPanel/DownloadHint/ProgressHint/WaitIcon` 在 dump 里 alpha=1，
但语义是「点击后才出现」。是否隐藏取决于交互状态，**不手调 opacity**——
那属于凭空猜布局。catalog 里那块蓝色「前往查看」+ 大光标就属于这一层。

## 重复贴图（NOTE，3 组，sha256 相同）

`UI_FrameGlow_03 = UI_Glow_06`、`WhiteBG = UI_WhiteBG`、`CircleGlow_01 = CircleGlow_06_Sliced`。
同一张图被两个名字引用，登记两次是正确的（sprite 名不同），只是打包时可以去重。
