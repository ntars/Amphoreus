# BLOCKED 台账（R-AMP-15）

> 数据不足时写「缺什么」+「已排除的假设」，不许编造坐标、尺寸、文本、颜色。
> 格式固定四列：事项 / 缺什么 / 已排除的假设 / 谁来决。
> 本文件是 `TODO.md` 的「做不到」对偶面：TODO 是待决事项，BLOCKED 是尝试过且卡住的事项。
> `gate_blocked` 校验格式，缺列或空列一律 FAIL。

| 事项 | 缺什么 | 已排除的假设 | 谁来决 |
|---|---|---|---|
| Shader 源码（材质 A 级的前提） | 客户端 1641 个 Shader 全为 `Shader #<hash>`，无名称、无内容、无 HLSL/GLSL | 试过按材质名反查（`LIKE %Tarot%/Glitch%/Dissolve%` 全无命中）；试过 sqlite `assets` 表（只有 name/pathid/offset 元数据，无字节流）；确认不是导出遗漏而是 Unity 打包后只剩编译产物 | 人：能否接受「按参数名 + 图形学常识反推算法」的 A 级，或明确 A 级必须等反编译工具 |
| 节点 → 材质的关联（`img.material`） | Image 组件的 `m_Material` PPtr。IL2CPP 的脚本字段定义在 `global-metadata.dat`，未随 block 导出，UnityPy 只能读 MonoBehaviour 基类布局 | ①扫 `ui/6c59002a…`（含十态 `GradualTalkBg`/`WhiteBG`/`GradualMini` 三张 sprite 的 block）214 个 CAB：7276 个 MonoBehaviour，`m_Sprite` 命中 **0**、`m_Material` 非零 **0**；②扫 `ui/038c68…`（34 材质 manifest 所在 block）1220 个 CAB：116 个可解析、MonoBehaviour **0**（纯素材包）；③`UnityPy.load(path)` 与 `load_file(bytes)` 两种加载方式结果相同；④放宽到 `read(check_read=False)` 后仍无脚本字段；⑤全盘找 `global-metadata.dat` 与 typetree/dummy 目录，均不存在；⑥原始 block 只剩 4 个（`0000bf1c`/`0048f9e3`/`small`/`tiny`），目标 block 不在 | 人：提供 `global-metadata.dat`（或 AssetRipper 导出的完整游戏目录），或接受「材质无法挂到节点」 |
| 290 个 Texture2D 未导出 | 加密 bundle 的可读字符串表（`read_str out of bounds` / `字符串长度非法`） | UnityPy 与手写解析器两条路径均失败；不是导出脚本缺陷，源侧限制 | 人：提供可解包版本，或接受当前 408/698 = 58.5% 覆盖率 |
| 54 个 sprite 未完成像素校验 | 对应的本地源 PNG；235 个 sprite 中 181 个已验证（147 identical + 34 visualIdentical） | 已在 tarot/ui 两处 bundle 与 `build/mhy_textures/` 查找；不是引用缺失（missingOnDisk=0） | 人：接受 77.0% 验证覆盖，或补导出后重跑 `gate_sprites` |
| 214 个 ACL-only clip 未比对曲线 | `m_ACLClip` 压缩数据解码器 | 已有 39/54 个 enriched clip 的 Hermite 采样比对；ACL 通道不是 `m_ClipBindingConstant` 曲线 | 人：确认是否接受 39/54 的曲线验证范围 |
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
