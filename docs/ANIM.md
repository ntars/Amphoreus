# T5 动画管线 — 编译 / 绑定 / 运行时

生成时间：2026-11-29T17:48:57+0800

## 数据流

```
tarotbook/*.anim (Unity YAML AnimationClip)
  └─ tools/build_clips.mjs   → app/data/anim/clips/<Clip>.json + _index.json
       └─ tools/build_bindings.mjs → app/data/anim/bindings.json + _coverage.json
            └─ app/js/anim.js (Web Animations API) ← window.__ANIM_REPORT__
                 └─ tools/check_anim.mjs（无头 Chrome 门禁）
```

## 编译结果

- clip 总数：26（另有 1 个 `TarotBookRealMainPageIcon_Loop2.anim` 无 FloatCurve，跳过）
- 曲线总数：723
- 关键帧总数：1668

## 绑定结果（按 prefab 宿主判定）

| state | clips | 绑定曲线 |
|---|---:|---:|
| bookletCover | 3 | 72 |
| bookletPage | 3 | 72 |
| catalog | 7 | 478 |
| entrance | 0 | 0 |
| mail | 0 | 0 |
| reward | 0 | 0 |
| star | 2 | 6 |
| talk | 0 | 0 |
| wikiDialog | 0 | 0 |
| wikiError | 0 | 0 |

合计绑定 628 / 723 条曲线；未绑定部分是宿主 prefab 未在抓取时刻实例化，见下。

## 已知缺口（不伪造）

### 1. 未实例化 prefab 的 clip（unhosted）

以下 clip 的 prefab 根在 10 个已抓取 state 里都不存在，无法绑定到任何真实节点：

- `TBBookletCatalogContent_FadeIn`（prefab `TBBookletCatalogContent`，18 条曲线）
- `TBBookletCatalogContent_FadeOut`（prefab `TBBookletCatalogContent`，17 条曲线）
- `TBBookletCoverPageContent_FadeIn`（prefab `TBBookletCoverPageContent`，18 条曲线）
- `TBBookletCoverPageContent_FadeOut`（prefab `TBBookletCoverPageContent`，17 条曲线）
- `TarotBookBookletBtn_FadeIn`（prefab `TarotBookBookletBtn`，3 条曲线）
- `TarotBookBookletPageRefresh_FadeIn`（prefab `TarotBookBookletPageRefresh`，5 条曲线）
- `TarotBookBookletPageRefresh_FadeOut`（prefab `TarotBookBookletPageRefresh`，5 条曲线）
- `TarotBookBookletTopBtn_FadeIn`（prefab `TarotBookBookletTopBtn`，3 条曲线）
- `TarotBookRealMainPageIcon_Loop1`（prefab `TarotBookRealMainPageIcon`，13 条曲线）
- `TarotBookRealMainPageIcon_Loop3`（prefab `TarotBookRealMainPageIcon`，12 条曲线）
- `TarotBookRealMainPageIcon_Loop4`（prefab `TarotBookRealMainPageIcon`，9 条曲线）
- `TarotBookRealMainPageIcon_Loop5`（prefab `TarotBookRealMainPageIcon`，2 条曲线）
- `TarotBookRealMainPageIcon_Loop6`（prefab `TarotBookRealMainPageIcon`，5 条曲线）
- `TarotBookStoryStarShow`（prefab `TarotBookStoryStarShow`，2 条曲线）

### 2. star 状态内容未展开

`star` state 只抓到 147 个节点，`Root/CenterPanel/Content/StarContent` 整枝缺失（面板处于关闭态），
因此 `TarotBookStarPanelPage_FadeIn/FadeOut` 只绑定到 3 条曲线，其余 29 条路径无对应节点。

### 3. 材质 UV 曲线

`material._DisTex_ST.*` / `material._MaskTex_ST.*` 共 26 条曲线驱动 shader 的 UV 平铺与偏移。
CSS 无法表达，需 WebGL 层（M6 材质阶段）。当前在 `__ANIM_REPORT__.skipped.unsupported` 里记账，不静默丢弃。

## 属性映射表

| Unity 属性 | CSS 输出 | 说明 |
|---|---|---|
| `m_Alpha` | `opacity` | CanvasGroup / Graphic 都映射到节点 opacity |
| `m_Color.a` / `_TargetAlpha` | `opacity` | 效果材质目标透明度用 opacity 近似 |
| `m_Color.r/g/b` | `background-color` + `background-blend-mode: multiply` | 对应 Unity 顶点色乘算贴图 |
| `m_AnchoredPosition.x/y` | `transform: translate3d()` | y 轴取负（Unity 向上 / CSS 向下） |
| `m_LocalScale.x/y` | `transform: scale()` | |
| `m_LocalEulerAngles.z` | `transform: rotate()` | 取负 |
| `m_SizeDelta.x/y` | `width` / `height` | |
| `m_Enabled` / `m_IsActive` | `visibility` | 阈值 0.5 |
| `material._*_ST.*` | — | 需 WebGL，记账 |

## 门禁

```
node tools/check_anim.mjs            # 全 state，exit 0 才算过
node tools/check_anim.mjs star       # 单 state
node tools/check_anim.mjs --verbose  # 打印未支持属性明细
```

判定：`errors==0` 且（`played>0` 或 `clips==0`）。exit 2 表示 Chrome/静态服务器不可用。

## 全量扫描后的修正（第 9 轮）

1. **动画源原本只读了一个目录**。塔罗书动画分散在
   `source-dump/tarot-source/…/animation/tarotbook`（27 个）和
   `source-dump/block-346e…/…/animation/tarotbook`（25 个）两处，同名 13 个。
   `tools/build_clips.mjs` 原来只扫第一个，漏掉按钮态与 Hint/Waiting 循环。
   现在按目录并集去重编译：clips 26 → **37**，curves 723 → **802**，keyframes 1668 → **1841**，
   skipped 2（`TarotBookRealMainPageIcon_Loop2`、`TarotBookWaitingLoop` 无 FloatCurve）。
2. **索引写了两份**。运行时读 `app/data/anim/clips/_index.json`，工具读 `app/data/anim/_index.json`，
   后者一直是旧的 26 条。现在 `build_clips` 同时写两处，同源。
3. **相对宿主绑定**。`TarotBookBottomGoToHintFadeIn`、`TarotBookMailHintFadeIn`、
   `TarotBookRealMainFunction{Download,Setup}Hint`、`TarotBookRealMainPageIcon_Loop{1,3,4}`
   这类 clip 的名字对不上任何 prefab，路径又是相对被动画节点写的。
   `tools/build_bindings.mjs` 新增反推：把每条曲线路径拼到候选节点下，要求**全曲线命中且候选全局唯一**，
   才接受为宿主（多解=同构兄弟，宁可留 UNHOSTED 也不随机绑）。catalog 绑定曲线 478 → **528**。
4. **Tiled Image**。Unity `Image.Type.Tiled` 的九宫格中心是平铺，原来和 Sliced 同档被拉伸（48 处）。
   编译期分出新档 `aspect: 'tile'`，渲染用 `border-image-repeat: round`。
5. **字体从未加载**。`@font-face` 写在已废弃的 `app/css/app.css` 里，而入口没引它，
   `--font-primary: RPG_CN` 一直回退到 sans-serif。新增 `app/css/base.css`（字体 + `#devnav`）并接入 `index.html`。
6. **遮罩贴图登记不全**。`assets.json` 原来只按 `Image.sprite` 生成，
   `SmoothMask(Texture)` 引用的贴图会漏。新增 `tools/add_mask_sprites.mjs`，
   补进 `TarotBookChartCataTabBg`(312×132)、`TarotBookCollectRewardMask`(284×460)、
   `TarotBookRewardAvatarMask`(1213×1080)。`ComCircle30`、`RoundCornerFrame` 在 65G 解包里确实不存在 → BLOCKED。
