[简体中文](README.md) | [English](README_EN.md)

# Amphoreus · 翁法罗斯「如我所书」Web 复刻

> 非官方玩家二创：《崩坏：星穹铁道》「如我所书 / TarotBook」交互范式的**本地研究性复刻**。不用于商业用途，与米哈游无隶属、赞助或背书关系。

**最终目标**：浏览器直接运行 + PWA 安装；严格参照原作解包素材与源码，做到 L1–L4 一致（几何误差 ≤1px、贴图 100% 原作同名同图、动画逐帧在阈值内、交互主流程 100% 通过）；无占位、无随意替代；交付完整可运行前端源码。实现方式不限（CSS / Canvas / WebGL 等均可），判定只看成品。

**当前状态**：10 个 P0 状态可运行，E1 自动门禁已过；**PWA 尚未实现**；E3 人工逐帧验收与部分采集/签字任务未完成，**不宣称逐像素 1:1**。逐项差异见 [docs/FIDELITY.md](docs/FIDELITY.md)。

## 运行

```bash
python3 -m http.server 8080 --directory app
# 或 node tools/serve.mjs
# 打开 http://localhost:8080/?state=entrance&debug=1
```

十个 state：`entrance`、`catalog`、`bookletCover`、`bookletPage`、`talk`、`wikiDialog`、`wikiError`、`mail`、`star`、`reward`。

## 素材与数据

布局、动画、材质来自本机游戏客户端解包，**不随仓库分发**。`app/assets/`、`dump/`、`app/css/clips/` 为本地生成，均被 `.gitignore` 忽略；仓库不含原作图片、音频或文本表。界面元素优先直接贴原作 sprite，CSS 只负责定位、动效、遮罩；屏幕截图不作为渲染源。

## 校验

`node tools/run_all.mjs`（全部门禁）；`node tools/verify_geometry.mjs --state wikiDialog --strict`（几何 ≤1px）。

## 不做

账号、联网、战斗、抽卡、角色养成、任务系统、生产 API；移动端触屏适配暂不支持。根目录 `main.py` / `amphoreus/` / `web/` 是早期世界模拟器，非本复刻交付物。

## 文档

[保真度差异](docs/FIDELITY.md) · [验收清单](docs/ACCEPTANCE.md) · [状态清单](docs/STATES.md) · [基线](docs/BASELINE.md) · [素材提取](docs/ASSET_EXTRACTION.md)

## 许可

代码与原创文档采用 MIT，见 [LICENSE](./LICENSE)。游戏素材及字体版权归米哈游；`RPG_CN.ttf` 不属于 MIT 授权范围，边界见 [NOTICE](./NOTICE)。
