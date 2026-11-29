# P0 状态清单与证据状态

| state | 游戏内对应 | dump 节点 | 布局/资产 | 判定 |
|---|---|---:|---|---|
| entrance | TarotBookMainEntrancePage | 342 | 编译通过 | READY（无动画） |
| catalog | TarotBookRealMainPage | 457 | 编译通过 | READY（无动画） |
| bookletCover | TarotBookBookletPage / Cover | 410 | 编译通过 | READY（无动画） |
| bookletPage | TarotBookBookletPage / Page | 410 | 编译通过 | READY（无动画；书页正文为数据缺口，见下） |
| talk | TarotBookMimiTalkPage | 271 | 编译通过 | READY（无动画） |
| wikiDialog | TarotBookWikiDialog / Normal | 246 | 编译通过 | READY（无动画） |
| wikiError | TarotBookWikiDialog / Error | 246 | 编译通过 | READY（无动画） |
| mail | TarotBookMailDialog | 118 | 编译通过 | READY（无动画） |
| star | TarotBookStarPanelPage | 147 | 编译通过 | READY（无动画） |
| reward | TarotBookQuestRewardPage | 336 | 编译通过 | READY（无动画） |

`READY` 表示静态几何、源 sprite、字体与可导航运行时就绪；不包含 M5 动画与 M6 特效保真。


## 组件覆盖与 supportRoots 策略（2026-11-29）

`tools/verify_render_coverage.mjs` 逐状态核对 dump 的视觉组件是否都落到编译字段：

| 组件 | 编译后字段 | 渲染 |
| --- | --- | --- |
| `Image` | `img`（sprite、九宫格、填充、颜色） | `app/js/image.js` |
| `Graphic`（无 sprite 的 Unity Graphic） | `img.plain=true` + 顶点色 | `background-color` 纯色矩形 |
| `Text` | `text` | `app/js/text.js` |
| `Spine`（`SkeletonGraphic`） | `spine.skeletonDataPathId` + 源布局元数据 | `app/js/spine_render.js`（Canvas 2D 网格） |
| `Button` | `hit=true` + 命中面 | `app/js/router.js` |

### supportRoots 为什么不渲染

`dump/*.json` 的 `supportRoots` 是**附属 prefab 模板采集**，不是当前状态的实例：

- catalog 的 7 个 `TarotBookMainIcon*` 全部落在同一个 AABB `[916,496,1004,584]`；
- reward 的 `TarotBookRewardInfoItem` 根在 `rt` 上是 `size=[1920,98]` 的模板尺寸。

没有实例级 transform 就无法确定它们在屏幕上的各自位置，按手册 9.3「数据不足写 BLOCKED，不得编造坐标」，这些节点不进入编译态，也不在渲染覆盖门禁里被当作缺失。运行时若需要这些列表项，应由交互/数据驱动动态实例化，不属于静态复刻范围。

### Spine 数据边界

`talk` 的 `MimiDeco/Fill/Spine` 引用 skeleton `2396551397568449043`，真源 `spine/` 目录只有 `ui_tarobook_page` / `ui_tarobook_pager` 两套，没有该 skeleton 的 `.skel`/atlas。`tools/verify_spine_state_refs.mjs` 把它登记为唯一已知缺口；数据补齐后门禁会失败并提示移除白名单。


## bookletPage 渲染链（第 13 轮修正）

一道「书页整块消失」的缺陷由四个独立原因叠加，逐个按数据修：

| 现象 | 根因 | 修法 |
|---|---|---|
| 书页完全不可见 | dump 在 `TarotBookBookletPage_FadeIn` t<0.1 采样，`PagePanel/PageFrame` 的 CanvasGroup.alpha 被写成 0 | `build_layout` 读 `app/data/anim/clips/*FadeIn*.json` 的 `m_Alpha` 曲线，取 `duration/2` 值作静置 alpha（D010） |
| 整个舞台是黑底 | `Bg/ScreenBg/RevertMask` 反相遮罩把 1922x1081 背景按 evenodd 掏空，只剩 1651x929 边框内可见 | 反相遮罩不参与裁剪（D011） |
| 星空盖住书页 | prefab sibling 顺序 `UIFrame/BgBlock/Root/Bg/Outside` 让 `Bg` 的 DFS order 大于 `PagePanel` | 根级走 `ROOT_LAYER` 表（D012） |
| 整屏上下镜像 | `stage.aabb` 是 Unity 坐标（原点左下、Y 向上），被当 CSS 用 | 编译与几何门禁统一 `screen.h - aabb[3]`（D013） |
| 只有右页没有左页 | `PageFrame/Left` 只有 SmoothMask(Texture)，纸本体应由 `SpinePge` 的 skeleton 绘制，而采集无 `.skel` | 遮罩贴图 `TarotBookChartBookPaperBgLeft` 当底板，打 `data-mask-base`（D014） |

### 书页正文数据缺口

`PagePanel/BookPage/BookPro/Page0..Page7/Text` 在 dump 里 `active=false` 且 `value` 为空——正文是运行时按章节数据生成的，本地化表不在采集范围（`docs/FIDELITY.md` 早已登记 `DevUI_Page0..7` 占位符）。因此书页里没有竖排正文、没有节标题，**不自行编造文本**。

### 按钮态的 active 语义

`FunctionPanel/Root/{BtnPanel,ArrowPanel}` 的 `PreBtn/NextBtn/BtnLeft/BtnRight` 里，`Root/Frame/Bg`（磨砂底 `TarotBookNextPageBtnBg`）在 dump 中 `active=false`，而 `Root/Frame/Mask/Bg`（`TarotBookComRoundBtn_RedPattern`，206x83）是 `alpha=1`——静态路径下红纹裸露成一块饱和橙。处理：`render.js` 的 `orphanMaskChildren()` 判定「Mask 的兄弟 `/Bg` 不可见 → Mask 子树是没底的装饰纹理」，整枝 `display:none` 并打 `data-mask-orphan`，几何门禁跳过（D017）。不改 active，也不改 alpha。

### 命中层与纸面遮挡

`MainBookPanel/Bg/BtnEmptyNext`（「回到目录」的命中节点）在 prefab 里排在 `PagePanel` 之前，按 sibling 顺序会被书页盖住。`render.js` 把 `data-hit` 节点整枝提到 `layer*100000+90000+order`（D016），书签羽毛（Spine）与「回到目录」随之浮出。依据手册 13.2：被遮挡的按钮既不可见也不可点。

### 与实机帧的剩余差距（bookletPage，2026-11-29 实测）

比对源：`/tmp/refvids/f1/041.jpg`（av114822259676203 抽帧，实机打开的书）。

| 差距 | 现状 | 原因 | 状态 |
|---|---|---|---|
| 书页顶部金色圆点花边、四角金角花 | 无 | `PageFrame/Left|Right/Pattern`（`TarotBookChartBookPaperTopPatternLeft/Right`）在 dump 里 `active=false`；prefab 模板默认关闭，运行时由脚本开启，源码不在采集范围 | BLOCKED（数据缺口，不伪造 active） |
| 左页竖排正文、节标题「1-4」胶囊 | 无 | `BookPage/BookPro/Page*/Text` 是 `DevUI_Page0..7` 占位符且 `active=false`；叙事文本运行时注入 | BLOCKED（同上） |
| 底部左右「上一节/下一节」按钮 | 显示为米黄长条（`Shadow` + `Outline`） | `Frame/Shadow`（`TarotBookChartTabBgShadow`）alpha=1 是 dump 原值；实机靠 `Frame/Bg` 磨砂底压暗，而 `Frame/Bg` 是 `active=false` | 已知差异（数据如此，不调色） |
| 「回到目录」按钮文字 | 红底可见、文字未显 | 文字节点 `TextPanel/Text` 的 raw 是「回到目录」，但其父 `TextPanel` 高度为 0（box 52x0），实机由布局撑开 | 已知差异（布局尺寸来自 dump） |

结论：几何、层序、可见性、alpha 已与 dump 一致且门禁全绿；剩下的都是**采集范围之外**的运行时数据（脚本置 active、叙事文本注入、布局撑开），按 AGENTS.md 第 8 条写 BLOCKED，不做猜测性补全。

