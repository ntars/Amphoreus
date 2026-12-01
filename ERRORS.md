# 错误模式库

每次返工追加三元组：**规则 ID → 根因 → 正确做法**。下一轮按当前卡注入相关条目。

## R-AMP-19（「通过」不算证据）→ 根因：首版 `gate_notice` 用肉眼判断「NOTICE 写了 MIT 边界」→ 正确做法：判据改成正则 `不(在|属于) ?MIT` 匹配原文，退出码由字符串命中决定

- 现象：`gate_notice` 输出 `mismatches=1`，`THIRD-PARTY.md` 实际写的是「不属于 MIT」，脚本却按「不在 MIT」找。
- 修复：`RegExp(r'不(在|属于) ?MIT')`，重跑 `PASS gate_notice facts=6 mismatches=0`。

## R-AMP-04（素材缺失硬报错）→ 根因：M0 阶段 `app/data/assets.json` 尚不存在→ 正确做法：骨架输出 `detail=skeleton:T-M1-09` 并显式说明「输入缺失」，不许输出一个假的 `missing=0` 让人误以为校验过

- 这条同时约束其余 8 个 gate：判据未实现时必须带 `skeleton` 标记，`gate_all` 原样透出。

## 手册 T-M0-05 验收判据自相矛盾 → 根因：`ls tool/gate_*.dart | wc -l` 预期 9，但产出路径要求 `gate_all.dart` 也位于 `tool/` 下（glob 会匹配到它）→ 正确做法：按产出路径建 10 个文件；验收用 `ls tool/gate_*.dart | grep -v gate_all | wc -l` = 9，并在 PROGRESS 对账段写明偏差

## ENCR 头部字段错位 → 根因：把 `flags` 的 4 字节当成 `0x000043e1`（多读了一个字节），推出 `compression=33` 的非法值 → 正确做法：`ENCR\0` 后是 `>qIII`，byte 4 是 NUL，size 从 byte 5 起；实测 flags=0x43 = `0x40 | 3`（blocksInfo 在头后 + LZ4）
