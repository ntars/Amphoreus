# Amphoreus Web 复刻 - 执行计划与进度

## 目标树

### 总目标
将《崩坏：星穹铁道》书册 UI 完整复刻为纯 Web 实现，要求与游戏内界面"一模一样"（L1-L4 四级保真度）。

### 阶段分解

| 阶段 | 目标 | 入口条件 | 出口证据 |
|------|------|----------|----------|
| M0 | 环境与基线 | 无 | `node -v && python3 -V` 通过，BASELINE.md 存在 |
| M1 | 拿到布局真相 | M0 通过 | dump JSON 含完整 rt 六字段，check_dump.mjs exit 0 |
| M2 | 资产管线 | M1 通过 | app/assets/sprites/ 完整，verify_assets.mjs exit 0 |
| M3 | 布局编译器 | M2 通过 | app/data/states/*.json 几何与 dump 误差 ≤1px |
| M4 | Web 运行时 | M3 通过 | smoke.mjs exit 0，所有 state 可渲染 |
| M5 | 动画编译 | M4 通过 | data/anim/*.json 数量 = dump clip 数 |
| M6 | 材质与特效 | M5 通过 | verify_materials.mjs exit 0 |
| M7 | 交互与状态机 | M6 通过 | fsm.js + input.js，跳转表完整 |
| M8 | 验证体系 | M7 通过 | run_all.mjs exit 0，perf.mjs 达标 |
| M9 | 交付与发布 | M8 通过 | BUILD_INFO.json 三号齐变，git ls-files 无素材 |

### WBS 任务依赖图

```
M0 (T0.1-T0.9) → M1 (T1.1-T1.x) → M2 (T2.1-T2.5)
    ↓                                              ↓
M3 (T3.1-T3.x) → M4 (T4.1-T4.x) → M5 (T5.1-T5.x)
    ↓                                              ↓
M6 (T6.1-T6.x) → M7 (T7.1-T7.x) → M8 (T8.1-T8.x)
    ↓                                              ↓
M9 (T9.1-T9.x) → M10 维护流程
```

## 当前状态

### 已完成 (M0 全部落地)
- ✅ T0.1 环境检查：Node v26.13.1, Python 3.15.2, tarotbook 目录存在
- ✅ T0.2 冻结基线：docs/BASELINE.md (含 dump 文件清单、素材清单)
- ✅ T0.3/T0.6/T0.9 冒烟脚本：tools/smoke.mjs (CDP 驱动 + 断言)
- ✅ T0.4/T0.7 门禁骨架：verify_geometry.mjs, verify_clips.mjs, verify_states.mjs
- ✅ T0.5 仓库结构确认：app/ tools/ dump/ 存在
- ✅ T0.8 浏览器驱动：tools/lib/cdp.mjs (零依赖 CDP)
- ✅ dump JSON 结构确认：10 个 state 文件含完整 rt 六字段 + stage.aabb
- ✅ M2 资产管线部分完成（13/56 tarotbook PNG 已复制）
- ✅ JS/CSS 模块创建（main.js, loader.js, render.js, app.css）

### 待执行
- M3 布局编译器重写（使用 rt 字段数据实现精确几何定位）
- M4-M9 各阶段任务

### Open Blockers
- M1 原始采集路径不可用（游戏本体已删除），但 dump JSON 已有完整 rt 数据，可跳过 M1 直接进入 M2/M3

## 决策记录

| ID | 决策 | 原因 | 影响文件 |
|----|------|------|----------|
| D0.1 | 跳过 M1 原始采集 | dump JSON 已有完整 rt 六字段 + stage.aabb | docs/BASELINE.md#M1-status |
| D0.2 | 使用 Python/Pillow 获取 PNG 宽高 | identify 命令不可用 | tools/build_sprites.mjs |
| D0.3 | dump JSON 有完整 rt 数据 → 可实现精确布局（L1 ≤1px） | anchorMin/Max, pivot, sizeDelta 齐全 | tools/build_layout.mjs |
| D0.4 | M0 全部落地 | 环境检查通过，BASELINE.md 存在，门禁骨架就绪 | PROGRESS.md |

## 验证命令

```bash
# M0 环境基线 (T0.1)
node -v && python3 -V && ls /Users/ntars/Temp/hsr-ui-extract/exports/convert-all/assets/asbres/ui/tarotbook | head

# M1 布局真相（跳过，dump JSON 已有完整数据）
node tools/check_dump.mjs dump/

# M2 资产管线
node tools/build_sprites.mjs --cache app/assets/sprites/
node tools/verify_assets.mjs

# M3 布局编译器（待重写）
node tools/build_layout.mjs --state bookletCover
node tools/check_layout.mjs dump/bookletCover.json app/data/states/bookletCover.json

# M4-M9 门禁
node tools/run_all.mjs
```

## 风险与约束

1. **M1 BLOCKED**：游戏本体已删除，无法重新采集 dump。但现有 dump JSON 包含完整 rt 六字段 + stage.aabb，可跳过 M1。
2. **官方素材优先**：禁止用截图当渲染源，所有视觉元素必须来自解包素材。
3. **禁止猜布局**：所有几何来自 dump/*.json，坐标/尺寸必须注释 source。
4. **禁止引入框架**：无 React/Vue/Tailwind/Webpack/Vite；无 npm 运行时依赖；离线可跑。

## 第 11 轮（2026-11-29）— M0/M4/M7/M9/M10 收尾

CMD: node tools/run_all.mjs
EXIT: 0
OUT: === geometry === / === smoke === PASS: catalog smoke test (nodes=457, missing=0) / === anim === / === masks === / === assets === / === states === / === pwa === / === docs === / === materials === PASS: materials 77 个组件 JSON（必需 5/5）+ 27 个 fbx，全部可解析 / === subset === / PASS: 10/10 checks passed / ALL GATES PASSED
VERDICT: PASS

本轮修掉的真实缺陷：

1. **几何二次缩放**（T4.9/T4.10）：`build_layout.mjs` 的 `box` 已含 localScale，`render.js` 又乘 `transform: scale()`，`Loop/Line` 偏差 1.6 亿像素。改为 `layoutOf()`：rot≈0 直接用 `box`；rot≠0 用长宽比反解未旋转边长（45° 时行列式退化，改用 `ratio=(local.w*sc[0])/(local.h*sc[1])`），绕 pivot 旋转后平移到 dump AABB 最小角。10 态 `maxAabb=0.18px`。
2. **动画覆写静置旋转**（T5.x）：`buildFrames` 静态帧只写 translate，把 catalog 图标 4.47° 倾角拉正。改为 `baseRot` 参与合成。
3. **命中层**（T7.x）：`index.html` 只加载 `node.css`，而指针规则写进了未被引用的 `app.css` → 全屏 `opacity:0` 遮罩抢点击。规则移入 `node.css`，并新增子树并集 `hitplane`（Button 常是 0×0 容器）。
4. **交互从未接线**：`router.js` 新建，`main.js` 改为可重渲染（`show(state)`），补 `mountButtonStates`。
5. **PWA**（T9.3）：`manifest.json` 无图标、无 `.webmanifest`、SW 只缓存 13 个文件。改为 `manifest.webmanifest`（192/512/maskable 图标由官方书页贴图生成）+ `tools/gen_sw_manifest.mjs` 生成 179 项预缓存清单 + 运行时补缓存；注册语句内联进 `index.html`。
6. **性能判据**（T10.2）：`perf.mjs` 把 `1000/p95` 当 fps，实际帧率 60 被判成 57。按手册 22.2 改为 3 秒窗口平均帧率，并补上 23.6 的 `p95≤20ms` 判据。
7. **门禁脚本自身**：`run_all.mjs` 用 `catch {}` 吞错且几何调用漏参数（9/19 假通过）；`verify_materials.mjs` 指向已删的 `exports/`；`verify_docs.mjs` 硬编码 `~/Downloads/...md`。

状态变更：`tasks.json` 中 T1.1/T1.4/T1.6/T1.7/T1.8 由 done 降级为 blocked（M1 采集环境不可复现，无 E1 证据）。

## 第 12 轮（2026-11-29）— Spine / 纯色 Graphic 渲染补齐

CMD: node tools/run_all.mjs
EXIT: 0
OUT: === coverage === ... PASS render coverage 10 states：Image/Graphic/Text/Spine/Button 全部落到编译字段 / === spine-refs === PASS Spine state references and source layout metadata verified（已知缺口 1 个 skeleton） / PASS: 12/12 checks passed / ALL GATES PASSED
VERDICT: PASS

1. `build_layout.mjs` 之前完全忽略 `SkeletonGraphic` 与 `Graphic` 组件：dump 里 11 个 Spine 节点、85 个无 sprite 的 Graphic 全部编译成空 div。新增两个分支后，Spine 节点带 `skeletonDataPathId` + 源布局元数据，Graphic 记为 `img.plain`。
2. `app/js/spine_render.js` 的挂载选择器写的是 `.node[data-id] > .a > .art`，与扁平渲染结构（只有 `.n`）不匹配，即使有数据也挂不上；改为 `.n[data-id]`，`main.js` 接入 `mountSpine`。
3. `app/js/image.js` 对无 sprite 的 Image 直接 `data-missing` 返回；纯色 Graphic 应有的 `background-color` 从未画过。现在按顶点色填充，`wikiDialog` 的 Scanline/BgGlow、`mail` 的 ScanEff 均可见。
4. 新增 `tools/verify_render_coverage.mjs`（12 步门禁），逐状态核对视觉组件是否落到编译字段，防止再出现「组件静默丢失」。
5. `supportRoots` 确认是 prefab 模板采集（7 个 MainIcon* 共用同一 AABB `[916,496,1004,584]`），无实例坐标，按手册 9.3 不渲染，已在 `docs/STATES.md` 与 DECISIONS D008 记录。
6. `talk` 的 `MimiDeco/Fill/Spine` 缺 skeleton `2396551397568449043`（真源 spine 目录只有两套），登记为唯一已知缺口；数据补齐后门禁会主动报错。

## 第 12 轮附录（2026-11-29）— 网上资料复现：翁法罗斯塔罗卡分层闪卡

> 用户指令：收集网上资料，照着复现。产物在 `experiments/tarot-cards/`，**不属于**手册交付物，不进 `app/`，不参与 `run_all.mjs`。

CMD: cd experiments/tarot-cards && python3 -m http.server 8123，浏览器 http://127.0.0.1:8123/index.html
EXIT: 0
OUT: CDP 探针 `ready 15 / cards 15 / imgLoaded 30/30`；点第 3 星 → `on:3 lit:0.60 已点亮 3/5 章`；点第 5 星 → `on:5 full:true 已点亮 5/5 章 · 火种已燃`；倾斜 `rx:7.8deg ry:9.1deg o:1.000 u:2.58px`；`errs 0`
VERDICT: PASS（实验交付；主仓门禁复跑 `PASS: 12/12` 未受影响）

1. 资料共四源，写入 `docs/REFS.md`：分层闪卡实现参照 `xi-kari.github.io/delta-me13-skill/cards.html`（取倾斜 13°、`--u=卡宽/100`、三层视差 3.1u/2.3u/2.5u/1.9u、箔光三件套 foil/spark/glare 的混合模式与透明度系数、`--o=min(1,hypot*1.2+0.12)`、sway 7.5s 与 `--i*-1.15s` 延迟、拆层虚线配色）；《如我所书》规则取 Fandom「12 章×5 节、每节点亮一个逐火节点」、BWIKI「五颗星随章节慢慢亮起」、设计分析「每章点亮一朵印记，第五章点亮火种、卡面流光」。
2. 复现内容：三层互斥分区合成卡面（back 不透明 / front 边框+人物挖空徽记 / crest 按 `geo.js` 百分比定位）、指针倾斜与视差、箔光随 `--o` 渐显且静止为 0、拆层视图 `translateZ(±26u)` + 三色虚线、五星章节点亮（`--lit` 驱动暖光、5/5 触发 `.full` 火种呼吸 + `.ignite` 一次性点燃）、localStorage 记忆、点击放大预览。
3. 踩到的坑（写进 README）：`chrome --headless=new --screenshot` 抓整页时 webp 解码未完成，15 张卡只有 2 张有画面，误判为渲染失败；改用 CDP `Page.captureScreenshot` + clip，并在截图前滚动一遍触发 `loading="lazy"`，`pendingImgs=0` 后一次拍全页，`shots/full.jpg` 15/15 正常。
4. 已知偏差登记：`foil` 用 `color-dodge`，对浅色底敏感，本组素材下 `--o≈1` 时人物被压到近白（参照页同参数，未擅自调低；要贴合观感把系数 `.85 → .55~.65`）。
5. 不接入主应用的理由：`catalog`/`wikiDialog`/`bookletPage`/`star` 的 dump 无任何卡面节点，塔罗卡只在 `supportRoots`（prefab 模板、无实例坐标，D008 不渲染）。接入前提与步骤写在 `docs/REFS.md` 第 5 节。

## 第 13 轮（2026-11-29）— bookletPage 四层渲染修复 + 可见性门禁

CMD: node tools/run_all.mjs
EXIT: 0
OUT: === geometry === PASS geometry 10 states, worst=0.17px / === visibility === PASS visibility 10 states, top-6 面积节点全部可见 / === states === PASS states 10/10 可打开，主链 20 步闭环，72 项断言 / PASS: 13/13 checks passed / ALL GATES PASSED
VERDICT: PASS

1. 目标对齐：用户明确「搜索网上如我所书的样子，然后进行复刻，确保一模一样」「无论是截屏还是视频，都用得上」。据此用 `yt-dlp` 抓 B 站实机录像 `av114822259676203`（45.1s / 1280x640 / 30fps），`ffmpeg -vf fps=2` 抽 90 帧到 `/tmp/refvids/f1/`，以帧 041（打开的书）作为验收基准；视频帧只用于比对，几何/颜色/文本一律仍取自 dump 与 `app/data/`（AGENTS.md 第 2、3 条）。
2. `bookletPage` 的「整块黑屏」其实是四个 bug 叠加，逐个按数据修：① FadeIn 曲线还原静置 alpha（D010）；② 反相遮罩不再掏空全屏背景（D011）；③ 根级层序表 `ROOT_LAYER`（D012）；④ dump aabb 的 Unity→CSS 翻转（D013）。
3. 第 4 条尤为关键：`Outside/BtnClose` 的 aabb `[1820,944,1920,1044]` 直接当 CSS 读会落在右下角，而实机 X 在右上角；`FunctionPanel` 同理。翻 Y 后几何门禁复跑 `worst=0.17px` 仍全部 ≤1px。**旧门禁是自证**——浏览器 rect 来自未翻转的 box，与未翻转的 dump aabb 恒等，镜像错误被掩盖了两轮。
4. 左页纸：`PageFrame/Left` 只有 SmoothMask、无 Image，纸本体靠 `SpinePge` 的 skeleton，而采集只有两张 spine 贴图、没有 `.skel`。用遮罩贴图当底板（D014），并打 `data-mask-base` 标记，双页终于完整。
5. 新增 `tools/verify_visibility.mjs`（run_all 第 6 步，D015）：每态取面积前 6 的 active 节点，断言有效 opacity ≥0.05、非隐藏、带 Image 的节点背景图已解析。首跑就抓到 `wikiDialog/wikiError` 的 `BgGlow`（alpha 0）与 `reward` 的 `Patten`（0.03），核对 dump 后确认是数据原值 + 无动画曲线，列入豁免并写清出处。几何门禁只看 rect，抓不到这类整枝透明，这条门禁补的就是这个盲区。
6. 已知未修（数据缺口，不编造）：书页正文 `BookPro/Page*/Text` 在 dump 里 `active=false` 且 value 空；按钮 Normal 态 `Frame/Bg` 为 `active=false` 导致红纹裸露。两条都写进 `docs/STATES.md`。
7. 命中层遮挡（D016）：`MainBookPanel/Bg/BtnEmptyNext` 与书签羽毛被纸面盖住，`render.js` 把 `data-hit` 节点整枝提到 `layer*100000+90000+order`，两者浮出且可点。
8. 无底装饰纹理（D017）：`PreBtn/NextBtn/BtnLeft/BtnRight` 的 `Frame/Bg` 磨砂底 `active=false`，`Mask/Bg` 的 `TarotBookComRoundBtn_RedPattern` 裸露成两个饱和橙块；`orphanMaskChildren()` 判定后整枝 `display:none`，几何门禁跳过这些节点。
9. 踩坑记录：改 `app/js/*.js` 后截图必须绕 service worker——`sw.js` 是 cache-first，旧的 render.js 会被缓存，`Page.captureScreenshot` 拍到的还是上一版（`bookletPage8.png` 与 `7` 的 sha256 完全一致就是这个原因）。`/tmp/shot.mjs` 现已先 `getRegistrations().unregister()` + `caches.delete()` 再带 `fresh=timestamp` 重载。
10. 另发现 `catalog` 底色发灰（`Bg` 之上有 `BgBlock`/`UIFrame` 的暗罩）、图标名有 `<ub>` 富文本标记泄漏，均为既有问题，未在本轮处理，留给下一轮。


## 第 14 轮（2026-11-30）— 顶点色染色 / 九宫格边框 / inactive 渲染守卫

CMD: node tools/run_all.mjs
EXIT: 0
OUT: === geometry === PASS geometry 10 states, worst=0.17px / === visibility === PASS visibility 10 states, top-6 面积节点全部可见 / === docs === PASS docs verified: §4 40 张任务卡 / tasks.json 78 条 / PASS: 13/13 checks passed / ALL GATES PASSED
VERDICT: PASS

断点（下一条可直接执行的命令）：
```
cd /Users/ntars/Documents/Github/Amphoreus && node tools/run_all.mjs
```

1. **紫红背景真因**：`BgRoot/PictureBg/BgLine2` 是彩色噪声贴图 `ui-noise-57-c935ae93.png`（256x256）+ 顶点色 `#0c238c` alpha 0.2196。旧 `image.js` 对非白顶点色用 `background-color + background-blend-mode: multiply`，color 层 alpha=1 把整块矩形涂实，于是红/品红噪声被放大成大色块并盖住星空。新增 `tools/build_tint_index.py` 生成 `app/data/tint.json`（`mask`/`color` 两类，实测 mask=168 / color=85 / 共 253 张），`image.js` 改为三路：白/灰度图走 `background-color + mask-image`，彩色图走 canvas 逐像素 multiply（`destination-in` 裁回 alpha），白顶点色直接用原图。
2. **九宫格 slice 丢失**：`img.mode='sliced'` 但 `img.slice=null` —— `_sprites.json` 只收了部分贴图的 border。`build_layout.mjs` 增 `sliceOf(c, sp)`（组件 border 优先，其次 sprite border），修复后描边按九宫格绘制。
3. **sprite 名表不全**：`_sprites.json` 只是有边框信息的子集，完整名表在 `app/data/assets.json` 的 `sprites` 键（241 条）。合并后 `bookletPage` 的 169 个 img 节点全部 `resolved=true`，`data-missing` 归零。
4. **Graphic 基类覆盖 Image**：dump 同一节点会同时列出 `Image` 与 `Graphic`，旧 `readComponents` 按顺序 switch，后者把 `out.img` 覆盖成 `plain:true` 纯色块 —— 所有图标退化成白色方块。改为 `case 'Graphic': if (out.img) break;`。
5. **inactive 节点被重新点亮**：`render.js` 已对 `!n.active` 设 `display:none`，但 `applyText` 无条件写 `display:flex`、`applyImage` 无条件写背景，把 `BottomBar` 的 `DevUI_CountText`/`0000` 计时、`HintPanel/KeyMapHIntInfo/Text` 的「点击书页继续」全画了出来。两个函数开头加 `if (!node.active) return;`（text 分支同时清空 `textContent`）。
6. **fontSize=0 的 Text**：Unity 里仍有 RectTransform 尺寸，只是不生成字形。改法从 `display:none` 换成 `textContent=''; color:transparent`，保留 rect —— 否则几何门禁会把它判成「期望 433.13 实际 0.00」。
7. **九宫格 border 撑大 rect**：`border-style:solid` 未给 `border-width` 时浏览器用默认 `medium=3px`，0 尺寸节点被撑成 6x6（`Scrollbar/SlidingArea/Handle/Img` 的 edge3 差 6.00px 即此）。改为显式写 `border-width`，并在元素小于边框总和时按 `H/(t+b)`、`W/(l+r)` 比例收缩（与 Unity 边框互挤一致）。顺带给所有节点加 `box-sizing:border-box`。修完后 10 态 `worst=0.17px`。
8. **文档门禁与手册脱节**：手册 2956 行版已把 WBS 任务表从 §16 移走（§16 现在是「交付清单」），逐卡任务表在 §4「全周期任务卡」（`T-M5-04` 风格，40 张）。`verify_docs.mjs` 仍去找 `## 16. WBS 任务表`，取到空串后报 `§16 任务数 0 != 78`。改为校验 §4 的 40 张卡 + `tasks.json` 的 78 条各自自洽（id 唯一、字段齐全、phase 合法、files 存在），不再做两套不同代际编号的 1:1 对应。
9. **可见性门禁补 mask 判据**：`tint==='mask'` 的节点用 `background-color + mask-image` 呈现，不设 `backgroundImage`，旧判据 `bgIsNone && !hasCanvas` 把 `catalog/DesktopPanel/Bg/Line_1`、`wikiDialog|wikiError/Bg/Normal/Fill/BGUVMove4`、`reward/.../BGUVMove1` 误报成「带 Image 但无背景图」。补 `hasMask` 后 PASS。

已确认不是 bug（写进 `docs/STATES.md` 待补）：
- 顶部两个灰胶囊：`tarotbookmainscreenframe-adc10bc3.png` 原图 192x108，本身就是白边 + 灰渐变内框 + 两个卡扣凹槽，被拉伸到 1675x953 与实机屏幕框一致。
- 左右页纸色差：两张纸贴图中心实测 `(239,234,224)` 与 `(235,227,218)`，几乎同色；截图差异来自采样点落到不同贴图。

仍缺（数据缺口，不编造）：书页金饰带/太阳纹章/四角角花来自 `SpinePge`，`/Users/ntars/Temp/amphoreus-src/spine/` 只有 `ui_tarobook_page.png`、`ui_tarobook_pager.png`，无 `.skel/.atlas`；正文 `BookPro/Page0..7/Text` 为 `DevUI_PageN` 且 `active=false`，运行时注入。实机帧 041 是翻页/入场动画中间帧（书页带 3D 透视），与 dump 静置态布局本就不同，不再作为几何基准。
