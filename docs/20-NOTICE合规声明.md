# NOTICE 合规声明

本文说明根目录 `THIRD-PARTY.md` 的内容与校验方式。

## NOTICE 声明的事实（六项）

| # | 事实 |
|---|---|
| 1 | 非官方玩家二创，与米哈游无关联 |
| 2 | 代码许可 Apache-2.0 |
| 3 | 原创文档许可 MIT |
| 4 | 游戏素材不属于上述许可，版权归米哈游 |
| 5 | 字体 `RPG_CN.ttf` 不属于 MIT，也不属于 Apache-2.0 |
| 6 | 仓库不含游戏素材二进制 |

## 三处一致性

同一组事实必须在三个地方表述一致：

| 位置 | 形态 |
|---|---|
| `README.md` | Markdown 段落 |
| `THIRD-PARTY.md` | 纯文本 |
| 应用内关于页 | 渲染的 `facts` 数组（`app/data/about.json`） |

`gate_notice` 实测：`{"sources":3,"facts":6,"mismatches":0}`。

## 关于页的六条必须恰好是 6 条

`test/about_page_test.dart` 断言 `facts.length == 6`。
曾有改动把 `designNote`（本作设计说明）塞进 `facts`，导致断言变 7 而红——
正确做法是 `designNote` 作为独立字段渲染在六条**之前**，不合并。

## 素材来源声明

`THIRD-PARTY.md` 第 3 条的展开在 `docs/21-素材来源与授权.md`：
素材由使用者从本机客户端解包，`tools/hsrext/` 与 `tool/build_assets.dart` 生成到被 `.gitignore` 忽略的路径。

## 校验

```bash
dart run tool/gate_notice.dart --json
# {"ok":true,"metrics":{"sources":3,"facts":6,"mismatches":0}}

flutter test test/about_page_test.dart
git ls-files app/assets | wc -l   # 0
```
