# 全量扫描报告

生成时间：2026-11-29T12:50:50.505Z

## 0. 概览

| 指标 | 数值 |
|---|---|
| 状态数 | 10 |
| 节点总数（编译） | 2983 |
| Image / Text / Mask | 1186 / 166 / 144 |
| 贴图 | 241 登记 / 235 被引用 / 缺文件 0 |
| 动画 | 37 clip / 802 曲线 / 1841 关键帧 |
| 字段判定 | consumed 27 · baked 10 · gap 2 · blocked 2 |
| 缺口 | BLOCKED 19 · GAP 2 · DEAD 11 · NOTE 42 |

## 0.1 扫描口径（10 项，全部由脚本重算，无人工读数）

1. **结构一致性**：dump 节点数 vs 编译产物节点数，逐态比对（含 supportRoots）。
2. **组件属性矩阵**：把 dump 的 6 类组件属性映射到编译字段，再 grep 现行模块判定 consumed / baked / blocked / gap。
3. **素材**：登记数、被引用数、缺文件、sha256 重复、Tiled/Sliced 分档。
4. **动画**：clip 数、曲线、关键帧、每态绑定率、未宿主 clip、缺失来源（按状态给反证）。
5. **遮罩**：形态（rect / rect-round / sprite）、类型、反向数、贴图遮罩的 sprite 是否登记。
6. **文字**：_textmap 规模、带 key 节点数、命中率、无 key 却有正文的节点。
7. **引导层**：路径命中 GoToPanel/HintPanel/DownloadHint 且 alpha≥0.9 的节点，列为「疑似常显」。
8. **产物洁净度**：从 app/index.html 出发解析 import 图，找未被引用的 JS/CSS/JSON。
9. **门禁状态**：check_anim / verify_masks / verify_geometry / verify_assets / audit_no_screenshots。
10. **缺口分级**：BLOCKED（缺数据）/ GAP（有能力缺口）/ DEAD（无用产物）/ NOTE（需人工判定）。

## 1. 每态结构

| 状态 | dump | 编译 | 一致 | 可见 | 父隐藏 | Image | Text | Mask | Layout | dev | 未解析图 | 越界 | alpha0 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| bookletCover | 410 | 410 | ✓ | 274 | 88 | 157 | 25 | 31 | 91 | 9 | 0 | 0 | 39 |
| bookletPage | 410 | 410 | ✓ | 274 | 88 | 157 | 25 | 31 | 91 | 9 | 0 | 0 | 39 |
| catalog | 457 | 457 | ✓ | 285 | 130 | 204 | 15 | 26 | 68 | 1 | 0 | 0 | 45 |
| entrance | 342 | 342 | ✓ | 198 | 100 | 136 | 17 | 1 | 104 | 2 | 0 | 0 | 14 |
| mail | 118 | 118 | ✓ | 99 | 14 | 27 | 11 | 3 | 18 | 3 | 0 | 0 | 8 |
| reward | 336 | 336 | ✓ | 184 | 112 | 131 | 39 | 12 | 103 | 4 | 0 | 0 | 10 |
| star | 147 | 147 | ✓ | 106 | 29 | 67 | 6 | 1 | 22 | 2 | 0 | 0 | 19 |
| talk | 271 | 271 | ✓ | 166 | 86 | 119 | 12 | 19 | 58 | 3 | 0 | 0 | 6 |
| wikiDialog | 246 | 246 | ✓ | 153 | 77 | 94 | 8 | 10 | 22 | 4 | 0 | 3 | 10 |
| wikiError | 246 | 246 | ✓ | 153 | 77 | 94 | 8 | 10 | 22 | 4 | 0 | 3 | 10 |

## 2. 组件属性 → 渲染器消费矩阵

consumed=现行模块真读；baked=编译期已折算；blocked=缺数据；gap=有能力缺口。

| 编译字段 | 判定 | 证据 | 消费模块 |
|---|---|---|---|
| `img.src` | consumed | background-image 来源 | fx.js, image.js, input.js, spine_render.js |
| `img.file` | consumed | loader 映射到 app/assets | fx.js, loader.js, spine_render.js |
| `img.mode` | consumed | Tiled 48 处 | — |
| `img.fill` | consumed | clip-path 按方向裁切 | image.js |
| `img.fillAmount` | consumed | 同上 | image.js |
| `img.slice` | consumed | border-image | image.js, input.js, spine_render.js |
| `img.size` | consumed | 动画写宽高 | anim.js, spine.js, text.js |
| `img.color` | consumed | background-color + multiply | anim.js, image.js, input.js, render.js, text.js |
| `img.colorAlpha` | baked | build_layout 已乘进 node.alpha | — |
| `img.aspect` | consumed | preserveAspect / border-image | image.js |
| `img.raycast` | gap | raycast=true 52 处 | — |
| `img.material` | blocked | dump 中 361 处 material 全空，无材质/模糊数据 | effects.js, fx.js |
| `text.raw` | consumed | innerText | text.js |
| `text.key` | blocked | 带 key 的 Text 130 个 | router.js |
| `text.font` | consumed | @font-face | text.js |
| `text.size` | consumed | font-size | anim.js, spine.js, text.js |
| `text.color` | consumed | color + alpha | anim.js, image.js, input.js, render.js, text.js |
| `text.align` | consumed | flex 对齐 | text.js |
| `text.lineSpacing` | consumed | line-height | text.js |
| `text.charSpacing` | consumed | letter-spacing | text.js |
| `text.preferred` | baked | dump 已给最终盒，无需再排 | — |
| `text.quads` | consumed | 逐字盒（供字形对齐） | text.js |
| `mask` | consumed | rect / sprite 分支 | mask.js, render.js |
| `maskKind` | baked | 与 mask 同义（编译期归一） | — |
| `maskType` | consumed | 经 smoothMask.type 读取 | — |
| `maskRadius` | baked | radius>0 0 处 | — |
| `maskSprite` | consumed | 纹理遮罩 | mask.js |
| `maskShow` | baked | showMaskGraphic=false 的节点 alpha 均为 0 | — |
| `reverseMask` | consumed | evenodd 挖洞 | mask.js |
| `smoothMask` | consumed | 纹理遮罩半径/反向 | mask.js |
| `layout` | baked | dump 已给 layout 结果盒，无运行时重排需求 | main.js |
| `layout.component` | baked | 同上 | — |
| `layout.fields` | baked | 同上 | — |
| `hit` | gap | hit 节点 124 个 | fsm.js, render.js |
| `alpha` | consumed | opacity | input.js, render.js |
| `selfAlpha` | baked | 与 alpha 的差仅来自父链 | — |
| `rot` | consumed | rotate 取负 | render.js |
| `scale` | consumed | scale | fx.js, render.js, spine_render.js, stage.js |
| `pivot` | consumed | transform-origin | render.js, spine_render.js |
| `clip` | baked | 全部为空数组 | spine_render.js |
| `order` | consumed | z-index | render.js |

组件出现频次（10 态累计）：

| 组件 | 节点数 | 属性 |
|---|---|---|
| CanvasGroup | 850 | type, alpha, interactable, blocksRaycasts, ignoreParentGroups |
| Layout | 715 | type, component, source, fields |
| Image | 1186 | type, sprite, spriteRect, border, texture, textureSize, imageType, fillMethod, fillAmount, preserveAspect, color, material, raycast, source |
| Mask | 160 | type, maskType, smoothMaskType, smoothMaskTypeCode, radius, reverseMask, showMaskGraphic, sprite, source |
| Button | 72 | type, interactable, source |
| Text | 166 | type, text, localizationKey, font, fontSize, color, alignment, lineSpacing, charSpacing, textQuads, preferredSize, source |
| Spine | 7 | type, skeletonDataPathId, source |
| Graphic | 35 | type, sprite, spriteRect, border, texture, textureSize, imageType, fillMethod, fillAmount, preserveAspect, color, material, raycast, source |

取值分布：Image.imageType〔Simple×793 Sliced×341 Tiled×48 Filled×4〕 Image.fillMethod〔4×1181 0×5〕 Mask.maskType〔SmoothMask×75 RectMask2D×59 Mask×26〕 Mask.smoothMaskType〔Texture×63 Rectangle×12〕 Text.alignment〔middleLeft×69 middleCenter×56 upperLeft×24 middleRight×10 lowerLeft×4 lowerCenter×2 lowerRight×1〕 Layout.component〔LayoutElement×405 HorizontalLayoutGroup×202 VerticalLayoutGroup×41 ContentSizeFitter×35 GraphicRaycaster×25 AspectRatioFitter×7〕 Layout.fields〔〕

## 3. 素材

未使用贴图 6 张：CircleSlice, TarotBookIconWaitLight, TarotBookIconWait, TarotBookChartCataTabBg, TarotBookCollectRewardMask, TarotBookRewardAvatarMask

重复（sha256 前 16 位相同）：UI_FrameGlow_03=UI_Glow_06；WhiteBG=UI_WhiteBG；CircleGlow_01=CircleGlow_06_Sliced

## 4. 动画

| 状态 | clip | 曲线 | 已绑定 | 未绑定 clip |
|---|---|---|---|---|
| bookletCover | 3 | 72 | 72 | — |
| bookletPage | 3 | 72 | 72 | — |
| catalog | 14 | 535 | 528 | — |
| entrance | 0 | 0 | 0 | — |
| mail | 0 | 0 | 0 | — |
| reward | 0 | 0 | 0 | — |
| star | 2 | 37 | 6 | — |
| talk | 0 | 0 | 0 | — |
| wikiDialog | 0 | 0 | 0 | — |
| wikiError | 0 | 0 | 0 | — |

无状态引用 clip（18）：Disabled, Highlighted, Normal, Pressed, Selected, TBBookletCatalogContent_FadeIn, TBBookletCatalogContent_FadeOut, TBBookletCoverPageContent_FadeIn, TBBookletCoverPageContent_FadeOut, TarotBookBookletBtn_FadeIn, TarotBookBookletPageRefresh_FadeIn, TarotBookBookletPageRefresh_FadeOut, TarotBookBookletTopBtn_FadeIn, TarotBookMailHintLoop, TarotBookRealMainPageIcon_Loop5, TarotBookRealMainPageIcon_Loop6, TarotBookSignLongPressNew, TarotBookStoryStarShow

## 5. 遮罩

形态：sprite×63 / rect×69 / rect-round×12；反向 7

类型：Texture×63 / RectMask2D×59 / Mask×10 / Rectangle×12

贴图遮罩 sprite：TarotBookBookDecoItem×2 / TarotBookChartCataTabBg×4 / TarotBookChartBookPaperBgLeft×14 / TarotBookChartBookPaperBg×11 / TarotBookNextPageBtnBg×8 / CircleSlice×6 / TarotBookIconWaitLight×1 / TarotBookIconWait×1 / ComCircle30×2 / GradualMini×1 / TarotBookRewardAvatarMask×1 / ComCircle36R×8 / TarotBookCollectRewardMask×1 / TarotBookCollectRewardNumbg×1 / ComCircleFrame36RFHD×1 / TarotBookMimiTalkPanelBg×1

## 6. 文字 / 本地化

- _textmap：schema textmap/1，373708 条
- 带 key 的 Text 节点：130，能在 textmap 命中：0
- 无 key 且有正文的节点：15

## 7. 缺口清单

| 级别 | 区域 | 说明 |
|---|---|---|
| BLOCKED | renderer | img.material：dump 中 361 处 material 全空，无材质/模糊数据 |
| BLOCKED | renderer | text.key：本地化键无 hash 映射，正文拿不到 |
| BLOCKED | renderer | Spine 组件 7 个节点没有渲染分支（build_layout 无 Spine 分支，节点被静默丢弃）：bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/PageFrame/Left/SpinePge / bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/PageFrame/Right/SpinePge / bookletPage:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/PageFrame/Left/SpinePge / bookletPage:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/PageFrame/Right/SpinePge / talk:TarotBookMimiTalkPage/Root/PanelContent/BookPanel/Frame/PageFrame/Right/SpinePge / talk:TarotBookMimiTalkPage/Root/PanelContent/BookPanel/Frame/PageFrame/Left/SpinePge …共 7 处 |
| BLOCKED | renderer | Graphic 组件 35 个节点没有渲染分支（build_layout 无 Graphic 分支，节点被静默丢弃）：bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/BookPage/BookPro / bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/BookPage/BookPro/Page7 / bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/BookPage/BookPro/Page6 / bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/BookPage/BookPro/Page5 / bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/BookPage/BookPro/Page4 / bookletCover:TarotBookBookletPage/Root/PanelContent/MainBookPanel/PagePanel/BookPage/BookPro/Page3 …共 35 处 |
| BLOCKED | anim | entrance 无任何绑定动画 |
| BLOCKED | anim | mail 无任何绑定动画 |
| BLOCKED | anim | reward 无任何绑定动画 |
| BLOCKED | anim | talk 无任何绑定动画 |
| BLOCKED | anim | wikiDialog 无任何绑定动画 |
| BLOCKED | anim | wikiError 无任何绑定动画 |
| BLOCKED | anim | entrance：bindings 中 0 个 clip；全库 37 个 clip 只落在 bookletCover(3) / bookletPage(3) / catalog(14) / star(2) —— 该 prefab 没有动画源 |
| BLOCKED | anim | mail：bindings 中 0 个 clip；全库 37 个 clip 只落在 bookletCover(3) / bookletPage(3) / catalog(14) / star(2) —— 该 prefab 没有动画源 |
| BLOCKED | anim | reward：bindings 中 0 个 clip；全库 37 个 clip 只落在 bookletCover(3) / bookletPage(3) / catalog(14) / star(2) —— 该 prefab 没有动画源 |
| BLOCKED | anim | talk：bindings 中 0 个 clip；全库 37 个 clip 只落在 bookletCover(3) / bookletPage(3) / catalog(14) / star(2) —— 该 prefab 没有动画源 |
| BLOCKED | anim | wikiDialog：bindings 中 0 个 clip；全库 37 个 clip 只落在 bookletCover(3) / bookletPage(3) / catalog(14) / star(2) —— 该 prefab 没有动画源 |
| BLOCKED | anim | wikiError：bindings 中 0 个 clip；全库 37 个 clip 只落在 bookletCover(3) / bookletPage(3) / catalog(14) / star(2) —— 该 prefab 没有动画源 |
| BLOCKED | mask | 遮罩贴图 ComCircle30 未登记（catalog/TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/BtnPanel/BtnGo/Frame/FrameBg/Fill2/Mask） |
| BLOCKED | mask | 遮罩贴图 ComCircle30 未登记（catalog/TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/BtnPanel/BtnGo/Frame/Highlight/Mas） |
| BLOCKED | text | 本地化键 130 个全部无法解析：_textmap 以数字 hash 为键，dump 只有名字键（示例 bookletCover:UIText_TarotBook_StoryTemplatePage_ToCata / bookletCover:DevUI_Page5 / bookletCover:DevUI_Page5） |
| GAP | renderer | img.raycast：无命中测试，点击层未实现（raycast=true 52 处） |
| GAP | renderer | hit：124 处可点区域未接事件（hit 节点 124 个） |
| DEAD | file | app/js/effects.js 未被入口引用 |
| DEAD | file | app/js/fx.js 未被入口引用 |
| DEAD | file | app/js/glitch.js 未被入口引用 |
| DEAD | file | app/js/save.js 未被入口引用 |
| DEAD | file | app/js/spine.js 未被入口引用 |
| DEAD | file | app/js/spine_render.js 未被入口引用 |
| DEAD | file | app/css/app.css 未被入口引用 |
| DEAD | file | app/css/booklet.css 未被入口引用 |
| DEAD | file | app/css/booklet3d.css 未被入口引用 |
| DEAD | file | app/css/clips.css 未被入口引用 |
| DEAD | file | app/css/spine.css 未被入口引用 |
| NOTE | guide | bookletCover TarotBookBookletPage/Root/PanelContent/FunctionPanel/Root/BtnPanel/HintPanel/Text alpha=0.902 text="点击书页继续" 常显（语义上是交互后才出现） |
| NOTE | guide | bookletPage TarotBookBookletPage/Root/PanelContent/FunctionPanel/Root/BtnPanel/HintPanel/Text alpha=0.902 text="点击书页继续" 常显（语义上是交互后才出现） |
| NOTE | guide | catalog TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/TextPanel/HintText alpha=1 text="DevUI_TipCon" 常显（语义上是交互后才出现） |
| NOTE | guide | catalog TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/IconPanel/Icon alpha=1 TarotBookIconCrystalMini 常显（语义上是交互后才出现） |
| NOTE | guide | catalog TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/BtnPanel/BtnGo/Frame/FrameBg/Fill1 alpha=1 ComCircleFrame30RFHD 常显（语义上是交互后才出现） |
| NOTE | guide | catalog TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/BtnPanel/BtnGo/Frame/FrameBg/Fill2 alpha=1 ComCircleFrame30RFHD 常显（语义上是交互后才出现） |
| NOTE | guide | catalog TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/BtnPanel/BtnGo/Frame/FrameBg/Fill2/Mask/Pattern alpha=1 PattenComLine1px 常显（语义上是交互后才出现） |
| NOTE | guide | catalog TarotBookRealMainPage/Root/PanelContent/GoToPanel/HintPanel/BtnPanel/BtnGo/TextPanel/Text alpha=1 text="载入" 常显（语义上是交互后才出现） |
| NOTE | guide | mail TarotBookMailDialog/Root/AutoMode/BtnFulScreen/BottomHintPanel/Text alpha=0.902 text="点击空白处继续" 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/ReadRewardPanel/LeftPanel/BtnPanel/HintPanel/HintText alpha=1 text="翻阅故事可获得" 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/ReadRewardPanel/LeftPanel/BtnPanel/HintPanel/RankPanel/Frame/Deco/Left alpha=0.9804 TarotBookComToastStarDeco 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/ReadRewardPanel/LeftPanel/BtnPanel/HintPanel/RankPanel/Frame/Deco/Right alpha=0.9804 TarotBookComToastStarDeco 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/ReadRewardPanel/LeftPanel/BtnPanel/HintPanel/RankPanel/ItemName alpha=1 text="「开拓者•记忆」的星魂×" 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/CollectRewardPanel/LeftPanel/HintPanel/RankPanel/FrameBg/Center alpha=1 TarotBookCollectRewardNumbg 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/CollectRewardPanel/LeftPanel/HintPanel/RankPanel/NumPanel/Num1 alpha=1 text="00" 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/CollectRewardPanel/LeftPanel/HintPanel/RankPanel/NumPanel/Slash alpha=1 text="/" 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/CollectRewardPanel/LeftPanel/HintPanel/RankPanel/NumPanel/Num2 alpha=1 text="00" 常显（语义上是交互后才出现） |
| NOTE | guide | reward TarotBookQuestRewardPage/Root/PanelContent/CollectRewardPanel/LeftPanel/HintPanel/HintText alpha=1 text="DevUI_HintTe" 常显（语义上是交互后才出现） |
| NOTE | guide | talk TarotBookMimiTalkPage/Root/PanelContent/FunctionPanel/TalkPanel/HintPanel/Frame/Bg alpha=1 ComCircle22 常显（语义上是交互后才出现） |
| NOTE | guide | talk TarotBookMimiTalkPage/Root/PanelContent/FunctionPanel/TalkPanel/HintPanel/HintText alpha=1 text="继续" 常显（语义上是交互后才出现） |
| NOTE | guide | talk TarotBookMimiTalkPage/Root/PanelContent/FunctionPanel/TalkPanel/HintPanel/Arrow alpha=1 TarotBookMimiTalkPanelHintArrow 常显（语义上是交互后才出现） |
| NOTE | asset | 重复贴图 UI_FrameGlow_03 = UI_Glow_06（同 sha256 前缀 a0d2260d6aca715d） |
| NOTE | asset | 重复贴图 WhiteBG = UI_WhiteBG（同 sha256 前缀 84595179392c2754） |
| NOTE | asset | 重复贴图 CircleGlow_01 = CircleGlow_06_Sliced（同 sha256 前缀 20bdfd04e286214d） |
| NOTE | anim | clip Disabled 无任何状态引用 |
| NOTE | anim | clip Highlighted 无任何状态引用 |
| NOTE | anim | clip Normal 无任何状态引用 |
| NOTE | anim | clip Pressed 无任何状态引用 |
| NOTE | anim | clip Selected 无任何状态引用 |
| NOTE | anim | clip TBBookletCatalogContent_FadeIn 无任何状态引用 |
| NOTE | anim | clip TBBookletCatalogContent_FadeOut 无任何状态引用 |
| NOTE | anim | clip TBBookletCoverPageContent_FadeIn 无任何状态引用 |
| NOTE | anim | clip TBBookletCoverPageContent_FadeOut 无任何状态引用 |
| NOTE | anim | clip TarotBookBookletBtn_FadeIn 无任何状态引用 |
| NOTE | anim | clip TarotBookBookletPageRefresh_FadeIn 无任何状态引用 |
| NOTE | anim | clip TarotBookBookletPageRefresh_FadeOut 无任何状态引用 |
| NOTE | anim | clip TarotBookBookletTopBtn_FadeIn 无任何状态引用 |
| NOTE | anim | clip TarotBookMailHintLoop 无任何状态引用 |
| NOTE | anim | clip TarotBookRealMainPageIcon_Loop5 无任何状态引用 |
| NOTE | anim | clip TarotBookRealMainPageIcon_Loop6 无任何状态引用 |
| NOTE | anim | clip TarotBookSignLongPressNew 无任何状态引用 |
| NOTE | anim | clip TarotBookStoryStarShow 无任何状态引用 |

## 8. 产物洁净度

未引用 JS：effects.js, fx.js, glitch.js, save.js, spine.js, spine_render.js

未引用 CSS：app.css, booklet.css, booklet3d.css, clips.css, spine.css

未引用 data：data/fx_bindings.json, data/materials.json, data/missing.json, data/spine.json, data/unbound.json, data/unmapped.json
