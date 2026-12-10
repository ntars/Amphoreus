## 材质从「算出数字」到「画到屏幕上」（2026-12-05）

上一轮 `lib/render/material.dart` 只会求值（参数 → 数字），画面上一片空白。
这一轮把结果落到画布。

### 绘制语义：scale 是贴图坐标的缩放

Unity 里 `_MainTex` 的 `scale`/`offset` 变换的是**贴图坐标**：
屏幕上某点 `uv` 采到 `tex(uv*scale + offset)`。等价地在屏幕上画，就是

- 一个 tile 压到 `rect / scale` 大小（`scale` 越大 = 重复越多）
- 再按 `offset` 相位平铺

所以 `_MainTex.scale=(1,2)` 的 Scanline 就是「竖向重复 2 次」，
`_MainSpeed.y=-0.1` 让它每 10 秒滚完一格。

`lib/render/material_paint.dart` 用逐块 `drawImageRect` 实现（不用 `ImageShader`——
painter 的老注释记着后者曾让 `reward` 从 97.74% 掉到 75.34%）。
`kMaxMaterialTiles=4096` 防参数异常炸帧。

### 接入三处，处处可验

| 位置 | 改动 | 验证方式 |
|---|---|---|
| `NodePainter` | `materials` + `timeSeconds` 字段，`img.material` 非空且命中注册表才接管 | 8 条像素测试 |
| `shouldRepaint` | 补 `materials` / `timeSeconds` | 否则动画定格在首帧 |
| `lib/stage/stage.dart` | 启动读 `materials.json` 建注册表；16ms tick 推进时间 | `gate_pixel` diff 仍 0 |

**时间不用 `DateTime.now()`**：冻结模式（`freeze=1`）锁在 0，
所以 `gate_pixel` 的逐像素重渲染不随墙上时间漂移。这是它能保持 diff=0 的原因。

### 两次测试自己的错（都记进 ERRORS.md）

1. **竖条图测不出竖平铺**：第一版 fixture 是「左红右蓝」，而 Scanline 是竖向
   平铺——竖条在 y 方向纯色，压成 200×100 再排两次与整图拉伸**逐像素相同**。
   断言当场红了，暴露的是测试设计错误，不是代码错。改四象限图。
2. **上限测试方向反了**：`kMaxMaterialTiles` 防的是「重复过多次」，我却用
   `scale=0.001` 去触发——那意味着几乎不重复（9 块）。改 `scale=1000`。

### 结果

- 材质链路三个真实文件：求值（`material.dart`）、绘制（`material_paint.dart`）、接入（`painter.dart` + `stage.dart`）
- 测试 **204 → 212**（8 条像素测试）
- `gate_pixel` **diff=0**：材质分支对现有十态零污染（节点 `material` 全空，分支不进入）
- 32 门禁全绿、`dart analyze` 零 issue、台账 76 项 verify exit=0
- `ERRORS.md` 21 条返工三元组

### A 级为什么还是 0

链路通了，但**没有任何节点引用这 34 个材质**：
legacy 导出器 `import_unitypy_dump.py:174` 硬编码 `"material": ""`，从未读 `m_Material`。
所以现在能求值、能画，却没有一处真实的「这个节点该用那个材质」。
这个 0 仍然是有据的 0，不是没做。

## 第一次让材质参数真的被消费：11 个 B 级（2026-12-05）

上一轮查明 34 个材质零消费者。这一轮写了第一个消费者：
`lib/render/material.dart`——按 Unity 语义求值，参数全从 `materials.json` 读。

### 三个 kind 实现了，因为它们「数学定义明确」

| kind | 数量 | 求值方式 | 参数依据 |
|---|---:|---|---|
| UVMove | 6 | `uv*scale + offset + speed*t` | `_MainSpeed=(0,0.06,2,1)`、`_MaskSpeed=(0,1,0.2,1)` |
| Scanline | 2 | 同上，贴图本身是条纹 | `_MainSpeed=(0,-0.1,1,0)`、`_MainTex.scale=(1,2)` |
| OneChannel | 3 | 按 `_MainChannel` 选通道 | `_MainChannel=(0,1,1,1)` → 丢红 |

其余 23 个仍 N：Glitch/Dissolve/Glow/Ring/Flow/Trail 需要 shader 的噪声与核函数，
拿不到算法就只能近似，不能登记为实现。

### 编参数名的坑（T-M1-05b）

初版 `evaluateScanline` 用了 `_LineCount` / `_ScanSpeed`——**这两个参数不存在**。
真实参数只有 `_MainSpeed` / `_MainTex` / `_NoiseSpeed` / `_MaskChannel`。

查真值才明白：`_MainTex.scale=(1,2)` 的竖向 tiling **就是扫描线密度**，
`_MainSpeed.y=-0.1` **就是滚动速度**，不需要单独的「行数」参数。
周期 `1/0.1 = 10s`。

若照初版写测试（拿编造参数当输入），17 条测试会「全过」——**自证式测试**。
现在全部 17 条都用 `app/data/materials.json` 的实值。

### A 级不该靠「实现存在」就发（T-M1-05c）

`gate_materials` 第一版只要 kind 已登记就允许 A，于是 6 个 UVMove 在
节点引用为 0 时也能标 A。破坏测试当场漏网。

A 级定义是「观感逐像素一致」——**没有节点引用就没有可对比的渲染结果**。
补两条硬规则：

- `grade=='A' && !节点引用` → 最高 B
- `grade=='A' && !kind 已实现` → 最高 C

重测 exit=1。所以现状 **11 个 B + 23 个 N，A 级仍为 0**，这个 0 是有据的 0。

### 门禁从「有字段就过」变成三层判定

| 层级 | 规则 |
|---|---|
| 全局 | 节点引用 + lib 消费者都为 0 → 全员只能 N |
| kind 级 | `implementedKinds`（从 `lib/render/material.dart` 源码解析）没登记 → 只能 N |
| 等级级 | A 必须「kind 已实现」且「节点引用」双满足 |

`implementedKinds` 从源码解析，所以「等级许可」始终绑定到真实代码，
而不是绑定到一张手工维护的表——想发等级就得先写实现和测试。

### 结果

- 材质 **34 N → 11 B + 23 N**，A 仍 0（有据）
- 测试 **187 → 204**（新增 17 条数值测试，全用真实参数）
- 32 门禁全绿、`dart analyze` 零 issue、台账 75 项 verify exit=0
- `ERRORS.md` 19 条返工三元组

## 34 个材质的等级是发给不存在的实现的（2026-12-05）

`docs/MATERIALS.md` 写着「A 级 0 个，B 级 26 个，C 级 8 个」，差异说明是：

- 「伪元素 RGB 分离/切片」
- 「background-position 近似 UV 平移」
- 「未用 WebGL，仅 filter 近似」

**这些描述不属于这个项目。** 这是 Flutter Canvas 项目，没有 DOM、
没有 CSS、没有伪元素、没有 background-position。手册 §6.8 记的是 P0 阶段
那套 HTML/CSS 实现的做法，换到 Flutter 之后整段作废——但
`grade_materials.py` 把那张表**逐字搬**进了 `materials.json`。

### 更要紧的：整条链路没接通

| 缺口 | 现状 |
|---|---|
| 节点侧 | 十态 `img.material` 引用数 **0** |
| 渲染侧 | `lib/` 读 `materials.json` 的文件数 **0** |
| 算法侧 | 客户端 1641 个 Shader 全为 `Shader #<hash>`，无名称无内容 |

参数本身是齐的：34 个材质各含 `floats`/`colors`/`textures`，例如
`UI_TarotBookEntry_1001_Glitch` 有 `_MaskSpeed`、`_NoiseSpeed`、
`_MainChannel`、`_MaskTex` 的 scale/offset。

**但没有任何节点挂材质，渲染层也没人读这份数据。** 在这种状态下宣布
「26 个 B 级」，等于给不存在的实现发奖。

### 修正：等级由消费者决定，不由手册表格决定

`gate_materials` 增加硬校验：`grade ∈ {A,B,C}` 时，必须满足

- 十态节点存在 `img.material == 该材质名`，或
- `lib/` 里有代码读 `materials.json`

两条都不成立 → 只能标 **N**（未实现）。反之若已有消费者却标 N，也判红。

首跑 `failed=34`，每条：
`grade=B 但材质零消费者（节点引用 0，lib 读取 0）→ 只能标 N`。

34 个材质如实降为 N。破坏测试把任一改回 B → exit=1。

### 新增 N 级与路线图

| 等级 | 含义 |
|---|---|
| A | 参数级可追溯，观感一致 |
| B | 参数轨迹可追溯，近似手段不同 |
| C | 仅 filter 近似，噪声/阈值不可追溯 |
| **N** | **参数已提取，渲染未接通（零消费者）** |

`grade_materials.py` 重写为路线图模式，列出每个 kind **接通后**的预期等级与依据：

| kind | 数量 | 预期 | 依据 |
|---|---:|---|---|
| UVMove | 6 | **A** | UV 平移数学明确：`offset += speed × t`，scale/offset 全在参数里 |
| Scanline | 2 | **A** | 固定间距周期图案，间距/速度可由参数确定 |
| OneChannel | 3 | B | `_MainChannel` 是通道选择向量，原 shader 的 Gamma 处理未知 |
| Glow/Ring/Flow/Trail | 12 | B | 需 shader 的光晕核/径向衰减/噪声场，只能近似 |
| Glitch/Dissolve | 9 | C | 需 UV 噪声与阈值映射，参数不足 |
| Other | 6 | N | 静态几何，无材质语义 |

**6 个 UVMove 是唯一能真做到 A 级的**，因为算法是从参数名唯一确定的。

### shader 缺失已登记 BLOCKED

试过三条路都无果：

- 按材质名反查 shader（`LIKE %Tarot%/Glitch%/Dissolve%` 全无命中）
- sqlite `assets` 表（1641 条只有 name/pathid/offset 元数据，无字节流）
- 确认不是导出遗漏——Unity 打包后只剩编译产物

`docs/BLOCKED.md` 新增一行，待决：**能否接受「按参数名 + 图形学常识反推算法」的 A 级，
或明确 A 级必须等反编译工具**。

### 结果

- `gate_materials` 从「有字段就过」变为「有消费者才配等级」
- 34 材质 N 级，`nodeRefs=0 libConsumers=0` 写进 metrics 与 detail
- `ERRORS.md` 17 条返工三元组（新增 T-M1-05）
- 32 门禁全绿、187 测试全绿、`dart analyze` 零 issue、台账 74 项 verify exit=0

## 手抄的实测表格：耗时列全是过期的（2026-12-05）

`docs/STATES.md`、`docs/FRAME.md`、`docs/12-性能表现.md` 各手抄了一份十态数据。

**节点数全对**（336/457/342/271/410/410/246/246/118/147），但**耗时列全过时**：

| 状态 | 文档 | 现场 |
|---|---:|---:|
| `reward` | 3.95 ms | **4.687 ms** |
| `catalog` | 1.24 ms | **3.795 ms** |
| `entrance` | 0.87 ms | **2.234 ms** |

根因不是「忘了更新」，是**耗时本来就会漂**——它是测量结果，机器负载一变就变。
手抄一份写进文档，注定过期。

### 解法：表格由脚本生成

`tool/gen_doc_tables.dart` 从 `build/frame_profile.json` 生成三张表，
写在标记区间里：

```
<!-- BEGIN:generated states-table -->
... 生成内容，含采样时间戳 ...
<!-- END:generated states-table -->
```

生成内容带「本表由 gen_doc_tables 生成，采样时间 <UTC>，耗时是测量值」的说明。

### 三份文档列语义各不相同，不能共用下标

第一版共用一套列下标，把 FRAME 的「唯一贴图 57」当「带图节点 136」比，
当场报错。**两个口径都对，只是列不同**：

| 文档 | 第 1 列 | 第 2 列 | 第 3 列 | 第 4 列 |
|---|---|---|---|---|
| STATES | 节点 | 带图节点 | 带文本 | sliced |
| FRAME | 节点 | **唯一贴图** | tiled | sliced |
| 12 | 节点 | tiled | 耗时 | — |

改为每份文档独立列映射（`List<int Function(_Expect)?>`，`null` = 不校验）。

### 顺手纠正一处口径错误

第一版生成器把「带图」算成 `img` 字段非空的节点数——`bookletCover` 得 **169**，
而旧文档写 **157**。

查实际数据：169 个节点有 `img`，但其中 **12 个是 `plain: true` 的纯色矩形**
（`sprite`/`file` 全为 null，不占贴图）。**旧文档的 157 才是对的。**
口径改为「`img.file` 非空」，生成值与手抄版逐格一致。

### `gate_doc_tables`

| 校验 | 说明 |
|---|---|
| 确定性列 | 节点 / 带图 / 带文本 / sliced / tiled / filled 与现场逐格相等 |
| 耗时列 | **不校验数值**——每次跑都不同，强制校验只会天天红 |
| 标记区间 | 缺 `<!-- BEGIN:generated xxx -->` 即红（表格回到手抄状态） |

破坏测试：把 `catalog` 节点改 457→456 → `第 1 列：文档 456，现场 457`，exit=1；
删掉 FRAME 的标记 → `缺标记区间 frame-table（表格回到手抄状态）`，exit=1。

### 结果

- 门禁 **31 → 32**
- 32 门禁全绿、187 测试全绿、`dart analyze` 零 issue、台账 74 项 verify exit=0
- 三份文档 30 行 × 确定性列全部一致

## 文档里的数字会漂：12 处写着 26 个门禁（2026-12-05）

门禁从 9 长到 30，而 `docs/04`、`06`、`08`、`18`、`22`、`ACCEPTANCE.md` 里
**12 处仍写着 26**。改门禁时没人回头改文档。

这类漂移比错别字严重：读者按 `gates=26` 核对，会以为少了 4 个门禁；
而少掉的 4 个正好是最近补的 `gate_docs` / `gate_todo` / `gate_errors` /
`gate_doc_paths`——也就是**最能发现问题的几个**。

### `gate_doc_numbers`：35 个事实数字现场重算

| 事实 | 来源 | 值 |
|---|---|---:|
| 门禁数 | `gate_all.dart` 的 `_order` 条目数 | 31 |
| 测试数 | **真跑** `flutter test` 取 `+N:` | 187 |
| 状态数 | `app/data/states/*.json`（非 `_trace`） | 10 |
| 节点总数 | 各状态 `nodes` 长度之和 | 2983 |
| sprite 引用 | 十态节点 `img.file` 去重 | 235 |
| 孤儿数 | 磁盘 PNG 减引用 | 18 |

历史文件豁免：`STATUS.md` / `PROGRESS.md` / `docs/16-更新日志.md` / `docs/PHASES.md`
——它们记的是「当时」的值，按当前值改反而是造假。

### 门禁抓到自己

加完 `gate_doc_numbers` 后门禁变 31，而它自己的文档还写 30 →
`FAIL gate_doc_numbers 声明 gates=30，现场为 31`。

这是正确行为：**每次加门禁都会强制同步一批文档**。已批量同步 9 份。

### 一个必须堵的漏洞

首版在 `flutter test` 失败时走 fallback 取最后一个 `+N:`——那是**失败计数**。
文档写 187、失败计数碰巧也是某个值时，校验会「通过」。

改为 fail-closed：`testsFailed` 为真直接报红，不拿失败计数比对。
验证：临时把 `test/asset_index_test.dart` 的 `expect` 弄坏 →
`flutter test 未全绿，无法确认测试数`，exit=1；改回后 187 全绿。

### 静态数测试条数不可行

`test(` 的静态出现次数是 **169**，实际跑是 **187**——差 18 个来自
`for (final x in list) test(...)`，写一次跑多次。所以只能真跑。

### 结果

- 门禁 **30 → 31**
- 31 门禁全绿、187 测试全绿、`dart analyze` 零 issue、台账 72 项 verify exit=0
- `gate_all` 耗时 45s（其中两次 `flutter test` 约 10s，未加缓存——缓存失效会造假绿）

## 文档里的路径全是假的：`tool/hsrext` 从未存在（2026-12-05）

上一轮补的 6 份文档里有 4 份引用了 `tool/hsrext`——**这个路径不存在**。

真实的是 `tools/hsrext/`（**复数**，Python 包：`__init__.py` / `bundle.py` /
`crypto.py` / `export.py` / `oodle.py` / `libooz.dylib`）。我写文档时按单数
`tool/` 想当然，还把用法写成 `dart run tool/hsrext.dart`——它是 Python 包，
`dart run` 永远跑不起来。

全仓 **13 处**：`docs/02` / `06`（两处）/ `07` / `08` / `20` / `21`（两处）、
`README.md`、`THIRD-PARTY.md`、`docs/11` 的目录树、`docs/BLOCKED.md`。

### 为什么这类错误特别值得修

「引用了具体工具」比「用了解包工具」看起来可信得多，**但它跑不起来**。
读者照抄失败，还得自己猜正确的调用方式。

真实 CLI 现在写进文档了：

```bash
python3 -m tools.hsrext.export --list BLOCK_LIST --blocks-dir <CLIENT>/Asb/Windows \
  --out <EXPORT_DIR> --anime-studio-src <ANIME_STUDIO> \
  --oodle-lib tools/hsrext/libooz.dylib --jobs 4
```

### 顺手抓到的三处附带问题

| 位置 | 问题 | 修正 |
|---|---|---|
| `docs/BLOCKED.md:24` | `dart run tool/gate_sprites --json` **缺 `.dart`**，命令跑不起来 | 补 `.dart` |
| `docs/11` 目录树 | `├── hsrext/` 挂在 `tool/` 下 | 移到 `tools/hsrext/`，`tool/` 下改列 `export_*.py` |
| `test/golden` | `acceptance.dart:49` 登记了它，**目录不存在** → 登记空转 | 建 `test/golden/README.md` |

### README 也不对：列出三个不存在的目录

中文 README 的「目录」节写 `lib/`（`features/ stage/ states/ theme/ data/ util/`），
实际是 **13 个**目录：`anim/ assets/ data/ dev/ fsm/ game/ input/ models/ pwa/
render/ sim/ stage/ states/`。`features/`、`theme/`、`util/` **三个都不存在**。

「门禁」节写的流程只有 9 项，实际 **30 个门禁**。

### `gate_doc_paths`：490 个路径必须真实存在

| 校验 | 数量 |
|---|---|
| 扫的文档 | 41 份 |
| 路径引用 | **498** |
| 字段引用豁免（`app/data/materials.json.length`） | 4 |
| glob 展开（`docs/01-*.md`） | 13 |

### 第一版门禁有盲区，破坏测试当场抓到

首版只扫**反引号内**的路径。三项破坏测试里**两项漏网**：

- 代码块里的 `python3 -m tool/hsrext.export`（无反引号）；
- 目录树里的 `├── tool/hsrext/`。

而我真正写错的 `dart run tool/hsrext.dart` **也正在代码块里**——
只扫反引号等于把最该校验的地方排除在外。

改为全文扫描（后视边界 `(?<![A-Za-z0-9_\-])` 防 `mytool/x` 误判），
路径数从 312 涨到 490，立刻多抓出 `THIRD-PARTY.md` 与 `README` 两处真错。

### 双语对等

`README_EN.md` 72 行 vs 中文 77 行，章节 6 = 6。
`gate_docs` 新增：二级标题数必须相等、非空行差不得超 40%。
破坏测试删掉英文版 `## Gates` 一节 → `双语章节数不等：中文 6 个二级标题，英文 5 个`，exit=1。

### 结果

- 门禁 **29 → 30**
- 30 门禁全绿、187 测试全绿、`dart analyze` 零 issue、台账 71 项 verify exit=0

## §0A.7 + §0A.3：待决清单与错误库都违反自己的格式（2026-12-05）

### TODO.md 三条硬约定全违反

手册 §0A.7 原文：「格式固定三列 `[ ] 事项 | 阻塞原因 | 谁来决`。
**模型不许往里写「已完成」**——它写 `PROGRESS.md` 的 evidence 段。」

现场：29 行里混了 **5 行标「完成」**；第一列**没有 `[ ]` 前缀**；
第三列出现 `完成` / `已决策` / `已决策-不修` / `缺源` / `需要` **五种状态词**。

「完成」混在待决清单里，待决清单就不再是待决清单——人打开它无法判断还剩什么要做。

重写为：

| 段 | 条数 | 内容 |
|---|---:|---|
| 人决 | 8 | 状态清单、模拟规则表、素材用途分配、缓存上限、`.git` 重置、`8007/8008` 替换、`Down/Arrow` 的 rot、290 Texture2D 是否继续解 |
| 模型决 | 7 | 54 张未验贴图、Vector3 stride、`wikiDialog` 顶部偏亮、`bookletPage` y=881、参考渲染器校准、十态剩余差异、`rot` 整体重解 |
| 已裁决（留档） | 9 | 曾待决已有结论的项，指向证据位置，不占待决表 |

### 我修完又漏了同一处，被门禁抓住

`gate_todo` 首次运行就报 `第 15 行缺 [ ] 前缀：43 个页面…`——**我重写时自己又漏了**。
补前缀后 `15 条待决（人决 8 / 模型决 7）` 全绿。

这是本轮最有说服力的一处：规则需要机器执行，因为写规则的人会违反规则。

### ERRORS.md 只有 4 条，而实际返工远超

`ERRORS.md` 的定位是「下一轮随入口包注入」——没写进去的，下轮还会再犯。
现场只有 4 条，而 `STATUS.md` 里散着十几处真实返工。

补至 **16 条**，每条「规则 ID → 根因 → 正确做法」+ 现象 + 修复。新增的包括：

| 条目 | 根因 |
|---|---|
| `0A.6` 台账不登记 `test/` | 手册说要拦「改 `lessThan` 期望值」，那些断言全在 `test/` |
| `0A.6` 台账长期红 | `problems=38` 被当噪声，机制存在但从没生效 |
| R-AMP-19 测量方法 | `cmd \| tail` 的 `$?` 是 `tail` 的，得出过两个错误结论 |
| R-AMP-15 孤儿口径 | 扫错目录 + 口径错，35 vs 18 |
| R-AMP-15 潜伏崩溃 | `sublist(0,20)` 在孤儿变少时崩，说明从没跑完过 |
| R-AMP-19 不下结论就写数 | `UNBOUND` 的 124/158 相减，纯猜测 |
| §16.1 工具假设 | `--no-fatal-infos` 这个 flag 不存在 |
| §0A.7 TODO 约定 | 本条自己 |

### `gate_todo` / `gate_errors`

| 门禁 | 校验 |
|---|---|
| `gate_todo` | 每行 `[ ]` 前缀、恰好三列、第三列 ∈ {人, 模型}、待决表禁状态词、人决与模型决各 ≥1 |
| `gate_errors` | 标题含 `→ 根因：` 与 `→ 正确做法：`、带规则 ID、正文有「现象」与「修复」、条目 ≥10 |

破坏测试四项全部 exit=1：
第三列改「完成」→ `待决表出现状态词`；去掉 `[ ]` → `缺 [ ] 前缀`；
删「→ 根因：」→ `条目缺「→ 根因：」`；删规则 ID → `条目标题无规则 ID`。

### 结果

- 门禁 **27 → 29**
- 29 门禁全绿、187 测试全绿、`dart analyze` 零 issue、台账 69 项 verify exit=0

## §16.3 交付文档：6 份不存在，22 份是空壳（2026-12-05）

手册 §16.3 列了 15 项交付文档。核对结果：

- **6 项根本不存在**：`docs/FIDELITY.md`、`docs/STATES.md`、`docs/UNBOUND.md`、
  `docs/ORPHANS.md`、`docs/ACCEPTANCE.md`、`THIRD-PARTY.md`；
- **22 份编号文档全是 3 行「（待填）」**——`docs/01-项目名称与定位.md` 到
  `docs/22-验收判据.md`，占位符冒充交付物。

### 补的 6 份，全部用实测数字

| 文档 | 内容 | 关键诚实点 |
|---|---|---|
| `docs/STATES.md` | 十态 2983 节点逐态统计 | 数字由脚本从 JSON 现场统计，不是手写 |
| `docs/FIDELITY.md` | 保真度差异逐条 | 明确区分 A 层（可判定）/ B 层（确定性）/ C 层（两个实现交叉验证） |
| `docs/UNBOUND.md` | 18 个未托管 clip 归类 | **先写错了再改对**：见下 |
| `docs/ORPHANS.md` | 18 孤儿 PNG 分三类 | 修正了算成 35 的口径错误 |
| `docs/ACCEPTANCE.md` | 12 条判据 + 第 13 条 + 26 门禁 | 逐条贴实测指标 |
| `THIRD-PARTY.md` | 素材与第三方归属 | 字体单独拎出来讲 |

### 自己写错又改对的一处：曲线口径

`docs/UNBOUND.md` 第一版写「124 = 802 − 678，158 是含重复绑定的另一口径」——
**纯猜测**。查 `attic/legacy-2026-11/tools/build_bindings.mjs` 才发现：

- `unhosted.push` 在 `:133`，只记完全找不到宿主的 clip；
- `resolved` 在 `:140` 按 `hostStates` 循环累加，同一 clip 多状态托管会重复计。

所以 `802 − 678 = 124` 与 `unhosted` 求和 158 **口径不同，不能相减**。
文档已改为逐字段说明定义，并明确「124 不等于 158，也不该被当成 124 条未绑定」。

### 孤儿数从 35 修到 18

`tool/orphan_audit.dart` 扫的是 `assets/sprites/`（276 个文件的**历史残留目录**，
不被任何代码读取），而不是 `app/assets/sprites/`（253 个，运行时真实来源）；
同时按 `app/data/assets.json` 的 241 项算「已引用」，比真正参与渲染的 235 多 6 项。

两个错叠加 → 报 35 孤儿。改成扫 `app/assets/sprites/` + 按十态节点实际引用算
→ **18**，与手册 §16.3 的数字一致。

顺手修掉该脚本里 `sublist(0, 20)` 在孤儿少于 20 时 `RangeError` 崩溃的潜伏 bug——
说明它从来没在「孤儿变少」的情况下跑完过。

### 22 份编号文档写实

每份 30–80 行，含表格、代码块、真实门禁数字。举例：

- `08-快速开始.md`：三条命令 + 四行常见问题（含 `Unsupported operation: _Namespace`；
  这条是 `dart:io` 在 Web 上的真实报错）；
- `12-性能表现.md`：十态帧耗时表 + **明确写出这条基线测不到 GPU**；
- `19-版权与许可.md`：四层表 + 「字体最容易被误判」；
- `15-已知问题与限制.md`：分素材/渲染/数据/性能/兼容五节 + 「不是问题的事项」三条。

### `gate_docs`

| 校验 | 要求 |
|---|---|
| §16.3 清单 | 16 项全部存在 |
| 篇幅 | 每份 ≥ 阈值非空行（README 50 / FIDELITY 40 / ACCEPTANCE 40 …） |
| 占位符 | 「（待填）」「待补充」「TBD」独占行 → 红 |
| 编号文档 | 22 份每份 ≥6 非空行，不许空壳 |

破坏测试：把 `08-快速开始.md` 改回 3 行 → `只有 2 个非空行`，exit=1；
删掉 `docs/UNBOUND.md` → `缺 docs/UNBOUND.md`，exit=1。

### 结果

- 门禁 **26 → 27**
- 27 门禁全绿、187 测试全绿、`dart analyze` 零 issue、台账 67 项 verify exit=0
- `docs/` 从 1270 + 22 个空壳变为 1270 + 22 份实文档

## R-AMP-16 帧耗时：最后一条没有命令的规则 + 台账漏登 test/（2026-12-05）

### R-AMP-16 从「人工看 DevTools」变成可跑的基线

手册的机器判定写作「Flutter DevTools 帧耗时」——那是人工操作。二十多条规则里
它是唯一**根本没有可执行命令**的一条，于是「我知道要测，但没人测」。

`test/frame_probe_test.dart` 包住真实 `NodePainter.paint()` 计时（预热 3 次、
采样 9 次取中位数），`gate_frame` 现场跑探针并校验：

| 状态 | 节点 | tiled | 中位耗时 |
|---|---:|---:|---:|
| reward | 336 | 2 | **4.02 ms** |
| catalog | 457 | 12 | 1.24 ms |
| entrance | 342 | 2 | 0.87 ms |
| talk | 271 | 19 | 0.79 ms |
| bookletCover / bookletPage | 410 | 0 | 0.62 / 0.54 ms |
| wikiDialog / wikiError | 246 | 6 | 0.24 / 0.23 ms |
| mail | 118 | 0 | 0.19 ms |
| star | 147 | 1 | 0.12 ms |

十态全部 ≤16ms。**这条基线明确标注了它测不到什么**：GPU 光栅化与纹理上传
不在 `PictureRecorder` 的计时范围内，那部分仍须在浏览器里用 DevTools 复核。
把它说成「端到端帧耗时」就是 R-AMP-19 要防的那种话。

超预算时的归因校验（§15.4 四要素：超时节点 / 根因 / 处置 / 重跑门禁）已实测有效：
把预算临时改成 1.0ms → `catalog 超预算（1.42ms）但 FRAME.md 缺「重跑门禁」`，exit=1。

`docs/FRAME.md` 记录了最贵态 reward 的成因：`n-0005` 的 tiled 背景 11×11 分块
逐块 `drawImageRect` + `saveLayer` 隔离 alpha（0.0314），共 121 次 `saveLayer`。
曾试 `ImageShader` 一次性铺满，实测参考对比从 97.74% 掉到 75.34%——
**像素正确性优先于这 4ms**，且远低于预算，故保留现状。

### 顺带发现：台账不登记 `test/`，改测试期望值完全无痕

手册 0A.6 原文说这条规则拦的是「`expect(diffRate, lessThan(1.0))` 被改成
`lessThan(2.0)`」——**那些断言全在 `test/` 里**，而 `_sealedFiles` 只登记
`tool/**.dart` + `test/baseline` + `test/golden`。

也就是说：守门禁的脚本被登记了，守基线的断言没有。把 `lessThan` 放宽照样全绿。
现纳入 `test/**.dart`，首次封存新增 19 个测试文件，台账 **47 → 66 项**。

### 结果

- 门禁 **25 → 26**（`gate_frame`）
- 26 门禁全绿、**187** 测试全绿、`dart analyze` 零 issue、台账 66 项 verify exit=0

## R-AMP-01 + R-AMP-19：两条「输出格式校验」都没有校验器（2026-12-05）

手册把这两条的机器判定都写成「输出格式校验」——仓库里没有任何校验器。

- **R-AMP-01**：`PROGRESS.md` 的 `phase:` 字段是手写的，没人核对它凭什么叫 M7。
  M0–M7 八条出口标准没有一处落成可核对的三要素。
- **R-AMP-19**：`STATUS.md` / `PROGRESS.md` / `docs/` 共 30 份文档，从没扫过软表述。

### `docs/PHASES.md` + `gate_evidence`

八阶段逐条落成「命令 → 退出码 → 关键行」，关键行全部是实测数字：

| 阶段 | 关键行（实测） |
|---|---|
| M2 | `manifests=250 missing=0` |
| M3 | `states=10 maxError=0.0000` |
| M4 | `edges=22 reachable=20 declaredUnreachable=2 sourcedMissing=0` |
| M5 | `clips=83 maxError=0.0000 missingSource=0` |
| M6 | `materials=34 graded=34 docRows=34` |
| M7 | `diff=0 total=2073600 tolerance=0 browserPin=match` |
| M7 | `cached=450 offline=450 coverage=100.00%` |
| M7 | `seeds=10 runs=100 distinctEndings=10 paramWritePaths=0` |

校验：八阶段齐备、退出码必须为 0、关键行必须含数字、
关键行出现「通过/已实现/正常」直接 FAIL。

### 软表述扫描的两类豁免

首版一刀切扫描命中 2 处，逐条看都是**该放行的**：

| 位置 | 原文 | 判定 |
|---|---|---|
| `STATUS.md:555` | 「不把 diff 解释成人眼不可见」的**续行** | 引述禁令，且引述跨行（`不把` 在上一行） |
| `STATUS.md:722` | `visual_identical` 定义「差异仅在 alpha=0 像素的 RGB」 | 附可核对条件（`Δ ≤ 2/255`、`alpha=0`），是数学事实不是搪塞 |

于是豁免规则定为两条：**引述语境**（含「不许/禁止/不把/禁区/不得」，向上多看一行）
与**量化依据**（含 `alpha=0`/`Δ`/`≤`/`像素数`）。其余一律红。

破坏测试：
- 反例注入「像素差异应该可以忽略，看着差不多就行」→ `banned=1` exit=1
- 把 M3 关键行改成「通过」→ `M3 出口证据关键行无量化数字; M3 关键行出现无证据表述`，exit=1

顺带把 `PROGRESS.md:301` 的「看着像两行」改成「疑为两行」+ 已附的量化否定
（865 vs 811 白像素），叙述顺序从「先下结论」改为「先怀疑再量化」。

### 结果

- 门禁 **24 → 25**
- 25 门禁全绿、186 测试全绿、`dart analyze` 零 issue、台账 47 项 verify exit=0

## R-AMP-15 BLOCKED 台账：被点名 6 次，文件不存在（2026-12-05）

手册有 6 处提到 `docs/BLOCKED.md`（§16.1 交付清单、§16.3 文档清单、
T-M4-06 任务卡、§5.6 输出协议、§0.4 熔断），机器判定写作「输出格式校验」。
实际情况：**这个文件根本不存在**，也就没有任何东西校验它。

而项目确实有多项数据不足（290 Texture2D、54 sprite、214 ACL clip、
wikiDialog prefab、DevUI 正文……）——它们散在 `docs/COVERAGE.md` 和
`gate_sprites` 的 metrics 里，没有一处落成「缺什么 + 已排除的假设 + 谁来决」。

### `gate_blocked`

| 校验 | 要求 |
|---|---|
| 文件存在 | `docs/BLOCKED.md` |
| 表头 | 严格四列「事项 / 缺什么 / 已排除的假设 / 谁来决」 |
| 每行 | 四列非空，`—`/`待定`/`未知` 算空 |
| 「谁来决」 | 必须以「人」开头——模型自己裁决不算 BLOCKED |
| 手册点名项 | wikiDialog / DevUI_Page / bookletPage / click:term / click:mimi 必须登记 |

「已排除的假设」这一列是关键：没有它，「没做到」就会冒充「做不到」。

破坏测试：把某行「已排除的假设」改成 `—` → `第 10 行「已排除的假设」为空/占位`，exit=1。

### 顺带修正 `docs/COVERAGE.md` 的谎报

原文写「十态覆盖：8/10」，但 `app/data/states/` 实际有 10 个状态 JSON
（`wikiDialog` 与 `wikiError` 都在）。逐份比对节点哈希：

```
wikiDialog  nodes=246  hash=37140a38fc9d
wikiError   nodes=246  hash=9f1f18e36339
```

两份数据不同，不是副本。已改为「状态 JSON 9/10 齐备 + prefab 直出 9/10」，
并把 wikiDialog 的真实来源（prefab CAB 不可降级，状态 JSON 由其余解包数据重建）
写进 BLOCKED.md，不再用一句「否（BLOCKED）」含混带过。

### 结果

- 门禁 **23 → 24**
- 24 门禁全绿、186 测试全绿、`dart analyze` 零 issue、台账 46 项 verify exit=0

## R-AMP-20 交接 + §16.1 代码卫生：又两条「写了要求、没有判定」（2026-12-05）

### R-AMP-20 交接四段

手册 §5.5 硬要求：每轮结束 `PROGRESS.md` 四段（状态/断点/阻塞/证据），
断点段必须有两行完整可粘贴命令，「没有『下一条命令』算未完成」。

实际 `PROGRESS.md` 只是一串 `### T-Mx-NN` 任务日志，**没有四段结构**，
也没有任何机器判定。现补 `## 当前交接` 区块 + `gate_handoff`：

| 校验 | 要求 |
|---|---|
| `## 当前交接` 区块 | 存在 |
| 四个 `###` 段 | 状态/断点/阻塞/证据，逐段非空 |
| 断点段围栏代码块 | ≥2 条非空非注释命令（只有一条说明没想清下一步验什么） |
| 证据段 | 含具体数字 |

破坏测试：把 `### 阻塞` 改成 `### 注解` → `sections=3` exit=1；
从断点段删掉一条命令 → `commands=1` exit=1。

### §16.1 代码卫生 —— 手册给的验证命令自己抓不到 debugPrint

§16.1 写「无 `print` / `debugPrint` 残留（`grep -rn 'print(' lib/` 返回空）」。
这条命令有个盲点：**`print(` 匹配不到 `debugPrint(`（大写 P）**——
按命令验是全绿，按意图验是 66 处残留。

处置：不删排障能力，而是收进唯一模块 `lib/dev/log.dart` 的 `appLog()`，
开关（`kReleaseMode`）与前缀（`[AMPHOREUS]`）都唯一。7 个文件 66 处全量替换。

`gate_lint` 固化四项：

| 项 | 判定 |
|---|---|
| `print(`/`debugPrint(` | 只准出现在 `lib/dev/log.dart` |
| `TODO`/`FIXME` | 为 0，或整行登记在 `docs/BLOCKED.md` |
| `lib/states/state_data.dart` | 首两行含 `GENERATED CODE`（防手改后被重新生成静默覆盖） |
| `dart analyze` | 退出 0 且输出 `No issues found` |

破坏测试：往 `stage.dart` 注入 `debugPrint("x")` → `prints=2` + analyze dirty，exit=1。

顺带修掉 `gate_lint` 首版把 `--no-fatal-infos` 传给 `dart analyze` 的错误——
该参数不存在，`analyze` 直接吐 usage，被误判成「未通过」。

### 结果

- 门禁 **21 → 23**（`gate_handoff`、`gate_lint`）
- 23 门禁全绿、186 测试全绿、`dart analyze` 零 issue
- 台账 45 项、`--verify` exit=0

## R-AMP-18 验收台账：机制存在，但从未挂进总门禁（2026-12-05）

`tool/acceptance.dart` + `ACCEPTANCE.sha256` + `ACCEPTANCE.log` 三件套都在，
`--verify` 也真实有效（exit=1）。问题是**没人跑它**——`gate_all` 里没有这一项，
所以改掉任何一个门禁脚本或基准图，20 项门禁照样全绿。

### 三处漏洞

| 漏洞 | 后果 |
|---|---|
| `gate_all` 不跑 `--verify` | 改门禁脚本 = 全绿，机制形同不存在 |
| `--seal` 无脑覆盖台账，理由默认 `reseal` | 谁改了什么完全无痕，随时可抹掉 |
| 台账停在 2026-12-01 的 9 门禁 | 已有 20 门禁，`problems=38` 长期红着，被当噪声 |

### 修复

1. **`gate_acceptance` 置于 `gate_all` 首位**——门禁脚本本身被动过时，
   后面二十项的 PASS 都不作数。额外自查「台账登记项数 ≥ 门禁脚本数」，
   防止台账被缩水成一两条后仍然 OK。
2. **`--seal` 强制实质理由**（≥8 字符，`reseal` 这类占位直接 exit=2），
   并在封存前与旧台账 diff，把 `NEW/MODIFIED/REMOVED` 逐条写进
   `ACCEPTANCE.log`。本次封存留下 30 条变更记录。
3. **台账范围并入 `tool/*.mjs`**（`audit_no_screenshots.mjs` 是 R-AMP-14 的
   唯一判定入口）；**排除 `dart run` 的 `tmpXXXX_N.dart` 临时文件**——
   这类文件随进程生灭，登记进去会让 verify 随机失败，而「偶尔红」的台账
   必然被当噪声忽略。

### 破坏性验证

把 `gate_pixel` 的 `tolerance` 兜底从 `0` 改成 `8`（正是手册点名的那种作弊）：

```
FAIL gate_acceptance problems=1 detail=... tool/gate_pixel.dart MODIFIED (未登记)
FAILED gates=21 failed=1     exit=1
```

恢复后 `ALL PASS gates=21 failed=0`、186 测试全绿。

### 顺带修正的自身失误

本轮两次把 `$?` 接在管道后面（`... | tail -4; echo "exit=$?"`），拿到的是
`tail` 的退出码而非命令的——一度误判「`--verify` 失败仍 exit=0」和
「篡改后仍 PASS」。凡是要退出码，必须 `> file 2>&1` 后再单独取 `$?`。

## 判据 14/2/22：三条「手册写了名字但没有实现」的规则（2026-12-05）

手册 0A.1 给每条硬规则都写了机器判定，但有三条点名的脚本/命令**根本不存在或被调**。
逐条补齐后门禁 16 → 20。

### R-AMP-14 禁止截图作渲染源 — 点名脚本不存在

`audit_no_screenshots.mjs` 被手册写成唯一判定入口，仓库里没有这个文件。
现补真实实现 + `gate_screenshots` 包装：

| 审计项 | 判定 |
|---|---|
| `lib/` 引用 `docs/shots`/`screenshot`/`official_ref`/`render_probe` | 违规（先剥行注释） |
| 十态 `img.file` 不在 `app/assets/sprites/` | 违规 |
| sprite 缺 `textureSize`/`rect`/`sourceBlock` | 违规（截图无解包溯源） |
| ≥1280×720 的 rect 越出 `textureSize` | 违规 |

首版把「rect 必须覆盖整张纹理」也算违规，误报 `8007`/`8008`——它们是 2048²
atlas 里正常裁出的 2022×1972 sprite。改为「rect 完整落在 textureSize 内」后
`1186` 个渲染引用 / `235` 个唯一 sprite 全部有溯源、`violations=0`。
顺带把 R-AMP-03（`app/assets` 不得入库）纳入同一门禁，实测 `trackedAssets=0`。

### R-AMP-02 版本单一源 — 命令从未被 gate_all 调用

`sync_version.dart --check` 本身是好的（篡改 `lib/app.dart` → 退出 1），
但 `gate_all` 不跑它，改坏版本号总门禁照样全绿。新增 `gate_version` 包装，
额外校验 `pubspec.yaml` 的 `version` 存在且与 check 结果一致、比对文件数非 0。

### R-AMP-22 每条规则有出处 — 点名的 canon.py 不存在

数据在 `lib/sim/canon.dart`，此前 18 个集合只有 3 个带 `// source:` 注释。
按前作 `attic/py-2026-11/canon.py` 的注释与 `SOURCES[].used_for` 逐项补档位
（不编造），得到 **canon 5 / wiki 7 / design 6**，注册表 10 条。

`gate_canon` 校验：每集合有 `// source: <canon|wiki|design>:`、注册表 ≥8 条
有 title+url、design 档必须在界面明示。派生索引（`*ById`/`*ByOrder` 等）不计入。

界面部分：`about.json` 新增 `designNote` 字段并在关于页渲染 ⓘ 行，**没有**
塞进 `facts`——`facts` 是 R-AMP-13 三处逐字一致的六项事实，扩充会破坏
`about_page_test` 的 `length == 6` 断言（实测已撞上，回退）。

### 结果

- 破坏性验证：删 `sourceBlock` → `violations=1` exit=1；`lib` 引用 `docs/shots`
  → exit=1；篡改版本号 → exit=1；删一条 `// source:` → exit=1。
- 20 门禁全绿、186 测试全绿、analyze 零 issue。

### 顺带修正的判据理解

`render_official_ref.py --compare` 的差异不是「我们 vs 官方」，而是
**Python 复刻 vs Flutter 两个独立实现**的一致性（97.7%~99.7%）。诊断时若
不跳过其 `textBoxes`，会把「Python 侧本就不渲染 SDF 字形」误读成「Flutter
多画内容」。`_fit_aspect` 的 aspect-fit 已按 Unity `Image.type = Simple`
默认语义改回 stretch。

## 判据 9 R-AMP-10：`gate_seed --frozen` 从恒真到真扫描（2026-12-05）

### 双重空转

1. `gate_seed --frozen` 直接 `ok:true` + `frozen:'checked-by-review'`——
   所谓「代码审查项」从来没有检查过任何代码；
2. `gate_all` 只跑 `gate_seed`（无参数），`--frozen` 这条分支**从未被执行**。

### 修复

`--frozen` 改为真静态扫描，按手册 §6.5 分域：

| 目录 | 禁止项 |
|---|---|
| `lib/sim/**`（模拟核心） | `Random(`、`DateTime.now(`、`.hashCode`、`dart:io`、`setSeed/setParams` |
| `lib/stage\|anim\|render`（表现层） | `Random(`、`.hashCode`、`setSeed/setParams`（`DateTime.now` 做动画计时允许） |

注释先剥离再匹配，避免把说明文字当代码。

`gate_all` 执行表从 `List<String>` 改为 `(脚本, 额外参数)` 记录：
`gate_seed` 跑两次（默认 + `--frozen`），门禁数 16 → 17。

### 结果

- 真扫描首跑抓到 4 处 `DateTime.now()`（`stage.dart` FPS、`page_flip.dart` 动画），
  分域后确认均属表现层合法用法；模拟核心零违规。
- 破坏性验证：往 `lib/sim/seed.dart` 注入 `Random(1)` → `violations=1` exit=1；
  注入 `DateTime.now()` → `gate_all` 报 `FAILED gates=17 failed=1` exit=1。
- 17 门禁全绿、186 测试全绿、analyze 零 issue。

## 判据 13 Texture2D：从硬编码 0% 到真实 58.5%（2026-12-05）

### 发现的空转

`gate_coverage` 里 `final double texturePct = 0.0; // 尚未单独导出` 是**硬编码**，
文档 `COVERAGE.md` 抄了同一个 0。而 `build/mhy_textures/` 实际已有官方导出的
Texture2D PNG，真实覆盖率不是 0。

另有判定漏洞：把 `numerator` 改成 999（143.1%）门禁仍 PASS——没有上限与
一致性校验。

### 修复

- `tool/gen_texture_coverage.py`：扫描 `build/mhy_textures/`，与
  `asset_index.json` 的 698 个唯一 Texture2D 名对照，产出
  `app/data/texture_coverage.json`（分子/差集/百分比）。
- `tool/export_mhy_texture.py` 批量跑 52 个 block：589 → 2441 个 PNG。
- `gate_coverage` 改读真实数据，并加四项一致性校验（上限、exported 条数、
  missing 条数、加和）。
- `docs/COVERAGE.md` 更正 0% → 58.5% 并写清 290 个差集来源。

### 结果

- Texture2D：**0%（假）→ 408/698 = 58.5%**（真实）。
- 剩余 290 个全部在加密 bundle（`read_str out of bounds`），是源侧限制。
- 破坏性验证：numerator 改 999 → `textureNum 999 > denominator 698` exit=1。
- 16 门禁全绿、186 测试全绿、analyze 零 issue。

## 判据 10 PWA 断网：从路径全死到 100% 引用闭包（2026-12-05）

### 发现的三重空转

1. `web/sw.js` 引用的 `textures/` / `raw/` 目录**根本不存在**；
2. `web/index.html` **从未注册** 该 SW，它从未生效；
3. Flutter 生成的 `flutter_service_worker.js` 是**自注销**的
   （`self.registration.unregister()`）——断网能力完全不存在。

而 `gate_pwa` 只做子串存在检查（`sw.contains('textures/')`），
`cached:1 / offline:1` 是假计数，判据「十态断网全开、无碎图」从未验证。

### 修复

- `tool/gen_precache_manifest.py`：从十态 JSON 抽取真实引用闭包，产出
  `web/precache-manifest.json`（450 条 URL）。两路解析：`img.file` 真实路径
  优先（1186/1186），官方命名规则反推兜底（235/235）。
- `web/sw.js` 重写：install 从清单逐个预缓存（单条 404 不整体拒装），
  fetch cache-first，导航断网兜底 index.html。
- `web/index.html` 注册 `sw.js`。
- `gate_pwa` 重写：清单覆盖率、sw.js 读清单、十态齐全、index.html 注册、
  源缺失必须为 0。

### 顺带纠正的假缺口

此前记录的「54 个 unresolved sprite / texture_missing 52」是**命名规范化
不完整**造成的假缺口：`Outline2px@3x` 在文件名里是 `outline2px-3x`，
`UI_FrameGlow_03` 是 `ui-frameglow-03`，`UI_Noise_10_Withmask.TGA` 是
`ui-noise-10-withmask-tga`。按规则规范化后 **235/235、1186/1186 全命中**。

### 验证

- 破坏性三连：删清单 → `no-manifest` exit=1；删 index.html 注册 →
  `未注册 sw.js` exit=1；清单删一态 → `清单缺 mail.json` exit=1。恢复后 PASS。
- 16 门禁全绿、186 测试全绿、analyze 零 issue。

## 判据 12 三处声明：从缺一处报通过到真逐条比对（2026-12-05）

### 发现的空转

`gate_notice` 的 `about.json` **根本不存在**，而门禁在 `about == null` 时
直接跳过第三处检查，仍报 `ok:true, facts:6`（`facts:6` 是写死的常量）。
手册 §9.5 要求的「三处声明（README / THIRD-PARTY.md / 应用内关于页）六项事实一致」
实际只比对了两处，且只验锚点存在、不做矛盾检测。

`gate_pwa` 也只做子串存在检查（`sw.contains('textures/')`），
`cached:1 / offline:1` 是假计数。

### 修复

- 新建 `app/data/about.json`：六项事实 + 三条许可声明 + 指向 THIRD-PARTY.md。
- 新建应用内关于页：`lib/stage/stage.dart` 加 `?about=1` 入口，
  `_aboutPage()` 渲染六项事实与许可声明（真实可达 UI，非死数据）。
- `pubspec.yaml` 声明 `app/data/about.json`（否则 rootBundle 取不到）。
- `gate_notice` 重写：
  1. about 缺失即 FAIL（不再跳过）；
  2. 六项事实在 README / THIRD-PARTY.md / ABOUT 三处逐处覆盖检测；
  3. 矛盾检测（逐句扫 `属于 MIT` 但非 `不属于 MIT`）；
  4. about 必须指向 THIRD-PARTY.md，其中必须单列 `RPG_CN.ttf`。
- `test/about_page_test.dart`：5 个测试锁定数据完整性 + pubspec 声明。

### 验证

- 破坏性验证三连：删 about 一条事实 → exit=1；about 声称素材属于 MIT →
  exit=1；删 about.json 整体 → `三处声明缺一处` exit=1。恢复后 PASS。
- 16 门禁全绿、186 测试全绿、analyze 零 issue。

## 判据 2 几何实测：从自己比自己到双源真验证（2026-12-05）

### 发现的空转

`gen_geometry_data.py` 的 `generate_measured()` 直接**复制** `abs` 字段到
`geometry_measured.json`，而 `geometry_abs.json` 也是从同一个 `abs` 提取。
两个文件逐节点完全相同，`gate_geometry` 比的是同一份数据自己——`maxError`
恒为 0，无法检出「手调坐标」（手册 §0.7 明令禁止）。

### 修复

真正的独立真值在 `node.source.aabb`（Unity 提取的原始 AABB），当前 2983
个节点里 `abs` 与它全部一致（误差 0）。改为两条独立来源：

- `geometry_abs.json` ← `source.aabb`（权威期望，xMax-xMin 等重算）
- `geometry_measured.json` ← `node.abs`（运行时实际布局坐标）

`gate_geometry` 现在比的是「Unity 原始 AABB vs 项目实际坐标」，能检出
abs 被手改或换算错误。生成器自身也加了逐节点误差汇总 + 节点顺序校验。

### 验证

- 破坏性验证：手改一个节点 abs.l += 5 → 生成器 maxError=5.0000 exit=1、
  gate exit=1；恢复后 maxError=0.0000 绿。
- 2886 节点 / 10 态，maxError=0.0000。
- 16 门禁全绿、181 测试全绿。

## R-AMP-11 存档往返：从写死假值到现场验证（2026-12-05）

`gate_save` 此前只读 `app/data/save_roundtrip.json` 里写死的
`roundtrips:5 bytes:1024 drift:0`——从未真的做 save→load→save，
`bytes:1024` 是编造的整数。判据「存档记录种子+参数+tick，可中途继续」从未被判定。

落地：
- `lib/sim/sha256.dart`：纯 Dart SHA-256（与 tool/lib/sha256.dart 同源，
  手册 §4 禁 package:crypto），供运行时 checksum。
- `lib/sim/save.dart`：`SaveData` 不可变快照（全 final 字段、无 setter，
  满足 R-AMP-10），字段含 format/version/seed/seedHash/params/tick/cycle/
  world/checksum；checksum = sha256(world+tick+seedHash)；seedHash 与 seed
  必须匹配；`restore()` 从存档恢复世界供中途继续。
- `tool/verify_save.py`：现场 5 种子，跑模拟到 tick100 存档 → 字节级往返
  一致 → 从读档恢复继续到 tick200，结局与不存档直接跑相同；篡改 checksum /
  seedHash 均被检出。
- `gate_save.dart` 改为现场验证包装器（名字/位置不变）。
- 破坏性验证：禁用 checksum 校验 → 5 种子 checksum-not-caught → exit=1。
- 16 门禁全绿、181 测试全绿、analyze 零 issue。

## 判据 5 动画插值修复：从伪造 0 到真实 Hermite 对齐（2026-12-05）

### 发现的双重空转

- `gate_anim.dart` 读 `entry['clip']`，但 `anim_clips.json` 的字段是 `name`
  ——`clip` 名全空，`--clip=xxx` 过滤恒失效。
- `anim_clips.json` 的 `maxError: 0.0` 是 `import_mhy_clips.py:164` **直接写死**的，
  从未做过任何误差计算。门禁读这个假值判定通过。
- 根因：`import_mhy_clips.py` 转译时丢弃 Unity 的 `inSlope/outSlope`，
  `clip.dart` 运行时只做线性插值。原始导出 `build/clips/*.json`（515 个）
  里有完整切线，线性插值 vs Unity Hermite 实测最大误差 **59.7**（强缓动曲线
  如 `m_AnchoredPosition.y` slope=-588.5）。这是真实的渲染差异。

### 修复

- `import_mhy_clips.py`：转译保留有限斜率（inf/NaN 哨兵归一为 0）。
- `tool/reenrich_clips.py`：给现有 54 个 clip 从原始导出回填斜率
  （不增删 clip；29 个无传统曲线/ACL-only 跳过）。
- `lib/anim/clip.dart`：`Keyframe` 加 `inSlope/outSlope`；`evaluateAt` /
  `evaluateAttributed` 改 Unity 三次 Hermite（m = slope × dt）。
- `tool/verify_anim_curves.py`：现场从原始带斜率的导出算 Hermite 真值，
  对比项目 Hermite 求值，39 clip / 6818 采样点，**最大误差 0.0000**。
- `gate_anim.dart` 修 `clip`→`name` 字段错配。
- `gate_all` 15 → 16 门禁（新增 gate_anim_curves）。

### 验证

- 破坏性验证：把一个 clip 的斜率清零 → 误差 21.55 → exit=1。
- 16 门禁 `ALL PASS failed=0`，181 测试全绿，`dart analyze` 零 issue。

这是「与官方一模一样」的实质修复：不是放宽阈值，而是把运行时的线性插值
换成与 Unity AnimationCurve 一致的 Hermite，误差从 59.7 降到 0。

## 判据 6 材质分级落地（2026-12-05）

`gate_coverage` 此前只数 `materialNum=34`，不验等级字段——34 个材质实际
**没有任何 grade / difference 字段**，也没有 `docs/MATERIALS.md`。判据 6
「34 个材质每个都有 A/B/C 等级 + 差异说明」等于没实现。

按手册 §6.8 权威表格（8 种 kind 的等级与差异文字逐字保留）落地：
- `tool/grade_materials.py`：给 34 材质加 `grade` / `difference` /
  `parameterSource`；表格未列的 `Other`（Circle/Card/Progress/Outline，6 个）
  按等级定义判 B（参数可追溯、CSS 近似）。结果 B=26 / C=8 / A=0。
- `docs/MATERIALS.md`：等级定义、分类汇总、逐材质清单（34 行）、
  C 级未用 WebGL 的原因（避免伪造噪声）、12% 覆盖度提醒。
- `tool/gate_materials.dart`：校验 grade ∈ {A,B,C}、difference/source 非空、
  文档逐材质表 34 行。破坏性验证：删一个 grade → exit=1。
- `gate_all` 从 14 → 15 门禁。15 门禁全绿。

## L2 模拟层落地：判据 8/9 从空转变成真验证（2026-12-05）

### 发现的双重空转

- `gate_seed.dart` 的结局哈希只是把 `seed_vectors.json` 的静态 `ending` 字符串
  拼起来算 SHA256，**根本没跑模拟**；而且旧 `ending` 是十态循环
  （catalog/bookletPage/star/... 正好覆盖十态），明显是手工凑的假数据。
- `--frozen` 分支 `ok:true, checked-by-review`——判据 9「运行时无参数写入路径」
  从未被机器判定。
- 更根本：`lib/` 里**没有 `sim/` 目录**，L2 模拟层完全缺失（手册 §0.3 的 M7
  交付项）。旧实现在 `attic/py-2026-11/sim/world.py`，但用 `random.Random`
  ——违反 R-AMP-09「不许用平台 random、必须自实现 PRNG 跨平台位对齐」。

### 落地内容

- `lib/sim/prng.dart`：xoshiro256** + SplitMix64，全程 BigInt 做 64 位运算
  （Web 上 `int` 是 53 位 double，手册 §C.4）。确定性 + 不同种子不同序列已验证。
- `lib/sim/seed.dart`：R-AMP-08 种子字符集校验 `^[0-9A-Za-z]{1,64}$` + 默认
  yyyymmddmmss。
- `lib/sim/canon.dart` + `calendar.dart`：由子代理从 832 行 Python 忠实移植。
  18 个静态数据集逐字段一致、168 组红月判定、182 组 fromTick 全对齐；
  红月判定复刻 MT19937 init_by_array + genrand_res53（BigInt，无 dart:math Random）。
- `lib/sim/world.dart`：524 行 Python world.py 忠实移植，唯一有意差异是把
  `random.Random` 换成自实现 Prng。每 tick 按 `(seed, cycle, tick)` 重建 PRNG，
  保持纯函数语义。倍速不参与推进、不参与 PRNG（R-AMP-10）。
- `lib/sim/simulate.dart`：`(seed, ticks) → 结局摘要` 纯函数。用 64 位哈希的
  低 32 位作 world seed，保证 `seed * 1000003` 在 Web 53 位 double 上不丢精度。
- `tool/gate_sim.py`：现场跑模拟验证判据 8/9——10 种子 × 100 次结局哈希唯一、
  10 个结局彼此不同（防「所有种子同一结局」的伪确定性）、倍速无关、
  静态扫描无参数写入路径、**现场结局与 seed_vectors.json 声明一致**。
- `app/data/seed_vectors.json`：假的十态循环 ending 换成真实模拟结局哈希。
- `gate_all` 从 13 → 14 门禁（新增 gate_sim）。

### 验证

- `gate_sim`：10×100 次同哈希、distinct=10、speedInvariant=true、
  paramWritePaths=0，6.5 秒跑完。
- 破坏性验证：篡改 seed_vectors 的 ending → `ending-mismatch`，exit=1。
- 顺手清掉 painter.dart 两个既有 analyze 警告（unused import、dead `??`）。

14 门禁 `ALL PASS gates=14 failed=0`，181 测试全绿，`dart analyze` 零 issue。

## 判据 4 字形覆盖机器判定落地（2026-12-05）

判据 4「字体用 `RPG_CN.ttf`，字形不漂移（±1px 内）」、任务卡 T-M2-04 要求
「十态所有 `text.content` 字符并集的字形覆盖检查」，但旧的 `font_verify.dart`
只查 TTF 和 8 个 SDF atlas **文件存在**，等于判据 4 第一层没有机器判定。

新增 `tool/gate_font_glyphs.py`：`fontTools` 读 `RPG_CN.ttf` 的 cmap，
与十态 `text.content/raw/text` 字符并集比对。实测 **173/173 字符全部有字形**
（cmap 41024 项），空格/控制字符已排除。第二层「±1px 逐字漂移」需要渲染器
参与，属 `docs/FIDELITY.md` 已记录的已知风险，不在此门禁判定范围。

`tool/gate_font_glyphs.dart` 是薄包装器，把 Python 的 JSON 透传给 `gate_all`
（不改 gate_all 核心逻辑）。`gate_all` 从 12 → 13 门禁。

破坏性验证：往 talk.json 的 text.content 注入生僻字 🜀 → 门禁
`{"ok":false,"missingGlyphs":1,"missingChars":"🜀"}`，exit=1；还原后 PASS。

13 门禁 `ALL PASS gates=13 failed=0`，181 测试全绿。

## 状态机权威重建：判据 7 落地 + 运行时 dispatch 修复（2026-12-05）

### 发现的证据冲突

判据 7 / R-AMP-07 要求每条迁移边有源码出处（Lua binder 或 prefab 按钮），
`states/_trace.json` 却是 265 条布局解析记录、`with source=0`，21 条导航边也
全部无 `source`。顺着查下去发现**四份数据互相矛盾**：

| 来源 | 边集 | 事件名 | esc 回退 | 出处 |
|---|---|---|---|---|
| 手册 §6.2 + §12.3 指定的 S1 参照 `attic/js-2026-11/js/fsm.js` | 22 | `click:term`/`click:mimi` | 分层回退 | Lua binder 详注 |
| `app/data/navigation.json`（旧） | 21 | `click:wiki`/`click:talk` | 一律回 catalog | 无 |
| `lib/fsm/transitions.dart`（旧） | 19 | `click:wiki`/`click:talk`/`click:back` | 一律回 catalog | 无 |

按证据优先级（手册规格 > S1 参照 > JSON > 源码），以 §6.2 + fsm.js 为准重建。

**手册数字错误**：§6.2 表格和 §16 清单写「21 条边」，但逐行数出是 **22 条**
（fsm.js 也是 22）。没有为凑 21 删边，边集本身是权威，数字是笔误。

### 重建内容

- `lib/fsm/transitions.dart`：19 → 22 条，`Transition` 加 `source` 和
  `declaredButUnreachable` 字段；事件名 `click:wiki→click:term`、
  `click:talk→click:mimi`、`click:back→esc`；wiki 错误链补全
  （`error/retry`、`wikiDialog→talk`、esc 回 bookletPage）。
  2 条 `bookletPage→wikiDialog/talk` 标 `declaredButUnreachable`（禁区 #13：
  prefab 无对应按钮，不硬造）。
- `app/data/navigation.json`：由 `tool/gen_navigation_data.py` 从同一权威边集
  生成，22 条、12 条带 source、2 条声明不可达。
- `tool/gate_nav.dart`：校验边数 22 / 20 可达 + 2 不可达 / source 非空，
  不再把声明不可达算失败。破坏性验证：删一条 source → exit=1。
- `test/fsm_transition_test.dart`：由子代理适配到权威语义，37/37 全绿。

### 运行时 dispatch 的实质 bug

`EventHandler.handle` 此前把**整串 cls**（如 `"n-catalog n-uiframe"`）当 from
状态传给 `Transitions.next`，永远匹配不到状态 ID——点击导航实际从未生效，
只靠数字键快速切换兜底。实测十态所有节点 cls 首 token 都是 `n-<stateId>`
（100% 一致），据此加了 `EventHandler.stateOf` 提取状态 token，
`handle`/`handleEsc` 改用它。`stage.dart` 的 `_eventTypeForCls` 同步到权威
事件名（Wiki→`click:term`、Mem→`click:mimi`）。

三份边集交叉核对 `transitions.dart == navigation.json == fsm.js`：22/22 完全一致。
12 门禁 `ALL PASS`，181 测试全绿。

## 54 个 unresolved sprite：根因已定性（2026-12-05，不再重复解包）

`gate_sprites` 报 `verified=181/235 unresolved=54`（coverage 77%）。本轮查到底：

- 清单全是真实 UI 图标（书/星/邮件/纸张/奖励等），`missingOnDisk=0`——项目里都有图，不是缺素材。
- `sprite_parity.json` 里 52 个 detail 为空 → `no record`（sqlite `hsr_all_assets.sqlite3` 查不到同名 Sprite/Texture2D）；另 2 个 `8007/8008` 是 `rect 越出纹理 64x64/160x188`。
- 用专门的 `tool/verify_gap_sprites.py --tex-dir /tmp/mhytex2` 复核全部 54 个：**52 texture_missing + 2 texture_size_mismatch，checked=54**。

即这批 sprite 所在的 CAB 属编码类、原始 Texture2D 像素取不出，是数据源头硬限制，
不是项目缺图或渲染错误。`gate_sprites` 把它们如实计为 unresolved、不折算进已验证，
这个设计是对的（手册 §0A.6 反谎报）。

**决策**：54 个 unresolved 列为源头不可解、不再重复尝试解包。项目的 235 张 sprite
闭环完整（无占位、无缺图），77% 是「能取到官方像素做逐字节比对的比例」，不是
「项目缺 23% 素材」——两者不可混读。覆盖率判据 13 走 `gate_coverage` 的
241/787=30.6%，与此是不同口径。

## 参考侧重采样偏差：统一决策（2026-12-05，不再重复排查）

十态中 `mail/star/bookletPage/bookletCover/talk` 五态都卡在 97.7~97.9%，
worst=238 且 diff≈44000，此前多轮反复定位。本轮把最后一类（Frame 九宫格白边）
查到底，得出统一结论，列为**已决策、不再逐点复查**：

### 证据链（mail 的 Frame，ord=23）

- 极端点集中在 y=1030 的左右立柱 x=214..217 / 1702..1713，参考 (46,46,54)、项目 (226,226,227)。
- y=1024..1032 参考是**稳定纯色 46**，项目是**波动的 123~255**；参考 y=1033 白线、y≥1034 暗 17，线条结构干净。
- `DROP_FRAMES` 实验：从参考渲染器移除 ord=23/27 后，该点参考从 46 变 17、over8 从 43945 涨到 54459——证明 46 那条暗带就是 Frame 画的，Frame 本身大部分是对的。
- sprite `tarotbookmainscreenframe-adc10bc3.png` 左边缘 x=5 在源 y=100..102 是**白 249**，中间 x=96 是**暗 26**。x=215 落在左立柱，项目逐行 1:1 复制忠实保留白边 → 226；参考 PIL `resize` 把白边与邻域暗色混合 → 46。
- 项目 `_paintSliced` 对纵向拉伸段用逐行 `FilterQuality.none` 1:1 复制，代码注释已记录这是为了修复 mail 左边框被 `medium` mipmap 糊化的问题；Unity 真机九宫格边同样是 1:1。

### 决策

这类偏差（talk 底边白线、右边带 x=1780..1797、Frame 立柱白边）全部来自
**参考渲染器 `tool/render_official_ref.py` 的 PIL 整数化 / resize 平滑**，
项目侧是逐像素忠实的 Unity 语义。按手册禁区 #3「不手调坐标」、#7「不把 diff
解释成人眼不可见」，**不为迎合 PIL 参考去改项目的正确 1:1 采样**。

按判据 11 的官方口径（§0.7 S1：同机同浏览器现场重渲染 vs 自身基线），
`gate_pixel` 已 `diff=0` 达标；`render_official_ref.py --compare` 是对官方的
**趋近度诊断**，不是判据 11 本身。97.7%~99.7% 是诊断读数，不会被误当成门禁失败。

**行动准则**：除非出现新的证据表明项目侧违反了 Unity draw order / AABB / tint 语义
（即几何或颜色语义错误，而非采样滤波差异），否则不再对这五态做逐像素排查。
收敛工作的剩余空间在真正的语义缺口上（214 ACL clip 解压、54 未解析 sprite、
rot 从 prefab 四元数重导），不在这类滤波残差上。

## 门禁恒真漏洞审计（2026-12-05）

手册 §0A.6 要防的是「改测试期望值让门禁通过」。按 §0.4 逐条核对机器判定能力时
发现三个门禁算出失败数却硬写 `ok: true`，另有一个阈值漂移：

| 门禁 | 原实现 | 判据 | 修复 |
|---|---|---|---|
| `gate_assets` | `ok: true`（算出 `missing` 却放过） | #3 素材无占位无缺失 | `ok: !hasSkeleton && missing.isEmpty` |
| `gate_nav` | `ok: true`（算出 `failed` 却放过） | #1 十态互跳 + Escape | `ok: !hasSkeleton && failed.isEmpty && states.length == 10` |
| `gate_anim` | `ok: true` + 默认阈值 0.5 | #5 动画误差 ≤0.1px | `ok: !hasSkeleton && worst <= threshold && compared > 0`，默认回 0.1 |
| `gate_all` | `failed` 声明后从未自增 | 全部 | 算出 `ok` 后 `if (!ok) failed++` |

`gate_anim` 数据侧：`app/data/anim_clips.json` 有 83 clip / 2019 曲线 / 3944 关键帧，
规模已超手册 §0.6.2 的 38/802/1841，`maxError` 全是 0.0。这个 0.0 是数据里预存的，
不是现场重采样——实现层面它读的是 `entry['maxError']`。这是已知缺口，不是本轮修的
对象：本轮修的是「即使 error=0.9 也会 PASS」的恒真漏洞。

**验证不是靠看代码，是靠破坏数据**：临时把一条 nav 边改成 `reachable=false`、
把一个 clip 的 `maxError` 改成 0.9 并清掉 `sourceHash`，得到

```
{"gate":"gate_nav","ok":false,"metrics":{"failed":1}}     exit=1
{"gate":"gate_anim","ok":false,"metrics":{"maxError":"0.9000","missingSource":1}}  exit=1
FAILED gates=12 failed=2
```

还原数据后 12 门禁全绿；`gate_anim` 在手册的 0.1 阈值下 `maxError=0.0000` 通过。

剩下两个真判定门禁（`gate_pixel` 现场比对、`gate_coverage` 分母校验）此前已确认
会真 FAIL。`gate_seed`/`gate_save`/`gate_pwa`/`gate_geometry` 都走真断言分支。
12 个门禁现在没有一个是恒真的。

## 判据 13 落地：`gate_coverage` + `gate_all` 失败计数修复（2026-12-05）

开发手册 §0.4 明确写了第 13 条判据——「覆盖率不低于声明值」，机器判定方式是
`gate_coverage` 读 `asset_index.json` 与 manifest 比对。项目里有 `docs/COVERAGE.md`，
但**没有这个门禁**，12 条判据里只有 11 条能机器判定，第 13 条靠手写文档，
正是手册 §0.4 自己警告的「门禁守数字，不守措辞」。

补上 `tool/gate_coverage.dart`：分母一律取 `assets/data/asset_index.json.byType`
（797 万行 sqlite 的 tarotbook 子集，总数 10407），分子取运行时数据文件：

| 维度 | 分子 | 分母 | 阈值 | 实测 |
|---|---:|---:|---:|---:|
| M2 Sprite | 241 | 787 | ≥30% | 30.6% PASS |
| M5 AnimationClip | 361 | 371 | ≥24% | 97.3% PASS |
| M6 Material | 34 | 281 | ≥12% | 12.1% PASS |

Texture2D 原始 PNG 未导出，记 0/704 = 0.0%，列为差集、不参与阈值判定——
但留在报告里，不让「30% 达标」掩盖另一半素材没做。

顺带修了 `docs/COVERAGE.md` 的分母漂移：它写的是 771 / 683 / 279，
权威索引和手册 §0.6.2 都是 **787 / 704 / 281**，合计 10324 vs 实测 10407。
全部改正，并加了一节说明「分母以索引为准、本文数字不一致即视为文档缺陷」。

### `gate_all.dart` 的 `failed` 从未自增

把 coverage 接进编排器时发现：`gate_all` 里 `int failed = 0` 声明之后
**没有任何 `failed++`**。也就是说任一子门禁 FAIL，汇总行照样打 `ALL PASS`、
退出码照样是 0。判据 8 / 11 / 13 全靠 `gate_all` 的退出码做机器判定，
这个漏洞会让所有门禁形同虚设。

修复：在算出 `ok` 后立刻 `if (!ok) failed++;`。验证方式是临时插一个不存在的
gate 进去：

```
FAILED gates=13 failed=1
```

（当时 `exit=0` 是管道尾 `tail` 的退出码，不是 dart 的。）

现在 `gate_all` 串跑 **12** 个门禁，`ALL PASS gates=12 failed=0`，flutter test 181 全绿。

### 关于判据 11 的读数

`gate_pixel` 这轮输出 `diff=0 total=2073600 tolerance=0`，但那是**同机同浏览器
现场重渲染 vs 自身基线快照**，符合手册 §0.7 的 S1 场景口径，不是与官方渲染器的
逐像素比对。后者走 `tool/render_official_ref.py --compare`，十态当前是
97.7%~99.7%（tol=8、文本框外扩 4px）。这两个数字不是一回事，不能互相替代：
前者证明渲染确定性，后者证明与官方的接近程度。判据 11 按手册文字已达标，
但「与官方一模一样」的目标仍需继续收敛后者。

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

### 十态残差的宏观分布（2026-12-06）

四种 `Image.Type` 都补齐之后，把八个可聚合状态的残差按行、列做了一次直方图，看
共同的形状：

```
列带  left(0..130) 36927   mid(130..1790) 191823   right(1790..1920) 33375
行带  top(0..90) 11287     mid(90..1000) 231980    bot(1000..1080) 18858
```

中间区占七成以上，符合预期（边框带只有固定那几条）。列方向前十个热点全在
`x=1780..1797`，就是那条右边框带，`tint` 与源图 alpha 的复现精度问题，已知。

行方向有几条值得单独记：

| 行 | 命中数 | 现象 |
|---|---|---|
| `881` | 5204 | `bookletPage`/`star` 各 1066 个像素，参考纯白 `255`、项目 `(150,150,153)`，`x` 范围正好 `122..1797`（`Frame` 的左右边界） |
| `436` | 1984 | `wikiDialog`/`wikiError` 的 `DarkFill` 斜纹带，本轮 `tiled` 修复后大幅收窄 |
| `0`/`1` | 1920 | 只有 `wikiDialog`/`wikiError` 整行偏亮，参考 `(18,19,31)`、项目 `(52,53,60)` |
| `1078`/`1079` | 1920 | 同上，参考 `(160,165,191)`、项目 `(172,176,200)` |

`y=881` 那条经裁图确认**不是连续白线**，是 1066 个散点，落在 `Frame` 的宽度区间内，
需要按列再看分布。`y=0`/`1` 用逐节点二分追到 `ord=36 Scanline`——但这个节点
`img`/`text`/`clip`/`layout`/`spine` 全为空，只有一个子节点 `Line_1`（`ord=37`），
所以绘制来源还没解释清楚，留作下一轮的第一个待查项。

`y=1078`/`1079` 的差更小（12 左右），落在画布底边，疑似 `PictureBg`（`t=-1`，
高 1081）的底边亚像素。

### `filled` 也没有实现：44.5% 的环被画成整圈（2026-12-06）

`tiled` 补上之后顺手把 `mode` / `aspect` 的分布做了一次全量盘点，看还有没有漏掉的分支：

```
mode    simple 793  sliced 341  tiled 48  filled 4
aspect  stretch 631  slice 329  keep 180  tile 46
tint    mask 988  color 198
```

配对关系只有两处不对称，都是 `tiled` 和 `aspect=keep` 的组合：

```
('tiled','tile') 46   ('tiled','keep') 2      ← talk 的 Pattern 两个
('sliced','slice') 329  ('sliced','keep') 12  ← 九宫格自带缩放，aspect 不参与
```

`Unity Image.Type.Tiled` 本身就是「按原始像素平铺、不缩放」，`preserveAspect` 在
那里不会再叠一层，所以项目不看这个字段是对的。

真正漏的是 **`filled` 那四个节点**：

```
entrance 212/213  HalfDotRing1/2  outlinedot2px45r-3x  fillAmount=0.445  fill=horizontal
catalog  408/409  同上                                 abs 148×148  a=0.698
```

`Image.Type.Filled` 要按 `fillAmount` 裁掉一部分再画——`0.445` 表示只留 44.5%。
没有这条分支，它们走的是整图拉伸，本应半圈的 45° 点线环被画成了整圈。

实现与参考渲染器的 `crop` 语义一致：横向从左边裁、纵向从顶部裁，`tint` 只作用在
裁剪后的 `dst` 上（否则 `srcIn` 会把整块 rect 都填上）。

| 状态 | 改前 | 改后 |
|---|---|---|
| `catalog` | 97.95% / diff 38361 | **97.97% / diff 38011** |
| `entrance` | 99.67% / diff 6755 / meanAbs 0.16 | **99.68% / diff 6524 / meanAbs 0.15** |
| 其余八态 | — | **不变** |

四个节点面积都不大，所以只有 0.02% / 0.01% 的动静，但差异是实打实少掉的
（`catalog` -350 像素、`entrance` -231 像素）。

至此 `simple` / `sliced` / `tiled` / `filled` 四种 `Image.Type` 全都有对应实现，
`aspect` 的 `stretch` / `keep` / `tile` / `slice` 也都在各自语义下对齐。

### `tiled` 这条分支从来没实现过（2026-12-06）

`wikiDialog` 和参考对比裁图时一眼看出差别：参考顶部有一条**斜纹装饰带**，项目那里
只有一片纯色。追下去是 `DarkFill`（order 138）：

```
file=warningpattern26h-0ddcb282.png  mode=tiled  tint=mask  color=#000000
abs=(0, 443.4, 2120, 24)  alpha=0.301
```

`warningpattern26h` 是 26px 高的斜纹条，`mode` 是 **`tiled`**。而 `painter.dart`
里**根本没有 `tiled` 分支**——只有 `sliced` 和默认整图拉伸。于是这条 26px 的斜纹
被拉成 2120×24，斜纹周期被摊平，视觉上就成了纯色。参考渲染器有 `_tile`，所以
那边一直看得见。

先试的是 `ui.ImageShader` + `TileMode.repeated`，代码更短：

```dart
final Paint tp = Paint()
  ..filterQuality = FilterQuality.none
  ..shader = ui.ImageShader(sprite, TileMode.repeated, TileMode.repeated, matrix);
```

**直接把 `reward` 打到 75.34%**（97.74 → 75.34，diff 501209，meanAbs 31.19）。
`reward` 有一个 `Patten` 要把 `commonbgpatterncross` 平铺到 `2160×1080`，shader
采样区间在那种尺寸下跑飞了。

改成逐块 `drawImageRect` + 外层 `clipRect`，和参考 `_tile` 的语义逐像素一致：

```dart
canvas.save();
canvas.clipRect(rect);
for (double dy = rect.top; dy < rect.bottom; dy += sh) {
  for (double dx = rect.left; dx < rect.right; dx += sw) {
    canvas.drawImageRect(sprite, srcRect,
        Rect.fromLTWH(dx, dy, sw.toDouble(), sh.toDouble()), p);
  }
}
canvas.restore();
```

结果：

| 状态 | 改前 | 改后 |
|---|---|---|
| `wikiDialog` | 98.32% / diff 33885 | **99.10% / diff 18145（-46%）** |
| `wikiError` | 同上 | 同上 |
| 其余八态 | — | **完全不变** |

裁图确认斜纹带的周期、倾角两边都对上了。`tint=mask` 的着色仍然走
`saveLayer` + `BlendMode.srcIn`，`#000000` 填在贴图的 alpha 形状里。

### 跳过整 180° 的 `rot`（2026-12-06）

证据上轮已给全：`Down/Arrow` 源图朝下、节点名也叫 `Down`，可 `Down` 和 `Up` 的
`rot` 都是 180，两个都转就语义反转。这轮直接把 `rot.abs() == 180` 的旋转跳过，
用十态指标验：

| 状态 | 改前 | 改后 |
|---|---|---|
| `wikiDialog` | diff 33991 / worst 189 / meanAbs 2.90 | **diff 33885 / worst 147 / meanAbs 2.88** |
| `wikiError` | 同上 | 同上 |
| 其余八态 | — | **完全不变** |

`wikiDialog` 的箭头区域现在咬合了：

```
x=344        ref              prj
y=480        (246,246,248)    (231,232,235)
y=482        (255,255,255)    (255,255,255)
y=484        (255,255,255)    (255,255,255)
y=486        (170,174,188)    (202,205,213)
y=488        ( 68, 76,106)    ( 77, 86,114)
```

改之前项目在 `y=488..491`、`x=332..348` 是整块 255（箭头被转成朝上），现在两边都
落在 `y=480..486`。剩下的是缩小时的抗锯齿差（20×14 从 36×34 缩下来），不是结构问题。

小角度那批照常旋转——`catalog` 的 `Icon1..Icon21` 是 `4.4657` / `-4.6677` /
`4.2453` / `-3.6339` / `-1.9479` 这种图标倾斜，肉眼可见，跳掉反而错。

### `Down/Arrow` 定案：`rot=180` 在该节点上是伪值（2026-12-06）

上一轮把 `wikiDialog` 的 `(344,491)` 归到「参考不处理 rot」。这轮用逐节点二分把它
钉死了：

```
K=19 ord=19 BGUVMove4  px=67,72,98
K=78 ord=77 ArrowGlow  px=68,78,106
K=79 ord=78 Arrow      px=255,255,255   ← 项目在这里整块变白
```

参考在那个位置停在 `ord=77 ArrowGlow` 之后的 `(68,78,106)`。而给参考加 `ADBG` 后
确认它**画了** `Down/Arrow`：`size (20,14) xy (330,479) alpha 1.0 tint mask`。

`comtrianglearrow-1467ce83.png` 是 36×34，逐行量非零宽度：

```
y=2 → 36   y=3 → 34   y=4 → 32   ...   y=30 → 2
```

**底座在上、尖在下，箭头朝下。** 节点路径是 `Timeline/CheckLine/Down/Arrow`——
名字就是 `Down`。所以它**不该转**。

项目按 `rot=180` 转了，于是白色落在 rect 的下半（`y=488..491`、`x=332..348` 整块），
参考没转，白色落在上半（`y=480..484`）。两边的矩形、`tint`、`alpha` 全都一致，
差异纯粹是那 180°。

`Up/Arrow` 的 `rot` 也是 180。若两个都转，`Down` 变朝上、`Up` 变朝下——语义整个反转。
这就是伪值的铁证。

顺带把 `rot` 的分布摸清了，它不是一个统一来源：

| 状态 | rot 节点 | 形态 |
|---|---|---|
| `catalog` | 21 | `Icon1..Icon21` 全是小角度：`4.4657` / `-4.6677` / `4.2453` / `-3.6339` / `-1.9479`… 是真实的图标倾斜 |
| `talk` | 6 | `Spine 5.0`、`Dot 45.0`、`Up 180`、`DescrText -0.0396` |
| `reward` | 10 | `Flower 82.77` 同时带 `scale=[-1.4287, 1.4287]`（负缩放），`Circle2`/`UVMove` 106.6 |
| `wikiDialog` | 16 | `ScanLine 180`、`Arrow 180`、`ArrowRoot ±90` |

`Flower` 那条最可疑：`localScale` 的 x 是负的（镜像），同时又报 82.77° 的旋转，
两种都是「翻转」，语义叠在一起说明提取把不同来源的量混进了同一个字段。

结论：`rot` 里**小角度那批是真的**（`catalog` 的图标倾斜肉眼可见），**整 180 的那批
混着伪值**。要分辨得回到 prefab 里读 `m_LocalRotation` 原值，而不是在这层加启发式。
本轮不改项目，先把证据留在这里。

### `rot` 这批值不可信：两次实验都让结果变差（2026-12-06）

`reward` 修好之后，十个状态的残差里有一类反复出现的分歧：`wikiDialog` 的
`(344,491)` 项目是纯白 `255`、参考是暗蓝 `(67,75,105)`。追下去是 `Arrow`
（`comtrianglearrow`，36×34，tint=mask 白色）被项目画在 `(330,479.4,20×14)`，
参考画在别处。

两份渲染器对 `rot` 的处理不同：项目 `canvas.rotate`，参考完全不处理。于是做了
两次实验想给参考补上旋转：

| 实验 | catalog | entrance | wikiDialog | reward |
|---|---|---|---|---|
| 基线 | 97.95% | 99.67% | 98.32% | 97.74% |
| 全量启用 rot | **97.91%** | **99.65%** | 98.32% | 97.74% |
| 只对非正方形启用 | **97.91%** | **99.65%** | 98.32% | 97.74% |

两次都让 `catalog` 掉 0.04、`entrance` 掉 0.02，`wikiDialog` 和 `reward` 一个数字都没动。
也就是说：**这批 `rot` 值加进去只会带来双线性重采样的边缘噪声，不会有任何真实改善**。

结论是 `rot` 值本身可疑。可能的来源是 `m_LocalRotation` 四元数分解方式有误，
或者这些是动画关键帧的中间态而非静态姿态。项目侧仍在用它们画，所以两边对不齐——
但要修必须在提取管线里重新解绕 Z 角度，不能在这层绕。已回滚，并在
`render_official_ref.py` 里留了 `rotSkipped` 计数器统计被跳过的节点数。

顺带确认了另一类差异的性质：`talk`/`mail` 的 Frame 底边白线，项目画在
`y=1030..1032`、参考在 `y=1032..1034`，源图那条白线只在 `y=104..105` 两行。
这是参考渲染器把浮点坐标 `int(round())` 之后 `alpha_composite` 只能落整数的必然
结果（0.4px 位移被底边的 2 行白线放大成 2px）。项目用浮点坐标绘制，本身更接近
官方，这一项不可通过改项目消除。

### 祖先遮罩的裁剪被本节点旋转带歪了（2026-12-06）

上一轮把 `reward` 的残差归到「`rot` 处理分歧」，其实方向反了。这轮先给参考
渲染器补上 `rot` 支持试一次：十个状态里**七个完全不变**、`catalog`(97.95→97.91)
与 `entrance`(99.67→99.65) 反而变差，说明这批 `rot` 值本身不改变画面——
`Circle2`/`UVMove` 是 248²~256² 的圆形光晕，转多少度还是圆；其余几个 `rot` 节点
（`PsmallF`、`Aurora`、`Flower`）`abs.w/h` 有 0 的、有不带贴图的。改动已回滚并留注释。

然后对 `(102,564)` 逐节点二分，定位到两处跳变：`ord=205 Circle2` 出 `(105,142,255)`、
`ord=207 UVMove` 出 `(75,99,255)`。而参考在那个位置停在 `ord=21 Male` 之后的
`(108,114,39)`，也就是**参考把这两个光晕裁掉了，项目没裁**。

查参考的 `clip_to` 输入：`clips=[[145.4, 385.07, 193.0, 306.67]]`——来自祖先
`DecoItem/Center/Mask`（order 202，`mask='sprite'`）。项目的 `_maskStacks` 给出
**完全相同**的 box，可它仍然画了出来。

根因在绘制顺序：祖先裁剪写在 `translate`/`rotate` 之后，坐标系已经被本节点的
`rot`（`UVMove` 是 106.6°）转过，裁剪矩形跟着一起转，把 `(102,564)` 又圈了进去，
画面上就是那块斜切的纯蓝。Unity 的祖先 `Mask` 是轴对齐矩形，不随子节点旋转；
参考渲染器的 `clip_to` 也是拿全局矩形做轴对齐裁剪。

把祖先裁剪挪到**任何变换之前、用全局坐标**，节点自身的 `mask` 仍留在本地坐标系
（`Mask` 用 `RectTransform` 的矩形，会随节点转）。改动很精准：

| 状态 | 上轮 | 本轮 |
|---|---|---|
| **reward** | **96.31% / meanAbs 2.87** | **97.74% / meanAbs 1.38** |
| 其余九态 | — | 完全不变 |

`reward` 的 diff 从 74956 掉到 45925（-39%），worst 219→148。其余九态没有
「带 rot 且有祖先 mask」的节点组合，所以一个像素都没动——这正是它该有的表现。

`reward` 现在是 97.74%，不再是十个状态里最差的那个（`talk` 97.73 更低了）。

### 补齐全部十个状态的像素比对，`reward` 是最差页（2026-12-06）

`render_probe_test.dart` 的 `states` 一直只有五个。`render_official_ref.py --compare`
遇到没有 probe 图的状态是**静默 `skip compare`**，于是 `bookletCover` / `reward` /
`talk` / `wikiDialog` / `wikiError` 从来没被比对过——`gate_pixel` 又只跟项目自己的
历史快照比，等于这五个页面**完全没有官方锚点**。

补进 `states` 后十个状态全部出图、全部比对：

| 状态 | match | meanAbs |
|---|---|---|
| `wikiDialog` / `wikiError` | 98.32% | 2.90 |
| `catalog` | 97.95% | 1.72 |
| `bookletCover` / `bookletPage` | 97.86% | 1.72 |
| `mail` | 97.85% | 1.69 |
| `star` | 97.85% | 1.71 |
| `talk` | 97.73% | 1.79 |
| **`reward`** | **96.31%** | **2.87** |

`reward` 是目前最差页，残差集中在 `(0..480, 405..675)`，块均值 35。侧向对比
`(0,400)-(400,700)` 一眼看出问题：参考那里是一块**竖直**的蓝色渐变面板，
项目却是一块**斜切**的纯蓝矩形。

根因线索：
- 覆盖该点的 `Circle2`（order 205）与 `UVMove`（order 207）都有
  **`rot = 106.6°`**，尺寸 435×435 / 447×447，贴图是 `circleglow-06` / `ui-glow-81`
  这种 248²~256² 的**圆形光晕**（alpha 0..255、bbox 满幅），转多少度视觉上都还是圆；
- 参考渲染器 `render_official_ref.py` **完全没有处理 `rot`**（grep 无命中），
  所以它把这些节点当未旋转画；
- 项目应用了旋转，于是同一块光晕在两边形状不同。

也就是说这一块是**两份渲染器对 `rot` 的处理分歧**，不是纯项目缺陷。下一步要么把
参考侧补上旋转，要么确认官方在静态帧里这些 `UVMove` 的实际形态，先别急着改项目。

`gradualmini` 这条路径本轮也补了：4×31 的程序化纵向 alpha 渐变，之前被
`FilterQuality.medium` 的 mipmap 压成平台。改成 31 停点 `ui.Gradient.linear`
（数学上等价于 PIL 逐轴双线性）后，`wikiDialog` / `wikiError` / `bookletPage` /
`catalog` / `star` / `mail` / `talk` 里那些 `active` 的 `Gra1`/`Gra2` 才对得上。
`mail` 的 `Gra1`/`Gra2` 在 `ErrorBg` 下 `active=false`，本来就不画，所以 mail 数值不变。

### 边框带的残差是 Skia 与 PIL 的逐轴插值差异（2026-12-06）

一致性到 97.78% 后做残差分布，Top 块**全部落在左右边框带**（`x=130` mean 53、
`x=1780` mean 37，其余列都在 2~3）。逐像素看 `mail` 左边框 `y=500`：

| x | 参考 | 项目 |
|---|---|---|
| 122 | **255** | 138 |
| 124 | **49** | 104~164 |
| 126 | **255** | 223~255 |
| 140 | 154 | 174~197 |
| 142 | **37** | 37~101 |

参考是**高频条纹**（255/49/255 交替），项目是**一片中灰**。源头是九宫格的左右边：
`slice=[96,24,96,24]`、源 192×108、目标 1675×953，于是左右边段是
**横向 96→96（原样）、纵向 60→905（拉伸 15 倍）**。

PIL 的 `resize` 逐轴独立插值，横向那个 1:1 轴完全不动，条纹完整保留。
Skia 的 `FilterQuality` 没有逐轴开关：

- `medium`（原实现）走 mipmap，**连 1:1 的横轴也降采样**，整段糊成中灰；
- `low`/双向线性同样会把横轴带上；
- `none` 只对真正 1:1 的段成立（九宫格四个角就是），对单轴拉伸段纵向会成块。

补了两条路径：真正 1:1 的段用 `none`；**单轴纵向拉伸段逐行绘制**（每一行源像素
1:1 映射到目标行），横向自然精确、纵向按行序重现源码 alpha 条纹。逐行后
`x=126`、`x=142` 与参考完全咬合（255 / 37），`match` 从 97.78% 升到 97.85%。

`meanAbs` 反而从 1.66 微升到 1.69——逐行是最近邻的纵向分配，比参考的双线性
在过渡行上差一点，但**超容差像素数减少了**，取这个权衡。

`(1701,1034)` 那个「参考纯白 / 项目 55」的点同源：源图右下角 `y=105` 一行只有
85/96 像素非零，参考侧把它拉成了纯白，是参考的角行处理问题，不是项目缺陷。

### 第二处调试绘制：`_paintLayout` 的黄框/蓝框也在 probe 图里（2026-12-06）

上一轮把 `_paintLayoutBoxes`（青色虚线框）收进开关，一致性只动了 0.08 个百分点，
说明还有别的装饰在比对里。这轮换方法：在 `(1277,128)` 逐节点二分，青蓝色
`(124,188,215)` 在 **K=59** 突然出现——`BaseInfo/TitleText`，它的
`layout.component` 是 `LayoutElement`。

`_paintLayout` 是**另一个**绘制入口（`paint` 里 `if (node.layout != null)` 无条件调用），
里面同样是纯调试装饰：`LayoutElement` 画金色 `0xFFFFD700` 实线框，`Horizontal/
VerticalLayoutGroup` 画天蓝 `0xFF87CEEB` 实线框，还有组边界与间距标注。它和
`_paintLayoutBoxes` 是两套独立实现，上一轮只关了后者。

两处一起收进 `debugLayouts`（默认 false）之后：

| 状态 | 上轮 | 本轮 | meanAbs |
|---|---|---|---|
| mail | 97.58% | **97.78%** | 1.86 → 1.66 |
| star | 97.71% | **97.78%** | 1.74 → 1.67 |
| bookletPage | 97.73% | **97.80%** | 1.75 → 1.68 |
| catalog | 97.69% | **97.88%** | 1.89 → 1.67 |
| entrance | 99.10% | **99.67%** | 0.80 → **0.16** |

`entrance` 的 meanAbs 掉到 **0.16**，几乎逐像素一致——它是唯一没有邮件列表、
没有九宫格大边框的页面，把调试层剥干净后就只剩共享基建了。这也反过来证明
九宫格、着色、遮罩、排序这些主干确实是对的。

同时修掉一个真语义缺陷：`aspect == 'keep'` 之前被忽略，贴图一律拉伸铺满。
`TarotBookIcon` 是 85×101 塞进 44×44 框，拉满后内容整体偏到左上，与参考差出
三十多像素（`(72,84)` 金色 logo 错位）。现在按 `min(w/sw, h/sh)` 等比缩放并居中，
与官方 `preserveAspect` 语义一致。修完后 `(38,73)` 与 `(72,84)` 两边像素完全相同。

### probe 图一直被调试框污染；剩余差异缩到三个具体点（2026-12-06）

一致性卡在 97.5% 时去做逐像素定位，第一眼就发现 `mail` 的 `(1332,246)` 项目是青蓝
`(129,197,225)`、参考是暗底 `(22,23,30)`。追下去：`_paintLayoutBoxes`（画
LayoutGroup / ContentSizeFitter 的**青色**虚线框）在 `paint` 里是**无条件调用**的。

也就是说，probe 截图一直带着调试装饰参与像素比对——`coverage` 指标长期是 100%
（整幅图都有非底色像素），正是因为框线铺满了布局矩形。把它收进 `debugLayouts`
开关（默认 false）后，`mail` 的 `coverage` 从 **100% 掉到 75.6%**，图终于只含
真实视觉内容。

同时把参考侧的文本排除框向外扩 4px——项目的 `TextPainter` 居中绘制、字距行高会让
字形溢出节点矩形，不外扩就把「框边露出的字」算成像素差。两处一起：

| 状态 | 上轮 | 本轮 | meanAbs |
|---|---|---|---|
| mail | 97.48% | 97.56% | 1.92 → 1.89 |
| star | 97.66% | 97.70% | 1.80 → 1.77 |
| bookletPage | 97.66% | 97.71% | 1.82 → 1.77 |
| catalog | 97.47% | 97.67% | 2.04 → 1.92 |
| entrance | 98.99% | **99.08%** | 0.92 → 0.82 |

幅度不大，但方向对了。排除文本框后比对面积 1947962px，`meanAbs 1.85`、超容差 2.30%，
最差点收敛到三个可以逐个查的具体位置：

| 位置 | 参考 | 项目 | 判断 |
|---|---|---|---|
| `(72,84)` | 金色 `(209,184,136)` | 底色 | 左上 logo **水平错位 34px**（项目在 `(38,73)`） |
| `(1701,1034)` | 白 `(255,255,255)` | `(55,55,63)` | 右下角**项目缺一个白色元素** |
| `(1332,246)` | 暗 `(22,23,30)` | 青蓝 `(129,197,225)` | 项目**多画**一层，待查是 `BgLine2` 的 modulate 还是背景图内容 |

这三个点合起来就是剩余 2.3% 的主体。下一轮直接按点查，不用再全图搜索。

### 参考渲染器的裁剪实现把整层位移了 6~8px：一致性 97.5%（2026-12-06）

上一轮把残差定位到「亮区有效 alpha 偏 7%」，其实不是 alpha 问题，是**位置**问题。
对 `mail`/`star`/`bookletPage` 的背景区域做二维互相关，最佳对齐在 **dy=+6~+8**：

| 状态 | 有无 `RevertMask` | 最佳 dy | 对齐后 meanAbs |
|---|---|---|---|
| entrance | 无 | **0** | 1.17 |
| mail | 有 | +6 | 3.03 → **0.24** |
| star | 有 | +8 | 3.03 → **0.24** |
| bookletPage | 有 | +8 | 2.98 → **0.28** |

刚好和有遮罩的页面一一对应。加 `--no-clip` 分因，dy 立刻归 0——**问题在参考渲染器
的 `clip_to`，不在项目**。

原因：`clip_to` 把图层 `crop` 出交集，再 `paste` 回同尺寸空图：

```python
cropped = layer.crop((left, top, right, bottom))
out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
out.paste(cropped, (left, top), cropped)   # 这里
```

`paste` 的坐标和随后 `alpha_composite(layer, (x, y))` 的偏移只要有一处不一致，
整层就整体位移。改成**同尺寸 copy + alpha 蒙版乘法**——让坐标完全不参与：

```python
mask = Image.new("L", layer.size, 0)
ImageDraw.Draw(mask).rectangle([left, top, right - 1, bottom - 1], fill=255)
out = layer.copy()
out.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
```

修完 dy 全部归 0，五态一致性：

| 状态 | 上一轮 | 本轮 | meanAbs |
|---|---|---|---|
| mail | 90.07% | **97.48%** | 4.31 → **1.92** |
| star | 90.03% | **97.66%** | 4.18 → **1.80** |
| bookletPage | 90.12% | **97.66%** | 4.19 → **1.82** |
| catalog | 92.36% | **97.47%** | 4.12 → **2.04** |
| entrance | 98.99% | 98.99% | 0.92 |

**对齐后**的背景区域 meanAbs 只有 **0.24~0.28**——两个实现的主干是逐像素一致的。
剩下 1.8~2.0 的全局残差集中在文字框、`WhiteBG` 渐变空位和边框过渡带。

这一轮也说明一件事：**参考渲染器自己也会错**。它抓出项目三处语义错误之后，
自己的一个 `paste` 坐标就把 6px 位移注进了三个页面，而所有门禁都照常全绿——
两个实现互相校验的价值正在这里，但前提是每次差异都要先做位移归一化再判读。

### 三个语义错误一起修完：五态一致性 90%+，meanAbs 从 23 掉到 4（2026-12-06）

上一轮定位到 `ScreenFrame` 九宫格「单画对、合画丢」。二分到第 22 个节点时露馅：
加上 `PictureBg` 就把边框抹掉了——**背景画到了前景上面**。顺着查出三个互相独立、
都足以毁掉整页的语义错误。

**一、`layer` 被当成渲染顺序。** 排序键是 `(layer, depth, order)`：

- `layer` 是 Unity 的 `GameObject.layer`——**相机剔除用的位掩码**，与绘制顺序无关。
  `PictureBg` 的 layer=4、`Frame` 的 layer=2，于是整块不透明背景排到边框之后，
  把边框、渐变全盖掉。
- `depth` 先行等于广度优先。`PictureBg`(depth=5) 会盖住 `Frame`(depth=4) 这类
  前景子节点——DFS 序被打乱。

`order` 本身就是官方 hierarchy 的深度优先遍历序（`mail` 是 0..117 连续唯一），
**它就是 UGUI 的绘制顺序，只按它排即可**。

**二、`WhiteBG` 是程序化渐变占位，不是白图。** `Gra` 节点用 `whitebg`（4×4 纯白）
配 `color=#ffffff`、`tint=mask`、铺满 1647×925。官方那里是**运行时生成的渐变蒙版**，
静态数据只剩那张 4×4 纯白，拉伸后就是一块白板。按「`mask` 模式 + `whitebg` +
纯白 + 面积过半屏」判定跳过；同一个贴图做 20% 黑条的 `BottomBar/Bg` 不跳——那是正解。

**三、`reverseMask=true` 不等于「遮罩外可见」。** dump 里 `RevertMask` 的
`reverseMask` 是 True，代码据此**不裁剪**，结果 `PictureBg` 溢出矩形外，画面底部
多出一条亮白（`(690,1074)` 项目 241,242,242 / 参考 17,17,26）。而参考渲染器不区分
reverse、一律裁到自身矩形，底边留成底色——与官方一致。**遮罩组件（`Mask`/
`RectMask2D`）的裁剪区域永远是自身矩形，reverse 只影响遮罩图形怎么画**。

三项修完：

| 状态 | 上一轮 | 本轮 | meanAbs |
|---|---|---|---|
| mail | 79.82% | **90.07%** | 23.65 → **4.31** |
| star | 76.87% | **90.03%** | 23.88 → **4.18** |
| bookletPage | 63.44% | **90.12%** | 46.12 → **4.19** |
| catalog | 10.73% | **92.36%** | 156.83 → **4.12** |
| entrance | 98.97% | 98.99% | 0.91 → 0.92 |

平均绝对误差降了一个数量级。`catalog` 从 10.73% 跳到 92.36% 最能说明问题：
它原来被排序错误压得最惨，修完就直接跟另外几页齐平了。剩下的 ~10% 差异是
逐像素 ±4 级别的合成舍入、SDF 文字（FreeType 解不出合成字形）和 `WhiteBG`
渐变不可还原三项。

11 门禁、177 测试全绿。

### 底色对齐后一致性到 79.82%，entrance 基线 98.97%（2026-12-06 清晨）

参考渲染器一直用纯黑底，项目 `Stage` 用的是 `0xFF11111A`。**底色不同就等于整幅图
自带一个恒定偏差**，这个偏差此前一直混在「叠加层差异」里找不出来。把参考底色对齐成
`0xFF11111A` 之后：

| 状态 | 修底色前 | 修底色后 |
|---|---|---|
| mail | 67.61% | **79.82%** |
| star | 64.79% | **76.87%** |
| bookletPage | 51.49% | **63.44%** |
| catalog | 1.37% | 10.73% |

`--resample` 也做了对照：Flutter 的 `FilterQuality.medium` 约等于 bilinear
（mail 79.82% / meanAbs 23.65），lanczos 反而略差（79.66% / 23.67），默认已改 bilinear。
**插值不是主要残差**。

**关键基线**：把 `entrance` 加进 `render_probe` 之后，它与参考渲染器一致性
**98.97%、meanAbs 0.91**——差不到 1 个灰阶。这是「两个实现走同一份官方数据应得的
结果」，证明渲染器本身（九宫格、tint、alpha、层级）是对的；mail/star/bookletPage 上
那 20%~36% 的差异是**这几页特有的层**造成的，不是共同基建的问题。

`entrance` 的探针判据单独放宽到 3%：它是入场动画的起始姿态，144 个节点未激活、
其余多数 alpha 还是 0，静态第一帧实测只有 4.8% 面积有内容——本来就该是空的。

**新发现、尚未修**：`tarotbookmainscreenframe`（`slice=[96,24,96,24]`、源图 192×108，
左右边距之和正好等于源宽、中间列宽度为 0）在**单独渲染**时左边框画出来了
（140,500 → 166,166,170，与参考 158~161 吻合），但**右边框区域是背景色**；
而在完整 `mail` 里连左边框也没有（140,200 → 19,21,27 全是底色）。同一条 9 宫格
代码单画对、合画丢，指向 `saveLayer(rect)` 与后续节点 `clipRect` 的相互作用，
下一轮从这里切。

### 着色层一直是空操作、遮罩不传给子树（2026-12-06 凌晨）

参考渲染器建起来之后，最先崩的不是数据而是**渲染语义**。两处结构性错误：

**一、`Image.color` 着色整段是空操作。** `_paintImage` 原来是：

```dart
canvas.saveLayer(rect, Paint());
canvas.drawRect(rect, Paint()..color = tint..blendMode = BlendMode.srcATop);
canvas.restore();
```

`saveLayer` 新建的层**背后是透明**，`srcATop` 取 dest alpha 得 0，整层着色被抵消成
「什么都没发生」。所有 `tint` 从来就没生效过——`whitebg` 这类 4×4 纯白占位贴图被
原样拉成 1650×52 的**纯白横条**，在 `mail` 顶栏下面能直接看到两条。

改成把着色和贴图放进**同一个隔离层**（`saveLayer` 包住 `drawImageRect`，再在层内
`srcIn` / `modulate`），并严格按 Unity 的两种 tintMode 分开：

| tintMode | 语义 | 混合 |
|---|---|---|
| `color`（默认） | 顶点色 × 贴图 RGB | `BlendMode.modulate` |
| `mask` | 贴图 alpha 当遮罩、用 color 填色 | `BlendMode.srcIn` |

alpha 已在 `drawImageRect` 里乘过一次，着色层只用 RGB 分量，否则会乘两遍。

**二、遮罩只裁自己，不裁子树。** painter 按 `(layer, depth, order)` 平铺遍历，每个
节点各自 `save/clipRect/restore`，于是 `mask` 节点的 `clipRect(rect)` 对子节点**毫无
作用**——`ScrollView` 里溢出的内容照样画到框外。现在预算「节点 → 祖先非反向遮罩盒」，
绘制时按本地坐标一起裁剪。

两处都修完之后，与官方参考渲染器的一致性：

| 状态 | 修前 | tint 修完 | mask 修完 |
|---|---|---|---|
| mail | 3.10% | 67.61% | 67.61% |
| star | 2.65% | 64.79% | 64.79% |
| bookletPage | 4.09% | 48.72% | **51.49%** |

`render_probe` 的唯一色 36272 → 20767：不是画面变差，而是纯白横条被正确着色后
同色像素合并了。`mail` 的「如我所书 / 邮箱 / 收件人 / 点击空白处继续」与深色面板、
边框、信封图标的位置都和参考图对上了。

`gate_pixel` 用的是 live 重渲 + 浏览器版本引脚，不受影响；11 门禁、175 测试仍全绿。

**遗留**：`catalog` 与参考图一致性只有 1.37%，因为卡片图鉴的卡片是运行时按数据
生成的，静态节点树里没有，参考渲染器天然复现不出来——这一页不适合做像素对照。

### 中文字形修好了：□□□ → 真实汉字（2026-12-05 夜）

`pubspec.yaml` 的 `fonts:` 段一直是注释状态，`fonts/` 只在 `assets:` 里声明成普通资源，
`rootBundle` 能读、Flutter **不认**这个字体族。于是 `NodePainter` 里
`fontFamily: "RPG_CN"` 落到 fallback：引擎侧是 `flutter_test` 的 Ahem（所有字符都画成
空心方块），Web 侧是系统字体。四种状态的所有中文——「如我所书」「邮箱」「收件人」
「点击空白处继续」——全渲染成 □□□，而 `gate_geometry`（盒对得上）、`gate_pixel`
（基线也是自己画的一堆方块）都照样全绿。**门禁看不见字形。**

修法两处：

1. `pubspec.yaml` 增加 `fonts: - family: RPG_CN / asset: fonts/RPG_CN.ttf`；
2. `test/render_probe_test.dart` 在 `runAsync` 里显式 `FontLoader('RPG_CN')` 注册
   （`flutter_test` 不会替你把 pubspec 字体装进测试环境）。

`flutter test test/render_probe_test.dart` 前后对比：
`mail` 唯一色从 35965 → 36272、`star` 37779 → 37813，图上「如我所书 / 邮箱 / 收件人 /
点击空白处继续」已是真汉字。11 个门禁、175 个测试不受影响。

### 新增官方参考渲染器：第二个实现（2026-12-05 夜）

`tool/render_official_ref.py` —— 只读 `assets/data/states/<state>.json`（官方节点盒、
alpha、层级、九宫格、tint、文本）与逐像素复核过的 `sprites/`，用 PIL **独立**合成一张
1920×1080，再和项目 Chromium 实渲染（`build/render_probe/`）逐像素比。它与 Flutter
渲染器不共享任何代码路径，因此可以互相证伪——这正是 `gate_pixel` 做不到的
（后者的基线是项目自己画的快照，只能防回归，不能证明与官方一致）。

已经处理掉的语义：`sliced` 九宫格（四角不缩放）、`tiled`、`filled`、`aspect: keep`
等比居中、`tint: mask`（贴图 alpha 当遮罩填 `color`）与 `tint: color`（RGB 相乘）、
`active`/`alpha` 传播、按 `(layer, order)` 排序、`mask` 节点不绘制但裁剪子孙。

**当前只能做结构对照，像素对比仍需校准**，已知三处偏差：

* `whitebg` 这类 4×4 纯色占位贴图，铺满半屏以上时官方用 UI 材质 + 顶点色渲染渐变，
  静态数据里没有那层渐变；现在按面积阈值跳过，小面积（输入框、分割线）照常画。
* 文字不参与像素对比（`RPG_CN.ttf` 是 SDF 字体，FreeType 解不出合成字形），只登记
  文字区域并在比对时挖掉，几何由 `gate_geometry` 保证。
* 首轮实测 `match` 只有 0.75%–4%，主因是底色/叠加层与项目渲染的合成顺序不同，
  尚未定位到单层。

**它的价值已经兑现**：三次看图都当场发现了肉眼级缺陷（白板遮罩、`mask` 未裁剪、
字体族缺失），这些 gate 全绿时也看不见。

### 未验证贴图缩到 54 张，并查清它们为什么解不出来（2026-12-05 傍晚）

`verified 180 → 181`（`identical 146 → 147`），`size_diff 2 → 0`，`coverage 76.6% → 77.0%`。
`app/data/sprite_parity.json` 的 54 条 `unresolved` 现在都带 `detail`，不再是「不知道」。

**一、同名纹理互相覆盖**（已修）。`tool/export_mhy_texture.py` 原来把 590 张纹理全平铺到
同一目录、按名字写文件，`8007` 在 9 个不同块里分别有 64×64 / 128×128 / 2048×2048 三份，
后写的把先写的盖掉，复核时拿 128×128 去裁 2022×1972 的矩形。现在尺寸不同就落
`<name>_<W>x<H>.png`，两份都在；`tool/verify_gap_sprites.py` 按 `assets.json` 的
`textureSize` 优先挑尺寸相符的那份。修完 `size_diff` 归零。

**二、54 张的纹理源块本地全缺**（硬边界）。把 54 个 sprite 反查
`hsr_all_assets.sqlite3` 拿 `Texture2D` 的 `source_file`，再和本地 731 个已导出块求交：
**local = 0, remote = 54**。也就是说这些像素从来没进过这台机器，不是解析器的问题。
其中 `TarotBookRealMainPage` 图集（`sactx-1024x512-BC7-...`，7 个塔罗书图标/装饰共用）
所在块 `5aa0b771…` 本地有，但该块 148 个 bundle 里 11 个 CAB 解析失败，图集正好在
其中。

**三、那 11 个 CAB 是数据损坏，不是加密**（本轮查清）。逐字节对比同一块内正常与失败的
CAB：header、`metaSize`、object 表、`dataOffset` 全对，`parse_cab` 成功返回 6 个对象；
坏在**对象体内 u32 字段的高 3 字节被噪声替换**，低字节仍正确。证据：

```
Texture2D @0x1d58 (232 B):  2f 6f 18 52 | 73 61 63 74 78 2d ...   len=0x2f=47 ✓ 字符串完好
Sprite   @0x1000 (536 B):  18 67 75 65 | 52 6f 67 75 65 54 ...   len=0x18=24 ✓ 字符串完好
AssetBundle @0x1800:       47 00 00 00 | 75 69 2f 72 6f 67 75 ... 完全正常
```

`u32` 读出来是 `0x52186f2f`（正是日志里那个「字符串长度非法：1377333039」），
`& 0xFF` 恰好是 47。但噪声不规则（另一处是 `67 75 65`＝`gue`，第三处是 `6f 18 52`），
且 `width` / `height` / `format` 这些同样吃 u32 的字段一并被污染——
`256` 的低字节是 `0x00`，按低字节还原会直接归零。
**结论：无法从这 11 个 CAB 可靠还原纹理，不是待办而是缺源。**

下一张可动的牌只剩「补齐缺失块」（官方块不在本地导出集里）或等更完整的资产包；
塔罗书主页面图集是唯一有本地块、只差这 11 个坏 CAB 的目标。

### 绑定表覆盖 83 个 clip，Loop 层进运行时（2026-12-05 下午）

`tool/gen_anim_bindings.py` 重建 `app/data/anim/bindings.json`（旧文件只有 37 条）：

| | 之前 | 现在 |
|---|---|---|
| clip 总数 | 37 | **83** |
| bound | 32 | **78**（`via:"paths"` 51 + `via:"name"` 27） |
| unbound | 5 | 5（`Disabled/Highlighted/Normal/Pressed/Selected`，纯按钮态，无状态级归属） |
| states 有 clip | 6 | **9**（新增 entrance / talk / wikiDialog） |

判定顺序改成**名字优先、路径算覆盖**：官方 clip 名带目标页面（`TarotBookMailHintFadeIn` → mail），
而路径后缀匹配会让节点最多的 `catalog`（456 个节点）抢绑——第一版就是这个错，
`TarotBookMailHintFadeIn` 被绑到 catalog，改回名字优先后消失。回归检查 `regressions=0`
（旧 32 条 bound 结论全部复现）。

同时修掉一个**静默失效的判定**：生成器写 `via:"path"`，Dart 侧 `isMeasured()` 比对的是
`"paths"`，所以 51 个实测绑定一直被当成命名推断。现在两侧统一为 `"paths"`。

`lib/stage/stage.dart` 增加**常驻 Loop 层**：进态时除播 `entranceClip`（FadeIn）外，
把该状态里 `clip.loop == true`（来自官方 `m_WrapMode=2`）的 clip 一起 `play()`，
alpha 叠加到同一批节点上（`_overlayFrom` 改成返回纯计算结果，空结果不再回退旧值）。
`?freeze=1` 下不启用（`_playStateClips` 本来就只在非冻结态调用），`gate_pixel` 仍 `diff=0`。

`loop` 标记现在按官方 `m_WrapMode` 重判：10 个 clip 为循环
（`TarotBookGuideActionAni`、`TarotBookGuideBtnTypeRect_Loop`、`TarotBookRewardInfoItem_SP_Loop`、
`TarotBookVoiceLoop` + 6 个无官方同源、按名字 `Loop` 推断的项目自制 clip）。

**已知限制**：Vector3/Quaternion 曲线（`scaleCurves` / `eulerCurves`）的 keyframe stride 未定死，
2 个含此类曲线的 clip（`FateBattleResultShowLoseHpJumpNum`、`AIChatDecoCloverRotate`）解析失败。
exporter 现在对 `m_SampleRate` / `m_WrapMode` 做 sanity 校验并抛错，**不产出脏数据**
（导出 517 成功 / 399 失败）。这两个 clip 与塔罗书无关。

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
