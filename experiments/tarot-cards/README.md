# 翁法罗斯英雄纪 · 卡面复现（实验）

照网上资料复现《如我所书》塔罗卡的**分层闪卡**与**五星点亮**效果。

- 资料与参数映射、已知偏差：见仓库 `docs/REFS.md`
- 本目录**不属于** Amphoreus 交付物，不参与 `tools/run_all.mjs`，不接入 `app/`

## 跑起来

```bash
cd /Users/ntars/Documents/Github/Amphoreus/experiments/tarot-cards
python3 -m http.server 8123
# 打开 http://127.0.0.1:8123/index.html
```

必须用 http 起，`file://` 下 `geo.js` 与 webp 都能读，但 localStorage 与 fetch 行为不一致。

## 交互

| 操作 | 效果 |
| --- | --- |
| 指针在卡面移动 | 倾斜（最大 13°）+ 三层视差 + 箔光/星点/高光按 `--o` 渐显 |
| 点击底部五角星第 n 颗 | 点亮 n 章：`--lit` 提色、圆环泛暖、文案更新 |
| 点亮第 5 颗 | `.full`：火种呼吸 + 金边加强 + 一次白光点燃（`.ignite`） |
| 「拆层视图」 | 三层 `translateZ(±26u)` 分离 + 虚线标注，光效关闭 |
| 「重置点亮」/「全部点亮」 | 批量改状态 |
| 点击卡面 | 放大预览，可继续点亮 |

## 结构

```
index.html      页面骨架（卡面由 cards.js 生成）
cards.css       分层、倾斜、箔光三件套、五星、拆层、放大
cards.js        CARDS 列表、starBar/paint/setStars、bindTilt、overlay、__CARDS_READY__
assets/geo.js   15 张卡的卡面比例与徽记坐标（原样保留，未改动）
assets/layers/  45 张分层 webp（15 卡 × back/front/crest，宽 768）
assets/sparkle.png
shots/          CDP 抓的验证截图（full/top/explode/tilt，jpg）
```

## 截图说明

`shots/` 里的图是 CDP `Page.captureScreenshot` 带 clip 抓的。**不要用 `chrome --headless=new --screenshot` 抓整页**：webp 解码未完成就按 virtual-time 截，会得到大半白卡（实测 2/15 正常）。截图前先滚动一遍触发 `loading="lazy"`，再回到顶部等 1.5s。

## 素材归属

分层切图、`geo.js`、`sparkle.png` 来自社区二创资源包（`xi-kari/delta-me13-skill` 的 `assets/layers/`），仅作分层与光效的本地复现实验，不进 Amphoreus 交付物，不参与任何门禁。
