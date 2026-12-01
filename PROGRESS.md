# Amphoreus 进度

## 状态

- phase: M0
- completed:
  - T-M0-01 Flutter web 骨架（`flutter create --platforms=web`，`flutter analyze` / `flutter test` 退出 0）
  - T-M0-03 七件套 + docs 22 章（`LICENSE` Apache-2.0 全文、`LICENSE-MIT`、`NOTICE`、`README.md`、`README_EN.md`、`.gitattributes`、`.gitignore`、`.metadata`）
  - T-M0-04 `tools/hsrext/` 解包工具（ENCR + Oodle + Mr0k + AES，冒烟 29 bundles / 58 nodes）
  - T-M0-05 门禁骨架 10 个脚本 + `acceptance.dart` + `sync_version.dart` + 四件台账文件
- open_blockers:
  - `.git` 历史未重置：`git rev-list --count HEAD` = 15（手册 T-M0-02 要求 1）
  - 9 个 gate 判据仍是骨架，输出带 `detail=skeleton:*`，M1 起逐卡替换
- current_card: T-M1-01
- evidence:
  - `dart run tool/gate_all.dart` → 退出 0，9 行 PASS
  - `dart run tool/acceptance.dart --verify` → 退出 0，14 files OK
  - `dart run tool/sync_version.dart --check` → 退出 0

## 断点

- 上一条命令：`dart run tool/acceptance.dart --verify; echo "verify_exit=$?"`
- 下一条命令：`dart run tool/gate_all.dart; echo "exit=$?"`
- 成功判据：输出 9 行 `PASS gate_*`，末行 `ALL PASS gates=9 failed=0`，再一行 `exit=0`

## 阻塞

- T-M0-02 git 历史重置：需要人确认 `rm -rf .git && git init` 方案（会丢弃现有 15 次历史），模型不自作主张删库。
- 9 个 gate 的判据数据（`app/data/assets.json`、`geometry_abs.json`、`navigation.json` 等）尚未生成，属 M1 任务卡，不在 M0 伪造。
- 43 个页面 / 10 个 P0 状态之外的完整清单，需人从解包源码枚举。

## 证据

### T-M0-04 解包冒烟

- `python3 -m tools.hsrext.export --list .../data/ui-blocks.txt --limit 1` → 退出 0，关键行：`0000bf1c48dacad9b181f3398b790ae9 bundles=29 nodes=58 files=58 0.55s warnings=0`
- `find /tmp/amp-smoke -name 'CAB-*' ! -name '*.resS' | wc -l` → 29（预期 ≥1）
- `python3 -c "...m['nodes']..."` → `bundles 29 nodes 58` + `OK nodes>0`

### T-M0-05 门禁骨架

- `dart run tool/gate_all.dart; echo "exit=$?"` → 退出 0，9 行 PASS + `ALL PASS gates=9 failed=0`
- `dart run tool/acceptance.dart --seal --reason "T-M0-05 初始封存..."` → 退出 0，`SEALED files=14 ledger=ACCEPTANCE.sha256`
- `dart run tool/acceptance.dart --verify; echo "verify_exit=$?"` → 退出 0，14 行 `OK`
- `dart run tool/sync_version.dart --check` → 退出 0，`OK version=0.0.1 problems=0`
- `ls tool/gate_*.dart | wc -l` → 10（9 门禁 + `gate_all.dart`；手册预期 9 与「产出 10 个文件」自相矛盾，按产出路径执行，修正判据 `ls tool/gate_*.dart | grep -v gate_all | wc -l` = 9）
- `flutter analyze` → 退出 0，`No issues found!`
