[简体中文](README.md) | [English](README_EN.md)

# Amphoreus · 翁法罗斯

**《崩坏：星穹铁道》「如我所书」交互界面的浏览器复刻：十个界面、2983 个节点、802 条动画曲线全部从解包数据编译而来，几何误差 0.06px。**

> **仓库描述 / Description**
>
> `翁法罗斯 Amphoreus：「如我所书」的浏览器复刻，以及种子决定历史的世界模拟——十态界面、2983 个节点、802 条动画曲线全部来自解包数据，同种子必得同一结局。 | Amphoreus: a browser recreation of the Tarot Book UI from unpacked game data, plus a seed-driven world simulation.`
>
> **话题标签 / Topics**（20 个，仅英文）
>
> `dart`、`javascript`、`flutter`、`flutter-web`、`spine`、`canvas`、`honkai-star-rail`、`tarot-book`、`game-recreation`、`fan-project`、`worldbuilding`、`web-app`、`pwa`、`pixel-perfect`、`pixel-comparison`、`deterministic-simulation`、`seed-based`、`world-simulation`、`procedural-generation`、`local-first`

![Status](https://img.shields.io/badge/status-JS%20reference%20runnable%20%2F%20Dart%20rewrite%20at%20M0-yellow?style=flat-square)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](./LICENSE)
[![Platform](https://img.shields.io/badge/platform-Web%20%2B%20PWA-4A90D9?style=flat-square)](#14-兼容性说明)

> **同人声明**：本项目是《崩坏：星穹铁道》的非官方玩家二创，**不用于商业用途**，与米哈游（miHoYo / HoYoverse）无隶属、赞助或背书关系。游戏素材不入库，见 [NOTICE](./NOTICE)。
>
> **当前状态（必须读）**：仓库里有**两套实现**，不要混淆。
>
> | 实现 | 位置 | 状态 | 说明 |
> |---|---|---|---|
> | **JS 参照实现** | `app/` | **可运行**，十态全通，几何 0.06px | 手写 CSS 绝对定位 + Canvas 2D。已冻结，只修 bug |
> | **Flutter Web 主线** | `lib/`（待建） | **未开工**（M0） | Dart 全包重写，目标替代 JS 版 |
>
> 阅读本 README 时，凡涉及「已实现」均指 JS 参照实现；凡涉及「目标 / 计划」均指 Dart 主线。两者的验收基准完全相同——JS 版的 0.06px 就是 Dart 版的门槛。

---

## 一、项目名称与定位

**是什么**：一个跑在浏览器里的《如我所书》复刻。打开链接 → 1920×1080 的入口页 → 点进去 → 十个界面完整可交互 → 可安装成 PWA → 断网还能用。在此之上挂一个世界模拟：给一个种子，跑出一段翁法罗斯的历史。

**一句话定位**：从 Unity 解包数据编译出的 Web 界面复刻工具，把 prefab 变换链、动画曲线与材质参数转成浏览器可渲染的静态数据。

**不是什么**（同样重要）：

- 不是游戏本体——没有战斗、抽卡、养成、任务。
- 不是模拟器——不跑 Unity 运行时，是按源数据重新实现。
- 不是服务端产品——纯静态托管或本地一键启动。
- 不是素材站——素材不入库，见 [NOTICE](./NOTICE)。

| 项 | 值 |
|---|---|
| 当前版本 | `0.0.1`（Dart 主线起点）；JS 参照实现冻结为 `js-2026-11` |
| 维护状态 | 活跃开发，单人项目 |
| 默认分支 | `main` |
| 许可 | MIT（代码与原创文档） |

---

## 二、项目简介

### 2.1 背景

《崩坏：星穹铁道》的「如我所书」是一套装订成册的交互界面：入口页、目录、书册封面与内页、角色对话、Wiki 弹窗、邮件、星图、任务奖励——十个互相关联的界面，共享一套视觉语言。这套界面的实现细节藏在 Unity prefab 里：每个控件的坐标由三级变换链算出，每段动效是一条 `.anim` 曲线，每种特效是一个 shader 材质。

想把它搬到浏览器，直接截图重画会得到「看起来像」但尺寸全错的东西；手调 CSS 坐标则永远停在 1–3px 误差，且改一处崩三处。

### 2.2 要解决的问题

| 问题 | 常见做法 | 本项目的做法 |
|---|---|---|
| 坐标从哪来 | 对着截图手量、手调 CSS | 从 dump 的 Unity `localPosition` 变换链**逐级算出 AABB**，不手调 |
| 动画怎么还原 | 看录屏猜时长、手写 `@keyframes` | 从源 `.anim` 采样编译，802 条曲线 / 1841 关键帧**没有一条手写** |
| 材质怎么近似 | 直接写「已完成」 | 34 个材质分 A/B/C 三级，**每级都登记差异在哪**（见 [docs/FIDELITY.md](docs/FIDELITY.md)） |
| 骨骼动画怎么办 | 引第三方 Spine 运行时 | 读 `.skel.asset` 二进制自实现 Spine 4.1 子集，对官方 4.1.56 采样交叉验证 |
| 怎么防止越改越偏 | 靠肉眼看 | 13 条自动门禁 + 像素三场景判定（§5.2） |

### 2.3 核心思路

```text
解包源（不入库）              编译期                     运行时
┌──────────────┐      ┌──────────────────┐      ┌─────────────────┐
│ prefab dump  │─────▶│ build_layout.mjs │─────▶│ states/*.json   │
│ *.anim       │─────▶│ build_clips.mjs  │─────▶│ clips/*.json    │
│ *.mat        │─────▶│ build_materials  │─────▶│ materials.json  │
│ sprite/atlas │─────▶│ build_sprites.mjs│─────▶│ assets/sprites/ │
│ *.skel.asset │─────▶│ build_spine.py   │─────▶│ spine.json      │
└──────────────┘      └──────────────────┘      └────────┬────────┘
                                                          │
                              ┌───────────────────────────▼──────────┐
                              │ render.js  layoutOf()  逐节点绝对定位 │
                              │ anim.js    CSS @keyframes 播放        │
                              │ spine_render.js  Canvas 2D 网格绘制   │
                              │ fsm.js     21 条迁移，每条注源码出处   │
                              └──────────────────────────────────────┘
```

**关键设计**：编译期把 Unity 的所有复杂变换压成「每个节点一个绝对盒 + 一个 z-index」。运行时不再有父子变换计算，只有 `position:absolute; left/top/width/height`。这让 2983 个节点的布局误差能做到 0.06px。

### 2.4 适用场景

- 研究 Unity UI prefab 到 Web 的数据迁移方法；
- 需要一套「源数据驱动、坐标不手调」的 Web 界面复刻参考实现；
- 需要可复现的种子驱动模拟（同种子必得同一结局）；
- 想了解像素级比对门禁怎么设计（S1/S2/S3 三场景分流）。

### 2.5 不适用场景

| 不适用 | 原因 |
|---|---|
| 想直接玩《星穹铁道》 | 没有战斗、抽卡、养成、任务，只有界面 |
| 想要响应式移动端布局 | 固定 1920×1080 舞台，触屏只做「能点」，不做重排 |
| 想要生产级组件库 | 这是复刻，不是通用 UI 框架 |
| 想拿它做商业产品 | 素材版权归米哈游，同人非商业 |

### 2.6 优势

1. **几何精度有数字**：十态活跃渲染节点 AABB 最大误差 0.06px，`offsetWidth/Height` 误差 0.00px。数字来自 `tools/verify_geometry.mjs --all --strict`，可复跑。
2. **动画全源编译**：802 条曲线 / 1841 关键帧来自源 `.anim`，405 条 `@keyframes` 共 862,699 字节。浏览器 computed transform 采样 5,640 帧，最大误差 0.0742px。
3. **Spine 自实现且交叉验证**：`app/js/spine.js` 读 `.skel.asset` 二进制，实现贝塞尔 LUT、setup blend、骨骼世界矩阵、交错权重网格、源 atlas UV；左页对官方 4.1.56 运行时采样通过 2e-3 容差。
4. **不伪造**：没有状态贴图的命中节点不假装高亮；书页正文是 `DevUI_Page0`–`DevUI_Page7` 占位符就标 `BLOCKED`，不编造叙事文本。
5. **13 条自动门禁**：几何、动画、遮罩、资产、PWA、渲染覆盖、子集完整性、交互导航、无截图输入——每条都有可执行命令。

### 2.7 局限（含影响范围与规避方式）

| 局限 | 影响范围 | 规避方式 |
|---|---|---|
| **P0 材质只到 B/C 级** | 10 个态中的 Dissolve / OneChannel 特效不是 shader 级一致 | 已登记等级与差异（[docs/FIDELITY.md](docs/FIDELITY.md)）；需要 A 级时只能补 shader 源码重建 |
| **99 个 `wikiDialog` Image/Graphic 材质引用为空** | wikiDialog 的节点级特效无证据 | 不宣称已逐节点复刻；材质表本身来自源文件，仅节点绑定缺证据 |
| **书页正文缺失** | `bookletPage` 的 8 页正文不可显示 | 静态 prefab 里是占位符，运行时叙事文本不在解包范围 → 标 `BLOCKED`，不编造 |
| **M1 采集环境不可复现** | 游戏本体已删除，T1.1–T1.9 永久 `blocked` | dump 作为历史事实源保留；新增采集需求无法满足 |
| **`star` 态只 147 节点** | 面板关闭态，`StarContent` 未实例化 | 已知缺口，见 [docs/STATES.md](docs/STATES.md) |
| **`supportRoots` 不渲染** | prefab 模板采集无实例坐标的节点不出现 | 按手册 9.3 不渲染；渲染会得到一堆重叠在原点 0,0 的碎片 |
| **E3 人工签字未完成** | 「与官方逐像素一致」无人工结论 | 自动门禁全绿 ≠ 人工验收通过；见 [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) |
| **仅本地 Chromium 冒烟** | Firefox / Safari 未验证 | 跨浏览器属 S3 场景，只验「能开、不碎图」 |
| **移动端不做响应式** | 手机上界面按 1920 缩放，字小 | 触屏只保「能点」；响应式重排明确不做 |

---

## 三、核心功能

### 3.1 十态界面渲染

| state | 节点数 | 实际 prefab 路径（`assets/asbres/ui/tarotbook/`） | 触发 |
|---|---:|---|---|
| `entrance` | 342 | `tarotbookmainentrancepage.prefab` | 默认入口，`?state=entrance` |
| `catalog` | 457 | `tarotbookrealmainpage.prefab` | 点入口按钮 |
| `bookletCover` | 410 | `booklet/tbbookletcoverpagecontent.prefab` | 目录点书册 |
| `bookletPage` | 410 | `booklet/tbbookletbasicpagecontent.prefab` + `tbbooklettemplate{1..6}page{l,r}content` | 封面翻页 |
| `talk` | 271 | `tarotbookmimitalkpage.prefab` | 目录点角色 |
| `wikiDialog` | 246 | `tarotbookwikidialog.prefab`（Normal 态） | 目录点 Wiki |
| `wikiError` | 246 | **同一个** `tarotbookwikidialog.prefab`（Error 态） | Wiki 异常分支 |
| `mail` | 118 | `tarotbookmaildialog.prefab` | 目录点邮件 |
| `star` | 147 | `tarotbookstarpanelpage.prefab` | 目录点星图 |
| `reward` | 336 | `tarotbookquestrewardpage.prefab` | 任务奖励 |
| **合计** | **2983** | — | — |

结果：每个态在 1920×1080 舞台上按源 AABB 绝对定位渲染，误差 ≤0.06px。

**`wikiDialog` 与 `wikiError` 是同一个 prefab 的两个状态**，不是两个页面。因此它们之间是**状态切换**，不是路由跳转——这直接决定 §3.2 的 FSM 该怎么建。

#### 3.1.1 全量资产规模（与上表的关系）

上表的 2,983 节点对应 **10 个主页面 prefab**。游戏里 `assets/asbres/ui/tarotbook/` 目录下实有 **124 个 `.prefab`**，本项目当前只覆盖其中 10 个主页面：

| 目录 | prefab 数 | 内容 | 当前状态 |
|---|---:|---|---|
| `ui/tarotbook/`（根） | 26 | 10 个主页面 + 14 个弹窗（卡牌详情 / 升级 / 能量 / 签署 / 引导提示） | 主页面已覆盖；14 个弹窗未做 |
| `ui/tarotbook/booklet/` | 26 | 书本内容模板 `tbbooklettemplate{1..6}page{l,r}content` + 元素组件 | 仅 `basic` / `cover` 两个纳入 |
| `ui/tarotbook/card/` | 14 | `tarotbookcard01element` … `14element`（14 张命途卡） | 卡片符号由 `sprites/` 静态图近似 |
| `ui/tarotbook/widget/` | 58 | 按钮 / 图标 / 列表项 / Tab 面板等控件 | 部分以 CSS 组件近似 |

**资产索引**：`hsr_all_assets.sqlite3`（5.0G，7,978,550 条，5 个索引）可反查任意资产的 container 路径、所在 `.block`、PathID、offset。container 含 `tarotbook` 的资产共 **10,407 条**（Sprite 787 / Texture2D 704 / AnimationClip 371 / Material 281 / Animator 139 / Mesh 11 / Shader 8 / MonoBehaviour 8,106）。

### 3.2 状态机导航

- **21 条迁移**，每条在 `app/js/fsm.js` 里注明了源出处（Lua binder 路径）。
- **Esc 逐级返回**：`bookletPage → bookletCover → catalog → entrance`。
- **命中面 = 子树并集**：`app/js/render.js` 的 `addHitPlanes` 为每个可点节点生成 hitplane，不用矩形硬猜。

两条边「声明存在但 DOM 不可达」，如实记录：

| 边 | 出处 | 状态 |
|---|---|---|
| `catalog → wikiDialog` | Lua `TarotBookNewMainPageBinder` maps `BtnWiki → btn_wiki → _on_btn_wiki_click` | 可达 |
| `catalog → talk` | Lua `FunctionList/BtnMem → btn_mem → MimiButton:GetDefaultInteraction` | 可达 |
| `bookletPage → wikiDialog` | 手册 13.1 声明，**prefab 无 Wiki 按钮节点** | `declaredButUnreachable` |
| `bookletPage → talk` | 同上 | `declaredButUnreachable` |

### 3.3 动画回放

| 项 | 数值 | 说明 |
|---|---:|---|
| clip 数 | 37（`_index.json`）/ 38 个文件（`clips/`） | **已转译的集合** |
| 曲线数 | 802 | 同上 |
| 关键帧数 | 1841 | |
| 已绑定到现有 prefab 根节点 | **678 / 802（84.5%）** | 分母是 802，不是游戏总量 |
| 未能绑定（`app/data/unbound.json` 有清单） | 124（15.5%） | |
| 分布 | catalog 528 / bookletCover 72 / bookletPage 72 / star 6 / 其余 6 态 0 | |

触发：进入某态时按 clip 名匹配该节点动画，使用 CSS `@keyframes` 播放。

**6 个态动画曲线为 0**（entrance / mail / reward / talk / wikiDialog / wikiError）——它们在源数据里本就没有节点动画，不是没实现。

> **口径提醒**：游戏里 `assets/asbres/ui/animation/tarotbook/` 下实有 **158 个 `.anim`**、**371 个 `AnimationClip`**。上表的 38 / 802 是「当前已转译」的口径，覆盖率约 24%。**不要把 84.5% 的绑定率读成「动画做了 84.5%」**——它说的是「已转译的 802 条曲线里，678 条能绑到现有 prefab 根节点」，分母不是游戏总量。未转译的 120 个 `.anim` 覆盖卡片升级（15 个）、弹窗（约 20 个）、引导与按钮（约 25 个）、循环动画（6 个）等。

### 3.4 材质特效

34 个材质分 8 类，按可追溯程度分三级：

| 类别 | 数量 | 等级 | 说明 |
|---|---:|---|---|
| Glitch | 6 | B | 参数轨迹可追溯，伪元素 RGB 分离不是原 shader 的精确 UV 噪声 |
| Scanline | — | B | 参数可追溯 |
| UVMove | — | B | 参数可追溯 |
| Glow | — | B | 参数可追溯 |
| Ring | — | B | 参数可追溯 |
| Flow | — | B | 参数可追溯 |
| Dissolve | 2 | **C** | 未用 WebGL 重建 shader，避免伪造噪声 |
| OneChannel | — | **C** | 同上 |

B 级含义：参数（`_MainSpeed` / `_MaskSpeed` / `_NoiseSpeed` / 纹理 scale-offset）逐项来自源材质 JSON，但噪声纹理不是原图。C 级含义：只有颜色与混合模式，没有 shader 源码级重建。

> **覆盖度**：游戏里 container 含 `tarotbook` 的 Material 实有 **281 条**，当前 34 个约覆盖 **12%**。上表是「现有 34 个逐个分级」，不是「材质层已完成」——剩下约 247 个集中在弹窗、卡片升级与引导层。

### 3.5 PWA 与离线

| 项 | 状态 |
|---|---|
| Service Worker | 已实现（`app/sw.js`） |
| Manifest | `app/manifest.webmanifest` |
| 图标 | `icon-192.png` / `icon-512.png` |
| 预缓存清单 | `app/sw-manifest.json`，179 条（`tools/gen_sw_manifest.mjs` 生成） |
| 离线验证 | 十态在 CDP `Network.emulateNetworkConditions offline` 下全部可渲染 |
| 门禁 | `tools/verify_pwa.mjs` |

### 3.6 存档

`app/js/save.js` 只写 `localStorage` 两项：`unlocked`（已解锁态）与 `lastState`（上次位置），附带 `v` / `at` 版本与时间戳。不保存任何原作资源 ID 映射。

### 3.7 世界模拟（种子驱动）

给一个种子跑一段翁法罗斯历史：`(seed, cycle, tick) → 状态` 是纯函数，同种子同参数必得同一结局。

**注意**：模拟层是早期 `main.py` / `amphoreus/` 的延续，与界面复刻是两条独立线。界面复刻不受它影响，它也不依赖界面。

### 3.8 调试开关

| 参数 | 作用 |
|---|---|
| `?state=<name>` | 直接进某态 |
| `?debug=1` | 显示节点边框与 id |
| `?only=<id>` | 只渲染某子树 |
| `?freeze=1` | 冻结动画在 t 时刻 |
| `?t=<秒>` | 指定动画时刻 |
| `?perf=1` | 显示帧耗时 |
| `?fx=gl` / `?fx=css` | 切换 WebGL / CSS 特效路径 |
| `?flip=1` | 触发翻页 |

逐帧检查不依赖截图叠加——这是「无截图输入」门禁（`tools/audit_no_screenshots.mjs`）的前提。

---

## 四、核心特性

格式：**特性名称 / 价值 / 实现方式 / 差异化 / 证据**。

### 4.1 十态几何 0.06px

- **价值**：界面「像不像」的第一决定因素是控件位置。1px 误差肉眼可见，0.06px 不可见。
- **实现方式**：`tools/build_layout.mjs` 读 dump 的 `stage.aabb`（已由 Unity `localPosition` 变换链算出），直接写成 CSS 绝对盒；运行时 `app/js/render.js` 的 `layoutOf()` 只在旋转非 0 时做二次计算。验证在 `tools/verify_geometry.mjs`。
- **差异化**：绝大多数复刻项目手调 CSS 坐标，上限 1–3px 且不可维护。这里坐标**从不手写**，全部来自 dump。
- **证据**：`node tools/verify_geometry.mjs --all --strict` → 10/10 states within 1px，worst 0.06px。

### 4.2 自实现 Spine 4.1 子集运行时

- **价值**：书册翻页是骨骼网格动画，用 CSS 3D 只能近似。要真还原必须跑 Spine。
- **实现方式**：`app/js/spine.js`（9,014 字节）直接读 `.skel.asset` 二进制：贝塞尔 LUT、首播 setup blend、骨骼世界矩阵、交错权重网格、源 atlas UV。`app/js/spine_render.js` 用 Canvas 2D 画源三角形网格，affine 平移由 UV 起点反推。
- **差异化**：不引第三方 Spine 运行时（会带进来一整套不需要的功能和版本绑定），只实现用到的子集，并对官方采样验证。
- **证据**：`tools/verify_spine_runtime.mjs` 把左页 `UI_TaroBook_Page` 的 setup / `FadeIn@0` / `FadeIn@0.2` 顶点与 UV 对照官方 4.1.56 运行时采样，通过 2e-3 容差。

### 4.3 802 条曲线全源编译

- **价值**：动画时长、缓动、关键帧位置全部来自源数据，不是看录屏猜的。
- **实现方式**：`tools/build_clips.mjs` 从 `.anim` 采样编译为 CSS `@keyframes`（405 条 / 862,699 字节）；运行时 `.n > .a > .art` 三层结构播放。
- **差异化**：`@keyframes` 手写无法保证与源曲线一致；采样编译可复跑、可 diff。
- **证据**：`node tools/check_anim.mjs` → 10/10 states PASS；浏览器 computed transform 采样 5,640 帧，最大误差 0.0742px。

### 4.4 21 条迁移每条有源码出处

- **价值**：状态机不是「我觉得应该这样跳」，是可追溯的。
- **实现方式**：`app/js/fsm.js` 每条边注释源路径，例如 `TarotBookNewMainPageBinder maps BtnWiki -> btn_wiki -> _on_btn_wiki_click`。
- **差异化**：多数复刻项目的跳转靠 UI 直觉。这里声明但 DOM 不可达的边会显式标 `declaredButUnreachable`。
- **证据**：`node tools/probe_nav.mjs` 用真实 DOM 点击验证五段主链 + 十态 Esc 归位。

### 4.5 种子决定历史且可复现

- **价值**：模拟结果可被第三方独立复算，不是「跑一次看看」。
- **实现方式**：`(seed, cycle, tick) → 状态` 纯函数；PRNG 在 Web 平台上拆成两个 32 位整数运算（见 §5.3）。
- **差异化**：把「随机」变成可验证的确定性函数。
- **证据**：同种子同参数两次运行结果逐字段相同。

### 4.6 素材不入库

- **价值**：仓库可公开，法律边界清晰。
- **实现方式**：`app/assets/`、`dump/`、`app/css/clips/` 全部被 `.gitignore` 忽略；仓库只含 MIT 代码与原创文档。
- **差异化**：素材缺失时**硬报错**而不是降级成灰块（R-AMP-04）。
- **证据**：`node tools/audit_no_screenshots.mjs`；`sprites: 235 / spriteRefs: 235 / missing: 0`。

---

## 五、设计细节与工程取舍

格式：**场景 → 处理方式 → 原因**。覆盖十类强制项。

### 5.1 AABB 存法：为什么不存父子变换链

- **场景**：Unity prefab 是树，每个节点相对父节点定位；浏览器 DOM 也是树。
- **处理方式**：编译期把树压平，每节点存一个 `stage.aabb` 绝对盒，运行时 DOM 全用 `position:absolute`。
- **原因**：保留父子链意味着运行时每帧要逐级矩阵乘，2983 个节点做不到 60fps；而且浮点误差会沿链累积，0.06px 不可能。压平后误差只在编译期算一次。

### 5.2 像素判定的三场景分流（全项目最容易做错的一条）

- **场景**：「像素差异率 = 0」这条要求，字面读会变成「跨设备也要 0」，物理上做不到。
- **处理方式**：

| 场景 | 是否做像素判定 | 标准 |
|---|---|---|
| **S1** Dart 版 vs JS 参照版，同机同浏览器同 DPR 同字体栈 | **做** | 差异率 **必须 = 0** |
| **S2** 改代码前后，同机同浏览器 | **做** | 差异率 **必须 = 0** |
| **S3** 换机器 / 换浏览器 / 换 DPR | **不做** | 只验「能开、不碎图、布局不炸」 |

- **原因**：这不是把阈值从 0 放宽到 0.1%，而是把「不同设备之间比像素」这个动作本身排除在验收之外。S1/S2 阈值仍是 0，一点没松。不同 GPU 抗锯齿算法不同、Canvas 采样不同、WebGL 浮点精度不同 → 像素必然有 1–3 值差异，那是环境不是 bug。

### 5.3 旧 JS 版必须留作黄金基准

- **场景**：Dart 重写需要证明「视觉没变」，但原实现即将被替代。
- **处理方式**：`app/js/`、`app/css/` 整体迁到 `attic/js-2026-11/`，**只读、不可变、永不删除**。
- **原因**：丢掉它，S1 就无法执行，「差异率 = 0」变成不可验证的口号。它现在的十态精度 0.06px 是现成的黄金基准。

### 5.4 AABB 与旋转：不再二次 scale

- **场景**：节点有旋转时，`stage.aabb` 已是变换后的包围盒。
- **处理方式**：`layoutOf()` 中 `rot.abs() < 0.0001` 时直接用 `n.box`，不再乘缩放。
- **原因**：aabb 是「最终形状」而不是「单位形状」；再乘一次 scale 会得到双倍尺寸。这个坑写进了 `layoutOf()` 注释。

### 5.5 45° 奇异：`det = c² - s² = 0`

- **场景**：从 aabb + 旋转反解原始宽高，45° 时行列式为 0。
- **处理方式**：改「长宽比 + 缩放比」两式求解。
- **原因**：直接求逆矩阵会除零得到 `Infinity`，节点消失。

### 5.6 pivot y 轴翻转

- **场景**：Unity pivot 原点在左下，Flutter/CSS 在左上。
- **处理方式**：`py = (1 - pivot[1]) * h`；旋转取负 `rad = -rad`。
- **原因**：不翻，所有以 pivot 为锚点的旋转和缩放都会上下颠倒。

### 5.7 setup pose 与 `StandbyR`

- **场景**：右页采样需要初始姿态。
- **处理方式**：从 setup pose 直接应用 `FadeInR`；**不**预先应用 `StandbyR`。
- **原因**：`StandbyR` 在 0 时刻含把 slot attachment 置空的 timeline，它不是可用初始姿态。无条件预应用会导致右页空白。

### 5.8 贴图三角形不落画布

- **场景**：Canvas 2D 画 Spine 网格，三角形画出来了但贴图错位。
- **处理方式**：affine 平移由 UV 起点反推。
- **原因**：网格顶点是舞台坐标，UV 是纹理坐标，两者原点不同。不反推平移，贴图整体偏移。
- **证据**：`tools/probe_spine.mjs` 在 bookletCover / bookletPage / talk 三态确认 canvas 有实际绘制像素。

### 5.9 `supportRoots` 为什么不渲染

- **场景**：部分节点是 prefab **模板**采集，同一 prefab 多实例共用同一 AABB，无实例坐标。
- **处理方式**：按手册 9.3 **不渲染**。
- **原因**：渲染会得到一堆重叠在原点 (0,0) 的碎片，比不渲染更糟。

### 5.10 素材缺失硬报错而非降级

- **场景**：素材不入库，clone 后必然缺文件。
- **处理方式**：`app/js/loader.js` 预加载，缺任何一项 → 立即抛错。
- **原因**：降级成灰块会让「缺素材」伪装成「渲染 bug」，排查成本高一个数量级。

### 5.11 不伪造高亮

- **场景**：按钮 hover/press 需要视觉反馈。
- **处理方式**：只用 dump 里已有 `Highlight` / `Press` / `Selected` / `Disable` 子树的贴图和颜色；**没有状态贴图的命中节点不伪造亮度变化**（不用 `filter: brightness(1.1)` 假装）。
- **原因**：伪造的亮度和原作不是一回事，等于在错误方向上「看起来对了」。

### 5.12 Web 平台 64 位整数陷阱

- **场景**：模拟层 PRNG 用 64 位 XOR/移位。
- **处理方式**：拆成两个 32 位整数，每次运算后 `& 0xFFFFFFFF`。
- **原因**：Dart 编译到 JS 时 `int` 是 53 位 double（`Number.MAX_SAFE_INTEGER = 2^53-1`），64 位运算丢精度，同种子会得到不同结果——直接摧毁「可复现」这个核心承诺。同理 `PathID` 在 jsonl 里保留原文 64 位数字，JS 侧解析会掉精度。

---

## 六、技术栈与依赖清单

### 6.1 运行时

| 层 | 当前（JS 参照实现） | 目标（Dart 主线） |
|---|---|---|
| 渲染 | 浏览器原生 CSS 绝对定位 + Canvas 2D | Flutter Web（CanvasKit） |
| 布局 | `app/js/render.js` `layoutOf()` | Dart 同算法，类型安全 |
| 动画 | CSS `@keyframes`（405 条） | `AnimationController` + `Tween`，同源数据生成 |
| 状态机 | `app/js/fsm.js` 对象字面量 | Dart `enum` + `Map`，编译期检查 |
| 骨骼 | `app/js/spine.js` 自实现 Spine 4.1 子集 | Dart 等价重写 |
| 特效 | CSS 近似 + 单层 WebGL（`?fx=gl`） | `CustomPainter` + `ImageFilter` |
| 存储 | `localStorage`（2 项） | 同 |
| 离线 | Service Worker（179 条预缓存） | 同 |

### 6.2 版本约束

| 工具 | 要求 | 用途 |
|---|---|---|
| Node.js | ≥20 | 编译脚本、门禁 |
| Python | ≥3.10 | `build_spine.py`、解包工具 |
| Flutter SDK | ≥3.24（Dart ≥3.5） | Dart 主线（未开工） |
| Chromium | 最新稳定版 | CDP 冒烟、像素比对 |
| `python3 -m http.server` | 任意 | 本地静态服务 |

### 6.3 依赖明细

- **运行时不引入第三方包**：网页部分不加载外部脚本、字体或图片，无 CDN。
- **编译期**：Node 内置模块 + Python 标准库，无 `npm install` 步骤。
- **完整清单**：[NOTICE](./NOTICE)。

### 6.4 产物体积

| 项 | 体积 |
|---|---|
| 素材（贴图 + 字体 + atlas） | ~50MB（占 96%） |
| Flutter Web 产物（CanvasKit，目标） | ~2MB（gzip 后 ~1MB） |
| 数据 JSON（含 2983 节点 + 38 clips） | ~8MB（gzip 后 ~1.5MB） |
| 解包子集（不在仓库内） | 29,412 文件 / 413MB |

---

## 七、安装与部署

### 7.1 环境要求

- Node.js ≥20
- Python ≥3.10
- 一份游戏解包（**必需**，仓库不含素材）

### 7.2 安装

```bash
git clone https://github.com/ntars/Amphoreus.git
cd Amphoreus
```

无 `npm install`，无 `pip install`。编译脚本只用标准库。

### 7.3 素材准备（关键步骤）

素材不入库，需自行从本机游戏客户端解包，放两处：

| 路径 | 内容 | 是否入库 |
|---|---|---|
| `dump/` | prefab / anim / mat JSON | 否（`.gitignore`） |
| `app/assets/sprites/` | 253 个 PNG | 否 |
| `app/assets/fonts/` | `RPG_CN.ttf` 等 | 否 |
| `app/assets/spine/` | `.skel` / `.atlas` / 纹理 | 否 |

若已有 `tools/export_subset.mjs` 导出的子集（29,412 文件 / 413MB），设 `EXTRACT_DIR` 指向它；未设且原解包不存在时工具自动回退到 `raw/`。

### 7.4 编译

```bash
node tools/build.mjs              # 全量编译，约 0.15s
node tools/build.mjs --out DIR    # 指定产物目录
```

**幂等验证**：连续两次 `diff -r` 产物一致。

### 7.5 启动

```bash
python3 -m http.server 8080 --directory app
# 或 node tools/serve.mjs
```

打开 `http://localhost:8080/?state=entrance&debug=1`。

### 7.6 验证（13 条门禁）

```bash
node tools/run_all.mjs                              # 全部门禁
node tools/verify_geometry.mjs --all --strict       # 几何 ≤1px
node tools/check_anim.mjs                           # 动画
node tools/verify_masks.mjs                         # 遮罩
node tools/verify_pwa.mjs                           # 离线
node tools/verify_render_coverage.mjs               # 组件覆盖
node tools/verify_subset.mjs                        # 解包子集完整性
node tools/probe_nav.mjs                            # 导航点击
node tools/audit_no_screenshots.mjs                 # 无截图输入
```

### 7.7 升级

```bash
git pull
node tools/build.mjs    # 数据变了必须重编译
```

### 7.8 卸载

删目录即可。不写注册表、不装服务、不改系统配置。

### 7.9 容器化

无官方镜像。纯静态站点可直接 `nginx` 或任意静态托管：把 `app/` 及其依赖的编译产物拷进去即可。

---

## 八、快速开始

最小可运行路径（假设素材已就位）：

```bash
# 1. 起服务
python3 -m http.server 8080 --directory app
# 预期输出：Serving HTTP on 0.0.0.0 port 8080 ...

# 2. 打开
open "http://localhost:8080/?state=entrance"
```

预期结果：1920×1080 入口页，十个界面可点进去，Esc 逐级返回，DevTools Console 无 error、无 404。

**若看到灰块**：素材没放对位置。检查 `app/assets/sprites/` 是否有 253 个 PNG。

验证编译是否正确：

```bash
node tools/verify_geometry.mjs --all --strict
# 预期输出：10/10 states within 1px (worst=0.06px)
```

---

## 九、配置说明

| 键 | 类型 | 默认值 | 必填 | 取值 | 作用 | 示例 |
|---|---|---|---|---|---|---|
| `EXTRACT_DIR` | 环境变量 | 空 | 否 | 路径 | 解包子集根目录 | `/Users/x/amphoreus-src` |
| `state` | URL 参数 | `entrance` | 否 | 十态名之一 | 直接进某态 | `?state=catalog` |
| `debug` | URL 参数 | 空 | 否 | `1` | 显示节点边框与 id | `?debug=1` |
| `only` | URL 参数 | 空 | 否 | 节点 id | 只渲染某子树 | `?only=n_123` |
| `freeze` | URL 参数 | 空 | 否 | `1` | 冻结动画 | `?freeze=1` |
| `t` | URL 参数 | 空 | 否 | 秒（浮点） | 指定动画时刻 | `?t=0.5` |
| `perf` | URL 参数 | 空 | 否 | `1` | 显示帧耗时 | `?perf=1` |
| `fx` | URL 参数 | `css` | 否 | `gl` / `css` | 特效路径 | `?fx=gl` |
| `flip` | URL 参数 | 空 | 否 | `1` | 触发翻页 | `?flip=1` |
| `manualVersion` | JSON 字段 | `v2.1` | 是 | 字符串 | `BUILD_INFO.json` 记录手册版本 | — |
| `version` | JSON 字段 | `1` | 是 | 整数 | `app/data/manifest.json` 数据结构版本 | — |

**配置优先级**：URL 参数 > 代码默认值。**无热更新**：改配置需刷新页面；`EXTRACT_DIR` 改动需重跑编译。

---

## 十、API 与模块说明

本项目无网络 API。对外接口是编译脚本与运行时模块。

### 10.1 编译脚本

| 脚本 | 输入 | 输出 | 失败行为 |
|---|---|---|---|
| `build_layout.mjs` | `dump/*.json` | `app/data/states/*.json` | 非 0 退出 |
| `build_clips.mjs` | `.anim` | `app/css/clips.css` + `app/data/anim/clips/*.json` | 非 0 退出 |
| `build_materials.mjs` | `*.mat` | `app/data/materials.json` | 非 0 退出 |
| `build_sprites.mjs` | atlas + 纹理 | `app/data/manifest.json` + `app/assets/sprites/` | 非 0 退出 |
| `build_spine.py` | `.skel.asset` | `app/data/spine.json` | 非 0 退出 |
| `build_text.mjs` | `Text.text` | `content/text/<state>.json` | 缺正文标 TODO |
| `build_tint_index.py` | 材质 tint | `app/data/tint.json` | 非 0 退出 |
| `build.mjs` | 以上全部 | 汇总 | 任一失败即中止 |

### 10.2 运行时模块

| 模块 | 职责 | 关键导出 |
|---|---|---|
| `render.js` | 节点渲染 + 命中面 | `layoutOf(node) → PlacedBox`、`addHitPlanes()` |
| `anim.js` | CSS 动画播放 | `playClip(clipName, nodeId)` |
| `spine.js` | Spine 4.1 子集运行时 | `Skeleton`、`samplePose()` |
| `spine_render.js` | Canvas 2D 网格绘制 | `drawMesh(ctx, skeleton)` |
| `image.js` | Image / Graphic 渲染 | `renderImage()`、`renderPlainGraphic()` |
| `mask.js` | 遮罩（rect / reverse / texture） | `applyMask()` |
| `fsm.js` | 状态机（21 边） | `transition(from, event) → to` |
| `router.js` | URL ↔ 状态 | `parseRoute()`、`navigate()` |
| `save.js` | localStorage 存档 | `load()`、`save()` |
| `loader.js` | 预加载 + 缺失硬报错 | `preload(assets) → Promise` |
| `pwa.js` | SW 注册 | `registerSW()` |
| `fx.js` / `glitch.js` | 特效层 | `applyFx(kind, params)` |

### 10.3 错误处理

| 场景 | 行为 |
|---|---|
| 素材缺失 | `loader.js` 立即抛错，控制台报缺失清单，**不降级** |
| 数据 JSON 损坏 | `JSON.parse` 抛错，页面白屏 + console error |
| 未映射的交互 | 不执行，不猜测 |
| 未知 state 名 | 回退 `entrance` |
| 门禁脚本失败 | 非 0 退出码 |

### 10.4 限流与配额

**无**。纯静态，无网络请求，无配额限制。

---

## 十一、目录结构

```text
Amphoreus/
├── app/                        # 运行时（JS 参照实现）
│   ├── index.html              # 唯一入口
│   ├── js/                     # 18 个模块
│   │   ├── render.js           #   layoutOf() 核心布局
│   │   ├── spine.js            #   Spine 4.1 子集运行时
│   │   ├── spine_render.js     #   Canvas 2D 网格绘制
│   │   ├── fsm.js              #   21 边状态机
│   │   └── ...
│   ├── css/                    # 样式 + clips.css（405 条 @keyframes）
│   ├── data/                   # 编译产物
│   │   ├── states/*.json       #   十态，共 2983 节点
│   │   ├── anim/clips/*.json   #   38 个 clip
│   │   ├── materials/          #   34 个材质 JSON
│   │   ├── manifest.json       #   235 sprite 引用
│   │   └── unbound.json        #   124 条未绑定曲线清单
│   ├── assets/                 # 素材（gitignore，不入库）
│   ├── sw.js                   # Service Worker
│   └── sw-manifest.json        #   179 条预缓存
├── tools/                      # 69 个脚本
│   ├── build_*.mjs / .py       #   编译期
│   ├── verify_*.mjs            #   门禁
│   ├── check_*.mjs             #   门禁
│   └── run_all.mjs             #   全量门禁入口
├── docs/                       # 22 份文档
│   ├── FIDELITY.md             #   保真度差异登记（必读）
│   ├── STATES.md               #   十态清单与证据状态
│   ├── ACCEPTANCE.md           #   E3 人工验收清单
│   ├── AUDIT_FULL.md           #   全量扫描报告
│   └── RENDER.md               #   渲染细节
├── dump/                       # 解包数据（gitignore）
├── content/                    # 文本数据
├── attic/js-2026-11/           # 【待建】旧 JS 版黄金基准，只读
├── lib/                        # 【待建】Dart 主线
├── BUILD_INFO.json             # 构建事实快照
├── LICENSE                     # MIT
└── NOTICE                      # 同人声明 + 版权边界
```

**每层职责**：

| 层 | 职责 | 不含 |
|---|---|---|
| `app/` | 浏览器可运行的全部代码与数据 | 素材原图、源 prefab |
| `tools/` | 编译期转换 + 门禁验证 | 运行时逻辑 |
| `docs/` | 事实记录、差异登记、验收清单 | 教程、营销文案 |
| `dump/` `app/assets/` | 素材（本地） | 一切可能入库的东西 |
| `attic/` | 旧实现（只读基准） | 新代码 |

---

## 十二、性能表现

### 12.1 测试环境

- 机器：本机 macOS（Apple Silicon）
- 浏览器：Chromium 最新稳定版（CDP 驱动）
- 视口：1920×1080 与 1280×720
- 数据：`catalog`（457 节点，最大态）

### 12.2 测试方法

`tools/perf.mjs` 通过 CDP 采样 300 帧的 `requestAnimationFrame` 间隔，取 p50 / p95。

### 12.3 指标

| 场景 | fps | p95 帧耗时 | DOM 节点数 |
|---|---:|---:|---:|
| catalog @1920×1080 | 60 | **17.5ms** | 507 |
| catalog @1280×720 | 60 | **17.1ms** | 507 |

| 其他指标 | 数值 |
|---|---|
| 全量编译 | 0.15s |
| 编译幂等性 | 两次产物 `diff -r` 一致 |
| 几何门禁 | 十态全量 < 1s |
| 首屏可交互（本地回环） | < 3s |

### 12.4 瓶颈分析

1. **DOM 节点数 507 是硬上限**：2983 个逻辑节点里只有 507 个活跃渲染（其余 `alpha=0` 或父隐藏）。超过 ~1000 活跃节点时 Chromium 的布局开销明显上升。
2. **`filter` / `mask-image` 是最大单点开销**：纹理遮罩（133 条）走 `mask-image`，在低端 GPU 上合成耗时会翻倍。
3. **素材体积 50MB 是首屏主要成本**：不在 CPU，在 IO。gzip 后约 12MB。

### 12.5 调优建议

| 症状 | 调法 |
|---|---|
| 帧耗时 > 20ms | `?perf=1` 定位到具体节点，看是否在大面积 `mask-image` |
| 首屏 > 5s | 检查素材是否被重复请求；确认 SW 预缓存生效 |
| 内存 > 500MB | 切 `?fx=css`（关掉 WebGL 层） |
| 滚动/拖拽掉帧 | 该类交互不在本案范围；固定舞台无需滚动 |

---

## 十三、安全与隐私

### 13.1 数据收集

**零收集**。无网络请求、无分析脚本、无 Cookie、无指纹、无 CDN。

### 13.2 数据存储

`localStorage` 仅两项：

| 键 | 内容 |
|---|---|
| `amphoreus.unlocked` | 已解锁的状态名数组 |
| `amphoreus.lastState` | 上次停留的状态名 + `v` / `at` |

**不存**：原作资源 ID 映射、用户身份、任何可关联信息。

### 13.3 传输加密

无传输。纯本地静态文件。

### 13.4 权限模型

无权限申请。Service Worker 用于离线缓存，不读取跨源内容。

### 13.5 已知风险

| 风险 | 影响 | 缓解 |
|---|---|---|
| 素材来自解包 | 版权风险 | 素材不入库；同人非商业；[NOTICE](./NOTICE) 明示 |
| `RPG_CN.ttf` 不属 MIT | 许可边界 | 字体不入库；NOTICE 单独声明边界 |
| 加载第三方解包脚本 | 供应链 | 编译脚本只用标准库，无 `npm install` |

### 13.6 漏洞上报

见 [SECURITY.md](./SECURITY.md)（若无此文件，通过 Issue 或邮件联系维护者）。**不承诺绝对安全**——本项目无服务端，攻击面仅为静态文件投毒。

---

## 十四、兼容性说明

### 14.1 浏览器

| 浏览器 | 状态 | 说明 |
|---|---|---|
| Chromium ≥120 | ✅ 主目标 | 全部门禁在此验证 |
| Edge（Chromium 内核） | ✅ 预期可用 | 未单独验证 |
| Firefox | ⚠️ 未验证 | S3 场景，只保「能开、不碎图」 |
| Safari | ⚠️ 未验证 | 同上；`mask-image` 前缀行为可能不同 |

### 14.2 平台

| 平台 | 状态 |
|---|---|
| Web（桌面浏览器） | ✅ |
| PWA（可安装） | ✅ 十态离线可开 |
| 移动端浏览器 | ⚠️ 可打开，非响应式（按 1920 缩放） |
| 桌面应用 / 原生 App | ❌ 明确不做（只做 Web + PWA） |

### 14.3 运行时

| 项 | 要求 |
|---|---|
| Node.js | ≥20（编译与门禁） |
| Python | ≥3.10（`build_spine.py`、解包工具） |
| Flutter SDK | ≥3.24（Dart 主线，未开工） |
| 分辨率 | 1920×1080 为设计基准；1280×720 已验证 |

### 14.4 明确不支持

- IE / 任何非 Chromium 旧内核
- 移动端响应式重排
- 触屏手势（只保「能点」）
- 音频播放（范围内无音频素材）

---

## 十五、已知问题与限制

### 15.1 已知问题

| # | 问题 | 影响范围 | 临时规避 | 跟踪 |
|---|---|---|---|---|
| 1 | P0 材质只到 B/C 级 | Dissolve / OneChannel 特效非 shader 级一致 | 已登记等级；需要时补 shader | [FIDELITY.md](docs/FIDELITY.md) |
| 2 | 99 个 `wikiDialog` 组件材质引用为空 | wikiDialog 节点级特效无证据 | 不宣称已复刻 | [FIDELITY.md](docs/FIDELITY.md) |
| 3 | 书页正文缺失 | `bookletPage` 8 页正文不可显示 | 标 `BLOCKED`，不编造 | [STATES.md](docs/STATES.md) |
| 4 | `talk` 的 `MimiDeco` 缺 skeleton `2396551397568449043` | talk 态该装饰不可画 | 真源仅两套 spine；跳过该节点 | BUILD_INFO `knownGaps` |
| 5 | `ComCircle30` / `RoundCornerFrame` 遮罩贴图不存在 | 两处遮罩缺失 | 解包目录中确无，无法补 | BUILD_INFO `knownGaps` |
| 6 | `star` 态仅 147 节点 | 面板关闭态 | 已知；`StarContent` 未实例化 | [STATES.md](docs/STATES.md) |
| 7 | 18 个孤儿 PNG | `sprites/` 253 vs 引用 235 | 待查是 atlas 分片还是真冗余 | §15.3 |
| 8 | 门禁仅本地 Chromium | Firefox/Safari 未验证 | S3 场景不判像素 | §14.1 |
| 9 | **124 个 prefab 只覆盖 10 个** | 14 个弹窗 + 26 个 booklet 模板 + 58 个 widget 未纳入 | 不宣称已复刻，见 §3.1.1 | §15.4 |
| 10 | **158 个 `.anim` 只转译 38 个** | 动画覆盖约 24% | 不把 84.5% 绑定率读成完成度 | §3.3 |
| 11 | **281 个 Material 只分级 34 个** | 材质覆盖约 12% | 同上 | §3.4 |
| 12 | **tarot block 导出曾实质失败** | 旧脚本漏 10 个 block，`source-dump/*` 全空 | 见 §15.4；日志不可作完成凭证 | §15.4 |

### 15.2 未实现功能

| 功能 | 未实现原因 | 计划状态 |
|---|---|---|
| Flutter Web 重写 | 主线未开工（M0） | 计划中，无时间承诺 |
| `attic/js-2026-11/` 归档 | 同上，是 M0 第一张卡 | 计划中 |
| 移动端响应式 | 与「固定 1920×1080 舞台」冲突 | 不做 |
| 音频 | 范围内无素材 | 不做 |
| 账号 / 云存档 / 联网 | 与纯静态冲突 | 不做 |
| 战斗 / 抽卡 / 养成 / 任务 | 原作独立系统，复刻界面不涉及 | 不做 |
| 书页叙事正文 | 运行时文本不在解包范围（**已验证**：`type='TextAsset'` 且 container/name 含 `tarot` 的资产为 **0**） | `BLOCKED`，不做 |
| 14 个 tarotbook 弹窗 | 未在十态范围内，且缺交互源码 | 待定，无排期 |
| 14 张命途卡（`tarotbookcard01..14element`） | 当前以 `sprites/` 静态图近似 | 待定，无排期 |

### 15.3 待查证

- **18 个孤儿 PNG**：`.gitignore` 掉的 `app/assets/sprites/` 有 253 个 PNG，`manifest.json` 引用 235 个。需确认剩余 18 个是 atlas 分片（应删）还是预留（应保留）。

### 15.4 tarot 资产的导出缺口（必须知道，否则会重复踩）

全量解包数据已完整就位（`hsr_all_assets.sqlite3` 797 万条 / 9,901 个 `.block` / 105G），但**「数据在手」不等于「资产已导出」**。当前状态：

| 项 | 状态 | 证据 |
|---|---|---|
| 资产索引 | ✅ 完整可用 | `SELECT COUNT(*) FROM assets` = 7,978,550 |
| 124 个 prefab 的路径 | ✅ 已全部查明 | `container_l LIKE 'assets/asbres/ui/tarotbook/%' AND container_l LIKE '%.prefab'` |
| 158 个 `.anim` 的路径 | ✅ 已全部查明 | 同上，`ui/animation/tarotbook/%` |
| **prefab 本体（节点树 JSON）** | ❌ **未导出** | `source-dump/{probe-prefab,tarot-main-dump,tarot-main-dump2,tarot-main-names,tarot-prefabs}` 与 `tarot-dump/` 全部 **0 文件** |
| **旧脚本产物** | ❌ **只有 7 个通用组件 JSON** | `exports/tarot-ui-all-blocks/`；日志写 `Finished exporting 107 assets` / `FILES=4350`，与产物不符 |

**根因**：`export_tarot_ui_all_blocks.ps1` 硬编码了 21 个 block 哈希，对照 sqlite 的真实分布只覆盖了 20 个关键 block 中的 **10 个**。漏掉的是资产量最大的几个：

| 漏掉的 block | tarot 资产数 |
|---|---:|
| `c7b2f65d4c4cf68f6019a10f5c535d2f` | 1,335 |
| `5fa305fde9c53665a4caceadb445129d` | 1,023 |
| `0c3c1fe882be95d337ffbb2c81fa43ac` | 1,004 |
| `a2457e8800b4d2fe5565b1bb630eb82b` | 283 |
| `a70f268126513a242ba88114eb240110` | 143 |
| `26c347d519581601daffbfd03c60be6a` | 132 |
| `09cae973350acd1061df72ee6b8e13f1` | 86 |
| `f816d4b66c62210d86bc8c0833838f06` | 74 |
| `16779d3492d72f6bb739bfbd95c437dd` | 66 |
| `c523f37e2a138ead734d3509a0ee1339` | 62 |
| **合计** | **4,208** |

**唯一的运行环境限制**：`AnimeStudio.CLI` 是 .NET 程序，但依赖 `Texture2DDecoderNative.dll` / `AnimeStudio.FBXNative.dll` / Windows 版 `libSkiaSharp.dll` / `glfw3.dll`，**只能在 Windows x86-64 上跑**。在 macOS arm64 上会直接抛：

```
System.IO.FileLoadException: The assembly architecture is not compatible
                          with the current process architecture.
```

**已有的跑法**（Windows 虚拟机 + `Z:` 盘映射）：

```powershell
& $cli (Join-Path $root "$hash.block") $out --game SR --export_type Dump `
       --group_assets ByContainer `
       --types GameObject,RectTransform,Transform,Image,Text,MonoBehaviour,Animator,AnimationClip --silent
```

关键在 `--export_type Dump`（不是 `Convert`）与 `--types` 里必须带 `GameObject,RectTransform,Transform`——只有 `Dump` 才产出节点树，`Convert` 只产出可渲染资产。这就是「7 个 JSON」与「124 个 prefab」的差别所在。

**判定标准**：**不信日志，只信产物。** `Finished exporting N assets` 与 `find <out> -type f | wc -l` 必须一致；不一致时以产物为准，且不得在 PROGRESS 里记为「已导出」。

### 15.5 E3 人工验收未通过项

| # | 场景 | 判定 |
|---|---|---|
| 1 | 书册翻页中帧序列无撕裂 | 否，未人工签字 |
| 2 | 1920×1080 与 2560×1440 布局一致 | 否，自动矩阵 4/4 通过但人工未签 |
| 3 | 十态与官方界面逐像素一致 | **否** |
| 4 | `?fx=gl` 与 `?fx=css` shader 差异符合官方材质 | 否 |
| 5 | 长时运行与跨浏览器兼容 | 否 |

**必须明确**：自动门禁全绿 ≠ 人工验收通过。本项目**不宣称逐像素 1:1**。

---

## 十六、更新日志

遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循[语义化版本](https://semver.org/lang/zh-CN/)。

### [Unreleased]

#### 计划
- M0：建 Flutter 工程骨架，旧 JS 迁 `attic/js-2026-11/`
- M0：五条门禁命令全绿

### [0.9.0] — 2026-11-29

#### 新增
- PWA 完整实现：Service Worker + manifest + 179 条预缓存，十态离线可开
- `tools/verify_pwa.mjs` 离线门禁
- `tools/verify_render_coverage.mjs` 组件覆盖门禁（Image / Graphic / Text / Spine / Button 全落到编译字段）
- `tools/verify_subset.mjs` 解包子集完整性验证（29,412 文件 / 241 纹理 / 39 动画 / 37 clip）
- `tools/inventory_extract.mjs` 解包清单生成
- `tools/project_indexes.mjs` 索引投影（12,547 行 SQLite）
- tarot-cards 卡牌实验

#### 修复
- 命中热点根因：`MonoInControlButton` / `IntroButton` / `UINavigationButton` 未被识别为按钮 → entrance 命中节点从 4 恢复到 8
- 贴图三角形不落画布：affine 平移改由 UV 起点反推
- 右页空白：不再无条件预应用 `StandbyR`

#### 变更
- 全量扫描重跑：BLOCKED 19 / GAP 2 / DEAD 11 / NOTE 42
- 节点总数更正为 2983（此前手册误记为 2573）

### [0.8.0] — 2026-11-26

#### 新增
- Spine 4.1 子集运行时（`app/js/spine.js`），对官方 4.1.56 采样通过 2e-3 容差
- 405 条 `@keyframes` 从源 `.anim` 编译（862,699 字节）
- 34 个材质参数表（`app/data/materials.json`），8 类分级
- `app/css/booklet3d.css` CSS 3D 翻页（时长 1.333333s 来自源 Spine）

#### 修复
- `app/js/render.js` 的 `layoutOf()` 三处坑（不再二次 scale / 45° 奇异 / pivot y 翻转）

### [0.7.0] — 2026-11-25

#### 新增
- 十态静态几何编译通过，AABB 最大误差 0.06px，`offsetWidth/Height` 误差 0.00px
- 21 边状态机，每边注源码出处
- 遮罩门禁：145 条（Texture 133 / Rectangle 12 / reverse 7）

#### 变更
- 明确 E3 人工验收未完成，不宣称逐像素一致

### [0.1.0] — 2026-11-20

#### 新增
- 初始版本：入口页骨架、解包导入工具链、双语文档

---

## 十七、后续路线图

**以下为非承诺计划，不含交付时间。**

| # | 计划项 | 状态 | 目标版本 |
|---|---|---|---|
| 1 | M0：Flutter 工程骨架成立 | 未开始 | 0.1.0 |
| 2 | M0：`attic/js-2026-11/` 归档为只读基准 | 未开始 | 0.1.0 |
| 3 | M1：146 个 JSON 进 `assets/data/`，Dart 全部解析（2983 节点 0 例外） | 未开始 | 0.2.0 |
| 4 | M2：素材层 + 缺失硬报错 | 未开始 | 0.3.0 |
| 5 | M3：渲染层 `CustomPainter` + `layoutOf()` 等价实现 | 未开始 | 0.4.0 |
| 6 | M4：Spine 运行时 Dart 重写 | 未开始 | 0.5.0 |
| 7 | M5：678 条曲线重放到 ≤0.1px，124 条给出不能绑的原因 | 未开始 | 0.6.0 |
| 8 | M6：材质分级复刻 | 未开始 | 0.7.0 |
| 9 | M7：状态机 + 存档 + PWA | 未开始 | 0.8.0 |
| 10 | **S1 回归：Dart vs JS 参照版差异率 = 0** | 未开始 | 1.0.0 |
| 11 | 18 个孤儿 PNG 定性 | 待查证 | 不限 |
| 12 | E3 人工逐帧签字 | 未完成 | 不限 |

---

## 十八、参与贡献

### 18.1 开发环境搭建

```bash
git clone https://github.com/ntars/Amphoreus.git
cd Amphoreus
# 素材需自行解包，见 §7.3
node tools/run_all.mjs    # 确认基线全绿再动手
```

### 18.2 分支模型

- `main` — 稳定可运行
- `feat/<主题>` — 功能
- `fix/<主题>` — 修复
- 合并前必须 `node tools/run_all.mjs` 全绿

### 18.3 提交规范

[Conventional Commits](https://www.conventionalcommits.org/zh-hans/)：

```text
feat(spine): 实现交错权重网格采样
fix(layout): 45° 时改用长宽比求解
docs(fidelity): 登记 wikiDialog 材质证据缺口
```

### 18.4 PR 要求

1. `node tools/run_all.mjs` 全绿；
2. 若改动渲染或布局，必须提供 `verify_geometry.mjs --strict` 前后数字；
3. 若改动动画，必须提供 `check_anim.mjs` 结果；
4. **不得引入截图作为渲染源**（`audit_no_screenshots.mjs` 会拦）；
5. **不得伪造高亮**或用假数据填补缺失；
6. 新增缺口必须登记到 [docs/FIDELITY.md](docs/FIDELITY.md)。

### 18.5 行为准则

- 讨论技术，不评价人；
- 缺证据就写「缺证据」，不猜；
- 版权问题一律按 [NOTICE](./NOTICE) 执行。

### 18.6 Issue 模板

| 类型 | 须包含 |
|---|---|
| Bug | 复现步骤、`?state=` 参数、Console 输出、`perf=1` 数据 |
| 保真度差异 | 哪个态、哪个节点 id、源数据出处、期望 vs 实际 |
| 功能建议 | 为什么现有方案不够、是否与「不伪造」原则冲突 |

---

## 十九、版权与许可

```text
Copyright © 2026 Amphoreus contributors. Licensed under MIT.
```

- **许可证**：MIT，全文见 [LICENSE](./LICENSE)。
- **SPDX 标识符**：`MIT`
- **覆盖范围**：仓库内全部原创代码、文档与数据构建脚本，无 Apache-2.0 或其他许可分区。
- **不覆盖**：《崩坏：星穹铁道》游戏素材（贴图、字体、atlas、prefab、动画、材质）版权归米哈游（miHoYo / HoYoverse）所有，**不入库**。`RPG_CN.ttf` 不属于 MIT 授权范围。

---

## 二十、NOTICE 合规声明

### 20.1 第三方依赖

| 类别 | 依赖 | 许可 |
|---|---|---|
| 运行时 | **无** | — |
| 编译期 | Node.js 内置模块 | MIT（Node.js 自身） |
| 编译期 | Python 标准库 | PSF |
| 数据格式 | Spine 4.1（`.skel` 解析，自实现） | Spine Runtimes License（仅格式参考，未引入其代码） |

网页部分**不加载**外部脚本、字体或图片，无 CDN 依赖。

### 20.2 同人声明

本项目是《崩坏：星穹铁道》的同人实现，不用于商业用途。游戏及其中的地名、人物、设定、美术与音频素材版权归米哈游所有。本项目与米哈游无隶属、赞助或背书关系。

### 20.3 完整声明

第三方依赖摘要、版权边界与素材使用限制见 [NOTICE](./NOTICE)。**本章不替代 NOTICE 文件。**

---

## 附：文档索引

| 文档 | 内容 |
|---|---|
| [docs/FIDELITY.md](docs/FIDELITY.md) | 保真度差异登记（**改动前必读**） |
| [docs/STATES.md](docs/STATES.md) | 十态清单、组件覆盖、supportRoots 策略 |
| [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) | E3 人工验收清单（含未通过项） |
| [docs/AUDIT_FULL.md](docs/AUDIT_FULL.md) | 全量扫描报告（10 项口径，脚本重算） |
| [docs/RENDER.md](docs/RENDER.md) | 渲染细节 |
| [docs/ANIM.md](docs/ANIM.md) | 动画编译细节 |
| [docs/ASSET_EXTRACTION.md](docs/ASSET_EXTRACTION.md) | 素材提取流程 |
| [docs/BASELINE.md](docs/BASELINE.md) | 基线快照 |
| [NOTICE](./NOTICE) | 第三方依赖与版权边界 |

---

## 相关文件

- 许可全文：[`LICENSE`](./LICENSE)
- 第三方依赖与版权边界：[`THIRD-PARTY.md`](./NOTICE)
- 参与方式与提交规范：[`CONTRIBUTING.md`](./CONTRIBUTING.md)
- 漏洞上报渠道：[`SECURITY.md`](./SECURITY.md)
- 社区行为规范：[`CODE_OF_CONDUCT.md`](./CODE_OF_CONDUCT.md)
- 交接说明与当前状态：[`HANDOFF.md`](./HANDOFF.md)、[`PROGRESS.md`](./PROGRESS.md)
- 开发约定：[`AGENTS.md`](./AGENTS.md)
- 英文版：[`README_EN.md`](./README_EN.md)
