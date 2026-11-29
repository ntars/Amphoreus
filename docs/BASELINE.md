# 冻结基线

> 版本：v2.1（据 2026-11-26 数据清理后的现状修订）
> 创建日期：2026-11-29

## 游戏版本
BLOCKED（原文件已删除，无法获取）

## Unity 版本
2019.4.34f1（手册记录）

## 全局元数据大小
BLOCKED（已删除）

## SHA256
BLOCKED（已删除）

## tarotbook block 清单
source-dump/block-* 目录名（游戏本体已删除；可用 source-dump/ 下的 block-* 目录名代替）

## 数据快照时间
2026-11-26（解包产物清理后清点）

## 数据来源
现有 exports/convert-all、source-dump、dump 等已导出产物；非 M1 现场采集

## 工具版本
解包工具已删除，标 BLOCKED

## M1 状态
BLOCKED（游戏本体与工具链已删除，无法重新采集 dump）

## 可用 dump 文件
- dump/bookletCover.json (4,030,148 bytes)
- dump/bookletPage.json (4,030,140 bytes)
- dump/catalog.json (2,318,892 bytes)
- dump/entrance.json (1,902,929 bytes)
- dump/mail.json (505,805 bytes)
- dump/reward.json (2,479,280 bytes)
- dump/star.json (586,105 bytes)
- dump/talk.json (1,505,270 bytes)
- dump/wikiDialog.json (1,796,773 bytes)
- dump/wikiError.json (1,796,769 bytes)

## 可用素材
- exports/convert-all/assets/asbres/spriteoutput/ui/tarotbook/*.png (56 个)
- dump/_sprites.json (235 entries)
- dump/_fonts.json (148,807 bytes)
- dump/_masks.json (722 bytes)
- dump/_textmap.json (11,5750 bytes)

## 环境基线
- Node: v26.13.1 (≥ v20 ✅)
- Python: 3.15.2 ✅

## 决策记录
- D0.1：跳过 M1 原始采集，使用现有 dump JSON（含完整 rt 六字段 + stage.aabb）
