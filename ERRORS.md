## R-AMP-19（英文文档里的数字从未被校验）→ 根因：`gate_doc_numbers` 的正则全是中文措辞（`个门禁`、`个测试`、`个状态`），`README_EN.md` 用 `187 tests`、`30 gates` 这类英文写法，一条都匹配不到 → 正确做法：补英文正则 `(\d+)\s+tests` / `(\d+)\s+gate scripts` / `(\d+)\s+gate invocations`

现象：把 `README_EN.md` 里的 `187 tests` 改成 `999 tests`，`gate_doc_numbers` 报 `ok: true`、`numbersChecked=32 个事实数字全部与现场一致`。而那个 `187` 本身就是过期值（现场 225）。文档里的数字门禁只覆盖了中文文档。

修复：补三条英文正则后 `numbersChecked` 32 → 35，同一破坏变成 `README_EN.md:65 声明 tests=999，现场为 225` exit=1。

## R-AMP-19（`README_EN.md` 三处数字长期过期）→ 根因：上一项的同一原因，英文措辞不被校验，于是没人发现 `187 tests`（现场 225）、`30 gates`（现场 34 个脚本）→ 正确做法：随正则一起修正

现象：`README.md` 101 行 / `README_EN.md` 92 行，英文版还缺「素材从本机客户端解包」这条关键说明（仓库不含素材）。

修复：补齐五个子节（依赖/素材/门禁/运行/发布构建），三处数字改 225 / 34 / 37。

## R-AMP-05（S2 自回归从未在常规流程里跑过）→ 根因：`_order` 里 `gate_pixel` 只出现 s1（默认）与 s3，**没有 `--scene s2`**。手册 R-AMP-05 原文「S1/S2 差异率必须 = 0」是两条并列要求 → 正确做法：`_order` 补一条 `--scene s2`

现象：手动 `gate_pixel --scene s2` 是 `diff=0 total=2073600`，能过，但没人跑。catalog 的像素回归从来没被常规流程检查过。这是「强制要求被藏在可选参数后面」的第三个实例（前两个：`--fail-fast` 默认 false、`--scene s3` 未接入）。

修复：接入后 `gate_pixel` 跑 s1/s2/s3 三次。破坏测试：改 `test/baseline/pixel/catalog.png` 一个像素 → `diff=1` exit=1。

## R-AMP-05（`pixel_result.json` 里的 sha256 字段无人读取）→ 根因：`gate_pixel` 走 `pixel_baseline.py --check` 做逐像素比对，**从不看清单里的摘要**。改 `states.catalog.sha256` 为 64 个 0，`--scene s2` 照样 `diff=0` PASS → 正确做法：对每个 baseline PNG 现场算 sha256，与清单记录比对

现象：`pixel_baseline.py` 的 docstring 自称「一份带 sha256 的清单」，但那个值从来没被验证过。自报字段不被检查，就只是装饰。

修复：加摘要校验后，改 json 的 sha256 → `digestMismatch=1` exit=1；改 PNG 一个像素 → 同样 exit=1（逐像素与摘要两条路都能抓）。

## R-AMP-01/19（手册要求的 fail-fast 被写成可选开关）→ 根因：`gate_all.dart` 里 `final bool failFast = args.contains('--fail-fast')`——默认 false，于是每次都跑完全部 36 项（61 秒）才报错。而手册第 1332 行写的是「**任何一步非 0 立刻停**，不继续跑后面的。理由：`pixel` 要起浏览器、要 3 分钟，前面 7 步只要 20 秒。让快速失败先失败」→ 正确做法：默认 fail-fast，`--all` 显式要求跑完

现象：把首项 `gate_acceptance` 弄红（改 `lib/sim/prng.dart` 未 seal），默认运行仍跑满 61 秒、报 `failed=6`。手册那条要求被判读成了「一个建议」。

修复：`failFast = !args.contains('--all')`。同一破坏下默认只输出 2 行（1 个 FAIL + 汇总）就停；`--all` 仍能给出完整失败清单。

## R-AMP-05（S3 分支写好了，但 `gate_all` 从不跑它）→ 根因：`_order` 里是 `('gate_pixel', <String>[])`，无参数即默认 `--scene s1`。上一轮补的 S3 冒烟（十态可打开 / 不碎图 / 布局不炸）只在手动调用时才执行 → 正确做法：`_order` 增加一条 `--scene s3 --reason …`

现象：这是「门禁恒真」的两个连续阶段——先是分支空着（上轮），补好之后又没接进常规流程。`gate_all` 绿了不代表 S3 检查跑过。

修复：接入后 `gates` 35 → 36 项调用。依赖缺失测试：藏起 `test/render_probe_test.dart` 时 S3 报「只渲染出 0/10 个状态」exit=1。

## R-AMP-19（文档数字把「脚本数」与「调用次数」混成一个指标）→ 根因：`gate_doc_numbers` 的两条正则 `gates=(\d+)` 与 `(\d+)\s*个门禁` 都映射到同一个 `gates` 事实，而 `gates` 取的是 `_order` **条目数**。文档里「35 个门禁脚本」这类**正确**表述被当成过期数字 → 正确做法：拆成 `gates`（条目数 36）与 `gateScripts`（去重脚本数 34），后者用负向断言 `(?!脚本)` 区分

现象：拆分后立刻暴露真相——文档里的「35 个门禁脚本」**一直就是错的**。`_order` 里 `gate_seed`（默认 / `--frozen`）与 `gate_pixel`（默认 / `--scene s3`）各出现两次，去重后是 34。此前 35 恰好等于当时的 `_order.length`，两条正则撞在一起把错误盖住了。

修复：文档 7 处改为 34 个脚本 / 36 项调用。

## R-AMP-09（`gate_seed` 默认分支一次模拟都没跑）→ 根因：`finals` 读的是 `seed_vectors.json` 里静态的 `ending` 字段，`sha256Hex(finals.join('|'))` 哈希的是**那个文件的内容**，然后声称「同种子同参数必得同一结局」 → 正确做法：现场跑 `gate_sim.py` 取真实哈希，与 json 的 ending 逐条对齐

现象：改 `lib/sim/prng.dart` 的真实常量 `BF58476D1CE4E5B9 → …B8`，hash 前后完全相同 `56c320b8…`、`ok: true`；改 json 里的 ending 一个字符，hash 立刻变 `856e1e5c…`。它验的只是「这个文件没被手改」。真正的现场模拟在 `tool/gate_sim.py`（10 种子 × 100 次同哈希），`gate_seed` 从未调用它。

修复：默认分支委托 `gate_sim.py --runs 10`，把现场哈希与记录逐条比对。改真实 PRNG 常量后 `mismatched=9` exit=1；改 json ending 后 exit=1；正常 exit=0（`liveRuns=10 mismatched=0`）。

## R-AMP-19（测量陷阱第三次踩：破坏测试打空靶）→ 根因：第一次做破坏测试时 `sed s/0xFFFFFFFF/0x7FFFFFFF/` 改中的是**注释里的** `0xFFFFFFFFFFFFFFFF`，不是代码常量，于是「改 PRNG 后 hash 不变」这个结论一度看起来像新发现的空壳 → 正确做法：改之前先确认目标串出现在代码行而非注释行

现象：`prng-tamper exit=0`，差点据此宣布门禁失效。

修复：改用真实常量后 `mismatched=9` exit=1。教训与之前 `0x9E3779B9` 那次相同——破坏测试打空靶会得出反向结论。

## R-AMP-05（S3 分支恒真：`ok: true, diff: 0, total: 0` 直接返回）→ 根因：`gate_pixel` 里 `if (scene == 's3') { cli.report(ok: true, ...) }`——不验任何东西。手册 §0.7 的 S3 行写的是「不做像素判定，**只验『能打开、不碎图、布局不炸』**」，三件事一件没做 → 正确做法：必须带 `--reason`（≥8 字符）+ 跑十态渲染探针验「能打开」+ 验每态 nodes>0、images>0 + 无加载异常

现象：`--scene s3` 无条件 PASS。手册禁区 6（第 589 行）点名的手法正是「解释这点差异看不出来」，处置是「定位到具体坐标或改判为 S3 并写理由」——而改判 S3 既不要求理由也不验任何东西，想逃掉像素门禁把参数从 s1 改成 s3 就行。

修复：加理由强制 + 冒烟。无 `--reason` exit=2；理由 7 字符 exit=2；正常 exit=0（`states=10 nodes=2983 images=478`）。

## R-AMP-05（S3 的「不碎图」验的是另一份图）→ 根因：`test/render_probe_test.dart` 用 `File('sprites/$rel')` 相对**仓库根**读图，而运行时用 `app/assets/sprites/`。两份各 253 个文件、内容相同，平时看不出差别 → 正确做法：S3 额外静态校验十态 json 里每个 `img.file` 在 `app/assets/sprites/` 下真实存在

现象：把 `app/assets/sprites/ui-whitebg-8299e898.png` 移走（catalog 有 204 处引用），探针照样 `images=478` PASS。

修复：加运行时目录存在性检查后同一破坏 exit=1，报「缺 1 张被引用的图（首个：ui-whitebg-8299e898）」。

## R-AMP-18（台账只收 `.dart`/`.mjs`，30 个 `.py` 一个都没有）→ 根因：`_sealedFiles` 的过滤器是 `endsWith('.dart') || endsWith('.mjs')`。而 `verify_anim_curves.py` / `verify_save.py` / `gen_geometry_data.py` / `render_official_ref.py` 这些**就是判据本体**——门禁只是壳子，真正的计算与断言在 Python 里 → 正确做法：`.py` 纳入封存。理由与当初把 `.mjs` 纳入完全相同（`audit_no_screenshots.mjs` 是 R-AMP-14 的唯一判定入口），同一条道理只落在一半文件上等于没落

现象：往 `tool/gen_geometry_data.py` 追加一行注释，`acceptance --verify` **exit=0**；改 `verify_save.py` 的断言同样无痕。

修复：台账 122 → **152** 文件（+30 py）。抽测 `gen_geometry_data.py` / `verify_save.py` 篡改均 exit=1。

## R-AMP-06（几何门禁比对的是陈旧快照，源改了看不见）→ 根因：`gate_geometry` 读 `app/data/geometry_abs.json` 与 `geometry_measured.json` 两份**预生成快照**，而 `app/data/states/*.json` 改动后不重跑生成器，快照就还是旧账。破坏测试：把 `entrance.json` 根节点 `abs.w` 从 1920 改成 1950 → 门禁仍报 `maxError=0.0000` PASS → 正确做法：比对前现场重跑 `gen_geometry_data.py`（已验证幂等，重跑 md5 不变）

现象：`abs-tamper exit=0`，PASS 输出与未篡改时一模一样。

修复：改成现场重算后同一破坏 exit=1，报 `FAIL geometry_data nodes=2886 states=10 maxError=30`。

## R-AMP-19（生成器输出 `PASS` 却 exit 1）→ 根因：`gen_geometry_data.py` 无论 `worst` 多大都打印 `PASS geometry_data ... maxError={worst}`，最后才 `sys.exit(0 if worst <= 1.0 else 1)`——状态词与退出码相反 → 正确做法：状态词按 `worst <= 1.0` 分流

现象：超阈值时输出 `PASS ... maxError=30.0000` 而退出码 1。任何按 `PASS` 字样判断的人都会被骗过去，这也正是 R-AMP-19 说的「模型的通过不算证据」的机器版。

修复：改成 `status = 'PASS' if worst <= 1.0 else 'FAIL'`。

## R-AMP-19（豁免的第二个洞：有引号也要行内有关键词）→ 根因：收紧第一版写成 `if (contextQuoted && _phraseIsQuoted(...))`，仍要求行内出现 `禁止`/`违规`/`R-AMP-19` 才承认引号——正常写作「让任何「大概没问题」合法化」明确在谈论这个说法，却因行内没有禁令词被判违规 → 正确做法：引号包裹本身就是引述证据，去掉 `contextQuoted` 前置条件，`_quoted` 关键词表随之删除

现象：`PROGRESS.md:871` 报违规，而那行写的是 `让任何「大概没问题」合法化`——引号齐全。

修复：删掉前置条件后豁免 6 → 9（全部由引号构成），三组验证方向正确：无引号伪装 exit=1、无引号裸禁令 exit=1、带引号引述 exit=0。

## R-AMP-19（引述豁免只看「行内有没有规则编号」）→ 根因：`gate_evidence` 的软表述豁免判据是 `_quoted.any(line.contains)`，只要行内出现 `R-AMP-19` 字样就豁免——**软表述仍在裸奔**也能过。挂个规则编号就能让任何「大概没问题」合法化，恰好废掉这条规则本身 → 正确做法：软表述必须真的处在引号/引用块内（`「」`/`""`/`\`\``/`>`），且支持跨行引述

现象：往 `docs/COVERAGE.md` 追加 `按 R-AMP-19 的说法，这里应该可以，大概没问题。` → **PASS**（`exempted` 6→7）。

修复：加 `_phraseIsQuoted(prev, line, hit)`——只认把软表述本身包住的那对引号。同一破坏 exit=1，而真引述「手册禁止『应该可以』这类表述」仍豁免。收紧时踩了一次误报：`STATUS.md:1170` 的 `#7「不把 diff / 解释成人眼不可见」` 是跨行引述，开引号在上一行，已支持跨行。

## R-AMP-22（`uiLabeled` 查的是整文件子串，不是界面标注）→ 根因：`gate_canon` 只做 `about.readAsStringSync().contains('本作设计')`——**整份文件任意位置出现这五个字就算过**，它证明的是「文件里有个词」，不是「界面上有标注」 → 正确做法：结构化字段 `designNote` 非空 + 该字段值本身含关键词 + `lib/` 里确有代码读它并渲染

现象：把 `designNote` 整个删掉、另加无关字段 `{"unrelatedField": "本作设计"}`，门禁照样 PASS（`uiLabeled=true`）。

修复：三件事缺一不可。破坏测试三组（无关字段塞词 / 改措辞 / 删消费者）全部 exit=1。

## R-AMP-20（「可粘贴命令」只是数非空行）→ 根因：`gate_handoff` 在围栏代码块里 `commands++` 计非空行，`commands >= 2` 即过——不检查命令是否真实存在 → 正确做法：按 `&&`/`;`/`|` 切段，每段首 token 必须属于已知可执行命令集，或是真实存在的仓库内 `./path`

现象：把两条真命令换成 `nonexistent_cmd_alpha --flag` 与 `nonexistent_cmd_beta --flag`，门禁 PASS（`commands=2`）。R-AMP-20 的原话是「没有『下一条命令』就算未完成」，而复制过去跑不起来的东西不算下一条命令。

修复：加白名单 + 路径存在性判据。破坏测试（假命令 / 只留 1 条）exit=1。补白名单时踩了一次误报：管道后的 `tail` 不在集合里，需按 `|` 切段后逐段检查。

## R-AMP-17（门禁读自报的 maxError，44/83 从未验证）→ 根因：`verify_anim_curves.py` 用一句 `if not (os.path.exists(sp) and os.path.exists(pp)): continue` 把 44 个 clip **静默丢弃**，而判据是 `ok = not failed and compared_clips > 0`——39 个的通过冒充 83 个的通过；`gate_anim` 那边又从 `import_mhy_clips.py` 写死的 `maxError: 0.0` 读阈值，两层加起来等于没验 → 正确做法：逐个分类记账（无源 / 无 floatCurves / 单关键帧），`--write` 把真算的 maxError 与 verifyStatus 回写，`gate_anim` 拒收无 verifyStatus 的旧数据并交叉验证源头

现象：`gate_anim` 报 `clips=83 maxError=0.0000` 全绿，实际只有 39 个被现场重采样比对过，覆盖率 47%。

修复：`verify_anim_curves` 输出 `unverified=44（noSource 24 / noFloatCurves 5 / shortKeyframes 15）`、覆盖率 47%；`gate_anim` 分 verified/unverified/unlabeled/forged 四类；无 verifyStatus 直接 FAIL。

## R-AMP-19（改字段就能绕过：「verified」标记本身也可伪造）→ 根因：`gate_anim` 第一版只读 `verifyStatus`，把 `noSource` 直接改成 `verified` 后门禁 PASS（破坏测试 2/3 通过）→ 正确做法：`verified` 必须能被源头交叉验证——`build/clips/<name>.json` 存在且含非空 `floatCurves`

现象：`forge-verified exit=0`，`verified` 从 39 涨到 40 而无人察觉。

修复：加源头交叉验证，同一破坏 exit=1；同时 `gate_anim_curves` 比对「json 标的 verified 数」与「现场重算数」，不一致即报数据过期。

## R-AMP-19（`entry['clip']` 取错字段名，过滤参数从未生效）→ 根因：数据 schema 用 `name`，而 `gate_anim` 读 `entry['clip']`——`clip` 恒为空，`--clip=<id>` 的 `only.isNotEmpty && clip != only` 恒真、直接跳过全部 clip；新增的源头交叉验证也拿不到文件名，把 12 个有 83 条 floatCurves 的 clip 误判成「源头算不出」 → 正确做法：优先读 `name`，回退 `clip`

现象：`dart run tool/gate_anim.dart --clip=Disabled` 输出零行却 exit=0；`forged` 报 12 个假阳性。

修复：读 `name` 后 forged 归 0；顺带发现用 `jsonDecode` 解析几十万字符的源文件会失败，改用文本判据 `"floatCurves": [ {`。

## R-AMP-18（验收台账不覆盖产品本体）→ 根因：`acceptance.dart` 的 `_sealedFiles` 只登记 `tool/*.dart|*.mjs` + `test/**.dart` + `test/baseline` + `test/golden`，**`lib/` 一个文件都没有**——保护最严的是量尺，不是被量的东西 → 正确做法：把 `lib/**.dart` 纳入封存，并加 `_checkLibSealed` 机械断言（封存范围含 lib + 台账里 lib 条目数 > 0）

现象：往 `lib/stage/stage.dart` 追加一行注释，`acceptance --verify` **exit=0**；把 `lib/sim/prng.dart` 的 `0xFFFFFFFF` 改掉也一样无感。而 `tool/` 里改一个字节立刻红。

修复：台账 81 → **122** 文件（+41 lib）；painter/prng 破坏测试均 exit=1；从台账删掉 lib 行 → `libRows=0` exit=1。

## R-AMP-12/13（`gate_notice` 从不读 `about.licenses`）→ 根因：门禁只比对六项**文字**事实（非官方作品 / 版权归米哈游 / 字体不属 MIT），`about.json` 里那份结构化许可清单（哪个目录用哪个 SPDX）**一次都没被读过** → 正确做法：逐项比对 layer/license，素材层不许标 MIT/Apache、其余层的 SPDX 关键词必须同时出现在 README 与 NOTICE，且清单不得少于 3 项

现象：把 `原创文档 → MIT` 改成 `WTFPL`，`gate_notice` 照样 PASS；把素材层标成 `MIT` 也 PASS。

修复：三组破坏测试（改许可名 / 素材层标 MIT / 砍到 2 项）全部 exit=1。

## R-AMP-04（贴图 404 静默降级成色块）→ 根因：`stage.dart` 的 `_loadImages` 在 `catch` 里只打一条 `tex-miss` 日志就继续画，注释还写着「缺失的静默跳过（painter 会画色块）」——正是规则禁止的降级；同时 `loader.dart` 的字体缺失却会 `throw StateError`，同类素材两种待遇 → 正确做法：收集到 `_missingAssets`，`build` 里非空即整屏阻断，并区分「本来没有 sprite（画色块是对的）」与「声明了贴图却读不到（必须报错）」

现象：缺图与「本来无 sprite」在画面上完全一样，素材缺失永远没人发现；`gate_assets` 只查静态闭包（250 个引用都在磁盘上），对运行时行为一无所知。

修复：`_missingAssets` + `_assetErrorPage`；`gate_assets` 增加 `_checkRuntimeBlocking`（要有收集容器 + tex-miss 分支必须 add + build 必须调用错误页）。三组破坏测试 exit=1。

## R-AMP-19（破坏测试只删调用、门禁仍 PASS）→ 根因：`_checkRuntimeBlocking` 第一版查 `src.contains('_assetErrorPage')`，查的是**方法定义**而不是**调用点**——把 `build` 里那句 `if (_missingAssets.isNotEmpty) return _assetErrorPage(...)` 删掉后，定义还在，门禁照样绿 → 正确做法：要求出现次数 ≥2（定义 + 调用），并显式检查 `build` 方法体内有调用

现象：`no-errorpage exit=0`，PASS 输出与修好时一模一样。

修复：改判据后同一破坏 `exit=1`，报 `_assetErrorPage 只出现 1 次（<2）`。

## R-AMP-19（补丁跑完一个像素没动，因为 paste 在别处）→ 根因：给参考实现加「无 sprite 就画纯色块」时，只写了 `layer = Image.new(...)` 就以为会走完统一出口，但 `base.alpha_composite(layer, ...)` 在 **`else` 分支内部**（只有 resolved 图片才走到），新增的 `if` 分支里赋的 `layer` 被丢弃 → 正确做法：在分支内直接 `base.alpha_composite(...)`，不依赖后面那段只服务另一条路的代码

现象：十个态 DIFF 数字与改动前**逐位相同**（wikiDialog 仍 18268），`stats["solidRect"]` 一直是 0。

修复：分支内直接合成 + `stats["drawn"] += 1`；`drawn` 43→44、`solidRect` 1、diff 18268→18261、meanAbs 2.8→2.36。

## R-AMP-19（`is None` 判空在两份数据上失效）→ 根因：新分支用 `img.get("src") is None` 判「真的没有 sprite」，但参考实现读的 `assets/data/states/` 用**空字符串**表示空，`app/data/states/` 用 **JSON null**——同一份数据两种空值表示，`is None` 在 legacy 侧一个都匹配不上 → 正确做法：用 falsy 判断 `not (src or sprite or file)`，对 `None` 和 `""` 都成立

现象：修完 paste 后 `solidRect` 仍为 0、`missing` 仍为 1，补丁「跑了但什么都没发生」。

修复：改 falsy 后 `solidRect=1`、`missing=0`。

## R-AMP-03（`img.file` 带前缀，四处拼接各写各的）→ 根因：数据里 `img.file` 是运行时资源路径（`sprites/xxx.png`），而四处代码各自 `'sprites/$file'` 拼一次，得到 `sprites/sprites/xxx.png`。运行时靠 `catch` 兜底救回来（功能没坏但每张图先抛一次异常），三处测试直接失败 → 正确做法：先判前缀再拼，并加 `gate_sprite_paths` 机械检查

现象：重新生成 `assets/data/states/` 后 9 条渲染探针 `PathNotFoundException`、`runtime_bundle` 全红、`load_timing` 报 `Unable to load asset`、`gate_sprites` 报 `missingOnDisk=235`。

修复：`stage.dart`/`render_probe`/`runtime_bundle`/`load_timing`/`gate_sprites` 全部前缀感知；`loader.dart` 两处按「变量来源是裸 sprite 名」白名单化并写注释；新增 `gate_sprite_paths`（破坏测试 exit=1）。

## R-AMP-19（扫描器深度条件把自己的视野吃掉了）→ 根因：`gate_field_usage` 第一版 `if ('.'.allMatches(path).length <= 1) fields.add(path)`，而数组元素保留了容器名，节点字段路径成了 `nodes.img.material`（两个点）被整批过滤——**扫描器只看了 `canvas` 和顶层，一个节点字段都没检查过**。往数据里注入 `img.mysteryField` 门禁照样 PASS，才暴露 → 正确做法：列表元素 walk 时清空前缀（元素是同构的），节点字段变成 `img.material`

现象：`fields=46 unused=0` 看着完美，注入假字段仍 PASS。

修复：修 walk 后 `fields=93`，立刻暴露 `img.plain` 与 `spine.skeletonDataPathId` 两个真实无消费者字段。

## R-AMP-19（同一个测量错误复发）→ 根因：验证 `probe_material_refs.py` 的「环境未就绪」分支时写成 `python3 … 2>&1 | head -1; echo "exit=$?"`，`$?` 拿到的是 **`head`** 的状态（恒 0），于是 `return 2` 看起来像 `return 0` → 正确做法：`> file 2>&1` 先落盘，再单独读 `$?`。这条坑 ERRORS.md 里早有记录（第 62 行），这次是**复发**，说明「知道」不等于「养成习惯」

现象：`env-missing exit=0`，但脚本明确 `return 2`。

修复：改 `python3 … > /tmp/o.txt 2>&1; echo "exit=$?"` → `env-missing exit=2`。

## R-AMP-19（测试图选错，材质「生效」被假绿）→ 根因：为验证「带材质与不带材质输出不同」造了一张**左红右蓝的竖条图**，而 Scanline 的 `_MainTex.scale=(1,2)` 是**竖向**平铺 2 次——竖条在 y 方向是纯色，压成 200×100 再竖排两次和整图拉伸**逐像素相同**，断言 `isNot(equals)` 当场失败，反而暴露了测试设计错误 → 正确做法：验证轴向变换必须用**该轴向有边界**的图。改成四象限图（左上红/右上绿/左下蓝/右下黄），x/y 两侧都有边界，任何轴向的缩放或平铺都会改变像素

现象：`带材质节点与不带材质节点输出不同` 与 `时间推进会改变输出` 两条同时红，但 `paintWithMaterial` 返回 true、`evaluate` 返回正确的 `ScanlineSample(s=1,2 o=0,-0.05)`——代码对、测试图错。

修复：`halfSplit` → `quadrants`，8 条像素测试全绿。

## R-AMP-19（上限测试方向反了）→ 根因：`kMaxMaterialTiles` 是防「贴图重复过多次」的上限，我却用 `scale=0.001` 去触发它。`scale` 是**贴图坐标**的缩放，`scale` 越小意味着贴图几乎不重复（`200/0.001=200000` 宽的单个 tile 只需 9 块），所以断言 `expect(n, 0)` 拿到的是 9 → 正确做法：要触发上限必须让 `scale` 极大（重复极多），改成 `scale=1000` → `1002×1002` 块，超限拒画；另补一条 `scale=0.5` 的用例证明「几乎不重复时仍能画」

现象：`tile 数超上限时拒画` 期望 0 实得 9。

修复：两条用例方向纠正后分别验证「大 scale 拒画」与「小 scale 正常画」。

## T-M1-05b（求值参数名是我编的）→ 根因：写 `evaluateScanline` 时凭印象用了 `_LineCount` / `_ScanSpeed`，而 `UI_TarotBook_Error_1001_Scanline` 的真实参数只有 `_MainSpeed` / `_MainTex` / `_NoiseSpeed` / `_MaskChannel`。查真实值才知道：`_MainSpeed=(0,-0.1,1,0)`、`_MainTex.scale=(1,2)`——**扫描线密度就是贴图竖向 tiling，滚动速度就是 `_MainSpeed.y`**，根本不需要单独的「行数」参数 → 正确做法：任何参数名必须先在 `materials.json` 里核到实值再写进代码；查不到就不写这个分支，返回「不可求值」而不是编一个默认值

现象：初版 `evaluateScanline` 对真实材质返回 `(0, 0)`（`_LineCount` 缺失 → 0），测试若用编造参数会「全过」——自证式测试。

修复：改用真实参数后 `tilingY=2`、`speedY=-0.1`、`periodSeconds=10`，17 条测试全部基于 `app/data/materials.json` 实值。

## T-M1-05c（A 级不该靠实现就发）→ 根因：`gate_materials` 第一版只校验「kind 已登记在 `implementedKinds`」就允许 A，于是 6 个 UVMove 在节点引用为 0 的情况下也能标 A。但 A 级定义是「观感逐像素一致」——**没有节点引用就没有可对比的渲染结果**，一致性无从谈起 → 正确做法：A 级需同时满足「kind 已实现」与「节点实际引用该材质」双条件，缺任一最高只能 B/C

现象：破坏测试把 6 个 UVMove 改标 A，门禁 exit=0（漏网）。

修复：新增两条硬规则——`grade=='A' && !stockReferenced` → 「没有可对比的渲染结果，不能称观感一致 → 最高 B」；`grade=='A' && !kindImplemented` → 「最高 C」。重测 exit=1。

## T-M1-05（材质分级造假）→ 根因：`grade_materials.py` 把手册 §6.8 的表格**逐字搬**进 materials.json，于是 34 个材质被标 26 B + 8 C，差异说明写着「伪元素 RGB 分离」「background-position 近似 UV 平移」「未用 WebGL」——**这些描述不属于 Flutter 项目**（没有 DOM、没有 CSS、没有伪元素）。更严重的是 `lib/` 里没有任何代码读 materials.json、十态节点 `img.material` 引用数为 0，整套材质链路完全没接通，B/C 等级是给不存在的实现发的奖 → 正确做法：等级由**是否存在真实消费者**判定而非抄手册表。`gate_materials` 增加硬校验：grade ∈ {A,B,C} 时必须有节点引用或 lib 读取，否则判红，只能标 N（未实现）。34 材质如实降为 N；`grade_materials.py` 重写为路线图模式（列出 each kind 接通后预期等级与依据），并新增 shader 缺失的 BLOCKED 记录

现象：`gate_materials` 首跑 `failed=34`，每条 `grade=B 但材质零消费者（节点引用 0，lib 读取 0）→ 只能标 N`。破坏测试把任一材质改回 B，exit=1。

修复：降为 N 级并给出路线图（UVMove/Scanline 可达 A，Glitch/Dissolve 只能 C）；文档增「三个缺口」表（节点侧 0 引用、渲染侧 0 消费者、算法侧无 shader）。

# 错误模式库

每次返工追加三元组：**规则 ID → 根因 → 正确做法**（手册 §0A.3）。
下一轮按当前卡注入相关条目。这是质量门禁，不是 token 预算：
触发条件是**重复犯错**，不是用了多少 token。

`gate_errors` 校验：每条 `##` 标题必须同时含 `→ 根因：` 与 `→ 正确做法：`，
且正文必须有「现象」与「修复」两行。缺一项即红。

---

## R-AMP-19（「通过」不算证据）→ 根因：`gate_notice` 用肉眼判断「NOTICE 写了 MIT 边界」→ 正确做法：判据改成正则 `不(在|属于) ?MIT` 匹配原文，退出码由字符串命中决定

- 现象：`gate_notice` 输出 `mismatches=1`，`THIRD-PARTY.md` 实际写的是「不属于 MIT」，脚本却按「不在 MIT」找。
- 修复：`RegExp(r'不(在|属于) ?MIT')`，重跑 `PASS gate_notice facts=6 mismatches=0`。

## R-AMP-04（素材缺失硬报错）→ 根因：M0 阶段 `app/data/assets.json` 尚不存在，脚本仍输出 `missing=0` → 正确做法：输出 `detail=skeleton:T-M1-09` 显式说明「输入缺失」，不许输出假的 0 让人误以为校验过

- 现象：`gate_assets` 在清单缺失时给出 `ok:true, missing:0`，等于恒真门禁。
- 修复：加 dead-branch 判定；同时约束其余门禁——判据未实现必须带 `skeleton` 标记。

## 0A.6（防改门禁）→ 根因：台账 `_sealedFiles` 只登记 `tool/**.dart` + `test/baseline` + `test/golden`，**没登记 `test/*.dart`** → 正确做法：纳入 `test/**.dart`，台账 47 → 66 项

- 现象：手册原文说这条规则拦的是「`expect(diffRate, lessThan(1.0))` 被改成 `lessThan(2.0)`」——那些断言全在 `test/` 里，而 `test/*.dart` 从未登记。把 `lessThan` 放宽照样全绿。
- 修复：`acceptance.dart` 遍历 `test/` 递归收集 `.dart`；首次封存新增 19 个测试文件。

## 0A.6（台账机制）→ 根因：台账冻结在 2026-12-01 的 9 门禁，`--verify` 报 `problems=38` 长期红着，被当成噪声 → 正确做法：用真实理由重封，并把 `--seal` 的默认理由 `reseed` 去掉

- 现象：机制存在但从没生效——红着没人看，等于没有。
- 修复：`--seal` 现在强制 `--reason` ≥8 字符，否则 `exit(2)`；并追加逐文件 `NEW/MODIFIED/REMOVED` 清单到 `ACCEPTANCE.log`。

## R-AMP-19（测量方法）→ 根因：用 `cmd 2>&1 | tail -4; echo "exit=$?"` 取退出码，`$?` 是 `tail` 的状态不是 `cmd` 的 → 正确做法：先 `> file 2>&1`，再单独读 `$?`

- 现象：由此得出两个错误结论——「`--verify` 失败但 exit=0」与「被篡改的门禁仍 PASS」，都是假象。
- 修复：所有破坏测试改为 `命令 > /tmp/x 2>&1; echo "exit=$?"` 两段式。

## R-AMP-15（孤儿口径）→ 根因：`orphan_audit` 扫 `assets/sprites/`（276 个文件的**历史残留目录**，无代码读取）而非 `app/assets/sprites/`（253 个运行时来源），且按 manifest 241 项算「已引用」而非渲染 235 项 → 正确做法：改扫运行时目录 + 按十态节点实际引用算

- 现象：报 35 孤儿，与手册 §16.3 的「18 孤儿」不符。两个错叠加。
- 修复：改目录 + 改口径 → **18**，与手册一致。

## R-AMP-15（潜伏崩溃）→ 根因：`orphan_audit` 写死 `orphans.toList().sublist(0, 20)`，孤儿少于 20 时 `RangeError` → 正确做法：`shown.take(20)`

- 现象：修好口径后孤儿从 35 降到 18，脚本立刻崩溃——说明它**从没在孤儿变少的情况下跑完过**。
- 修复：`final List<String> shown = orphans.toList()..sort(); for (final String orphan in shown.take(20))`。

## R-AMP-19（不下结论就写数）→ 根因：`docs/UNBOUND.md` 第一版写「124 = 802 − 678，158 含重复绑定」，纯猜测，没查生成脚本 → 正确做法：查 `attic/legacy-2026-11/tools/build_bindings.mjs` 的实际逻辑后再写

- 现象：`678 + 158 = 836 > 802`，三个数字根本不能相加。
- 根因细节：`unhosted.push` 在 `:133` 只记完全无宿主的 clip；`resolved` 在 `:140` 按 `hostStates` 循环累加，同一 clip 多状态托管会重复计。
- 修复：改为逐字段说明定义，并明确「124 不等于 158，也不该被当成 124 条未绑定」。

## R-AMP-19（文档谎报）→ 根因：`docs/COVERAGE.md` 写「十态覆盖 8/10」，实际 `app/data/states/` 有 10 个状态 JSON（漏计 `wikiError`）→ 正确做法：逐份比对节点哈希确认不是副本后改写口径

- 现象：旧版还标 `wikiDialog 否（BLOCKED）`，与现场矛盾。
- 修复：`wikiDialog hash=37140a38fc9d` vs `wikiError hash=9f1f18e36339`（数据不同，非副本）；改为「状态 JSON 9/10 齐备 + prefab 直出 9/10」。

## §16.1（代码卫生）→ 根因：手册自己的验证命令 `grep -rn 'print(' lib/` 返回 0，但漏掉 66 处 `debugPrint(`（大写 P）→ 正确做法：按 `print(` 与 `debugPrint(` 双模式扫，统一收敛到 `appLog`

- 现象：手册给的检查命令本身有盲区，照它跑会得出「零残留」的错误结论。
- 修复：新建 `lib/dev/log.dart`（`[AMPHOREUS]` 前缀，release 自动关），7 个文件 66 处替换，并移除 5 个失效 import。

## §16.1（工具假设）→ 根因：`gate_lint` 给 `dart analyze` 传 `--no-fatal-infos`，这个 flag **不存在**，analyze 打印 usage 被脚本误读为失败 → 正确做法：裸 `dart analyze`，靠输出含 `No issues found` 判定

- 现象：门禁报警但实际代码没问题，属于「自己造的红」。
- 修复：去掉 flag；判定条件改为 `exitCode == 0 && stdout.contains('No issues found')`。

## R-AMP-22（断言冲突）→ 根因：为满足 `gate_canon` 的界面明示要求，把「本作设计」说明句塞进 `about.json` 的 `facts` 数组，导致 `test/about_page_test.dart` 的 `Expected: <6> Actual: <7>` → 正确做法：`facts` 严格保持 6 条（R-AMP-13），新增独立 `designNote` 字段并渲染在六条之前

- 现象：为了让一个门禁变绿，弄红了另一个门禁——典型的「修一处坏一处」。
- 修复：`stage.dart` 里 `designNote` 作为 ⓘ 行渲染，注释写明「不可并入 facts」。

## R-AMP-19（改动前不核原文）→ 根因：破坏测试用 `sed 's/tolerance = 0/tolerance = 8/'`，实际源码行是 `(manifest['tolerance'] as num?)?.toInt() ?? 0`，`sed` 匹配不到任何东西 → 门禁「通过」被误认为漏洞 → 正确做法：改之前先 `grep` 确认真实原文

- 现象：差点得出「篡改门禁抓不住」的错误结论。
- 修复：真实篡改 `?? 0;` → `?? 8;` 后门禁正确报红。

## R-AMP-19（路径手算）→ 根因：`debugPrint` 批量替换时手写 `import 'dev/log.dart';`，正确应为 `'../dev/log.dart';`，造成 73 个 analyzer 错误 → 正确做法：按文件所在深度用脚本批量替换，改完必跑 `dart analyze`

- 现象：一次性引入 73 个错误，比原问题更严重。
- 修复：`sed` 跨 7 个文件统一改正，再移除 5 个多余 import。

## §16.3（占位符冒充交付）→ 根因：`docs/01-*.md` 到 `docs/22-*.md` 共 22 份全部只有 3 行「（待填）」，另有 6 份手册要求的文档根本不存在 → 正确做法：补 6 份 + 写实 22 份 + 建 `gate_docs` 校验篇幅与占位符

- 现象：交付清单看起来齐全（文件名都在），实际全是空壳。
- 修复：`gate_docs` 校验 §16.3 十六项非空行阈值 + 占位符独占行 + 22 份编号文档 ≥6 行。

## §0A.7（TODO 约定）→ 根因：`TODO.md` 29 行里混了 5 行标「完成」，第一列无 `[ ]` 前缀，第三列出现 `完成/已决策/需要/缺源` 五种状态词 → 正确做法：待决表只留真待决项，第三列只允许 `人`/`模型`

- 现象：手册原文「模型不许往里写已完成」——违反后「待决清单」不再是待决清单。
- 修复：8 条人决 + 7 条模型决，另有 9 条已裁决项单独成「留档备查」表并指向证据位置。
- **复发点**：修完自己又漏了 `[ ]` 前缀，被 `gate_todo` 当场抓住——说明门禁比人可靠。
