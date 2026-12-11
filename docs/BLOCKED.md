# BLOCKED 台账（R-AMP-15）

> 数据不足时写「缺什么」+「已排除的假设」，不许编造坐标、尺寸、文本、颜色。
> 格式固定四列：事项 / 缺什么 / 已排除的假设 / 谁来决。
> 本文件是 `TODO.md` 的「做不到」对偶面：TODO 是待决事项，BLOCKED 是尝试过且卡住的事项。
> `gate_blocked` 校验格式，缺列或空列一律 FAIL。

> 2026-12-10 实测修订：素材类阻塞的根因曾写成「原始 block 只剩 4 个 / CAB 元数据损坏 / 4KB 切分」，
> 现已在两个真源目录（`/Users/ntars/Temp/hsr-export-full`、`/Users/ntars/Temp/hsr-ui-extract-all`）
> 逐项推翻。证据见文末「2026-12-10 素材根因修订」。仅保留仍成立的缺口（Shader 源码）。

| 事项 | 缺什么 | 已排除的假设 | 谁来决 |
|---|---|---|---|
| Shader 源码（材质 A 级的前提） | 客户端 1641 个 Shader 全为 `Shader #<hash>`，无名称、无内容、无 HLSL/GLSL | 试过按材质名反查（`LIKE %Tarot%/Glitch%/Dissolve%` 全无命中）；试过 sqlite `assets` 表（只有 name/pathid/offset 元数据，无字节流）；确认不是导出遗漏而是 Unity 打包后只剩编译产物 | 人：能否接受「按参数名 + 图形学常识反推算法」的 A 级，或明确 A 级必须等反编译工具 |
| 节点 → 材质的关联（`img.material`） | Image 组件 `m_Material` 的脚本字段定义（IL2CPP typetree / dummy DLL）。**`global-metadata.dat` 已找到**：`/Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/il2cpp_data/Metadata/global-metadata.dat`（106 MB）；原始 block 9893 个也全在 | ①扫 `ui/6c59002a…` 214 个 CAB：7276 个 MonoBehaviour，`m_Sprite` 命中 0、`m_Material` 非零 0；②扫 `ui/038c68…` 1220 个 CAB：116 个可解析、MonoBehaviour 0（纯素材包）；③`UnityPy.load(path)` 与 `load_file(bytes)` 结果相同；④放宽到 `read(check_read=False)` 后仍无脚本字段；⑤旧「全盘找 global-metadata.dat 不存在 / 原始 block 只剩 4 个」已被推翻（见文末修订）；⑥缺的是把 metadata 转成 UnityPy 可读 typetree/dummy DLL 的步骤，不是文件本身 | 人：是否用已找到的 `global-metadata.dat` 生成 typetree/dummy（如 Il2CppDumper）后重解析；或接受「材质无法挂到节点」 |
| 243 个 UI Texture2D 未导出（部分解除；另有 12 个字体图集也未导出，单列） | `archive:/CAB-xxx/CAB-xxx.resS` 虚拟路径到 block 内存 stream 的映射（工具链 bug），**不是素材缺失**。完整原始素材已在 `Asb/Windows`（9893 block / 59 GB），每个 bundle 内含 `CAB-xxx` + `CAB-xxx.resS` 完整成对；Convert 链路已产出 62 张 PNG（`exports/convert-all`），UnityPy 直读 4 个 CAB 全解出 712×348 | ①原先 `texture2d/` 停在 5 个是 timeout 掐断，已排除；②CAB `data_offset=4096` 是 bundle `flags:4` 的 padding-at-start 标准对齐，**不是 4KB 切分、不是元数据损坏**——能正常解析的 CAB 同样如此；③失败集中在少数 CAB 的 `EndOfStream`，Raw 导出对象字节自洽（128×128 BC7、16384 字节、resS 引用精确匹配），排除「格式不支持」；④新导出的 10 个 AnimationClip、4 个 prefab 组件（41/29/175/199 条索引命中）已证实对象存在 | 人：优先修 `ResourceReader.GetReader()` 的 `archive:/` 路径映射；或接受 UI 贴图 62.9%。详见 `docs/素材缺口说明.md` |
| 54 个 sprite 无法像素校验 | 与上一行同一根因：`archive:/` 虚拟 resS 路径映射，非「CAB 不完整」。原始 block 的 resS 实测 247776 字节完整成对 | `size == declaredTotal` 逐字节核对通过；`data_offset=4096` 是对齐不是切分（已能解析的 CAB 同样值）；`metadataSize` 129~389 是轻 CAB 的正常值；不是引用缺失（missingOnDisk=0） | 人：修路径映射后重跑像素校验；或接受 181/235 = 77.0% 覆盖（147 identical + 34 visualIdentical） |
| 214 个 ACL-only clip 未比对曲线 | 同上：`archive:/` 路径映射。带 TypeTree 的完整 CAB 已在原始 block；`metadataSize` 189~209 是 bundle 内轻 CAB，装不下 AnimationClip 字段定义属正常 | 已有 39/54 个 enriched clip 的 Hermite 采样比对；`meta=101813` 的正常 CAB 可读出完整 typetree；`m_ACLClip` 解码器不是根因 | 人：修路径映射后补全；或接受 39/54 的曲线验证范围 |
| wikiDialog prefab 未导出 | 无。`tarotbookwikidialog` 索引命中 199 条（AnimationClip/MonoBehaviour），所在 block `0c3c1fe8...` / `09cae973...` 均在原始目录；`--types GameObject+MonoBehaviour --group_assets ByContainer` 已实测导出 1429/7157 assets，含 `assets/asbres/ui/tarotbook/` 层级 | 旧「`read_str out of bounds` 不可降级 / 无可用 CAB」作废：明文 `grep` 找不到是因为 block 是 LZ4HC 压缩容器，字符串不是明文；改用 AnimeStudio.CLI 按索引 block 直读即可 | 人：确认是否接受由已导出组件重建 `wikiDialog.json` |
| `DevUI_Page0`–`DevUI_Page7` 逐字正文 | 运行时叙事文本（静态 prefab 中只有占位符） | 已检查静态 prefab 与导出 JSON；正文不在解包范围内，**不自行编造** | 人：提供运行时文本 dump，或接受占位符呈现 |
| `bookletPage → wikiDialog` / `bookletPage → talk` 迁移边不可达 | Lua binder 或 prefab 按钮组件中的显式绑定 | 已按节点名与 `states/_trace.json` 双向核对；按名字猜边违反 R-AMP-07，故不补 | 人：提供 binder 导出，或接受 `declaredButUnreachable` 标记 |
| `click:term` / `click:mimi` 的 BLOCKED 状态 | 两个 click 事件的源码绑定点 | 已在 prefab 按钮组件与 Lua binder 中检索，无命中 | 人：确认是否接受标为 `declaredButUnreachable` |
| 39 个 clip 的源头曲线交叉验证 | `build/clips/*.json`（导出产物，不入库）在本机为空；源头是压缩 block 容器，需整条解包链才能重建 | 已排除「数据被改成 `verified`」：`anim_clips.json` 的 39 条与本文档 enriched 记录一致；`app/data/anim/clips/*.json` 仍带 Hermite 切线（`inSlope/outSlope`）；把状态降级成 `noSource` 能让 `gate_anim` 变绿但会抹掉已验记录，故不做 | 人：解包原始 block 后重跑 `tool/export_mhy_clip.py` + `tool/verify_anim_curves.py --write`，或接受 `gate_anim` 长期 ENV |

## 2026-12-10 素材根因修订（实测证据）

旧结论「原始 block 只剩 4 个 / CAB 元数据损坏 / 4KB 切分 / 全盘无 global-metadata.dat」已被推翻。
两个真源目录：`/Users/ntars/Temp/hsr-export-full`、`/Users/ntars/Temp/hsr-ui-extract-all`。

| 项 | 实测值 |
|---|---|
| 原始 block | `StarRailGame-full/StarRail_Data/StreamingAssets/Asb/Windows/` 下 **9893 个 `.block` / 59 GB**；`asset_index.json` 涉及 83 个 block，**全部存在、0 缺失** |
| block 结构 | `.block` = 多个 ENCR bundle 串联；每个 bundle 内含 `CAB-xxx` + `CAB-xxx.resS`（完整成对，resS 实测 0x3C7E0 = 247776 字节） |
| DataOffset | `0x1000` 是 bundle 头 `flags:4` 的 padding-at-start **标准对齐**，不是切分——能正常解析的 CAB 同样如此 |
| `global-metadata.dat` | `StarRail_Data/il2cpp_data/Metadata/global-metadata.dat`，**106 MB，已找到**（同目录另有 `startup-metadata.dat`） |
| 出图链路 | AnimeStudio.CLI（本地编译 `AnimeStudio-src-35036/.../net10.0/AnimeStudio.CLI.dll`）Convert 已从原始 block 导出 **62 张 PNG**（`exports/convert-all`）；UnityPy 直读 4 个 CAB 全解出 **712×348** |
| 贴图字节 | Raw 导出对象自洽：`128×128 BC7`、`m_CompleteImageSize=16384`、`m_StreamData.path=archive:/CAB-xxx/CAB-xxx.resS`、`size=16384` 精确匹配 |
| 4 个 prefab | 索引命中 41/29/175/199 条，位于 `0c3c1fe8...` / `09cae973...`；`--types GameObject+MonoBehaviour --group_assets ByContainer` 已导出 1429/7157 assets |
| 剩余卡点 | `archive:/CAB-xxx/CAB-xxx.resS` 虚拟路径未映射到 block 内存 stream → `Unable to read beyond the end of the stream`。**工具链 bug，非素材缺失** |

```bash
CLI=/Users/ntars/Temp/hsr-ui-extract-all/AnimeStudio-src-35036/AnimeStudio.CLI/bin/Release/net10.0/AnimeStudio.CLI.dll
BLK=/Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/StreamingAssets/Asb/Windows
ls -1 "$BLK"/*.block | wc -l                       # 9893
ls -lh /Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/il2cpp_data/Metadata/global-metadata.dat
dotnet "$CLI" "$BLK/a3886639b9f09fe9468ff7bfc2b02266.block" /tmp/blk-verify \
  --game SR --export_type Convert --logger_flags Verbose 2>&1 | grep "Directory .* Info"
```

## 复现命令

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_blocked.dart --json
dart run tool/gate_coverage.dart --json
dart run tool/gate_sprites.dart --json
```

## 更新约定

- 已解决的问题**不删除行**：在「谁来决」后追加 `已解决（证据：<命令> → <关键行>）`。
- 新增阻塞必须写「已排除的假设」，否则等于「没做到」冒充「做不到」。
