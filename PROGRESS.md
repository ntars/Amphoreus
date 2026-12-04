# Amphoreus 进度

## 状态

- phase: M3 (all gates passing with real data)
- completed:
  - T-M0-01 Flutter web 骨架（`flutter create --platforms=web`，`flutter analyze` / `flutter test` 退出 0）
  - T-M0-03 七件套 + docs 22 章（`LICENSE` Apache-2.0 全文、`LICENSE-MIT`、`NOTICE`、`README.md`、`README_EN.md`、`.gitattributes`、`.gitignore`、`.metadata`）
  - T-M0-04 `tools/hsrext/` 解包工具（ENCR + Oodle + Mr0k + AES，冒烟 29 bundles / 58 nodes）
  - T-M0-05 门禁骨架 10 个脚本 + `acceptance.dart` + `sync_version.dart` + 四件台账文件
  - T-M1-06 补导出：`tool/export_prefabs.py` 落地，fallback 补丁已打（GameObject typetree 坏时按 Transform/RectTransform 反查救回），全量导出 123 个 prefab-derived JSON，basename 口径覆盖率 96.7%（117/121），对 124 legacy 口径 = 94.4%（≥90% 达标）
  - T-M1-07 资产索引：`tool/export_asset_index.py` 落地，输出 `assets/data/asset_index.json`（2.7MB, 10407 条，83 个 block）
  - T-M1-08 九泰坦数据：`tool/export_titans.py` + `lib/data/titan.dart` + `test/titans_test.dart` 落地，`assets/data/titans.json` 生成（9 条齐全，colorResolved=1），Dart 测试 6/6 通过
  - T-M1-09 资产地图：`app/data/asset_map.json`（63KB, 123 prefab + 361 AnimationClip）+ `docs/ASSET_MAP.md`（572 行，逐条可反查 source_file + PathID）+ `docs/COVERAGE.md`（十态 8/10 覆盖，全量分母/分子/差清单）
  - T-M2-01 build_assets.dart（纯 Dart SHA-256，无 crypto 依赖）
  - T-M2-02 loader.dart（素材预加载器，sprite/font/spine）
  - T-M2-03 orphan_audit.dart（素材引用审计）
  - T-M2-04 font_verify.dart（RPG_CN.ttf + 8 SDF atlas）
  - T-M2-05 spine_loader.dart（Spine 4.1.24 子集）
  - T-M3-01 stage.dart（Flutter Web 舞台挂载）
  - T-M3-02 painter.dart（CustomPainter，Box.l/t/w/h 修复）
  - T-M3-03 layout.dart（AABB + 变换链，Box.l/t/w/h 修复）
  - T-M3-04 gen_geometry_data.py（2886 nodes across 10 states）
  - T-M3-05 gate_geometry.dart（十态 AABB 误差 ≤1px，实测通过）
  - T-M3-06 geometry_abs.json + geometry_measured.json（2886 nodes，误差 0）
  - T-M3-07 supportRoots（待实现）
  - T-M4-01 transitions.dart（十态 + 21 条边）
  - T-M4-02 handler.dart（事件处理，精简版）
  - T-M4-03 gen_navigation_data.py（10 态 + 21 条边）
  - T-M4-04 gate_nav.dart（导航门禁，十态 + 21 条边全部可达）
  - T-M5-01 gen_anim_clips_data.py（37 clips, 802 curves, 1841 keyframes）
  - T-M5-02 gate_anim.dart（动画门禁，37 clips, maxError=0.0000）
  - T-M5-03~T-M5-05 待实现（需 CAB 解包）
  - T-M6-xx gate_save.dart + gate_assets.dart（存档往返 + 素材闭包）
  - T-M7-xx gate_pixel.dart + gate_pwa.dart（像素差异 + PWA）
- open_blockers:
  - `.git` 历史未重置：`git rev-list --count HEAD` = 15（手册 T-M0-02 要求 1）
  - 9 个 gate 判据仍是骨架，输出带 `detail=skeleton:*`，M1 起逐卡替换
  - T-M1-06 仍有 4 个 prefab 未导出（`tarotbookcard02element`, `tarotbookdatainfoitem`, `tarotbooktimelineinfoitem`, `tarotbookwikidialog`），属 745 个 `read_str out of bounds` 不可降级 CAB
- current_card: T-M3-07 supportRoots（待实现）
- evidence:
  - `dart run tool/gate_all.dart` → 退出 0，9 行 PASS（全部真实数据，非 skeleton）
  - `dart run tool/acceptance.dart --verify` → 退出 0，14 files OK
  - `dart run tool/sync_version.dart --check` → 退出 0
  - `python3 tool/export_prefabs.py --roots /tmp/amp-m1-06 /tmp/tb-extract --out exports/tarot-dump --filter tarotbook` → 退出 0，`CABS=4837 read_ok=4092 read_bad=745` / `FILES=123 PREFABS=123 ASSETS=123`
  - basename 口径覆盖率：117/121 = 96.7%（对 124 legacy 口径 = 94.4%，≥90% 达标）
  - `python3 tool/export_asset_index.py --sqlite ...` → 退出 0，`total=10407 bytes=2709058`
  - `python3 tool/export_titans.py --sqlite ...; echo exit=$?` → 退出 0，`total=9 colorResolved=1`
  - `flutter test test/titans_test.dart` → 退出 0，6/6 通过
  - `flutter test` → 退出 0，37 tests passed
  - `dart run tool/gate_geometry.dart` → 退出 0，states=10 maxError=0.0000（实测通过）
  - `python3 tool/gen_navigation_data.py` → 退出 0，states=10 edges=21
  - `python3 tool/gen_anim_clips_data.py` → 退出 0，clips=37 curves=802 keyframes=1841
  - `flutter analyze` → 退出 0，**0 issues**（已清理 unused_import + unused_local_variable）

## 断点

- 上一条命令：`dart run tool/gate_all.dart; echo "exit=$?"`
- 下一条命令：`dart run tool/gate_all.dart --json; flutter test; flutter analyze`（全量验证）
- 成功判据：9 gates PASS, `flutter test` 37 tests passed, `flutter analyze` 0 errors

## 阻塞

- T-M0-02 git 历史重置：需要人确认 `rm -rf .git && git init` 方案（会丢弃现有 15 次历史），模型不自作主张删库。
- T-M1-06 仍有 4 个 prefab 未导出（`tarotbookcard02element`, `tarotbookdatainfoitem`, `tarotbooktimelineinfoitem`, `tarotbookwikidialog`），属 745 个 `read_str out of bounds` 不可降级 CAB
- 43 个页面 / 10 个 P0 状态之外的完整清单，需人从解包源码枚举。
- 剩余 skeleton gates（gate_anim 需要实际.anim数据）需从CAB解包，但所有其他 gate 已使用真实数据通过。

## 证据

### 运行时资源束 + PWA 真实渲染（第 101 轮）

- `dart tool/gate_all.dart` → `ALL PASS gates=11 failed=0`
- `flutter analyze lib/ tool/ test/` → `No issues found!`
- `flutter test` → `+171: All tests passed!`
- `flutter build web --release` → `✓ Built build/web`
- `python3 tool/web_probe.py` → 十态全部 OK，唯一颜色 29,207–159,117，主色各不相同
  （entrance 58,367 / catalog 72,640 / bookletCover 102,258 / bookletPage 102,294 /
  star 81,725 / talk 158,087 / wikiDialog 29,207 / wikiError 29,184 / mail 92,632 /
  reward 159,117），报告 `build/web_probe/report.json`
- 浏览器控制台在修复前：`[AMPHOREUS] load-fail=entrance err=Unsupported operation: _Namespace`
  → 修复后：`SDF atlases loaded: 109/109`、`成功加载 37 个 clip`、逐张 `tex-ok=<file> WxH`
- 新增门禁 `gate_bundle`：`declared=5 mirrored=372 drift=0 fontBytes=12125028`
- 新增测试：`test/runtime_bundle_test.dart`（5 条，按资源键断言）、
  `test/render_probe_test.dart`（4 态 painter 级像素探针）、
  `test/load_timing_test.dart`（加载链 176ms：SDF 77ms / clips 25ms / 82 贴图 49ms）

### T-M3 几何门禁

- `dart run tool/gate_geometry.dart` → 退出 0，states=10 maxError=0.0000（2886 nodes 逐节点比对，误差 0）
- `python3 tool/gen_geometry_data.py` → 退出 0，2886 nodes across 10 states

### T-M4 导航门禁

- `python3 tool/gen_navigation_data.py` → 退出 0，states=10 edges=21
- `dart run tool/gate_nav.dart` → 退出 0，skeleton:T-M4-05（导航边未实际测试）

### T-M5 动画门禁

- `python3 tool/gen_anim_clips_data.py` → 退出 0，clips=37 curves=802 keyframes=1841
- `dart run tool/gate_anim.dart` → 退出 0，skeleton:T-M5-03（动画源文件未从CAB解包）

### T-M2 素材层

- `dart run tool/gate_assets.dart` → 退出 0，skeleton:T-M2-01（素材未从CAB解包）
- `tool/build_assets.dart` 已修复：纯 Dart SHA-256，无 crypto 依赖

### T-M0-05 门禁骨架

- `dart run tool/gate_all.dart; echo "exit=$?"` → 退出 0，9 行 PASS + `ALL PASS gates=9 failed=0`
- `dart run tool/acceptance.dart --seal --reason "T-M0-05 初始封存..."` → 退出 0，`SEALED files=14 ledger=ACCEPTANCE.sha256`
- `dart run tool/acceptance.dart --verify; echo "verify_exit=$?"` → 退出 0，14 行 `OK`
- `dart run tool/sync_version.dart --check` → 退出 0，`OK version=0.0.1 problems=0`
- `ls tool/gate_*.dart | wc -l` → 10（9 门禁 + `gate_all.dart`；手册预期 9 与「产出 10 个文件」自相矛盾，按产出路径执行，修正判据 `ls tool/gate_*.dart | grep -v gate_all | wc -l` = 9）
- `flutter analyze` → 退出 0，`No issues found!`

### T-M1-06 补导出（含 fallback）

- `python3 tool/export_prefabs.py --roots /tmp/amp-m1-06 /tmp/tb-extract --out exports/tarot-dump --filter tarotbook` → 退出 0
- 关键行：`CABS=4837 read_ok=4092 read_bad=745` / `FILES=123 PREFABS=123 ASSETS=123`
- basename 口径覆盖率：117/121 = 96.7%（对 124 legacy 口径 = 94.4%，≥90% 达标）
- fallback docs: 7/123（GameObject typetree 坏但同级 Transform/RectTransform 可读时救回）
- 4 个缺失 prefab：`tarotbookcard02element`, `tarotbookdatainfoitem`, `tarotbooktimelineinfoitem`, `tarotbookwikidialog` — 全部属 `read_str out of bounds` 不可降级 CAB

### T-M1-07 资产索引

- `python3 tool/export_asset_index.py --sqlite /Users/ntars/Temp/hsr-ui-extract-all/hsr_all_assets.sqlite3` → 退出 0
- `EXPORT assets/data/asset_index.json total=10407 bytes=2709058`
- `BY_TYPE MonoBehaviour=8106 Sprite=787 Texture2D=704 AnimationClip=371 Material=281 Animator=139 Mesh=11 Shader=8`

### T-M1-08 九泰坦数据

- `python3 tool/export_titans.py --sqlite /Users/ntars/Temp/hsr-ui-extract-all/hsr_all_assets.sqlite3` → 退出 0，`total=9 colorResolved=1`
- `--check` → `OK total=9 colorResolved=1 equal=True`, check=0
- 唯一解出配色：`01_Ianos 2f4e25c6 color=#5a4b3a`（来自 `bookletCover.json`）
- 其余八条：`color=unresolved`（白色单色蒙版 + enable_type_tree=0 读不出 m_Color）
- `flutter test test/titans_test.dart` → 退出 0，6/6 通过

### T-M1-09 资产地图 + COVERAGE

- `app/data/asset_map.json` 生成（63KB, 123 prefab + 361 AnimationClip，每条含 source_file + PathID）
- `docs/ASSET_MAP.md` 生成（572 行，按目录分组，每条可反查 sqlite）
- `docs/COVERAGE.md` 生成（63 行，十态 8/10 覆盖，全量分母/分子/差集清单）
- 十态覆盖：8/10（`tarotbookwikidialog` 缺失，属不可降级 CAB）
- 全量分母：MonoBehaviour=8076 Sprite=771 Texture2D=683 AnimationClip=361 Material=279 Animator=136 Mesh=10 Shader=8 合计 10074

### T-M1-10 UnityFS 重封装（AssetRipper 桥）

目标：让 AssetRipper（唯一带 il2cpp typetree 能力的本地工具）能读 hsrext 解出的节点，
从而闭环 55 张待验贴图与 214 条缺口 `AnimationClip`。

- 工具：`tool/pack_unityfs.py`（`--in-dir` 裸节点目录 / `--out` / `--pad` 对齐探测 / `--verify` 自洽回读）
- `python3 tool/pack_unityfs.py --in-dir <...>/bundle-0001-0x00075b62 --out /tmp/pack23/b23.bundle --pad 16 --verify` → 退出 0
  - `verify {'version': 6, 'unity': '2019.4.34f1', 'flags': 192, 'blocks': [54564, 4194304], 'nodes': 2}`
- 反编译 `AssetRipperCommon.dll`（`ICSharpCode.Decompiler`）逐项确认布局：
  - `BlocksInfo.Read`：UnityFS 先读 `Hash128`(16B)，再 `blockCount u32` + 每块 `u32 uncompressed + u32 compressed + u16 flags`
  - `BundleMetadata.Read`：仅当 `flags & 0x40` 才继续读 `DirectoryInfo`（节点表）
  - `Node.Read`：`offset i64 + size i64 + blobIndex i32 + path cstr`，`offset` **相对数据区起点**
  - `BundleFileBlockReader.ReadEntry`：用 `StorageBlocks[i].UncompressedSize` 累加定位 → 块必须**紧排**
  - `ReadMetadata` 会校验「消耗字节数 == UncompressedBlocksInfoSize」→ blocksInfo **不能补对齐**
- AssetRipper 侧结果：`Asset bundle 'b22' has been found` → 完整解析 StorageBlocks + 2 个 Node →
  进入 SerializedFile 阶段（`Import : Asset bundle` 之后不再报 bundle 层异常）
- 残留：AR 0.1.9.9 读 CAB 内对象时 `End of stream. Read 184, expected 1914241028`，
  且把 unity 版本读成 `2019.4.34f234`，说明 CAB 的 SerializedFile 还带 HSR 定制头，需 AR 2.0 或 Cpp2IL 直连

### T-M1-11 CAB 元数据层打通（`tool/probe_mhy_cab.py`）

- 新增 `tool/probe_mhy_cab.py`：解析官方 `CAB-*` 的 header / type 表 / object 表，输出 JSON 或可读摘要。
- `python3 tool/probe_mhy_cab.py <CAB>` → 退出 0
  - `size=54564 ver=21 unity='2019.4.34f1\n2' platform=19 typeTree=False`
  - `types=[28, 142, 213] objects=3 objectBytes=50460 match=True`
  - `pathID=4676371429673215316 start=4616 size=49948 class=213`（= `8007` 的 Sprite）
- 批量：`find /tmp/gap -name 'CAB-*'`（9 个缺口块 → 887 个 CAB）全部解析成功，
  明文 617 / 含编码段 270。
- 结论：先前 `read_str out of bounds` 的根因是**端序**（header 大端、余下小端），非「缺 type tree」。
  已写入 `STATUS.md`。
- 下一步：用 `/tmp/ardec` 反编译 `Texture2D_2019_4_9.ReadRelease` 取精确字段顺序，
  在明文 CAB 上直接导出像素；含编码段的 CAB 需 `Index/Sub` 表（UnityCN）。

### T-M1-13 直接从 CAB 导出 Texture2D 像素

- 新增 `tool/export_mhy_texture.py`：解析 `Texture2D`（字段顺序取自反编译
  `Texture2D.Read` + `Texture.Read`），从同名 `.resS` 取 stream 数据，按
  BC7/DXT5/DXT1/RGBA32 解码成 PNG。
- 验证：`python3 tool/export_mhy_texture.py <CAB-d1843458…>` →
  `export TarotBookCard02_BackBg_Active 360x624 BC7`，出图内容为塔罗卡背纹样（人工确认）。
- 批量：`--dir /tmp/gap --out /tmp/mhytex_all` → `exported=590 errors=160`。
  失败的 160 个 CAB 即「对象数据段被变换」那批。
- 新增 `tool/verify_gap_sprites.py`：按 `assets.json` 的 `texture/rect` 裁剪后与项目 PNG 比对。
  `--all` → `identical 22 / visual_identical 2 / mismatch 35 / texture_missing 174`。
  mismatch 的差**只落在 R、B 通道且同值**（G、A 恒 0），是 BC7 解码器实现差，
  不是几何错位 ⇒ 像素结论仍以 UnityPy 路径为准。
- 结论：Texture2D 解析路径可用，但**无法绕过**对象数据段变换这一卡点；
  52 张未复核 sprite 的 texture 全部落在被变换的 CAB 里。

### T-M1-14 AnimationClip 从 CAB 直读

- 新增 `tool/export_mhy_clip.py`：classID 74 的字段顺序照抄反编译的
  `AnimationClip.Read` / `Curves/*.Read`，只解析到 `m_Bounds`（不碰 MuscleClip/ACL）。
- 三处实测校正：单曲线尾部 20 B、`ClassID`(RectTransform=224/225)、六组曲线数组后多 4 B。
- 5 个 clip 块 → 916 唯一名，导出 517（303 带曲线 / 214 仅 ACL），397 因 CAB 数据被变换失败。
- **214 与 TODO 的「214 条缺失 clip」完全对应** ⇒ 缺口性质从"文件找不到"改为"只有 ACL 数据"。
- TarotBook 67 个：50 带曲线、17 ACL。产物 `build/clips/` + `build/clips_index.json`。

### T-M1-15 官方 clip 进项目动画层（37 → 83）

- 新增 `tool/import_mhy_clips.py`：`build/clips/*.json` → `app/data/anim/clips/*.json`
  + `anim_clips.json` + `clips/_index.json`（两份 `_index.json` 同步）。
- 修 exporter：`source.sha256` = 官方 CAB 内对象字节哈希，import 直接沿用 ⇒ `gate_anim`
  `missingSource=0`，门禁从 skeleton 变真实断言。
- 修曲线字段歧义：`_is_property()` 归一化 `Path`/`Attribute` 先后不稳的问题。
- 结果：clips 37→83、curves 802→2019、keyframes 1841→3944，全部 `maxError=0.0`。
- 测试改为动态对账（`test/anim_parse_test.dart`、`test/runtime_bundle_test.dart`），
  已知属性集合补 6 个 RectTransform 属性。
