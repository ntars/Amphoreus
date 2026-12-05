# Amphoreus 进度

## 当前交接（R-AMP-20：四段齐备，断点段给可粘贴命令）

### 状态

M7 判据加固阶段。32 门禁全绿、186 测试全绿、`dart analyze` 零 issue。
已填平假判定：判据 2/4/5/6/7/8/9/10/11/12/13/14/18/22 与 R-AMP-20、§16.1 代码卫生、R-AMP-15、R-AMP-01/19、R-AMP-16、§16.3 文档、§0A.3/§0A.7、文档路径真实性、数字与表格一致性。
`gate_acceptance` 置于 `gate_all` 首位，改门禁脚本会直接使总门禁失败。

### 断点

```bash
cd /Users/ntars/Documents/Github/Amphoreus && timeout 500 dart run tool/gate_all.dart 2>&1 | tail -3
cd /Users/ntars/Documents/Github/Amphoreus && flutter test 2>&1 | tail -2
```

### 阻塞

无。290 个 Texture2D 与 54 个 sprite 像素校验受加密 bundle 限制（`read_str out of bounds`），
属源侧限制，已在 `docs/COVERAGE.md` 与 `gate_sprites` 如实计入，不作阻塞。

### 证据

- `dart run tool/gate_all.dart` → `ALL PASS gates=32 failed=0`
- `flutter test` → `+187: All tests passed!`
- `dart run tool/acceptance.dart --verify` → `OK files=74 problems=0`
- 篡改 `gate_pixel` 的 `tolerance` 兜底 → `FAILED gates=1 failed=1`，exit=1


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

### T-M1-16 绑定表重建 + 常驻 Loop 层

- 新增 `tool/gen_anim_bindings.py`：名字优先 / 路径算 coverage，重建 `bindings.json`
  37 → 83 条，bound 32 → 78，states 有 clip 6 → 9，回归 0。
- 修 `via` 命名不一致（生成器 `path` vs Dart `paths`）⇒ `isMeasured()` 恢复有效。
- `stage.dart` 增加常驻 Loop 层（多 clip alpha 叠加），`freeze=1` 不受影响。
- `loop` 按官方 `m_WrapMode=2` 重判，10 个循环 clip。
- exporter 加 `m_SampleRate`/`m_WrapMode` sanity 校验，拦下 2 个 vector 曲线解析失败的脏 clip。

### T-M1-17 贴图复核归因，未验证缩到 54 张

- `export_mhy_texture.py`：同名纹理尺寸不同时落 `<name>_<W>x<H>.png`，不再互相覆盖。
- `verify_gap_sprites.py`：按 `textureSize` 优先选纹理；新增 `--write-parity`（verdict 归一，
  原因写 `detail`）；`texture_missing` / `texture_size_mismatch` 不再算 `error`。
- 结果：`verified 180→181`、`identical 146→147`、`size_diff 2→0`、`coverage 76.6%→77.0%`。
- 归因完成：54 张的 `Texture2D.source_file` 与本地 731 块求交 `local=0`（缺源）；
  塔罗书主页面图集所在块本地有，但 11 个 CAB 对象体 u32 高 3 字节被噪声覆盖，不可还原。

### T-M1-18 字体族注册 + 官方参考渲染器

- `pubspec.yaml` 补 `fonts: - family: RPG_CN`；`test/render_probe_test.dart` 用 `FontLoader` 注册。
  中文从 Ahem 方块恢复为真实字形（mail 唯一色 35965→36272）。
- 新增 `tool/render_official_ref.py`：官方 state + 官方贴图 → 独立合成 PNG，与
  `build/render_probe/` 逐像素比对；已实现九宫格/平铺/填充/等比/tint 两态/alpha 传播/
  mask 裁剪。当前用于结构对照，像素校准待续（底色与叠加层未定位）。

### T-M1-19 着色层与遮罩继承两处渲染语义修复

- `lib/render/painter.dart` `_paintImage`：`saveLayer` 改为包住贴图绘制，着色层在层内
  按 `tint == mask ? srcIn : modulate` 混合。此前 `saveLayer` 只包 `drawRect`，层内 dest
  透明、结果为 0，**着色一直是空操作**。
- `lib/render/painter.dart`：新增 `_maskStacks()` 预计算祖先遮罩盒，绘制时按本地坐标裁剪，
  修正 `RectMask2D` 对子树失效（滚动区内容溢出框外）。
- 与官方参考渲染器一致性：mail 3.10%→67.61%、star 2.65%→64.79%、bookletPage 4.09%→51.49%。
- `render_probe` 唯一色 36272→20767（纯白横条被正确着色后同色合并，非画质下降）。

### T-M1-20 底色对齐 + entrance 基线 + 重采样对照

- `tool/render_official_ref.py` 底色对齐 `Stage` 的 `0xFF11111A`：mail 67.61%→79.82%、
  star 64.79%→76.87%、bookletPage 51.49%→63.44%、catalog 1.37%→10.73%。
- 新增 `--resample`，实测 Flutter `FilterQuality.medium` ≈ bilinear（优于 lanczos），默认改 bilinear。
- `render_probe` 增加 `entrance` 态：与参考渲染器一致性 98.97%、meanAbs 0.91，作为共同基建的
  正确性基线；其覆盖度判据单独放宽到 3%（入场起始帧实测 4.8%）。
- 未修：`tarotbookmainscreenframe` 九宫格单画正确、合画丢左右边框，定位到
  `saveLayer(rect)` 与后续 `clipRect` 交互，下一轮入口。

### T-M1-21 渲染顺序 / 程序化占位 / 遮罩三个语义错误

- 排序键 `(layer, depth, order)` → 只按 `order`。`layer` 是 `GameObject.layer`（相机剔除位掩码），
  `depth` 先行等于广度优先，两者都会把 `PictureBg` 排到前景之上。
- `_paintImage` 增加「程序化渐变占位」判定：`tint==mask` + `whitebg` + 纯白 + 面积过半屏 → 跳过。
- 遮罩一律裁剪到自身矩形，不再因 `reverseMask=true` 而放弃裁剪。
- 一致性：mail 90.07%、star 90.03%、bookletPage 90.12%、catalog 92.36%、entrance 98.99%；
  meanAbs 23~157 → 4.12~4.31。

### T-M1-22 重影假警报排除 + 残差分桶

- `mail` 左下角「点击空白处继续」疑为两行：把该节点单独渲染清晰单行、完整渲染只多 865 白像素而单画就有 811（量化否定），
  证明**只画一次**；视觉上的双层是 `RPG_CN`（SDF 字体）在 20px 下的字形采样特征，官方用同一字体同样如此。
- 二分确认「程序化占位跳过」生效：加 `Frame` 白像素 +1093，再加 `Gra`（`whitebg` 铺 1647×925）像素数不变。
- 残差分桶（mail）：ref 0-31 → meanAbs 2.02（原 40.31）；32-63 → 4.91；96-127 → 8.70；224-255 → 21.53。
  越亮差异越大，指向亮区有效 alpha 系统性偏 ≈7%。

### T-M1-23 参考渲染器 clip_to 位移缺陷

- 二维互相关发现 mail/star/bookletPage 整体下移 6~8px，entrance 为 0；与「有无 RevertMask」一一对应，
  `--no-clip` 分因后 dy 归 0 → 缺陷在参考渲染器而非项目。
- `clip_to` 的 `crop` + `paste` 坐标与 `alpha_composite` 偏移不一致导致整层位移；改为
  `layer.copy()` + `ImageChops.multiply(alpha, 矩形蒙版)`，坐标完全不参与。
- 一致性：mail 97.48%、star 97.66%、bookletPage 97.66%、catalog 97.47%、entrance 98.99%；
  对齐后背景区域 meanAbs 仅 0.24~0.28。

### T-M1-24 调试框污染 probe 图

- `_paintLayoutBoxes` 原本无条件绘制青色虚线框，probe 截图带调试装饰参与像素比对，
  `coverage` 长期 100% 正因此。收进 `debugLayouts`（默认 false）后 mail coverage 100%→75.6%。
- 参考侧文本排除框外扩 4px。
- 一致性：mail 97.56%、star 97.70%、bookletPage 97.71%、catalog 97.67%、entrance 99.08%。
- 排除文本后剩 2.30% 超容差像素，收敛到三个具体点（logo 错位 34px / 右下缺白元素 / (1332,246) 多画）。

### T-M1-25 `_paintLayout` 调试框 + aspect keep

- `_paintLayout`（LayoutElement 金框、LayoutGroup 天蓝框）与 `_paintLayoutBoxes` 是两套独立调试绘制，
  上一轮只关了后者；两处统一收进 `debugLayouts`。
- `_paintImage` 实现 `aspect == 'keep'`：按 `min(w/sw, h/sh)` 等比缩放居中，不再拉伸铺满。
- 一致性：mail 97.78%、star 97.78%、bookletPage 97.80%、catalog 97.88%、entrance 99.67%（meanAbs 0.16）。

### T-M1-26 九宫格单轴拉伸的插值核

- 残差集中在左右边框带（x=130/1780 mean 37~53），因九宫格边段横向 1:1、纵向 15 倍拉伸。
- Skia 无逐轴 FilterQuality：`medium` 的 mipmap 连 1:1 轴也降采样。改为「真 1:1 用 none +
  单轴纵向拉伸段逐行绘制」。
- 一致性：mail 97.85%、star 97.85%、bookletPage 97.86%、catalog 97.95%、entrance 99.67%；
  meanAbs 1.66→1.69（逐行纵向为最近邻，超容差像素数反而减少）。

### T-M1-27 十态全比对 + gradualmini 渐变

- probe 测试扩展到全部 10 个状态（此前 5 个从未被 `--compare` 覆盖，因为缺图是静默跳过）。
- `gradualmini`（4×31 纵向 alpha 渐变）改用 31 停点 `ui.Gradient.linear`，等价 PIL 逐轴双线性。
- 十态结果：wikiDialog/wikiError 98.32%、catalog 97.95%、bookletPage/bookletCover 97.86%、
  mail 97.85%、star 97.85%、talk 97.73%、reward 96.31%（最差）。
- reward 残差根因指向 `rot` 处理分歧：`Circle2`/`UVMove` 带 `rot=106.6°`，参考渲染器完全不处理旋转。

### T-M1-28 祖先遮罩裁剪的坐标系

- 祖先 mask clip 原本写在 translate/rotate 之后，裁剪矩形被本节点 rot 带歪；
  改为在任何变换之前用全局坐标裁剪，节点自身 mask 仍用本地坐标。
- reward 96.31%→97.74%、meanAbs 2.87→1.38、diff 74956→45925；其余九态不变。
- 参考渲染器补 rot 的实验已回滚（7/10 不变、2 态变差），留注释说明这批 rot 值不改变画面。

### T-M1-29 rot 值的可信性

- 两次实验（全量 / 只对非正方形）启用参考侧 rot 都让 catalog 97.95→97.91、entrance 99.67→99.65，
  wikiDialog 与 reward 零变化。结论：这批 rot 值只带来重采样噪声，来源可疑（四元数分解或动画中间态）。
- 已回滚，参考渲染器留 rotSkipped 计数。
- talk/mail 的 Frame 底边 1~2px 差来自参考侧 int(round()) + 整数粘贴，项目浮点坐标更接近官方。

### T-M1-30 Down/Arrow 的 rot=180 是伪值

- 二分定位 wikiDialog (344,491)：项目 ord=78 Arrow 出纯白，参考停在 ord=77 ArrowGlow。
- comtrianglearrow 36×34 逐行宽度 y=2→36、y=30→2，底座在上尖在下=朝下；节点名 Down。
- Up/Arrow 与 Down/Arrow 的 rot 都是 180，若都转则语义反转 → rot=180 是伪值。
- rot 分布：catalog 21 个小角度（真实倾斜）、talk Dot 45、reward Flower 82.77 且 scale x 为负、wikiDialog ScanLine/Arrow 180。
- 本轮不改项目，需回 prefab 读 m_LocalRotation 原值。

### T-M1-31 跳过 180 度伪旋转

- painter 的 canvas.rotate 增加 `(rot.abs()-180).abs() > 0.01` 条件。
- wikiDialog/wikiError diff 33991→33885、worst 189→147、meanAbs 2.90→2.88；其余八态零变化。
- 箭头区域 y=480..486 两边咬合，余下是 36×34→20×14 的抗锯齿差。

### T-M1-32 实现 tiled 贴图模式

- painter 此前无 tiled 分支，tiled 落到整图拉伸：warningpattern26h（26px 斜纹）被拉成 2120×24 变纯色。
- ImageShader+TileMode.repeated 方案让 reward 崩到 75.34%（Patten 平铺 2160×1080 采样跑飞）。
- 改用逐块 drawImageRect + clipRect：wikiDialog/wikiError 98.32%→99.10%（diff 33885→18145），其余八态不变。
- tint=mask 仍走 saveLayer + BlendMode.srcIn。

### T-M1-33 实现 filled 贴图模式

- mode 分布盘点：simple 793 / sliced 341 / tiled 48 / filled 4；aspect 的 tiled+keep 与 sliced+keep 组合不冲突。
- filled 四个节点全是 HalfDotRing（outlinedot2px45r，fillAmount=0.445，horizontal），此前按整图拉伸画成整圈。
- 实现横向左裁、纵向上裁，tint 只作用于裁剪后 dst。
- catalog 97.95→97.97%（diff -350）、entrance 99.67→99.68%（diff -231），其余八态不变。

### T-M1-34 十态残差宏观直方图

- 列带 mid 191823 / left 36927 / right 33375；行带 mid 231980 / top 11287 / bot 18858。
- 列热点全在 x=1780..1797 右边框带（已知 tint/alpha 复现精度）。
- 行热点：881（bookletPage/star 各 1066 点，参考纯白项目 150,150,153，x 落在 Frame 左右边界）、436（斜纹带，已收窄）、0/1 与 1078/1079（仅 wikiDialog/wikiError 整行偏亮）。
- y=0/1 二分追到 ord=36 Scanline，但该节点 img/text/clip/layout/spine 全空、只有一个子节点 Line_1，来源待查。

### T-M1-35 判据 13 落地 + gate_all 失败计数修复

- 新增 tool/gate_coverage.dart：分母取 assets/data/asset_index.json.byType，分子取 asset_manifest/asset_map/materials.json。
- 阈值 M2 Sprite ≥30%（241/787=30.6%）、M5 Anim ≥24%（361/371=97.3%）、M6 Material ≥12%（34/281=12.1%），全 PASS。
- Texture2D 0/704 列为差集，不参与阈值判定但留在报告里。
- 修正 docs/COVERAGE.md 分母漂移：771/683/279 → 787/704/281，合计 10324 → 10407。
- gate_all 修复 failed 从未自增的漏洞（此前子门禁 FAIL 仍报 ALL PASS / 退出 0）；临时插入不存在 gate 验证报 FAILED gates=13 failed=1。
- gate_all 现串跑 12 门禁，ALL PASS gates=12 failed=0。

### T-M1-36 门禁恒真漏洞审计

- gate_assets/gate_nav/gate_anim 三处 `ok: true` 恒真分支改成真判定（missing/failed/worst 参与）。
- gate_anim 默认阈值 0.5 → 0.1，对齐手册 M5 与 R-AMP-17；threshold 参数开始真正参与判定。
- 破坏数据验证：nav 一条边 reachable=false 与 anim maxError=0.9 各自 exit=1，gate_all 汇总 FAILED gates=12 failed=2；还原后全绿。
- 12 门禁现无恒真项。anim 的 maxError=0.0 是预存数字而非现场重采样，仍是已知缺口。

### T-M1-37 Frame 九宫格白边根因 + 参考侧滤波偏差统一决策

- mail/star/bookletPage/bookletCover/talk 五态 worst=238、diff≈44000 同源：Frame 九宫格左右立柱。
- DROP_FRAMES 实验确认暗带 46 由 ord=23 Frame 绘制；sprite 左边缘源 y=100 白 249、中间暗 26，项目 1:1 复制保留白边 226，参考 PIL resize 平滑成 46。
- 统一决策：此类偏差来自参考渲染器 PIL 重采样，项目是 Unity 忠实语义；按禁区 #3/#7 不迎合 PIL 改项目，列为已决策不再逐点复查。
- render_official_ref.py 实验改动已用备份还原（DROP_FRAMES 计数 0）。

### T-M1-38 54 个 unresolved sprite 根因定性

- 54 个均为真实 UI 图标、磁盘文件齐全（missingOnDisk=0）。
- sprite_parity：52 个 no record（sqlite 无同名记录），8007/8008 是 rect 越界。
- verify_gap_sprites.py 复核 /tmp/mhytex2：52 texture_missing + 2 texture_size_mismatch。
- 决策：源头 CAB 编码类像素不可解，列为硬限制不再重复解包；77% 是可逐字节验证比例而非缺素材。

### T-M4-07 状态机权威重建（判据 7 落地）

- 发现四份数据冲突：手册 §6.2 / fsm.js（22 边、有出处）vs navigation.json（21 边）vs transitions.dart（19 边）。
- 手册「21 条」为笔误，逐数与参照均 22 条，不删边。
- transitions.dart 重建为 22 边 + source + declaredButUnreachable；事件名对齐 click:term/click:mimi/esc；补 wiki 错误链。
- navigation.json 由 gen_navigation_data.py 从权威边集生成；gate_nav 校验 source 非空，删 source 实测 exit=1。
- 修复 EventHandler 用整串 cls 当状态 ID 的 dispatch bug（加 stateOf 提取 n-xxx token）。
- 子代理适配 fsm 测试 37/37；三份边集交叉核对一致；12 门禁全绿、181 测试全绿。

### T-M2-09 判据 4 字形覆盖机器判定

- font_verify.dart 旧版只查文件存在，判据 4 字形覆盖无机器判定。
- 新增 gate_font_glyphs.py（fontTools 读 cmap）对比十态 text.content 字符并集：173/173 全覆盖。
- gate_font_glyphs.dart 包装透传 JSON，gate_all 从 12→13 门禁。
- 注入 🜀 验证门禁 exit=1，还原 PASS；13 门禁全绿、181 测试全绿。

### T-M7-06 L2 模拟层落地（判据 8/9 真验证）

- 发现 gate_seed 只拼静态假 ending、--frozen 恒真、lib/sim/ 整个缺失。
- prng.dart：xoshiro256** + SplitMix64，BigInt 保证 Web 位对齐。
- seed.dart 字符集校验；canon/calendar 由子代理从 832+189 行 Python 忠实移植（18 数据集逐字段一致）。
- world.dart 从 524 行 Python 移植，random.Random 换自实现 Prng；simulate.dart 纯函数结局。
- gate_sim.py 现场跑 10 种子 ×100 次同哈希、distinct=10、倍速无关、无参数写入；篡改 ending 实测 exit=1。
- seed_vectors.json 假十态 ending 换真实哈希；gate_all 13→14 门禁。
- 14 门禁全绿、181 测试全绿、analyze 零 issue。

### T-M6-05 判据 6 材质分级落地

- 发现 materials.json 34 材质无 grade/difference，docs/MATERIALS.md 缺失，判据 6 空转。
- grade_materials.py 按手册 §6.8 表格加分级（B=26/C=8/A=0），Other 按定义判 B。
- 生成 docs/MATERIALS.md（等级定义+汇总+34 行清单+C 级原因+12% 覆盖提醒）。
- gate_materials.dart 校验字段与文档行数，删 grade 实测 exit=1；gate_all 14→15。
- 15 门禁全绿。

### T-M5-09 判据 5 动画插值 Hermite 修复

- 发现 gate_anim 读错字段（clip vs name）、maxError=0 是写死假值；转译丢斜率，
  运行时线性插值 vs Unity Hermite 实测误差 59.7。
- import_mhy_clips.py 保留斜率；reenrich_clips.py 给 54 clip 回填。
- clip.dart Keyframe 加斜率、evaluateAt/Attributed 改 Hermite（m=slope×dt）。
- verify_anim_curves.py 现场重采样 39 clip/6818 点误差 0.0；清零斜率实测 exit=1。
- gate_all 15→16 门禁；16 全绿、181 测试、analyze 零 issue。

### T-M7-07 R-AMP-11 存档往返现场验证

- 发现 gate_save 读写死的 drift:0/bytes:1024，从未真做往返；判据未判定。
- sha256.dart 复制到 lib/sim；save.dart 实现不可变 SaveData + checksum + restore。
- verify_save.py 现场 5 种子：字节级往返一致、中途续跑结局与直跑相同、篡改检出。
- gate_save.dart 改现场包装器；禁用 checksum 实测 exit=1；16 门禁全绿、181 测试。

### T-M3-10 判据 2 几何双源真验证

- 发现 generate_measured 复制 abs，gate_geometry 自己比自己恒 0，测不出手改坐标。
- 改：abs.json 从 source.aabb 独立重建（权威期望），measured 从 node.abs 提取。
- 生成器加逐节点误差+顺序校验；手改 abs+5 实测 gen/gate 均 exit=1。
- 2886 节点 maxError=0.0000；16 门禁全绿、181 测试。

### T-M7-08 判据 12 三处声明真比对

- 发现 about.json 缺失而 gate_notice 跳过第三处仍报 ok:true、facts:6 写死。
- 新建 app/data/about.json + stage ?about=1 关于页（真实可达 UI）+ pubspec 声明。
- gate_notice 重写：about 缺失即 FAIL、六项事实三处逐处检测、MIT 矛盾逐句检测。
- 破坏性验证三连均 exit=1；新增 5 测试；16 门禁全绿、186 测试。

### T-M7-09 判据 10 PWA 断网真验证

- 发现 web/sw.js 路径全死、index.html 未注册、flutter SW 自注销 → 断网能力不存在。
- gen_precache_manifest.py 产出 450 URL 清单；img.file 优先 + 命名规则兜底 235/235。
- sw.js 重写离线优先；index.html 注册；gate_pwa 重写真验证。
- 纠正 54 unresolved 假缺口（@3x→-3x、_→-、.TGA→-tga）；破坏性三连 exit=1。
- 16 门禁全绿、186 测试。

### T-M2-11 判据 13 Texture2D 真实覆盖率

- 发现 gate_coverage texturePct 硬编码 0.0，COVERAGE.md 抄了同一个 0。
- export_mhy_texture 批量 52 block：589→2441 PNG；gen_texture_coverage 产出真实分子。
- Texture2D 0% → 408/698 = 58.5%；剩 290 在加密 bundle（read_str out of bounds）。
- gate_coverage 加四项一致性校验；改 999 实测 exit=1；16 门禁、186 测试。

### T-M7-10 判据 9 gate_seed --frozen 真扫描

- 恒真 'checked-by-review' → 分域静态扫描（sim 全禁 / UI 禁 Random/hashCode/参数写入）。
- gate_all 执行表改 (script, args)，gate_seed 跑两次，门禁 16→17。
- 注入 Random( / DateTime.now() 实测 exit=1；17 门禁、186 测试。

### T-M7-11 三条无实现规则补齐（R-AMP-14/02/22）

- audit_no_screenshots.mjs 从不存在 → 真实实现 + gate_screenshots（含 R-AMP-03）。
- sync_version --check 从未被 gate_all 调用 → gate_version 包装。
- canon.py 不存在 → gate_canon + 18 集合补档位（canon 5/wiki 7/design 6）+ about 页 designNote。
- 门禁 16→20；破坏性验证各 exit=1；186 测试全绿。

### T-M7-12 R-AMP-18 台账挂进总门禁

- gate_acceptance 置于 gate_all 首位；台账项数须 ≥ 门禁脚本数。
- --seal 强制实质理由 + 记录 NEW/MODIFIED/REMOVED 变更清单（首次留痕 30 条）。
- 台账范围并入 .mjs；排除 dart run 的 tmpXXXX_N.dart。
- 篡改 gate_pixel tolerance 0→8 → gate_all exit=1；恢复后 21 门禁 + 186 测试。

### T-M7-13 R-AMP-20 交接 + §16.1 代码卫生

- gate_handoff：四段齐备 + 断点段 ≥2 条可粘贴命令 + 证据含量化；PROGRESS.md 建四段区块。
- gate_lint：print/debugPrint 只准在 lib/dev/log.dart；TODO 登记；生成文件头；analyze 零 issue。
- 66 处 debugPrint 全部收进 appLog()（手册的 grep 'print(' 抓不到 debugPrint）。
- 门禁 21→23；破坏测试均 exit=1；186 测试全绿。

### T-M7-14 R-AMP-15 BLOCKED 台账

- gate_blocked：四列格式 + 「谁来决」须以「人」开头 + 手册 5 个点名项须登记。
- 补建 docs/BLOCKED.md，登记 7 条真实阻塞（290 Texture2D / 54 sprite / 214 ACL clip / wikiDialog prefab / DevUI 正文 / 两条不可达边 / click 事件）。
- 修正 docs/COVERAGE.md：十态 8/10 → 状态 JSON 9/10（漏计 wikiError），wikiDialog 标注真实来源。
- 门禁 23→24；破坏测试 exit=1；186 测试全绿。

### T-M7-15 R-AMP-01/19 出口证据与软表述

- docs/PHASES.md：M0-M7 八阶段「命令 → 退出码 → 关键行」十条证据，全部实测数字。
- gate_evidence：八阶段齐备 + 退出码须 0 + 关键行须含数字 + 禁「通过/已实现/正常」。
- 软表述扫描 30 份文档：引述语境与量化依据两类豁免，其余红。
- 门禁 24→25；注入软表述 exit=1；M3 改「通过」exit=1；186 测试全绿。

### T-M7-16 R-AMP-16 帧耗时基线 + 台账纳入 test/

- test/frame_probe_test.dart：真实 NodePainter.paint 计时，预热 3 / 采样 9 取中位，输出 build/frame_profile.json。
- gate_frame：十态齐备 + ≤16ms + 超预算须 FRAME.md 四要素归因（实测 1.0ms 预算 → exit=1）。
- docs/FRAME.md：十态实测基线 + reward 4.02ms 成因（121 次 saveLayer）+ 明确标注不覆盖 GPU。
- acceptance 台账纳入 test/**.dart（此前改 lessThan 期望值无痕），47→66 项。
- 门禁 25→26；187 测试全绿。

### T-M7-17 §16.3 交付文档补建

- 补 6 份：FIDELITY / STATES / UNBOUND / ORPHANS / ACCEPTANCE / LICENSING，全部用实测数字。
- 22 份编号文档由 3 行空壳写实（每份 30-80 行）。
- orphan_audit 修两处错：扫错目录（assets→app/assets）+ 口径错（manifest 241→渲染 235），35→18 与手册一致；
  附带修 sublist(0,20) 越界崩溃。
- UNBOUND 的曲线口径查生成脚本后才写对（802-678=124 与 unhosted 158 不能相减）。
- gate_docs：§16.3 清单 + 篇幅 + 占位符 + 编号文档空壳，破坏测试两项 exit=1。
- 门禁 26→27；187 测试全绿。

### T-M7-18 §0A.7 TODO + §0A.3 ERRORS

- TODO.md 按 §0A.7 重写：8 人决 + 7 模型决 + 9 条已裁决留档；去掉 5 条「完成」项与五种状态词。
- ERRORS.md 从 4 条补至 16 条返工三元组，每条带规则 ID + 根因 + 正确做法 + 现象 + 修复。
- gate_todo：`[ ]` 前缀 / 三列 / 第三列只含人模型 / 禁状态词 / 两段各≥1。
- gate_errors：标题含根因与正确做法 / 带规则 ID / 有现象与修复 / ≥10 条。
- 破坏测试四项 exit=1；门禁 27→29；187 测试全绿。

### T-M7-19 文档路径真实性 + 双语对等

- 修 13 处 `tool/hsrext` 假路径 → 真实 `tools/hsrext/`（Python 包），并写入真实 CLI。
- 附带修：`docs/BLOCKED.md` 命令缺 `.dart`、`docs/11` 目录树挂错父目录、`test/golden` 登记空转。
- README 双语重写目录节（三个不存在的目录 features/theme/util）与门禁节（9 → 30）。
- gate_doc_paths：全文扫 498 个路径，字段引用豁免 4、glob 展开 13。
- 首版只扫反引号，破坏测试两项漏网 → 改全文扫描后多抓 2 处真错。
- gate_docs 加双语对等（章节数相等 + 行数差 ≤40%）。
- 门禁 29→30；187 测试全绿。

### T-M7-20 文档数字一致性

- 修 12 处过期门禁数（26→30→31），遍及 docs/04/06/08/11/18/22/ACCEPTANCE/README。
- gate_doc_numbers：门禁数/测试数/状态数/节点数/sprite/孤儿 现场重算，校验 35 处声明。
- 静态数 test( 得 169、实跑 187（循环内 test 写一次跑多次）→ 改为真跑 flutter test。
- fail-closed：测试未全绿直接报红，不拿失败计数比对文档（破坏测试验证 exit=1）。
- 历史文件豁免 4 份（STATUS/PROGRESS/更新日志/PHASES），按当时值保留。
- 门禁 30→31；187 测试全绿；gate_all 45s，未加缓存以避免假绿。

### T-M7-21 实测表格由脚本生成

- 新建 gen_doc_tables：从 frame_profile.json 生成 STATES/FRAME/12 三张表，标记区间替换，带采样时间戳。
- 纠正口径：带图 = img.file 非空（169→157，12 个 plain 纯色块不算），与旧文档一致。
- 三份文档列语义不同（唯一贴图 vs 带图节点），改为逐份独立列映射。
- gate_doc_tables：30 行确定性列逐格校验；耗时列不校验（测量值）；缺标记区间即红。
- 破坏测试两项 exit=1。门禁 31→32；187 测试全绿。

### T-M1-05 材质分级造假修正

- 发现：34 材质被标 26 B + 8 C，差异说明是 HTML/CSS 时代的产物（伪元素/background-position/WebGL），不属 Flutter 项目。
- 发现：节点 img.material 引用 0、lib/ 读 materials.json 为 0、shader 全为无名 hash → 链路完全未接通。
- gate_materials 增加消费者硬校验：A/B/C 必须有节点引用或 lib 读取，否则只能 N；有消费者却标 N 也判红。
- 34 材质如实降 N；新增 N 级定义与路线图（UVMove/Scanline 可达 A，Glitch/Dissolve 只能 C）。
- shader 缺失登记 BLOCKED；ERRORS.md 新增 T-M1-05（17 条）。
- 破坏测试：改回 B → exit=1。32 门禁全绿、187 测试全绿。

### T-M1-05 材质求值引擎（第一批）

- 新建 lib/render/material.dart：MaterialParams 解析、UVMove/Scanline/OneChannel 按 Unity 语义求值、Mathf.Repeat。
- implementedKinds 为唯一等级许可来源，gate_materials 从源码解析该集合。
- 17 条数值测试全部基于 materials.json 实值（前身曾用编造参数名，见 T-M1-05b）。
- gate_materials 三级判定：全局消费者 / kind 登记 / A 需节点引用。破坏测试 3 项 exit=1。
- 材质 34N → 11B + 23N，A 仍 0（无节点引用，无可对比渲染）。
- 测试 187→204；32 门禁全绿。

### 材质绘制链路接通（求值 → 画面）

- 新建 lib/render/material_paint.dart：UV 变换落画布，tile = rect/scale，相位由 offset 决定，kMaxMaterialTiles=4096 上限保护。
- NodePainter 增加 materials/timeSeconds 字段与材质分支（仅 img.material 非空且注册表命中才接管），shouldRepaint 补两项避免动画定格。
- lib/stage/stage.dart 启动加载 materials.json 建注册表；用 16ms tick 推进材质时间，freeze 模式锁 0。
- 8 条像素测试：接管成功、未注册不接管、无材质零污染、材质真的生效、时间推进改变输出、上限拒画、小 scale 可画、相位折回有界。
- 两次测试自身错误被记录（竖条图测不出竖平铺；上限测试方向反了）。
- gate_pixel diff=0 证明材质分支对现有基线零污染；212 测试全绿；32 门禁全绿。

### 材质关联层探底（m_Material 不可读，已登记 BLOCKED）

- 新建 tool/probe_material_refs.py：扫 block 目录统计 MonoBehaviour / 含 m_Sprite / m_Material 非零，退出码 0/1/2 区分「可提取/不可提取/环境未就绪」。
- 实测 ui/6c59002a（含十态三张 sprite）214 CAB：7276 MonoBehaviour，m_Sprite 命中 0，m_Material 非零 0。
- 实测 ui/038c68（34 材质 manifest）1220 CAB：0 MonoBehaviour（纯素材包）。
- 根因：UI Image 是 MonoBehaviour(classID 114)，脚本字段需类型定义；HSR 为 IL2CPP，global-metadata.dat 未随 block 导出；全盘无该文件与 typetree 目录。
- UnityPy.load(path) 与 load_file(bytes) 结果相同；read(check_read=False) 仍无脚本字段；原始 block 只剩 4 个。
- docs/BLOCKED.md 新增一行（四列齐备）；gate_blocked 增加 m_Material / global-metadata 必登记校验，删除即 exit=1。
- ERRORS.md 新增一条 R-AMP-19 测量错误复发（| head 吃掉退出码）。

### 无 sprite 的 Image 该画色块 + 四条真 bug 被门禁抓出

起因是怀疑材质那条线不是孤例，扫了一遍「数据有、代码不读」的字段。

**1. 无 sprite 的 Image 被整批跳过（真漏画）**

Unity 的 `Image` 在没有 sprite 时 `mainTexture` 回退到 `s_WhiteTexture`，
画的是 `Graphic.color` 着色矩形——**不是不画**。原来 `isPlaceholder` 直接 `return`。

证据：`wikiDialog` 的 `Bg/Scanline/Line_1`，`color=#484974`、`colorAlpha=0.1686`、
`abs=(0,90,1920,900)`，src/sprite/file 全空，节点名就叫 Scanline。

实验（参考实现加同一分支）：`drawn` 43→44、`solidRect` 1、`missing` 1→0、
`diff` 18268→**18261**、`meanAbs` 2.8→**2.36**（降 16%）。十态中其余 34 个
`plain` 节点 alpha=0 或 active=false，阈值挡掉，符合预期。

**2. `gate_field_usage` 扫描器自己的视野 bug**

第一版把数组元素保留容器名，节点字段路径成了 `nodes.img.material`（两个点），
被 `<= 1` 的深度条件整批过滤——**只看了 canvas 和顶层**。往数据注入假字段仍 PASS。
修 walk 后 46→93 个字段，立刻暴露两个真字段。

**3. `img.file` 双前缀，四处各写各的**

数据里 `file` 是运行时路径 `sprites/xxx.png`，四处代码各拼一次 `'sprites/$file'`。
运行时靠 `catch` 兜底救回（每张图先抛一次异常），三处测试直接红，
`gate_sprites` 报 `missingOnDisk=235`。全部改成前缀感知，新增 `gate_sprite_paths`。

**4. 参考实现读的 `assets/data/states/` 已过时**

跑 `build_states` 重新生成后十态全变（`file` 从裸名变带前缀）。查清：
`app/data/states` 才是权威，`assets/data/states` 是派生产物且长期未重建。

### 结果

- 门禁 **33 → 35**（+`gate_canvas`、`gate_sprite_paths`、`gate_field_usage`，34 次破坏测试全部 exit=1）
- 测试 **224 → 225**（`test/image_plain_test.dart` 钉住 plain ≡ isPlaceholder）
- `gate_pixel` 仍 **diff=0**（entrance 无 plain 节点，改动零污染）
- `gate_sprites` 恢复 181/235 = 77.0%
- `ERRORS.md` 22 → **26 条**
- 参考实现从「只看 resolved」改为「真的没 sprite 就画色块」，wikiDialog/wikiError 各改善 7px、meanAbs 降 0.44

### 规则级缺口：三条硬规则的门禁全是假绿

上一轮在数据侧找「有数据、没消费者」。这轮换到**规则侧**——手册 22 条规则表面都有门禁，
逐条做破坏测试才发现三道是空壳。

**1. `gate_notice` 从不读 `about.licenses`（R-AMP-12/13）**

门禁只比对六项**文字**事实：非官方作品、版权归米哈游、字体不属 MIT。而
`about.json` 里那份结构化许可清单（代码 Apache-2.0 / 文档 MIT / 素材不属两者）
**一次都没被读过**。

把 `原创文档 → MIT` 改成 `WTFPL` 照样 PASS；把素材层标成 `MIT` 也 PASS。

修：逐项比对 layer/license，素材层不许标 MIT/Apache，其余层 SPDX 关键词必须
同时出现在 README 与 NOTICE，清单不得少于 3 项。三组破坏测试 exit=1。

**2. `gate_assets` 只查静态闭包，不管运行时（R-AMP-04）**

规则原文：「贴图 404 / 字体缺字形 / atlas 缺页 / 动画帧缺失 → **立即阻断**，
不许降级成占位图」。

实际：`loader.dart` 字体缺失会 `throw StateError`，而 `stage.dart` 的贴图缺失
只打一条 `tex-miss` 日志就继续画，注释还写着「缺失的静默跳过（painter 会画色块）」
——正是规则禁止的那个降级。缺图与「本来无 sprite」在画面上完全一样，
素材缺失永远没人发现。

修：`_missingAssets` + `_assetErrorPage`，贴图缺失整屏阻断。同时区分两件事：
`img.isPlaceholder`（本来无 sprite，画 `Graphic.color` 矩形是 Unity 的
`s_WhiteTexture` 语义，正确）vs 声明了 `img.file` 却读不到（素材缺失，必须报错）。

**3. 验收台账不覆盖 `lib/`（R-AMP-18）**

这是最大的一处。`_sealedFiles` 只登记 `tool/*.dart|*.mjs` + `test/**.dart` +
基准图，**产品本体一个文件都没有**。

实测：往 `lib/stage/stage.dart` 追加一行注释，`--verify` **exit=0**；
把 `lib/sim/prng.dart` 的 `0xFFFFFFFF` 改掉也一样无感。
而 `tool/` 里改一个字节立刻红——**保护最严的是量尺，不是被量的东西**。

修：`lib/**.dart` 纳入封存，台账 81 → **122** 文件（+41 lib）。
加 `_checkLibSealed` 机械断言防止后来被删。破坏测试：painter 篡改 exit=1、
prng 常量篡改 exit=1、从台账删 lib 行 `libRows=0` exit=1。

### 又一个「只查定义不查调用」

`_checkRuntimeBlocking` 第一版查 `src.contains('_assetErrorPage')`——查的是
**方法定义**。把 `build` 里那句调用删掉后定义还在，门禁照样绿。
要求出现次数 ≥2 且显式检查 `build` 体内调用，同一破坏才 exit=1。

### 结果

- 门禁 **35** 条（无增减，但三道从空壳变成有牙）
- 台账 **81 → 122** 文件
- `ERRORS.md` 26 → **30 条**
- 三组规则破坏测试共 **8 次**全部 exit=1，恢复后全部 exit=0
- `gate_pixel` diff=0、225 测试全绿、analyze 干净

### R-AMP-17 的动画验证：39/83 冒充全票通过

上一轮测出三条规则门禁是空壳，这轮轮到动画。

**门禁读的是自报值**

`gate_anim` 从 `app/data/anim_clips.json` 读 `maxError`，而那个值是
`import_mhy_clips.py` **写死的 `0.0`**。83 个 clip 全部 `0.0`，门禁报
「maxError=0.0000，阈值<=0.10，通过」。

`verify_anim_curves.py` 是真做现场重采样的（用 `build/clips/*.json` 的
inSlope/outSlope 算 Hermite 真值，比项目的线性转译），但它的判据是
`ok = not failed and compared_clips > 0`——**39 > 0 就算过**。

真实覆盖率：

| 分类 | 数量 | 原因 |
|---|---:|---|
| verified | 39 | 有源、有 floatCurves、有采样点 |
| noSource | 24 | `build/clips/<name>.json` 不存在（ACL-only 无原始导出） |
| noFloatCurves | 5 | 源里只有 rotationCurves |
| shortKeyframes | 15 | 单关键帧/常量曲线，无插值误差可言 |
| **合计** | **83** | 覆盖 **47.0%** |

44 个未验证的，被一句 `continue` 静默丢弃，然后 39 个的通过冒充了全部。

**修法：自报值必须是被验过的值**

1. `verify_anim_curves.py` 逐个分类记账，输出 `unverified/noSource/noFloatCurves/shortKeyframes/coverage`
2. 新增 `--write`：把真算的 `maxError` 与 `verifyStatus` 回写进 `anim_clips.json`，未验证的 `maxError` 写 `null`（不是 0）
3. `gate_anim` 分四类：`verified`（查阈值）/ `unverified`（计数不判失败）/ `unlabeled`（缺 verifyStatus 直接 FAIL）/ `forged`
4. `gate_anim_curves` 比对「json 标的 verified 数」vs「现场重算数」，不一致报数据过期

**「verified」标记本身也能伪造**

第一版 `gate_anim` 只看 `verifyStatus` 字段。把 `noSource` 改成 `verified`，
门禁 PASS（verified 39 → 40，无人察觉）。

补源头交叉验证：`verified` 的条目必须能在 `build/clips/<name>.json` 找到，
且含非空 `floatCurves`。同一破坏立刻 exit=1。

**顺手挖出两个既有 bug**

- `entry['clip']` 取错字段（数据 schema 用 `name`）：`clip` 恒为空，`--clip=<id>`
  过滤参数**从来没匹配上任何东西**（`clip != only` 恒真，直接跳过全部）
- 用 `jsonDecode` 解析几十万字符的源文件会失败，12 个有 83 条 floatCurves 的
  clip 被误判「源头算不出」；改成文本判据 `"floatCurves": [ {`

### 结果

- R-AMP-17 从「83 全绿」变成「39 verified / 44 unverified，覆盖率 47% 显式可见」
- `ERRORS.md` 30 → **33 条**
- 4 组破坏测试（删 verifyStatus / 伪造 verified / 改超阈值 / 数据漂移）全部 exit=1
- 225 测试、35 门禁、`gate_pixel` diff=0 全绿

### 两条规则既检测到位也有真正拦截，两条是空壳

这轮把剩下几条逐个过破坏测试，结果分两类。

**R-AMP-10（参数冻结）—— 有真正拦截**

`gate_seed --frozen` 扫 `lib/sim/**` 与 `lib/stage|anim|render`，禁 `Random(` /
`DateTime.now(` / `.hashCode` / `dart:io` / 运行期参数写入，注释不参与判定。

破坏测试：往 `lib/sim/prng.dart` 注入 `Random(42)` + `setSeed(...)` → exit=1
（`scanned=21 violations=2`）。往表现层注入 `DateTime.now()` → exit=0，
这是**正确**的（动画计时允许，手册只约束 `lib/sim`）。

**R-AMP-11（存档往返）—— 有真正拦截**

`verify_save.py` 现场跑 5 个种子：跑到 tick 100 存档 → 字节级往返 →
读档续跑到 tick 200 与直接跑结局比对，再篡改 `checksum`/`seedHash` 验证
`validate()` 能检出。五项都参与 `ok`。

破坏测试：让 `validate()` 直接 `return null` → exit=1。4338 字节、5 种子、
drift=0。

**R-AMP-21（PWA 闭包）—— 有真正拦截**

`cached=450 / referencedSprites=235 / coveragePercent=100`。

破坏测试：删 5 个 URL → exit=1（`closure=incomplete`）；删 `index.html` 的
SW 注册 → exit=1。改自报的 `coveragePercent=50` → exit=0，这是**正确**的——
门禁自己重算覆盖率，不信自报值。

**R-AMP-22（design 档界面明示）—— 空壳**

`uiLabeled` 只做 `about.readAsStringSync().contains('本作设计')`。
把 `designNote` 整个删掉、另加 `{"unrelatedField": "本作设计"}`，照样 PASS。

它证明的是「文件里有个词」，不是「界面上有标注」。

修：三件事缺一不可——`designNote` 字段存在且非空、该字段值本身含关键词、
`lib/` 里有代码读它并渲染。三组破坏测试（无关字段塞词 / 改措辞 / 删消费者）
全部 exit=1。

**R-AMP-20（交接必须有下一条命令）—— 空壳**

`gate_handoff` 在围栏代码块里数非空行，`>= 2` 即过。
换成 `nonexistent_cmd_alpha --flag` + `nonexistent_cmd_beta --flag`，PASS。

手册原话是「没有『下一条命令』就算未完成」，而复制过去跑不起来的东西不算命令。

修：按 `&&`/`;`/`|` 切段，每段首 token 必须在已知可执行命令集里，或是真实存在
的 `./path`。补白名单时踩了一次误报（管道后的 `tail` 不在集合里）。

### 结果

- 实测规则累计 **14 条**（01 待测）：10 条能真正拦截 / 4 条曾为空壳已修
- `ERRORS.md` 33 → **35 条**
- 本轮破坏测试 **9 次**，全部预期退出码
- 225 测试、35 门禁、`gate_pixel` diff=0 全绿

### 专测 R-AMP-19：「模型的通过不算证据」自己的门禁

这轮直接查这条规则的门禁怎么实现——它是前四轮反复踩到的那件事。

**R-AMP-01 / 19 的主体是实的**

`gate_evidence` 做三件事：`docs/PHASES.md` 八阶段齐备、每条出口证据行有
「命令 / 退出码 0 / 含数字的关键行」、全仓文档扫软表述。

把某条证据的命令改成 `gate_does_not_exist.dart`，`gate_evidence` 自身 PASS，
但 `gate_doc_paths` 抓到（exit=1）——路径存在性有别的门禁兜底，整链是闭合的。
这类「单条门禁不管、组合起来管住」的情况要连 `gate_all` 一起看才算数。

**但豁免判据是空的**

软表述豁免写的是 `_quoted.any(line.contains)`，`_quoted` 里有 `R-AMP-19`。
于是这样一行会被放行：

```
按 R-AMP-19 的说法，这里「应该可以，大概没问题」。
```

注意上面这句在加了引号之后才合法——**这就是修复后的判据本身**。
修复前不带引号也 PASS，因为行内有规则编号 → 豁免 → **PASS**。挂个编号就能让任何「大概没问题」合法化，
恰好废掉这条规则本身。这跟 `gate_canon` 的 `contains('本作设计')` 是同一个
毛病：把「出现过某个词」当成「满足某个语义」。

修：软表述必须真的被引号包住——`「」`/`""`/`'`/`` ` ``，或整行 `>` 引用块。
支持跨行（`#7「不把 diff` / `解释成人眼不可见」`，开引号在上一行）。

修完两组测试都对：伪装引述 exit=1，真引述仍豁免（`exempted` 保持 6）。

**R-AMP-15 / 14 都过的门禁**

- `gate_blocked`：把「缺什么」列写成「待定」→ exit=1；删掉 `wikiDialog` 那条
  手册点名项 → exit=1
- `gate_screenshots`：往 `lib/` 注入 `Image.asset("screenshot_2024.png")` →
  exit=1（`violations=1`）

### 结果

- 实测规则累计 **18 条**，剩 01 的部分判据与 03/05/06/08/09/16 未逐一破坏测试
- 命中空壳 **6 处**（04/12/13/17/18/20/22 及本轮的 19 豁免）
- `ERRORS.md` 35 → **36 条**
- 225 测试、35 门禁全绿

### 门禁读的是陈旧快照，而判据本体根本不在台账里

这轮测 R-AMP-16 与 R-AMP-06，前者的判断机制确实在运行，后者的问题比预想更深。

**R-AMP-16 帧耗时 —— 有实际约束力**

判据原文写「Flutter DevTools 帧耗时」，那是人工操作，没有可跑的命令。
`gate_frame` 的处理是对的做法：跑真实探针 `test/frame_probe_test.dart`
（包住 `NodePainter.paint()`，预热 3 次、采样 9 次取中位数），读
`build/frame_profile.json` 校验，且每次**自己重跑探针**（`Process.runSync('flutter', ...)`），
不是读既有数字。

超预算分支此前从未执行过（十态最贵 4.37ms）。把探针预算临时压到 0.5ms
强制触发，它逐项报 `entrance 超预算（2.20ms）但 FRAME.md 缺「处置」`——归因
检查是真的。恢复预算后 `restored exit=0`。

**R-AMP-06 几何 —— 比的是两份陈旧快照**

`gate_geometry` 读 `geometry_abs.json`（源 AABB）与 `geometry_measured.json`
（项目 abs）。注释说这两个是「两条独立来源」，这点是真的（旧实现是同一份数据
写两遍，已修）。

但破坏测试暴露了另一层：把 `entrance.json` 根节点的 `abs.w` 从 1920 改成 1950，
门禁仍报 `maxError=0.0000` **PASS**——因为它比的是**预生成的快照**，源数据改了
而生成器没重跑，它看的是旧账。

生成器 `gen_geometry_data.py` 是幂等的（重跑 md5 不变，已验证）。改成比对前
现场重跑一次，同一破坏立刻 `exit=1`，报 `maxError=30`。

**判据本体不在台账里**

改完 `gen_geometry_data.py` 去封存，`changed=1` 只列了 `gate_geometry.dart`
——因为台账的过滤器是 `.dart || .mjs`，而 `tool/*.py` **30 个一个都没有**。

这 30 个里包括 `verify_anim_curves.py`、`verify_save.py`、`gen_geometry_data.py`、
`render_official_ref.py`——它们**就是判据本体**，门禁只是壳子，真正的计算与断言
全在 Python 里。改它们等于改门禁，却完全无痕。

当初把 `.mjs` 纳入台账的理由写得很清楚：「`audit_no_screenshots.mjs` 是 R-AMP-14
的唯一判定入口，改掉等于改门禁」。同一条道理只落在一半文件上，等于没落。

台账 122 → **152** 文件。抽测 `gen_geometry_data.py` / `verify_save.py` 篡改
均 exit=1。

**顺带修掉一个自相矛盾**

`gen_geometry_data.py` 无论误差多大都打印 `PASS geometry_data ... maxError=30`，
最后才 `sys.exit(1)`。状态词与退出码相反——任何按 `PASS` 字样判断的人都会被骗。
这正是 R-AMP-19 说的「模型的通过不算证据」的机器版：连生成器自己都在输出
误导性的通过字样。

### 结果

- 实测规则累计 **20 条**，剩 03/05/08/09 未逐一破坏测试
- 台账 122 → **152**（+30 py），`libRows=43`
- 命中空壳 **8 处**
- `ERRORS.md` 37 → **40 条**
- 225 测试、35 门禁、`gate_pixel` diff=0 全绿

### S3 分支恒真，而它的「不碎图」验的是另一份图

R-AMP-05 的三场景分流实现得不错：S1（entrance）、S2（catalog）各自现场重渲染
并逐像素比对，S3 不做判定。浏览器版本 pin 也是真的——把 `gate.lock.json` 与
`pixel_result.json` 同时改成 `999.0.0.0`，输出 `browserPin=mismatch`（`mode=live`），
说明它读的是**真实浏览器版本**，不是两个 json 互相印证。

**但 S3 是空的**

```dart
if (scene == 's3') {
  cli.report(ok: true, metrics: {'scene': 's3', 'diff': 0, 'total': 0}, ...);
}
```

恒真。手册 §0.7 的 S3 行写的是「**不做像素判定，只验『能打开、不碎图、布局不炸』**」，
三件事一件没做。

这个空档有实际后果：手册禁区 6 点名的手法正是「解释这点差异看不出来」，处置是
「必须定位到具体坐标或**改判为 S3 并写理由**」。而改判 S3 既不要求理由也不验
任何东西——想逃掉像素门禁，把参数从 `s1` 改成 `s3` 就行。

补成：`--reason` 强制（≥8 字符）+ 十态渲染探针 + 每态 `nodes>0`/`images>0` +
无加载异常。无理由 exit=2，理由 7 字符也被 exit=2 拦下（长度检查真的在数）。

**然后发现探针读的不是运行时那份图**

给 S3 加完冒烟，把 `app/assets/sprites/ui-whitebg-8299e898.png` 移走
（catalog 有 204 处引用它），S3 照样 PASS，`images=478` 一个不少。

原因：`render_probe_test.dart` 用 `File('sprites/$rel')` 相对**仓库根**读图，
而运行时用 `app/assets/sprites/`。根目录另有一份 253 个文件的副本，内容相同。
所以「不碎图」验的是跟运行时无关的那份。

补静态校验：十态 json 里每个 `img.file` 都要在 `app/assets/sprites/` 下存在。
同一破坏立刻 exit=1。

**这也顺带确认了一个结构问题**：`sprites/`（253）、`app/assets/sprites/`（253）、
`assets/sprites/`（276）三份并存，都 gitignore。前两份内容相同却没有同步门禁，
改一份不影响另一份的任何检查。

### 结果

- 实测规则累计 **21 条**，剩 03/08/09 未逐一破坏测试
- 命中空壳 **10 处**
- `ERRORS.md` 40 → **42 条**
- 225 测试、35 门禁全绿

### 确定性门禁验的是「那个文件没被改」

R-AMP-03 是这批里最干脆的：判据直接给了命令和期望值，`git ls-files app/assets`
= 0，实测就是 0，没有解释空间。

R-AMP-08（种子只含数字字母）也有牙：往 `seed_vectors.json` 加一条
`2024-12-01` → `invalid=1` exit=1。

**R-AMP-09 是空的**

```dart
finals.add('$seed=$ending');            // ending 来自 seed_vectors.json
...
'hash': sha256Hex(utf8Bytes(finals.join('|'))),
detail: 'R-AMP-09 同种子同参数必得同一结局',
```

它哈希的是**那个文件的内容**，一次模拟都没跑：

- 改 `lib/sim/prng.dart` 的真实常量 `BF58476D1CE4E5B9 → …B8`：hash 前后完全
  相同 `56c320b8…`，`ok: true`
- 改 json 里 ending 一个字符：hash 立刻变 `856e1e5c…`

也就是说它验的只是「这个文件没被手改」。而 `gate_sim.py` 的注释早就写着
「旧 `gate_seed.dart` 只是把 seed_vectors.json 的静态 ending 字符串拼起来算哈希，
**根本没跑模拟**」——那边写了真门禁（10 种子 × 100 次同哈希），但 `gate_seed`
自己还在输出「同种子同参数必得同一结局」这句话。

改成委托 `gate_sim.py --runs 10` 取现场哈希，与记录的 ending 逐条对齐。
改真实 PRNG 常量后 `mismatched=9` exit=1。

**又一次打空靶**

第一次做破坏测试用的是 `sed s/0xFFFFFFFF/0x7FFFFFFF/`，结果 exit=0，
看起来像又一枚空壳。实际上那串只出现在注释 `0xFFFFFFFFFFFFFFFF` 里。
换成代码行里的 `BF58476D1CE4E5B9` 才打中。这跟之前 `0x9E3779B9` 那次是
同一个错：**破坏测试打空靶会得出反向结论**，比不测更危险。

### 结果

- 实测规则累计 **24 条**，手册 22 条规则全部过了一遍破坏测试
- 命中空壳 **11 处**
- `ERRORS.md` 42 → **44 条**
- 225 测试、35 门禁全绿

### 修好的门禁没接进常规流程，等于没修

上轮给 S3 补了冒烟。这轮先验「修复本身有没有牙」——把门禁依赖的外部脚本
一个个藏起来：

| 藏起 | 结果 |
|---|---|
| `tool/gen_geometry_data.py` | `gate_geometry` exit=1，`gen_geometry_data.py 退出 2` |
| `tool/gate_sim.py` | `gate_seed` exit=1，`未返回可解析 JSON（退出 2）` |
| `test/render_probe_test.dart` | `gate_pixel` exit=1，`只渲染出 0/10 个状态` |

三处都是干净失败，不崩溃、不静默通过。失败传播也正确：删掉 `about.json`
导致 6 个门禁红，`gate_all exit=1`。

**然后发现 S3 根本没跑**

`gate_all` 里是 `('gate_pixel', <String>[])`——无参数即默认 `--scene s1`。
上轮补的 S3 冒烟只在手动调用时执行。`gate_all` 绿了不代表 S3 检查跑过。

这是「门禁恒真」的两个连续阶段：先是分支空着（上轮），补好之后又没接进
常规流程。接入后 `gates` 35 → 36 项。

**接入又炸出一个既有错误**

`gate_doc_numbers` 报 6 处文档「声明 gates=35，现场为 36」。改的时候发现它
把两个概念混成一个：`gates=(\d+)` 和 `(\d+)\s*个门禁` 都映射到 `gates`，
而 `gates` 取的是 `_order` **条目数**。于是「35 个门禁脚本」这种正确表述被
当成过期数字。

拆成 `gates`（条目数 36）与 `gateScripts`（去重脚本数），后者用负向断言
区分。拆完立刻暴露真相：

> `_order` 里 `gate_seed`（默认 / `--frozen`）与 `gate_pixel`（默认 / `--scene s3`）
> 各出现两次，**去重后是 34**。

文档里写的「35 个门禁脚本」一直就是错的。此前 35 恰好等于当时的
`_order.length`，两条正则撞在一起把错误盖住了——一个指标同时承担两种含义，
两种含义都失去了校验力。

### 结果

- 实测规则累计 **24 条**（22 条全过一遍）
- 命中空壳 **13 处**
- `ERRORS.md` 44 → **46 条**
- `gates` 35 → **36 项调用 / 34 个脚本**
- 225 测试全绿

### 手册那条「立刻停」被写成了可选开关

先量了耗时分布（36 项调用，合计 61.2s）：

| 项 | 耗时 |
|---|---|
| `gate_pixel --scene s1` | 9.42s |
| `gate_doc_numbers` | 7.72s |
| `gate_sim` | 7.03s |
| `gate_pixel --scene s3` | 6.29s |
| `gate_frame` | 3.68s |
| `gate_lint` | 3.27s |
| `gate_seed` | 2.96s |
| 其余 29 项合计 | 约 14s |

前 7 项占 47s。本想并行化，但查手册第 1332 行：

> 任何一步非 0 立刻停，不继续跑后面的。理由：`pixel` 要起浏览器、要 3 分钟，
> 前面 7 步只要 20 秒。让快速失败先失败。

**手册要的是 fail-fast，不是并行**。并行会让所有门禁都跑完才报错，正好违背
这一条。而当时的实现是：

```dart
final bool failFast = args.contains('--fail-fast');   // 默认 false
```

把强制要求降级成了偏好。默认运行永远跑满 61 秒，即使首项就红。

改成 `failFast = !args.contains('--all')`。同一破坏下默认只输出 2 行就停；
`--all` 仍能给出完整清单（`failed=3`）。

### 三个数字的来路

改 fail-fast 时注意到 `gate_acceptance` 报 `gateScripts=35`，而
`gate_doc_numbers` 算出 34。查清楚是三件事：

- `ls tool/gate_*.dart` = **35**（含 `gate_all` 自己）
- 被 `gate_all` 调用的去重子门禁 = **34**（= 35 − gate_all）
- `_order` 里的调用项 = **36**（`gate_seed` 与 `gate_pixel` 各两次）

没有遗漏的门禁脚本，只是同一个名字「gateScripts」在两个门禁里指不同的量。
已在两处都写明来源，避免以后又撞在一起。

### 结果

- 耗时 **61.2s**，默认 fail-fast 后首项失败只需 ~1s 返回
- 命中空壳 **14 处**
- `ERRORS.md` 46 → **47 条**
- 36 项门禁全绿

### 三场景里，S2 从来没跑过

上节说「参数没传时门禁照样 PASS」，这轮把全部参数分支列了一遍：

| 门禁 | 参数分支 |
|---|---|
| `gate_anim` | `--stats`、`clip`、`threshold`（过滤/输出，默认全跑） |
| `gate_geometry` | `--detail`、`state`（同上） |
| `gate_assets` / `gate_sprites` | `--stats` / `--list`（只是输出模式） |
| `gate_seed` | `frozen`、`validate`（已在 `_order` 里各调一次） |
| `gate_pixel` | `live`、`reason`、`scene`（**s1 / s3 各一次，缺 s2**） |

手册 R-AMP-05 的原话是「S1/S2 差异率必须 = 0」，两条并列。而 `_order` 里只有
s1（entrance）和上轮补的 s3。手动跑 `--scene s2` 是 `diff=0 total=2073600`，
能过，但常规流程里一次都没执行过——**catalog 的像素回归从来没被检查**。

补上。破坏测试：改 `test/baseline/pixel/catalog.png` 一个像素 → `diff=1` exit=1。

### 清单自称带 sha256，但没人验过那个值

补 s2 时发现另一件事。`pixel_result.json` 里每个状态都记了 sha256，
`pixel_baseline.py` 的 docstring 也写「一份带 sha256 的清单」。但这个字段
**无人读取**：

> 把 `states.catalog.sha256` 改成 64 个 0，`gate_pixel --scene s2` 照样
> `diff=0 total=2073600 tolerance=0 browserPin=match mode=live`。

`--check` 走的是逐像素比对，根本不看 json 的摘要。所以清单自称的东西没被
验证过——和 `about.json` 的 `designNote` 是同一类：

先加摘要校验，再测两个方向：

| 破坏 | 结果 |
|---|---|
| 改 json 的 sha256 | `digestMismatch=1` exit=1 |
| 改 PNG 一个像素 | `digestMismatch=1` exit=1（逐像素与摘要两条路都能抓） |

### 结果

- `gate_pixel` 现在跑 s1/s2/s3 三次
- 命中空壳 **16 处**
- `ERRORS.md` 47 → **49 条**
- 22 条规则全部经过破坏测试

### 中英文档，只有中文那份的数字被查

先查了 `docs/PHASES.md` 的豁免——`_historical` 是四份文件的白名单
（`STATUS.md` / `PROGRESS.md` / `docs/16-更新日志.md` / `docs/PHASES.md`），
按文件名硬编码。逐一看了内容，都是逐轮/逐阶段的历史叙述（`STATUS.md` 通篇
「上一轮……这一轮……」），豁免是对的，M0 行写 `gates=24` 是当时值。

转去补 `README_EN.md` 缺的五个子节（`README.md` 101 行 / EN 92 行），补完顺手
验数字，发现：

> `README_EN.md` 里写着 `187 tests`（现场 **225**）、`30 gates`（现场 **34** 个脚本）。
> 把 `187` 改成 `999`，`gate_doc_numbers` 报
> `ok: true`、`32 个事实数字全部与现场一致`。

`patterns` 里全是中文措辞——`个门禁`、`个测试`、`个状态`、`个节点`——英文的
`187 tests` 一条都匹配不到。所以英文文档的数字**从来没被校验过**，那三个过期
数字也就没人发现。

补三条英文正则：

```dart
('tests', RegExp(r'(\d+)\s+tests')),
('gateScripts', RegExp(r'(\d+)\s+gate scripts')),
('gates', RegExp(r'(\d+)\s+gate invocations')),
```

`numbersChecked` 32 → 35，同一破坏变成
`README_EN.md:65 声明 tests=999，现场为 225` exit=1。

顺带把措辞写明确：`30 gates` 这种说法在中英文里都指不清是脚本数还是调用数，
统一成 `34 gate scripts` 与 `37 gate invocations` 之后才能分别校验。

### 结果

- 命中空壳 **18 处**
- `ERRORS.md` 49 → **51 条**
- `README_EN.md` 92 → 110 行，与中文版章节结构对齐
- 37 项门禁、225 测试全绿
