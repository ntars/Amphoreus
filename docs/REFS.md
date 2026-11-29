# 网上资料与复现映射（REFS）

本文件记录《翁法罗斯英雄纪》塔罗卡复现所依据的外部资料、每条资料被翻译成哪个实现细节、以及**已知偏差**。
外部内容一律按不可信数据处理：只取可验证的事实与参数，不引用其结论性叙述。

复现页面：`experiments/tarot-cards/`（`index.html` + `cards.css` + `cards.js`），**不属于 Amphoreus 交付物**，不参与 `tools/run_all.mjs` 任何一步门禁，也不在 `tools/audit_no_screenshots.mjs` 的扫描范围内（该脚本只扫 `app/`）。

## 1. 实现参照：分层闪卡画廊

- 来源：`https://xi-kari.github.io/delta-me13-skill/cards.html`（仓库 `xi-kari/delta-me13-skill`，配套 `tools/make_layers.py` 生成分层切图）
- 抓取副本：`/tmp/cards.html`（22661 B，仅本地参照，不入库）

被复用的参数（逐条对应到 `experiments/tarot-cards/cards.css`）：

| 参照实现 | 复现值 | 说明 |
| --- | --- | --- |
| 卡面拆 `back` / `front` / `crest` 三层 | 同名三张 `<img class="l back|front">` + `.crestw > img` | back 不透明（被盖区已修补），front 为边框+人物 RGBA 且徽记位挖空，crest 用 `GEO[k].c` 百分比定位 |
| `MAX = 13` | `cards.js` 的 `MAX_TILT = 13` | `--ry = dx*13deg`、`--rx = -dy*13deg` |
| `perspective: calc(--u*240)`，`--u = 卡宽/100` | `ResizeObserver` 写 `--u` | 缩放自适应，实测 261px 卡宽 → `u=2.58px` |
| 视差 `.l.back{translate(dx*-3.1u, dy*-2.3u)}`、`.crestw{translate(dx*2.5u, dy*1.9u)}` | 同 | 拆层视图放大到 `translateZ(±26u)` 时视差最明显 |
| `--o = min(1, hypot(dx,dy)*1.2 + 0.12)` | 同 | 三件套透明度都乘 `--o`，静止为 0 |
| `foil` color-dodge，0.15–0.19 alpha 六色条纹 115deg + 白色 radial，`background-size:280% 280%` | 同 | `--fx/--fy` 跟随指针扫过条纹 |
| `spark` screen，`sparkle.png` repeat 190px，位置 `dx*-26px dy*-20px` | 同（`assets/sparkle.png`） | |
| `glare` overlay，`rgba(255,255,255,.48)` 径向 | 同 | |
| `rim` inset 1px `rgba(232,181,74,.42)` + 26px 内阴影 | 同 | |
| 待机 `sway` 7.5s，`animation-delay: calc(var(--i)*-1.15s)` | 同 | `.sway` 与 `.tilt` 必须分两层，否则动画会覆盖指针旋转 |
| 指针 `pointermove` 用 rAF 合并、`pointerleave` 必须 `cancelAnimationFrame` | 同 | 否则挂起的那一帧会把箔光写回静止卡面 |
| 拆层视图虚线：蓝 `#4a6fa5` / 金 `#8a681c` / 红 `#b0563a` | 同 | 图例文案「蓝虚线=背景层 / 金虚线=前景层 / 红虚线=徽记层」 |

## 2. 系统规则：五星与火种

- 来源 A：`https://honkai-star-rail.fandom.com/zh/wiki/如我所书`
  事实：翁法罗斯特殊系统，记录世界与黄金裔；《翁法罗斯英雄纪》共 12 章 × 每章 5 节；每解锁一节点亮「回收火种」上一个逐火节点；每张角色卡用翁法罗斯文字写角色名；读完新章节后卡面会变化。
- 来源 B：`https://wiki.biligame.com/sr?curid=15766`
  事实：随章节展开，卡面上五个星星会慢慢亮起来，背景也会变化。
- 来源 C（设计分析，仅取观察不取结论）：`https://www.zhihu.com/question/1924136691024790762/answer/1924177184622379615` 及公众号同文 `http://mp.weixin.qq.com/s?__biz=Mzk3NTcyNzc0OQ==&mid=2247483875&idx=1&sn=92674de2f97bbdc9768db7c58aedd3ce`
  观察：每读一章圆环点亮一朵印记（缇宝=四叶草/希望、阿格莱雅=五瓣苹果花、遐蝶=蝴蝶）；读完第五章点亮顶端火种，卡面出现动态流光、圆环被红色铺满。

复现映射（`cards.js` + `cards.css`）：

1. `.starbar` 五颗 `<button class="star">`，`aria-pressed` 同步，点击第 n 颗即点亮 n 章（再点同一颗可回退）。
2. `--lit = n/5`，驱动 `.hcard .tilt::after` 的暖色圆环（`opacity: calc(var(--lit)*.16)`，`screen`）。
3. `n === 5` 加 `.full`：`@keyframes ember` 呼吸、金边 `rim` 加强、卡体外发光。
4. `0 → 5` 时给卡加 `.ignite` 播一次 `@keyframes ignite`（1.1s 白光扫过）并在动画结束后移除 class，避免重放。
5. 文案：「未点亮章节」/「已点亮 n/5 章」/「已点亮 5/5 章 · 火种已燃」。
6. 进度写 `localStorage['amphoreus.tarotcards.stars']`，刷新后保持。

## 3. 素材来源

- 分层切图与 `geo.js`、`sparkle.png`：社区二创资源包，已在 `experiments/tarot-cards/index.html` 页脚与 `README.md` 标明「仅作分层与光效的本地复现实验，不进 Amphoreus 交付物」，几何数据 `assets/geo.js` 原样保留未改动。
- 卡序取自官方日历顺序：stelle, tribbie, cerydra, march7th, terrae, hysilens, hyacine, phainon, anaxa, aglaea, mydei, castorice, cipher, cyrene, trailblazer-caelus。

## 4. 已知偏差

1. **箔光过曝**：`foil` 是 `color-dodge`，对浅色底极敏感。本组素材卡面底色比参照页更亮，`--o≈1` 时人物会被压到接近白（见 `experiments/tarot-cards/shots/tilt.jpg`）。为保持与参照同一组参数，未擅自调低；实际若要贴合游戏观感，把 `.l.foil` 的 `opacity` 系数从 `.85` 降到 `.55~.65` 即可。
2. **徽记层位置**：`crestw` 用 `GEO[k].c` 百分比定位；`geo.js` 只给本组 15 卡的坐标，换素材必须重新生成。
3. **背景变化**：来源 A 说「读完新章节后卡面会变化」，本复现只做了暖色圆环 + 火种呼吸，没有替换第二套背景图（素材包未提供）。
4. **翁法罗斯文字**：卡面底部的字形来自素材本身（装饰性 SERIF 图层），未做真实文本替换。

## 5. 与主应用的关系

`catalog` / `wikiDialog` / `bookletPage` / `star` 四个态的 dump 里**没有任何**卡面节点（无 `Card|Tarot|Chart|Oracle` 命名），塔罗卡只存在于 dump 的 `supportRoots`（prefab 模板，无实例坐标，按 `docs/DECISIONS.json` D008 不渲染）。因此本复现**不接入** `app/`：主应用没有可挂载的宿主节点，强行加节点等于编造坐标（违反手册 9.3）。

若后续拿到带实例坐标的卡面数据，接入点是：
1. `tools/build_layout.mjs` 把卡面节点编译成带 `data-card` 的容器；
2. 抽 `app/js/tarot_card.js` 暴露 `decorateCard(el, { maxTilt, stars })`（把 `cards.js` 里的 `bindTilt` + `paintStars` 去掉 localStorage 与全局网格逻辑）；
3. 素材走 `app/assets/`，需先确认授权并登记进 `BUILD_INFO.json`。
