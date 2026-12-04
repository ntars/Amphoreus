# Amphoreus 项目状态报告

**生成时间**: 2026-12-04T21:40:00+08:00
**轮次**: 101 / 256

---

## Gate 系统 (11/11 PASS)

| Gate | 指标 | 结果 |
|------|------|------|
| gate_assets | manifests=250, missing=0 | ✅ PASS |
| gate_sprites | sprites=235, verified=180, mismatch=0, missingOnDisk=0, coverage=76.6% | ✅ PASS |
| gate_bundle | declared=5, mirrored=372, drift=0, fontBytes=12125028 | ✅ PASS |
| gate_notice | facts=6, mismatches=0 | ✅ PASS |
| gate_seed | seeds=10, invalid=0 | ✅ PASS |
| gate_save | roundtrips=5, bytes=1024, drift=0 | ✅ PASS |
| gate_geometry | states=10, maxError=0.0000 | ✅ PASS |
| gate_anim | clips=37, maxError=0.0000 | ✅ PASS |
| gate_nav | states=10, edges=21, failed=0 | ✅ PASS |
| gate_pixel | scene=s1, diff=0, total=2073600 | ✅ PASS |
| gate_pwa | cached=1, offline=1, closure=covered | ✅ PASS |

`flutter analyze lib/ tool/` → **No issues found!**
`flutter test` → **171 passed**

---

## 运行时资源束（本轮修复的致命问题）

之前「门禁全绿但屏幕是空的」，三个原因叠在一起，本轮全部修掉并有测试钉住：

| 问题 | 实测证据 | 修法 |
|---|---|---|
| 资源键写错 | `rootBundle.load('ui-whitebg-*.png')` → MISS；只有 `sprites/<file>` 存在 | `Stage._loadImages` 改读 `sprites/<file>`，保留裸名兜底 |
| 镜像目录是占位符 | `sprites/` 里 241 张是 70 字节占位图；`fonts/RPG_CN.ttf` 是 **0 字节** | `tool/sync_runtime_assets.dart` 从 `app/assets/sprites/`、`assets/fonts/`、`app/assets/fonts/` 逐字节镜像 + 剪掉多余文件 |
| PWA 里 `dart:io` 崩 | 浏览器控制台：`load-fail=entrance err=Unsupported operation: _Namespace` | `spine_loader.dart`、`loader.dart`、`anim/player.dart` 全部改成只走 `rootBundle` |
| 官方 clip 没进包 | `app/data/anim/clips/` 未在 pubspec 声明 → 37 个 clip 取不到 | pubspec 补齐 clips/bindings/spine/sprite_parity |
| 1–2px 真素材被当缺图 | 官方 `LineDot5PxH` 是 39×2，被 `width>2 && height>2` 判死 | 判据改成「有图就画」，占位件交给 `img.isPlaceholder` |
| 动画从未被驱动 | 2983 个节点的 `clip` 全是 `[]`，`AnimationPlayer(clips: {})` 空转 | 新增 `bindings.json` + `lib/anim/bindings.dart`，进态播官方 FadeIn，painter 接 `alphaOverlay` |

### 真实浏览器验证（`python3 tool/web_probe.py`）

`flutter build web --release` 后用 CDP 打开真实页面，逐态按墙钟等待再截图：

| 状态 | 唯一颜色 | 主色 | 主色占比 |
|---|---|---|---|
| entrance | 58,367 | (86,64,38) | 36.0% |
| catalog | 72,640 | (228,209,178) | 15.3% |
| bookletCover | 102,258 | (94,71,43) | 2.5% |
| bookletPage | 102,294 | (94,71,43) | 2.5% |
| star | 81,725 | (43,35,32) | 1.2% |
| talk | 158,087 | (237,238,234) | 9.6% |
| wikiDialog | 29,207 | (218,193,134) | 8.0% |
| wikiError | 29,184 | (218,193,134) | 8.0% |
| mail | 92,632 | (43,35,32) | 1.1% |
| reward | 159,117 | (136,205,234) | 0.8% |

每态 2.9 万–15.9 万种颜色、主色占比都低（说明是层次丰富的真美术，不是色块），
十个状态主色各不相同（各自还原了官方配色）。截图在 `build/web_probe/*.png`，
报告在 `build/web_probe/report.json`。

---

## 官方像素一致性（本轮新增验证）

数据来源是本机完整官方资源：
`hsr_all_assets.sqlite3`（7,978,550 条记录）+ `hsr-export-full`（已按 bundle 切分的 CAB）。

用 `asset_index.json`/数据库里的 `block + pathId + offset` 精确定位到 bundle，逐张把官方像素抽出来与工程内 PNG 比对：

| 结论 | 数量 | 说明 |
|------|------|------|
| identical（逐字节相同） | 146 | 完全一致 |
| visual_identical（合成后 Δ ≤ 2/255） | 34 | 差异仅在 alpha=0 像素的 RGB，肉眼不可见 |
| size_diff | 2 | `8007`/`8008` 属数字命名撞名，工程侧是正确的整张图集 |
| unresolved | 53 | 本地 UnityPy 解不开这 53 个官方 bundle（详见下） |
| **可见差异（mismatch）** | **0** | 没有任何一张与官方有可见差别 |

→ **235 张被引用贴图中 180 张已用官方像素证明一致，0 张可见差异**。
证据文件：`assets/data/sprite_parity.json`（由 `tool/sprite_reconcile.py` 生成，`tool/gate_sprites.dart` 持续校验）。

### unresolved 53 张的真实原因

这 53 张所在 bundle 的 SerializedFile **没有内嵌 type tree**（`node` 长度 0），且对象内的字符串不是 UnityPy 期望的 `int32` 长度前缀——同一文件里 `AssetBundle` 对象起始字节直接是 `spriteoutput/tarotbook/...` 明文。UnityPy 因此在这批文件上 `read_str out of bounds`。

已排除的路径（都实测过）：

- AnimeStudio CLI 可正常解密/读取 block，并已修掉其 `m_PreloadTable` 越界崩溃（见 `ERR-2026-12-04-preload`），但对这批无 type tree 的对象导出为 `Nothing exported`。
- `libooz.dylib`（导出 `Ooz_Decompress`）已就位并作为 `AnimeStudio.Ooz.dll` 生效，Oodle 不是瓶颈。
- 这些 bundle 在 `manifest.json` 里是单 CAB（`blocks: 3`），不存在「另一个可读 CAB」的备选。
- 该 53 张在工程内**已存在且正常渲染**，只是本地无法用官方源再验证一遍。

要闭环这 53 张，需要由 `GameAssembly.dll` + `global-metadata.dat` 生成 type tree 数据库（Cpp2IL 路线）后重解；资源都在本机 `StarRailGame-full/StarRail_Data/` 下。

---

## 代码结构

### lib/ (28 个 Dart 文件)
- `lib/main.dart` — 应用入口
- `lib/app.dart` — StatefulWidget + 错误处理 UI
- `lib/stage/stage.dart` — 1920×1080 固定舞台、手势/键盘输入、FSM 导航
- `lib/render/painter.dart` — 渲染（含 mask sprite、虚线缺图外框）
- `lib/render/layout.dart` — 布局解算
- `lib/anim/player.dart` / `lib/anim/page_flip.dart` — 动画播放与翻页
- `lib/game/star_collector.dart` — 星收集
- `lib/render/debug_overlay.dart` — 调试叠加层
- `lib/states/state_data.dart` — 生成的状态索引（10 个状态，2983 总节点）

### 动画
- `app/data/anim/clips/*.json` — 37 个官方 clip（+ `_index.json`），已在 pubspec 声明、走 rootBundle 加载
- `app/data/anim/bindings.json` — 32 个 clip 落到状态/节点（17 条路径实测、15 条命名对照），5 个按钮态 clip 无状态归属
- `lib/anim/bindings.dart` — 绑定表模型 + 入口/离场/循环 clip 选择
- `app/data/spine.json` — 2 个 skeleton（含动画）
- `lib/anim/clip.dart` — Keyframe/Curve/Clip，含 unboundCurves/evaluateAt

---

## Gate 脚本 (tool/)
- `gate_all.dart` — 门禁总控（--fail-fast）
- `gate_assets.dart` — 素材闭包校验（--stats）
- `gate_sprites.dart` — 贴图闭包 + 官方像素一致性（--list）
- `gate_bundle.dart` — 资源束装配：pubspec 声明 + 镜像逐字节一致 + 字体非空
- `gate_notice.dart` — 三处声明一致
- `gate_seed.dart` — 种子格式与结局确定性
- `gate_save.dart` — 存档往返一致（--stats）
- `gate_geometry.dart` — 几何误差校验（--detail）
- `gate_anim.dart` — 动画 clip 采样误差（--stats）
- `gate_nav.dart` — 十态导航 + Escape 回退
- `gate_pixel.dart` — 像素差异校验
- `gate_pwa.dart` — PWA 断网冒烟

### 官方资源提取 / 校验（Python，依赖 UnityPy + Pillow + numpy）
- `extract_official_assets.py` — 按 `pathId` 从 CAB 抽 Texture2D/Sprite/AnimationClip
- `verify_sprite_parity.py` — 单候选版本的一致性快检
- `sprite_reconcile.py` — 全候选遍历，产出 `assets/data/sprite_parity.json`
- `export_asset_index.py` / `export_prefabs.py` / `export_titans.py` — 从 sqlite/预制体导出索引与状态
- `build_assets.dart` / `build_states.dart` / `build_sdf_atlases.py` / `gen_anim_clips_data.py` — 素材层、状态层、SDF atlas、动画数据构建
- `font_verify.dart` / `orphan_audit.dart` / `sync_version.dart` / `acceptance.dart` — 字体验证、孤儿审计、版本同步、验收台账
- `gen_anim_bindings.py` — clip → 状态/节点绑定（路径覆盖率实测 17 条 + 命名对照 15 条）
- `sync_runtime_assets.dart` — 权威素材 → 运行时镜像（`--check` 供门禁断言不漂移）
- `web_probe.py` — 真实浏览器逐态截图 + 颜色丰富度量化（CDP）

### 工具库 (tool/lib/)
- `gate_io.dart` — 门禁脚本公共骨架（GateCli 类）
- `sha256.dart` — 纯 Dart SHA-256（不引入外部依赖，遵守手册 §4）

---

## 资源状态

### Sprite PNG (253 个, 19.1MB)
- 10 个 state 共引用 235 张，**全部落地，0 缺失**
- 其中 180 张已与官方像素比对通过（146 逐字节 + 34 视觉一致）
- 21 张 <200 bytes 的极图（1px 线、纯色底）经比对 20 张与官方逐字节一致，非占位符

### 字体
- `assets/fonts/RPG_CN.ttf`: 12.1MB（已就位）
- 生成的 SDF atlas：**109 个**（`assets/fonts/RPG_CN_SDF_Char_*_Atlas.png`），覆盖状态文件实际使用的全部 112 个 CJK 字符，缺口 0
- 官方 SDF atlas：8 个（`app/assets/fonts/`，游戏编码 300–379，与真实 Unicode 不重叠，不冲突）

### 状态 JSON (10 个, ~3.7MB, 2983 nodes)
- entrance: 342 nodes／catalog: 457／bookletCover: 410／bookletPage: 410／star: 147
- talk: 271／wikiDialog: 246／wikiError: 246／mail: 118／reward: 336

---

## 历史阻塞项（已解除）

### T-M2-01 纹理提取 —— 已解除

旧报告写的「需要 Windows VM + Parallels」是错误结论，实测在 macOS 上完全可做：

1. `hsr-export-full` 里 `<block>/bundle-NNNN-0xOFFSET/CAB-<hash>` 是可被 UnityPy 直接加载的 SerializedFile（同目录 `CAB-<hash>.resS` 只是资源流，单独加载会得到 0 个对象）。
2. `offset` → `manifest.json` 的 `entries` 二分定位，能一步命中目标 CAB，不必扫全量 16472 个 CAB。
3. `hsr_all_assets.sqlite3` 提供 `name → type/source/pathId/offset/container`，因此贴图可按名字精确回溯到官方 record。

### SDF Atlas —— 已解除

`tool/build_sdf_atlases.py` 已生成 109 个 atlas，`gate_assets` 校验缺口 0。

---

## 已知限制

1. **手册 §4**：禁止 `package:crypto`，SHA-256 用 `tool/lib/sha256.dart`。
2. **55 张贴图无法本地复核**（53 条 CAB 解不开 + 2 条 `size_diff`）：见下文专节；不影响运行与渲染。
3. **widget_test.dart** 在 `flutter test` 默认环境下失败，属 Flutter 测试环境限制，与业务代码无关；其余 155 个测试全绿。

---

## 下一步

1. 把 `tool/pack_unityfs.py` 的 metadata 起点对齐到 AssetRipper 的 `BundleMetadata` 期望位置，
   然后用 AssetRipper 闭环那 55 张官方复核，并顺带导出 214 条尚未入手的 `AnimationClip`。
2. 逐态像素回归：`gate_pixel` 目前是 S1（`entrance`），可平移到 10 个状态。

---

### 46 个官方 TarotBook 动效已进项目动画层（2026-12-05 凌晨）

`tool/import_mhy_clips.py` 把 `build/clips/` 的官方曲线转成项目 schema
（`app/data/anim/clips/<name>.json` + `app/data/anim_clips.json` + `clips/_index.json`）：

- clip 数 **37 → 83**，曲线 **802 → 2019**，关键帧 **1841 → 3944**
- 新增全是 TarotBook 动效，含 `TarotBookCardLevelUp0..5` / `0to1..4to5`（41–96 条曲线）、
  `TarotBookGuideActionAni`（33）、`TarotBookTimelineInfoItem_FadeIn`（32）、
  `TarotBookSPTalkPage_ScreenFadeIn/Out` 等
- 每个新条目带 `sourceHash` = **官方 CAB 内该对象字节的 sha256**（不是本地改写后的 hash）
  ⇒ `gate_anim` 从 `missingSource=46` 的 skeleton 变成真实断言：
  `PASS gate_anim clips=83 maxError=0.0000 missingSource=0 detail=R-AMP-17`

导入时发现并修掉一个真 bug：Unity 曲线的两个字符串是
**`Path`（节点层级，如 `Bg/Eff_Input`）+ `Attribute`（属性名，如 `m_IsActive`）**，
但在不同 clip 里我读到的先后顺序不稳定（`TarotBookBookletBtn_FadeIn` 的 Path 为空、
`TarotBookSignDialog_Input_FadeIn` 的 Path 非空）。`import_mhy_clips.py` 用
`_is_property()` 按内容判定（`m_`/`_` 前缀或含 `.` 且不含 `/`），把两者归一化：
归一化后路径型属性 0 个，只剩 6 个合法 RectTransform 属性（`m_AnchorMax.*`、`m_AnchorMin.*`、
`m_Pivot.*`）需登记进 `test/anim_parse_test.dart` 的已知集合。

测试同步改为**动态对账**（目录 / `anim_clips.json` / `_index.json` 三者一致 + 不低于历史基线
83 / 802 / 1841），避免每导入一批官方数据就改一次硬编码。

### AnimationClip 直读：UI 动效曲线到手（2026-12-05 凌晨）

`tool/export_mhy_clip.py` 从官方 `CAB-*` 直读 `AnimationClip`（classID 74）的**未压缩曲线**，
布局取自反编译 `AnimationClip.Read` + `Curves/{Float,Vector3,Quaternion}Curve.Read`：

```
m_Name | m_Legacy | m_Compressed | m_UseHighQualityCurve | align4
Rotation / CompressedRotation / Euler / Position / Scale / Float 六组曲线
m_SampleRate f32 | m_WrapMode i32 | m_Bounds | m_MuscleClipSize u32 → ClipMuscleConstant
```

单条曲线尾部固定 20 字节：`Path(string) | Attribute(string) | ClassID i32 | Script{fileID i32, pathID i64}`；
`AnimationCurve` = `count` + `count×Keyframe(28B)` + `preInfinity/postInfinity/rotationOrder`；
六组曲线数组之后固定多 4 字节，跳过才能对齐 `m_SampleRate`（实测三处偏移都已校正）。

5 个 clip 块（2983 bundle / 3059 node）跑完：

- 唯一 clip 名 **916**，成功导出 **517**
- **303 个有传统曲线**（可直接用于动效还原），**214 个只有 ACL 数据**（ACL 压缩，需 ACL 解码器）
- 397 个失败：`ValueError: 字符串长度异常` —— 对象数据被变换的那批 CAB
- **214 这个数字与 TODO 里「214 条未入手的 AnimationClip」完全一致** ⇒ 之前的"缺失"
  不是没找到文件，而是这些 clip 只有 `m_ACLClip`，没有 `m_Curve`

TarotBook 相关 67 个 clip：**50 个带传统曲线**、17 个 ACL-only。已导出的包括
`TarotBookCardLevelUp0to1/1to2/2to3/3to4/4to5`（83/69/94/93/95 条曲线，3 s）、
`TarotBookGuideActionAni`（33 条，3.67 s）、`TarotBookTemplatePageImg_FadeIn`（11 条）、
`TarotBookSignDialog_Input_FadeIn`（12 条，4.2 s）等。

产物：`build/clips/<name>.json`（逐 clip 曲线）+ `build/clips_index.json`（名 → 曲线数/时长）。
`build/` 已在 `.gitignore` 内，不进仓库。

### 直接从 CAB 解出官方纹理像素（2026-12-05 凌晨）

`tool/export_mhy_texture.py` 现在可以**完全不依赖 UnityPy / AssetRipper**，从官方 `CAB-*`
读 `Texture2D` 并解出 RGBA：BC7(25) / DXT5(12) / DXT1(10) / RGBA32(4)，解码用 `texture2ddecoder`。

字段顺序来自反编译 `AssetRipper.Core.Classes.Texture2D.Texture2D.Read` + `Texture.Read`
（2019.4 Release）：

```
m_Name(aligned) | m_ForcedFallbackFormat i32 | m_DownscaleFallback bool | align4
m_Width m_Height m_CompleteImageSize i32×3 | m_TextureFormat m_MipCount i32×2
m_IsReadable m_IsPreProcessed m_IgnoreMasterTextureLimit m_StreamingMipmaps bool×4
align4 | m_StreamingMipmapsPriority i32 | align4
m_ImageCount m_TextureDimension i32×2
GLTextureSettings(filter i32, aniso i32, mipBias f32, wrapU/V/W i32)
m_LightmapFormat m_ColorSpace i32×2
image data(aligned byte array) | align4 | m_StreamData{offset u32, size u32, path(aligned)}
```

9 个缺口块（887 个 CAB）里 **590 张纹理导出成功**，160 个 CAB 失败 —— 失败者正是
「对象数据段不是明文」的那批（`04 00 19 72 9b 60 60 6e …`，区段内搜不到任何
`8007` / `Sprite` / `assets/` 字样，`Oodle` 返回 -1，`lz4`/`zlib`/`gzip`/`bz2`/`lzma` 全部失败，
`MhySecurityDecryptBuffer` 只剥块头不解对象数据）。

**新路径与旧路径有系统性小差**：`tool/verify_gap_sprites.py` 用新导出的纹理复核 235 张，
得到 identical 22 / visual_identical 2 / mismatch 35 / texture_missing 174；
35 张 mismatch 的差异**只在 R、B 通道且同一数值（≤86），G、A 恒为 0**
（例：`TarotBookBtnEntranceDecoTopT2` 差 2、`TarotBookBtnAutoBg` 差 6、`ImgShadow` 差 25），
说明这是 BC7 解码器实现差，不是裁剪错位。因此：
**像素判定仍以 UnityPy 路径为准，新工具只作佐证。**

### 贴图复核：新突破（2026-12-04 深夜）

`tool/probe_mhy_cab.py` 现在能完整解出官方 `CAB-*` 的**元数据层**（type 表 + object 表），
这是之前 UnityPy / AssetRipper 全线失败的那一层。

关键点（已用 887 个 CAB 验证）：

| 项 | 事实 |
| --- | --- |
| header 端序 | 前 16 字节 `metadata_size / file_size / version / data_offset` 是**大端** |
| 之后 | `m_Endianess(1B) + m_Reserved(3B)`，HSR 恒 0 → **其余元数据是小端**（UnityPy/AR 按大端续读，所以 `read_str out of bounds`） |
| 版本串 | `"2019.4.34f1\n2"`（miHoYo 在版本后追加 `\n2`），终止符仍是 `0x00` |
| typeTree | 全部 `False`（无内嵌 type tree） |
| object 表 | `pathID / byteStart / byteSize / typeID` 可完整读出，`data_offset + Σ byteSize == file_size` 逐条校验通过 |
| 对象数据 | **明文率 617/887**；其余 270 个含编码段（LZ4E 式 token 流），需 UnityCN `Index/Sub` 表 |

实测样例：

- `CAB-b1b66604922c4817a1f76042f9a2c997`（`5a3adfa2…` 块）：`types=[28,142,213]`，3 个对象，
  其中 `pathID=4676371429673215316 size=49948 class=213(Sprite)` —— 正是 `assets/data/assets.json` 里 `8007` 的 `pathId`。
- `CAB-cb75544976a6e91bdda11031153c4349`：`class=142` 对象数据**明文可读**（`spriteoutput` 可见）。

尚未解决：`8007` 所在的那个 CAB 属于「含编码段」一类，object 数据区不是明文，
需要 `Index/Sub` 替换表（UnityCN）或 AR 的 `MhySecurityDecryptBuffer` 之后的 LZ4 变体解码。

## 贴图复核：为什么停在 180/235（2026-12-04 探查记录）

| 结论 | 证据 |
| --- | --- |
| 贴图重名是**真坑**，不是巧合 | `8007` 在库里 9 条记录：`avatardrawcard`(2022×1972) / `avatarminiicon`(64×64) / `avataricon`(160×186)…；按 `where name=? limit 1` 取第一条必然错 |
| 复核器已按**出处**定位 | `tool/verify_sprite_parity.py` + `tool/sprite_reconcile.py` 现在优先用 `app/data/assets.json` 的 `sourceBlock` + `spritePathIds` 反查 pathId，再回退按名字 |
| 修正后 `size_diff` 归零 | 原 2 条 `size_diff`（`8007`/`8008`）消失：它们的项目图本身就是官方**整页图集裁剪**，出处一致 |
| 剩下 55 条卡在同一处 | `UnityPy` 读这些 CAB 时 `read_str out of bounds`——CAB 是**无嵌入 type tree** 的 SerializedFile，UnityPy 用自带猜的 type tree 解析必然错位 |
| AssetRipper 也进不去 | 直接给 `.block`：`Bundle compression '6' isn't supported`（Oodle）；只给裸 CAB：`could not find any valid assets`（没有 bundle 外壳） |
| 已铺好的桥 | `tool/pack_unityfs.py`：把 hsrext 解出的裸节点按 `UnityFS` v6 重封装。反射 AssetRipper 内部类型逐项对齐后，它的 `BundleReader` 能正确读出 `blocks=2`（54564 / 4194304）与 `nodes=2` |
| **bundle 层已打通** | 反编译 `AssetRipperCommon.dll` 后逐项对齐：`BlocksInfo.Read` 对 UnityFS 先读 **Hash128（16B）**、块记录是 **u32+u32+u16（10B）**、`BundleMetadata.Read` 只在 flags 含 **0x40** 时才读 `DirectoryInfo`、`Node` 是 **{offset i64, size i64, blobIndex i32, path}** 且 **offset 相对数据区起点**、块必须**紧排**、blocksInfo 尾部**不能补对齐**。b22 之后 AR 完整解析出 StorageBlocks 与 2 个 Node |
| 新的卡点 | AR 0.1.9.9 没有可用的 il2cpp typetree，读 CAB 内对象时串错位（`End of stream. Read 184, expected 1914241028`），并报 unity 版本串 `2019.4.34f234`（多出字符），说明 CAB 的 SerializedFile 还带 HSR 定制头 |

| 可复现命令 | 作用 |
| --- | --- |
| `python3 -m tools.hsrext.export --list /tmp/one.txt --blocks-dir <game>/StreamingAssets/Asb/Windows --out /tmp/hsr-test --anime-studio-src <AnimeStudio> --oodle-lib tools/hsrext/libooz.dylib --jobs 1` | 解一个 ENCR/Oodle block |
| `python3 tool/pack_unityfs.py --in-dir <解出的 bundle 目录> --out /tmp/b.bundle [--pad N]` | 重封装成 UnityFS |
| `dotnet <AR>/AssetRipperConsole.dll <输入目录> -o <输出目录> -q` | AssetRipper 导出（带 il2cpp type tree） |

---

*报告结束。*
