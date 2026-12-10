# 材质分级（判据 6 / T-M1-05）

每个材质都有等级与差异说明，不写「已实现」敷衍（手册 §6.8）。

## 等级定义

| 等级 | 含义 |
|---|---|
| **A** | 参数级可追溯，且与官方观感逐像素一致 |
| **B** | 参数级可追溯，算法按 Unity 语义实现，但观感未与官方逐像素对比 |
| **C** | 算法依赖不可得的 shader，只能近似 |
| **N** | 参数已提取，但该 kind 无实现、节点也未引用 |

## 当前状态：11 个 B 级 + 23 个 N 级，A 级 0 个

**参数侧是齐的**：34 个材质各含 `floats` / `colors` / `textures`，
例如 `UI_TarotBook_Error_1001_Scanline` 有 `_MainSpeed=(0,-0.1,1,0)`、
`_MainTex.scale=(1,2)`——竖向 tiling 就是扫描线密度，滚动速度就是 `_MainSpeed.y`。

### 已实现求值的三种 kind

`lib/render/material.dart` 按 Unity 语义求值，参数全部来自 `materials.json`：

| kind | 数量 | 求值 |
|---|---:|---|
| UVMove | 6 | `uv*scale + offset + _MainSpeed.xy*t`，主/遮罩贴图各一套速度 |
| Scanline | 2 | 同上，贴图本身是条纹图案 |
| OneChannel | 3 | 按 `_MainChannel` 四分量掩码选通道 |

### 绘制链路已接通（不只是求值）

`lib/render/material_paint.dart` 把 UV 变换落到画布：
`uv*scale` 让贴图在屏幕上重复 `scale` 次，所以一个 tile 压到 `rect/scale`，
再按 `offset` 相位平铺。`NodePainter` 在 `img.material` 非空且注册表命中时
交给它接管，否则回退普通绘制。

`lib/stage/stage.dart` 启动时从 `app/data/materials.json` 建注册表，
并用动画定时器的 16ms tick 推进 `timeSeconds`——**不用 `DateTime.now()`**，
冻结模式（`freeze=1`）下锁在 0，所以 `gate_pixel` 的 diff 仍是 0。

8 条像素测试钉住四件事：接管成功、未注册不接管、**无材质时输出与注册表无关**（零污染）、
时间推进会改变输出（动画真的在动）。

### 关联层为什么补不上（已探到底）

`img.material` 全空的根因不在本项目：Unity 的 UI `Image` 是
`MonoBehaviour`(classID 114)，`m_Material` 属于**脚本自定义字段**，
需要脚本类型定义才能解析。HSR 是 IL2CPP，定义在 `global-metadata.dat`，
该文件未随 block 导出。

实测（`tool/probe_material_refs.py`，可复现）：

| block 目录 | CAB 数 | MonoBehaviour | 含 m_Sprite | m_Material 非零 |
|---|---:|---:|---:|---:|
| ui/6c59002a…（含十态三张 sprite） | 214 | 7276 | 0 | 0 |
| ui/038c68…（34 材质 manifest） | 1220 | 0（纯素材包） | 0 | 0 |

`UnityPy.load(path)` 与 `load_file(bytes)` 两种加载方式结果相同；
放宽到 `read(check_read=False)` 后仍无脚本字段。旧记录「全盘无 `global-metadata.dat`、
原始 block 只剩 4 个」已于 2026-12-10 推翻（见下）。

### 2026-12-10 修订：素材已找到

- **`global-metadata.dat` 已找到**：`/Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/il2cpp_data/Metadata/global-metadata.dat`（106 MB，同目录另有 `startup-metadata.dat`）。
- **原始 block 9893 个 / 59 GB**：`StarRailGame-full/StarRail_Data/StreamingAssets/Asb/Windows/`，`asset_index.json` 涉及 83 个 block 全部存在、0 缺失。
- 剩余缺口不是文件，而是把 metadata 转成 UnityPy 可读 typetree/dummy DLL 的步骤（如 Il2CppDumper）。
  `img.material` 仍为 0 直到这一步完成。

结论已登记 `docs/BLOCKED.md`：要补这层关联，先把已找到的 `global-metadata.dat` 转成 typetree/dummy。

### 为什么还不是 A 级

A 级的定义是「观感逐像素一致」。**十态节点 `img.material` 引用数为 0**，
没有任何节点挂这些材质，也就没有可对比的渲染结果——一致性无从验证。
所以这 11 个只能标 B：算法已按 Unity 语义实现，观感未对比。

### 三个缺口

| 缺口 | 现状 |
|---|---|
| 节点侧 | 十态 `img.material` 引用数 **0**；legacy 导出器 `import_unitypy_dump.py:174` 硬编码 `"material": ""`，从未读取 `m_Material` |
| 渲染侧 | `lib/` 读 `materials.json` 的文件 **3** 个（`lib/render/material.dart` 求值、`lib/render/material_paint.dart` 绘制） |
| 算法侧 | 客户端 1641 个 Shader 全为 `Shader #<hash>`，无名称无内容；Glitch/Dissolve 等需噪声与阈值映射的 kind 无法重建 |

## 各 kind 的等级依据

| kind | 数量 | 预期 | 依据 |
|---|---:|---|---|
| Dissolve | 5 | C | _NoiseTex 的采样与阈值映射不可追溯 |
| Flow | 2 | B | 需 shader 的噪声场，当前只能近似 |
| Glitch | 4 | C | 需 shader 的 UV 噪声与 RGB 分离算法，参数不足 |
| Glow | 3 | B | 需 shader 的光晕核函数，当前只能近似 |
| OneChannel | 3 | B | _MainChannel 是通道选择向量，可按向量取通道；原 shader 的 Gamma 处理未知 |
| Other | 6 | N | 静态几何，无材质语义 |
| Ring | 2 | B | 需 shader 的径向衰减函数，当前只能近似 |
| Scanline | 2 | A | 扫描线为固定间距的周期性图案，间距/速度可由参数确定 |
| Trail | 1 | B | 需 shader 的拖尾衰减，当前只能近似 |
| UVMove | 6 | A | UV 平移是数学定义明确的量：offset += speed × t，_MainTex 的 scale/offset 全在参数里，可逐帧精确复现 |

## 分类汇总

共 34 个材质：B 级 11 个、N 级 23 个。

## 逐材质清单

| 材质名 | kind | 等级 | 差异说明 |
|---|---|---|---|
| `UI_TarotBookEntry_1001_Glitch` | Glitch | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glitch 无求值实现、节点也未引用；接通后预期 C 级：需 shader 的 UV 噪声与 RGB 分离算法，参数不足 |
| `UI_TarotBookEntry_1002_UVMove_Data` | UVMove | **B** | UVMove 的求值已实现（lib/render/material.dart 的 `evaluateUVMove`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBookMailDialog_1001_ScreenScan` | Scanline | **B** | Scanline 的求值已实现（lib/render/material.dart 的 `evaluateScanline`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBookSiri_1001_Airflow` | Flow | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Flow 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的噪声场，当前只能近似 |
| `UI_TarotBookSiri_1002_Ring` | Ring | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Ring 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的径向衰减函数，当前只能近似 |
| `UI_TarotBookSiri_1003_Trail` | Trail | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Trail 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的拖尾衰减，当前只能近似 |
| `UI_TarotBookSiri_1004_Ring` | Ring | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Ring 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的径向衰减函数，当前只能近似 |
| `UI_TarotBookSiri_1007_Flow` | Flow | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Flow 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的噪声场，当前只能近似 |
| `UI_TarotBookWiki_1006_UVMove_Glitch` | Glitch | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glitch 无求值实现、节点也未引用；接通后预期 C 级：需 shader 的 UV 噪声与 RGB 分离算法，参数不足 |
| `UI_TarotBookWiki_1013_Glitch` | Glitch | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glitch 无求值实现、节点也未引用；接通后预期 C 级：需 shader 的 UV 噪声与 RGB 分离算法，参数不足 |
| `UI_TarotBook_1009_DissolveSwirl_New` | Dissolve | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Dissolve 无求值实现、节点也未引用；接通后预期 C 级：_NoiseTex 的采样与阈值映射不可追溯 |
| `UI_TarotBook_1038_Circle` | Other | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Other 无求值实现、节点也未引用；接通后预期 N 级：静态几何，无材质语义 |
| `UI_TarotBook_1039_Dissolve_1` | Dissolve | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Dissolve 无求值实现、节点也未引用；接通后预期 C 级：_NoiseTex 的采样与阈值映射不可追溯 |
| `UI_TarotBook_1046_Dissolve_1` | Dissolve | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Dissolve 无求值实现、节点也未引用；接通后预期 C 级：_NoiseTex 的采样与阈值映射不可追溯 |
| `UI_TarotBook_1064_UVMove` | UVMove | **B** | UVMove 的求值已实现（lib/render/material.dart 的 `evaluateUVMove`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_1066_UVmove_Data` | UVMove | **B** | UVMove 的求值已实现（lib/render/material.dart 的 `evaluateUVMove`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_1068_RoundGlow` | Glow | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glow 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的光晕核函数，当前只能近似 |
| `UI_TarotBook_1069_DissolveSwirl_New` | Dissolve | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Dissolve 无求值实现、节点也未引用；接通后预期 C 级：_NoiseTex 的采样与阈值映射不可追溯 |
| `UI_TarotBook_1070_UVMove` | UVMove | **B** | UVMove 的求值已实现（lib/render/material.dart 的 `evaluateUVMove`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_1071_OneChannel` | OneChannel | **B** | OneChannel 的求值已实现（lib/render/material.dart 的 `evaluateOneChannel`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_1072_Glow_On` | Glow | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glow 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的光晕核函数，当前只能近似 |
| `UI_TarotBook_1073_Glow_On` | Glow | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glow 无求值实现、节点也未引用；接通后预期 B 级：需 shader 的光晕核函数，当前只能近似 |
| `UI_TarotBook_1074_UVMove` | UVMove | **B** | UVMove 的求值已实现（lib/render/material.dart 的 `evaluateUVMove`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_Aura_33_OneChannel_641` | OneChannel | **B** | OneChannel 的求值已实现（lib/render/material.dart 的 `evaluateOneChannel`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_Card_Dark` | Other | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Other 无求值实现、节点也未引用；接通后预期 N 级：静态几何，无材质语义 |
| `UI_TarotBook_Error_1001_Scanline` | Scanline | **B** | Scanline 的求值已实现（lib/render/material.dart 的 `evaluateScanline`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook_Error_1002_Dissolve` | Dissolve | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Dissolve 无求值实现、节点也未引用；接通后预期 C 级：_NoiseTex 的采样与阈值映射不可追溯 |
| `UI_TarotBook_Error_1006_Glitch` | Glitch | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Glitch 无求值实现、节点也未引用；接通后预期 C 级：需 shader 的 UV 噪声与 RGB 分离算法，参数不足 |
| `UI_TarotBook_Progress_Eff1` | Other | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Other 无求值实现、节点也未引用；接通后预期 N 级：静态几何，无材质语义 |
| `UI_TarotBook_StarProgress_1` | Other | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Other 无求值实现、节点也未引用；接通后预期 N 级：静态几何，无材质语义 |
| `UI_TarotBook_StarProgress_ComOutline1` | Other | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Other 无求值实现、节点也未引用；接通后预期 N 级：静态几何，无材质语义 |
| `UI_TarotBook_StarProgress_ComOutline2` | Other | **N** | 参数已从客户端 Material 提取（floats/colors/textures 齐全），但 kind=Other 无求值实现、节点也未引用；接通后预期 N 级：静态几何，无材质语义 |
| `UI_TarotBook_UVMove_02` | UVMove | **B** | UVMove 的求值已实现（lib/render/material.dart 的 `evaluateUVMove`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
| `UI_TarotBook__Aura_33_OneChannel_642` | OneChannel | **B** | OneChannel 的求值已实现（lib/render/material.dart 的 `evaluateOneChannel`），参数全部来自 materials.json；但十态节点无一引用该材质，无法与官方渲染逐像素对比，故不是 A 级 |
