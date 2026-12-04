# 待决清单

格式固定三列：`[ ] 事项 | 阻塞原因 | 谁来决`。模型只写本文件，不在此宣布「已完成」——
完成证据写 `PROGRESS.md` 的 `## 证据` 段。

| 事项 | 阻塞原因 | 谁来决 |
|---|---|---|
| 43 个页面 / 10 个 P0 状态的完整清单 | 需从解包源码枚举，当前只有 10 个 P0 | 人 |
| 世界模拟「种子决定历史」的转移规则表 | 需把官方文案转成算法，尚未定 | 人 |
| 56 个 TarotBook PNG / 33 卡牌 / 77 JSON 的用途分配 | 部分素材来源未明 | 人 |
| 39/47 动画缺失的 8 个能否补齐 | 需确认缺失原因（未解包 / 动态生成 / 版本差异） | 人 |
| PWA 离线缓存总体积上限 | 需实测首屏时间后定 | 人 |
| `app/assets/sprites/` 18 个孤儿 PNG 是分片还是冗余 | 需比对 atlas 元数据 | 人 |
| `.git` 历史重置（`git rev-list --count HEAD` 应为 1） | 重置会丢弃现有 15 次提交历史，需明确授权 | 人 |
| 55 张未验贴图的像素核对（`gate_sprites unresolved=53 sizeDiff=2`） | 元数据层已通；`tool/export_mhy_texture.py` 能从明文 CAB 直接解 BC7/DXT5/RGBA32 出图（590 张成功），但 52 张未验 sprite 的 texture 全在**对象数据段被变换**的 CAB 里（160 个 CAB：区段无任何明文字符串，Oodle/-1、lz4/zlib/gzip/bz2/lzma 全失败、`MhySecurityDecryptBuffer` 只剥块头）。下一步：按块 flags 对比「明文 CAB 来源块」与「变换 CAB 来源块」定位差异 | 模型 |
| 46 个官方 TarotBook 动效接入运行时 | 数据已进 `app/data/anim/clips/`（83 clip / 2019 曲线 / 3944 关键帧，`gate_anim missingSource=0`），但 `bindings.json` 未包含新 clip → 尚未被 FSM 状态驱动。下一步：为 46 个新 clip 生成 binding（path 已含真实节点层级，可匹配 states 节点） | 模型 |
| `assert_size_diff_8007_8008`：`8007`/`8008` 的项目图是官方整页图集裁剪 | 已确认出处一致（`avatardrawcard` 2022×1972 / `avataricon` 2021×1972），是否替换成 icon 需对官方最终渲染取图 | 人 |
