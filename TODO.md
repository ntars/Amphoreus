# 待决清单

格式固定三列：`[ ] 事项 | 阻塞原因 | 谁来决`（手册 §0A.7）。

**本文件只给人看。模型不在此写「已完成」**——完成证据写 `PROGRESS.md` 的
`## 证据` 段。第三列只允许 `人` 或 `模型` 两种值。

`gate_todo` 校验：每行 `[ ]` 前缀、恰好三列、第三列 ∈ {人, 模型}、
全文不得出现「完成 / 已决策」这类状态词。

## 人决

| 事项 | 阻塞原因 | 谁来决 |
|---|---|---|
| [ ] 43 个页面 / 10 个 P0 之外的 33 个状态清单 | 需从解包源码枚举，当前只有 10 个 P0 | 人 |
| [ ] 世界模拟「种子决定历史」的转移规则表 | 需把官方文案转成算法，尚未定 | 人 |
| [ ] 56 个 TarotBook PNG / 33 卡牌 / 77 JSON 的用途分配 | 部分素材来源未明 | 人 |
| [ ] 动画源头交叉验证（39 个 `verified` 当前无源可验） | `build/clips` 是导出产物、不入库；源头为压缩 block，需解包后才能重建 | 人 |
| [ ] PWA 离线缓存总体积上限 | 需实测首屏时间后定 | 人 |
| [ ] `.git` 历史重置（`git rev-list --count HEAD` 应为 1） | 重置会丢弃现有提交历史，需明确授权 | 人 |
| [ ] `8007` / `8008` 是否替换成 icon 版 | 项目图是官方整页图集裁剪，出处已确认一致；替换需对官方最终渲染取图 | 人 |
| [ ] `Down/Arrow` 的 `rot=180` 是否该转 | 源图底座在上尖在下，节点名却是 `Down`；`Up`/`Down` 同为 `rot=180`，若都转则语义反转 | 人 |
| [ ] 290 个加密 Texture2D 是否值得继续解 | 格式变体超出 `texture2ddecoder` 支持范围（4/10/12/24/25）；已排除「导出脚本缺陷」与「UnityPy 用法错误」两个假设 | 人 |

## 模型决

| 事项 | 阻塞原因 | 谁来决 |
|---|---|---|
| [ ] 54 张未验贴图的像素核对 | 元数据层已通；这些 sprite 的 texture 全在**对象数据段被变换**的 CAB 里（160 个 CAB：区段无明文字符串，Oodle/-1、lz4/zlib/gzip/bz2/lzma 全失败，`MhySecurityDecryptBuffer` 只剥块头）。下一步：按块 flags 对比「明文 CAB 来源块」与「变换 CAB 来源块」定位差异 | 模型 |
| [ ] `Vector3`/`Quaternion` 曲线的 keyframe stride | `scaleCurves`/`eulerCurves` 布局未知，`FateBattleResultShowLoseHpJumpNum`、`AIChatDecoCloverRotate` 解析失败（已用 sanity 校验拦下，不产脏数据）。下一步：对单条 vector 曲线做 stride 穷举 + tail 校验 | 模型 |
| [ ] `wikiDialog` 顶部整行偏亮 | y=0/1 参考 (18,19,31) vs 项目 (52,53,60)，二分到 `ord=36` 的 `Scanline`（img/text/clip 全空，仅一个子节点 `Line_1`），来源未解释 | 模型 |
| [ ] `bookletPage` y=881 散点 | 参考纯白 255 / 项目 (150,150,153)，1066 点落在 Frame 左右边界内 | 模型 |
| [ ] 官方参考渲染器像素校准 | 三个语义错误修完后五态 90%+ / meanAbs≈4；残差为 ±4 合成舍入、SDF 文字、`WhiteBG` 渐变不可还原 | 模型 |
| [ ] 十态剩余差异分布 | 十态 97.7~99.7%；`wikiDialog`/`wikiError` meanAbs 2.90 但 match 98.32%（局部 `(344,491)` 纯白 vs 暗，疑 `Arrow` mask 着色），`talk` 97.73% 最低 | 模型 |
| [ ] `rot` 值是否该整体重解 | 参考侧启用旋转两次都让 `catalog` 97.95→97.91、`entrance` 99.67→99.65 变差，`wikiDialog`/`reward` 零变化 → 这批 `rot` 只带来重采样噪声 | 模型 |

## 已裁决（不再待决，留档备查）

以下曾被列为待决，已有结论。**不写在本文件的待决表里**，因为模型不许在此写完成项；
结论证据在对应文档：

| 事项 | 结论 | 证据位置 |
|---|---|---|
| `filled` 贴图模式 | 已实现（横向左裁 / 纵向上裁，tint 只作用于 dst） | `catalog` 97.97% / `entrance` 99.68% |
| `tiled` 贴图模式 | 已实现逐块 `drawImageRect`（`ImageShader` 让 reward 崩到 75.34%） | `wikiDialog` 98.32→99.10% |
| 180° 伪旋转 | 已在 painter 跳过 `rot.abs()==180` | `wikiDialog` diff 33991→33885，其余八态零变化 |
| 手册边数笔误 | §6.2/§16 写 21 条，实为 22 条（`fsm.js` 亦 22）；不改边集 | `PROGRESS.md`、`STATUS.md` |
| 18 孤儿是分片还是冗余 | 解包有、十态用不到；分遮罩/按钮/图标三类各 6 | `docs/ORPHANS.md` |
| 54 unresolved sprite 是否继续解 | 源头 CAB 像素不可解，项目图闭环完整 | `docs/BLOCKED.md` |
| 参考侧滤波残差（talk 白线 / Frame 白边） | 不迎合 PIL 改项目，Unity 真机语义在项目侧 | `docs/FIDELITY.md` |
| 动画重采样现场化 | `gate_anim_curves` 已现场重采样 39 clip / 6818 点 | `gate_anim_curves` 输出 |
| 判据 13 / `gate_all` 接入 | `gate_coverage` 已接入，`failed` 累加漏洞已修 | `tool/gate_all.dart` |

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_todo.dart --json
dart run tool/gate_handoff.dart --json
```
