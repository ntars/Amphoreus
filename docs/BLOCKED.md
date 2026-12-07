# BLOCKED 台账（R-AMP-15）

> 数据不足时写「缺什么」+「已排除的假设」，不许编造坐标、尺寸、文本、颜色。
> 格式固定四列：事项 / 缺什么 / 已排除的假设 / 谁来决。
> 本文件是 `TODO.md` 的「做不到」对偶面：TODO 是待决事项，BLOCKED 是尝试过且卡住的事项。
> `gate_blocked` 校验格式，缺列或空列一律 FAIL。

| 事项 | 缺什么 | 已排除的假设 | 谁来决 |
|---|---|---|---|
| Shader 源码（材质 A 级的前提） | 客户端 1641 个 Shader 全为 `Shader #<hash>`，无名称、无内容、无 HLSL/GLSL | 试过按材质名反查（`LIKE %Tarot%/Glitch%/Dissolve%` 全无命中）；试过 sqlite `assets` 表（只有 name/pathid/offset 元数据，无字节流）；确认不是导出遗漏而是 Unity 打包后只剩编译产物 | 人：能否接受「按参数名 + 图形学常识反推算法」的 A 级，或明确 A 级必须等反编译工具 |
| 节点 → 材质的关联（`img.material`） | Image 组件的 `m_Material` PPtr。IL2CPP 的脚本字段定义在 `global-metadata.dat`，未随 block 导出，UnityPy 只能读 MonoBehaviour 基类布局 | ①扫 `ui/6c59002a…`（含十态 `GradualTalkBg`/`WhiteBG`/`GradualMini` 三张 sprite 的 block）214 个 CAB：7276 个 MonoBehaviour，`m_Sprite` 命中 **0**、`m_Material` 非零 **0**；②扫 `ui/038c68…`（34 材质 manifest 所在 block）1220 个 CAB：116 个可解析、MonoBehaviour **0**（纯素材包）；③`UnityPy.load(path)` 与 `load_file(bytes)` 两种加载方式结果相同；④放宽到 `read(check_read=False)` 后仍无脚本字段；⑤全盘找 `global-metadata.dat` 与 typetree/dummy 目录，均不存在；⑥原始 block 只剩 4 个（`0000bf1c`/`0048f9e3`/`small`/`tiny`），目标 block 不在 | 人：提供 `global-metadata.dat`（或 AssetRipper 导出的完整游戏目录），或接受「材质无法挂到节点」 |
| 243 个 UI Texture2D 未导出（部分解除；另有 12 个字体图集也未导出，单列） | 可解析的 CAB。**导出工具本身没问题**：完整跑完（62 block / 13374 CAB）拿到 443 个 Texture2D / 492 个 Sprite，UI 贴图 412/655 = 62.9% 命中（字体图集 31/43 另计，两者相加 443/698 = 63.5%）。243 个 UI 贴图分布在 **36 个 block**（最大 `26c347d5…` 占 42 个），根因是**部分 CAB 元数据损坏**（UnityPy 报 `read_str out of bounds`）。**34 个 block 全部实测**：CAB 2657 个、能加载 1997、失败 660（24.8%），失败率中位 23.0%、最高 100%（`a3886639` 17 个 CAB 全坏）；243 个缺失 pathId 在 1997 个可读 CAB 里**找到 0 个**，即对象就在坏 CAB 里。CAB 数从未少于 Texture2D 数（2657 vs 2265），不是「CAB 缺失」。成功的 CAB 5.2K~9.3K、失败 5.2K~9.3K，大小区间完全重叠，**不是截断也不是 4KB 碎片**（早期 `data_offset=4096` 的结论已推翻）。**36 个 block 已逐块验证**：各取 1 条查 pathId，34 个「全部 CAB 里都没有此 pathId」，2 个「其实可导出」（`RPG_CN/CHT_SDF_TarotBook Atlas`，UnityPy 能读而自研解析器读不出，已由 `tool/export_unitypy_fallback.py` 补导） | ①原先 `texture2d/` 停在 5 个是 timeout 掐断（`kinds` 在涨、目标类型零产出），已排除；②对 60 个缺失项遍历所在 block 的**全部** CAB，`pathId` 一个都找不到；③抽 4 个 block 统计 CAB 构成，正常 CAB 均为 0（例：`acf370cc…` 170 个 CAB，碎片 85、大小不符 85） | 人：提供完整 bundle；或接受 UI 贴图 62.9% 并停止在本机补素材。详见 `docs/素材缺口说明.md` |
| 54 个 sprite 无法像素校验 | 完整 CAB。这些 CAB 的 `data_offset` 固定 4096、`metadataSize` 只有 129~389，剩余全零填到 4KB 边界——**导出工具的 4KB 切分产物，文件本身不完整** | 逐字节核对 `size == declaredTotal`；已遍历 tarot/ui 两处 bundle；不是引用缺失（missingOnDisk=0） | 人：提供完整 bundle，或接受 181/235 = 77.0% 验证覆盖（147 identical + 34 visualIdentical，`pixel_diff` 为 0） |
| 214 个 ACL-only clip 未比对曲线 | 带 TypeTree 的完整 CAB。**不是 `m_ACLClip` 解码器缺失**：抽样 40 个，40 个的 `source.cab` 全部是 `data_offset=4096` 的碎片，`metadataSize` 189~209——这个大小装不下 AnimationClip 的字段定义，UnityPy 报 `read_i out of bounds` / `Negative length read from TypeTree` 是正确反应 | 已有 39/54 个 enriched clip 的 Hermite 采样比对；另核对 `meta=101813` 的正常 CAB 可读出完整 typetree | 人：提供完整 CAB，或接受 39/54 的曲线验证范围 |
| wikiDialog prefab 未导出 | 可降级的 CAB 字符串表（`read_str out of bounds`） | 已遍历 ui/ 与 tarot/ 下列出的 bundle；`tarotbookwikidialog` 无可用 CAB | 人：确认是否接受由其余状态数据重建的 `wikiDialog.json` |
| `DevUI_Page0`–`DevUI_Page7` 逐字正文 | 运行时叙事文本（静态 prefab 中只有占位符） | 已检查静态 prefab 与导出 JSON；正文不在解包范围内，**不自行编造** | 人：提供运行时文本 dump，或接受占位符呈现 |
| `bookletPage → wikiDialog` / `bookletPage → talk` 迁移边不可达 | Lua binder 或 prefab 按钮组件中的显式绑定 | 已按节点名与 `states/_trace.json` 双向核对；按名字猜边违反 R-AMP-07，故不补 | 人：提供 binder 导出，或接受 `declaredButUnreachable` 标记 |
| `click:term` / `click:mimi` 的 BLOCKED 状态 | 两个 click 事件的源码绑定点 | 已在 prefab 按钮组件与 Lua binder 中检索，无命中 | 人：确认是否接受标为 `declaredButUnreachable` |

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
