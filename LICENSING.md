# 分层许可说明（§16.3）

本仓库同时容纳**原创代码**与**第三方游戏素材**，两者许可完全不同。
一句「本项目是 Apache-2.0」会误导使用者以为可以随意使用游戏贴图——所以本文件
逐层说明，`NOTICE` 给事实，这里给使用指引。

## 四层

| 层 | 范围 | 许可 | 全文 | 可否商用 |
|---|---|---|---|---|
| ① 代码 | `lib/` `tool/` `test/` `web/` 下的原创代码 | **Apache-2.0** | [LICENSE](LICENSE) | 可（须保留声明） |
| ② 原创文档 | `README.md` `README_EN.md` `docs/` 中本项目撰写的部分 | **MIT** | [LICENSE-MIT](LICENSE-MIT) | 可（须保留版权声明） |
| ③ 游戏素材 | 贴图 PNG、Spine（skel/atlas）、`.anim` 导出 JSON、`assets/data/*.json`、`RPG_CN.ttf` | **不属于 ① ② 任何许可** | 见 `NOTICE` | **否** |
| ④ 游戏本身 | 「崩坏：星穹铁道」的名称、世界观、角色、UI 设计 | 归米哈游（miHoYo / HoYoverse） | — | **否** |

**仓库不含 ③ 的二进制。** 素材由使用者从本机游戏客户端自行解包，用 `tools/hsrext/`（ENCR + Oodle 解包器）配合 `tool/build_assets.dart`
生成到被 `.gitignore` 忽略的路径（R-AMP-03）。克隆本仓库得到的是代码与文档，
不是素材。

## 为什么字体单独拎出来

`RPG_CN.ttf` 最容易被误判：它是**导入的字体文件**，不是本项目绘制；
它又出现在 `app/assets/fonts/`，看起来像「项目自带资源」。

事实：版权归米哈游，**不属于 MIT，也不属于 Apache-2.0**。
LICENSE-MIT 的「software and associated documentation files」不覆盖它。

`test/about_page_test.dart` 会校验关于页的四层声明与 `app/data/about.json`
逐条一致，`gate_notice` 校验三方（README / NOTICE / 关于页）事实不矛盾。

## 使用建议

| 你想做什么 | 可以吗 |
|---|---|
| 阅读、学习本项目如何从 Unity prefab 还原 UGUI 绘制顺序 | 可以（① ② 层） |
| 复用 `lib/render/painter.dart` 的九宫格/平铺逻辑到自己的项目 | 可以，遵守 Apache-2.0（含专利授权与 NOTICE 保留） |
| 把 `app/data/states/*.json` 用到自己的产品 | **不可以**——那是游戏数据导出，属 ③ |
| 把贴图或字体打包进自己的游戏/应用 | **不可以** |
| 二次分发本项目代码 + 自行解包的素材 | 代码可以，素材随 ③ 自行承担 |

## 与官方的关系

非官方玩家二创，**与米哈游无任何关联、未获授权、不声称授权**。
本项目不提供游戏本体的下载或破解，不绕过任何技术保护措施；
所处理的资源来自使用者本机已安装的客户端。

若版权方要求，仓库将立即移除对应的解包产物与素材引用。

## 校验

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_notice.dart --json   # 三方声明六项事实一致
flutter test test/about_page_test.dart  # 关于页四层声明与 about.json 逐条一致
git ls-files app/assets | wc -l         # 0 —— 仓库不含素材二进制
```
