# 第三方组件与素材归属声明

Amphoreus — 非官方玩家二创 · 研究性复刻
Copyright 2026 the Amphoreus contributors

本项目全部原创代码与文档统一适用根目录 [`LICENSE`](./LICENSE)（MIT），不按目录区分，
不存在第二套许可。

---

## 一、游戏素材

范围：贴图（PNG）· Spine（skel/atlas）· 动画（`.anim` 导出的 JSON）· 字体 `RPG_CN.ttf` ·
由游戏数据导出的 `assets/data/*.json`。

许可：**不属于本项目许可**。版权归米哈游（miHoYo / HoYoverse）所有。
本项目对这些素材不作任何权利主张，仅作研究、学习与非商业展示之用。
**仓库不含游戏素材二进制**；素材由使用者从本机游戏客户端自行解包，
通过 `tools/hsrext/` 与 `tool/build_assets.dart` 生成到被 `.gitignore` 忽略的 paths（见 R-AMP-03）。

---

## 二、字体单独声明

`assets/fonts/RPG_CN.ttf` —— 版权归米哈游，**不属于 MIT**。
该字体只能与从本机游戏客户端导出的同一素材集一起使用，不得单独分发。

---

## 三、声明（与 README.md、应用内「关于」页逐字一致）

- 本项目是非官方玩家二创作品。
- 本项目是研究性复刻，用于学习 Flutter Web 渲染与游戏 UI 结构分析。
- 本项目不用于任何商业用途。
- 本项目与米哈游（miHoYo / HoYoverse）无隶属、赞助或背书关系。
- 游戏素材版权归米哈游所有。
- RPG_CN.ttf 不属于 MIT 许可。

---

第三方依赖的许可见各自 pubspec 与 `LICENSE` 文件；本文件不改变它们的条款。
