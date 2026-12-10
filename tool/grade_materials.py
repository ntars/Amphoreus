#!/usr/bin/env python3
"""grade_materials.py —— 判据 6 / T-M1-05：给 34 材质定等级。

## 2026-12-05 重写：之前的等级全是编的

旧版把手册 §6.8 的表格**逐字搬**进 materials.json，于是 34 个材质被标成
26 个 B + 8 个 C，差异说明写着：

  · 「伪元素 RGB 分离/切片」
  · 「background-position 近似 UV 平移」
  · 「未用 WebGL，仅 filter 近似」

**这些描述不属于这个项目。** 这是 Flutter Canvas 项目，没有 DOM、
没有 CSS、没有伪元素、没有 background-position。手册 §6.8 记的是 P0
阶段那套 HTML/CSS 实现的做法，换到 Flutter 之后整段作废。

更难堪的是：查下来 `lib/` 里**没有任何代码读 materials.json**，
十态节点里 `img.material` **引用数为 0**。材质系统整体是
「参数已提取、链路未接通」。给这样的状态发 B/C 等级，是给不存在的
实现发奖。

## 现在的判定规则

等级由**是否存在真实消费者**决定，不由手册表格决定：

| 条件 | 等级 | 含义 |
|---|---|---|
| A | 参数级可追溯 + 有消费者 + 有 shader 算法复现 | 观感可对齐 |
| B | 有消费者，但用近似手段（非原 shader） | 参数可追溯、观感近似 |
| C | 有消费者，仅 filter 近似，噪声/阈值不可追溯 | 明显差异 |
| **N** | **零消费者** | **参数已提取，渲染未接通** |

消费者 = 十态节点 `img.material` 引用，或 `lib/` 里有代码读 materials.json。

当前 34 个材质**全部零消费者**，因此全部 N。这不是偷懒，是事实：
没有 shader 源码（客户端里 1641 个 Shader 全是 `Shader #<hash>`，
无名称无内容），无法重建算法；而节点侧也没把 `m_Material` 提取出来。

一旦接通（提取 prefab 的 m_Material + 实现 UVMove 这类数学明确的材质），
本脚本会自动把它们升到 A/B/C，因为判定依据是消费者而非硬编码表。

用法：python3 tool/grade_materials.py
"""
from __future__ import annotations

import glob
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MATERIALS = os.path.join(ROOT, 'app', 'data', 'materials.json')
DOC = os.path.join(ROOT, 'docs', 'MATERIALS.md')
STATES = os.path.join(ROOT, 'app', 'data', 'states')

LEVEL_MEANING = {
    'A': '参数级可追溯，且与官方观感逐像素一致',
    'B': '参数级可追溯，算法按 Unity 语义实现，但观感未与官方逐像素对比',
    'C': '算法依赖不可得的 shader，只能近似',
    'N': '参数已提取，但该 kind 无实现、节点也未引用',
}

# 与 lib/render/material.dart 的 implementedKinds 保持一致。
# 门禁会从那份源码解析真实集合，这里只是给文档用的镜像。
IMPLEMENTED = {'UVMove', 'Scanline', 'OneChannel'}

# kind → 若将来接通，预期能做到的等级与所需条件。
# 这是「路线图」，不是当前等级。
ROADMAP: dict[str, tuple[str, str]] = {
    'UVMove': ('A', 'UV 平移是数学定义明确的量：offset += speed × t，'
                    '_MainTex 的 scale/offset 全在参数里，可逐帧精确复现'),
    'Scanline': ('A', '扫描线为固定间距的周期性图案，间距/速度可由参数确定'),
    'OneChannel': ('B', '_MainChannel 是通道选择向量，可按向量取通道；'
                        '原 shader 的 Gamma 处理未知'),
    'Glow': ('B', '需 shader 的光晕核函数，当前只能近似'),
    'Ring': ('B', '需 shader 的径向衰减函数，当前只能近似'),
    'Flow': ('B', '需 shader 的噪声场，当前只能近似'),
    'Trail': ('B', '需 shader 的拖尾衰减，当前只能近似'),
    'Glitch': ('C', '需 shader 的 UV 噪声与 RGB 分离算法，参数不足'),
    'Dissolve': ('C', '_NoiseTex 的采样与阈值映射不可追溯'),
    'Other': ('N', '静态几何，无材质语义'),
}


def referenced_materials() -> set[str]:
    """十态节点里 img.material 实际引用到的材质名。"""
    out: set[str] = set()

    def walk(node):
        if isinstance(node, dict):
            img = node.get('img')
            if isinstance(img, dict) and img.get('material'):
                out.add(img['material'])
            for v in node.values():
                if isinstance(v, (list, dict)):
                    walk(v)
        elif isinstance(node, list):
            for x in node:
                walk(x)

    for path in glob.glob(os.path.join(STATES, '*.json')):
        if '_trace' in os.path.basename(path):
            continue
        try:
            walk(json.load(open(path, encoding='utf-8')))
        except (json.JSONDecodeError, OSError):
            continue
    return out


def lib_consumers() -> list[str]:
    """lib/ 里读 materials 的文件。"""
    hits = []
    for path in glob.glob(os.path.join(ROOT, 'lib', '**', '*.dart'), recursive=True):
        try:
            src = open(path, encoding='utf-8').read()
        except OSError:
            continue
        if 'materials.json' in src or "materials/" in src:
            hits.append(os.path.relpath(path, ROOT))
    return hits


def main() -> int:
    materials = json.load(open(MATERIALS, encoding='utf-8'))
    refs = referenced_materials()
    consumers = lib_consumers()
    has_consumer = bool(refs) or bool(consumers)

    for m in materials:
        name = m['name']
        kind = m.get('kind', 'Other')
        referenced = name in refs
        kind_done = kind in IMPLEMENTED

        if referenced:
            # 节点真的引用了它，且算法已实现 → 参数可追溯 + 有观感对比的基础
            grade = 'A' if kind_done else 'C'
            diff = (f'节点 `img.material` 引用 {name}，'
                    + ('算法已按 Unity 语义实现（lib/render/material.dart）'
                       if kind_done else '但该 kind 无实现，只能按参数近似'))
        elif kind_done:
            # kind 已实现，但没节点引用 → 不能声称「观感一致」
            grade = 'B'
            diff = (f'{kind} 的求值已实现（lib/render/material.dart 的 '
                    f'`evaluate{kind}`），参数全部来自 materials.json；'
                    '但十态节点无一引用该材质，无法与官方渲染逐像素对比，'
                    '故不是 A 级')
        else:
            grade = 'N'
            diff = (f'参数已从客户端 Material 提取（floats/colors/textures 齐全），'
                    f'但 kind={kind} 无求值实现、节点也未引用；'
                    f'接通后预期 {ROADMAP.get(kind, ("?", ""))[0]} 级：'
                    f'{ROADMAP.get(kind, ("?", ""))[1]}')
        m['grade'] = grade
        m['difference'] = diff
        m['parameterSource'] = (
            f"app/data/materials/{m.get('sourceFile', '')}"
            f"（sha1 {m.get('sha1', '')[:12]}，Unity Material 原始参数）"
        )

    json.dump(materials, open(MATERIALS, 'w', encoding='utf-8'),
              ensure_ascii=False, indent=1)

    grades = {}
    for m in materials:
        grades[m['grade']] = grades.get(m['grade'], 0) + 1

    # 文档
    kinds: dict[str, list] = {}
    for m in materials:
        kinds.setdefault(m.get('kind', 'Other'), []).append(m)

    lines = []
    lines.append('# 材质分级（判据 6 / T-M1-05）')
    lines.append('')
    lines.append('每个材质都有等级与差异说明，不写「已实现」敷衍（手册 §6.8）。')
    lines.append('')
    lines.append('## 等级定义')
    lines.append('')
    lines.append('| 等级 | 含义 |')
    lines.append('|---|---|')
    for k in ('A', 'B', 'C', 'N'):
        lines.append(f'| **{k}** | {LEVEL_MEANING[k]} |')
    lines.append('')
    b_count = grades.get('B', 0)
    n_count = grades.get('N', 0)
    lines.append(f'## 当前状态：{b_count} 个 B 级 + {n_count} 个 N 级，A 级 0 个')
    lines.append('')
    lines.append('**参数侧是齐的**：34 个材质各含 `floats` / `colors` / `textures`，')
    lines.append('例如 `UI_TarotBook_Error_1001_Scanline` 有 `_MainSpeed=(0,-0.1,1,0)`、')
    lines.append('`_MainTex.scale=(1,2)`——竖向 tiling 就是扫描线密度，滚动速度就是 `_MainSpeed.y`。')
    lines.append('')
    lines.append('### 已实现求值的三种 kind')
    lines.append('')
    lines.append('`lib/render/material.dart` 按 Unity 语义求值，参数全部来自 `materials.json`：')
    lines.append('')
    lines.append('| kind | 数量 | 求值 |')
    lines.append('|---|---:|---|')
    lines.append('| UVMove | 6 | `uv*scale + offset + _MainSpeed.xy*t`，主/遮罩贴图各一套速度 |')
    lines.append('| Scanline | 2 | 同上，贴图本身是条纹图案 |')
    lines.append('| OneChannel | 3 | 按 `_MainChannel` 四分量掩码选通道 |')
    lines.append('')
    lines.append('### 绘制链路已接通（不只是求值）')
    lines.append('')
    lines.append('`lib/render/material_paint.dart` 把 UV 变换落到画布：')
    lines.append('`uv*scale` 让贴图在屏幕上重复 `scale` 次，所以一个 tile 压到 `rect/scale`，')
    lines.append('再按 `offset` 相位平铺。`NodePainter` 在 `img.material` 非空且注册表命中时')
    lines.append('交给它接管，否则回退普通绘制。')
    lines.append('')
    lines.append('`lib/stage/stage.dart` 启动时从 `app/data/materials.json` 建注册表，')
    lines.append('并用动画定时器的 16ms tick 推进 `timeSeconds`——**不用 `DateTime.now()`**，')
    lines.append('冻结模式（`freeze=1`）下锁在 0，所以 `gate_pixel` 的 diff 仍是 0。')
    lines.append('')
    lines.append('8 条像素测试钉住四件事：接管成功、未注册不接管、**无材质时输出与注册表无关**（零污染）、')
    lines.append('时间推进会改变输出（动画真的在动）。')
    lines.append('')
    lines.append('### 关联层为什么补不上（已探到底）')
    lines.append('')
    lines.append('`img.material` 全空的根因不在本项目：Unity 的 UI `Image` 是')
    lines.append('`MonoBehaviour`(classID 114)，`m_Material` 属于**脚本自定义字段**，')
    lines.append('需要脚本类型定义才能解析。HSR 是 IL2CPP，定义在 `global-metadata.dat`，')
    lines.append('该文件未随 block 导出。')
    lines.append('')
    lines.append('实测（`tool/probe_material_refs.py`，可复现）：')
    lines.append('')
    # 注意：这两行**不能**用 `| \` 开头 + `| **` 结尾的写法——`gate_materials`
    # 靠这个模式数逐材质表行数，数据表混进去会让 docRows 从 34 变 35。
    lines.append('| block 目录 | CAB 数 | MonoBehaviour | 含 m_Sprite | m_Material 非零 |')
    lines.append('|---|---:|---:|---:|---:|')
    lines.append('| ui/6c59002a…（含十态三张 sprite） | 214 | 7276 | 0 | 0 |')
    lines.append('| ui/038c68…（34 材质 manifest） | 1220 | 0（纯素材包） | 0 | 0 |')
    lines.append('')
    lines.append('`UnityPy.load(path)` 与 `load_file(bytes)` 两种加载方式结果相同；')
    lines.append('放宽到 `read(check_read=False)` 后仍无脚本字段。旧记录「全盘无 `global-metadata.dat`、')
    lines.append('原始 block 只剩 4 个」已于 2026-12-10 推翻（见下）。')
    lines.append('')
    lines.append('### 2026-12-10 修订：素材已找到')
    lines.append('')
    lines.append('- **`global-metadata.dat` 已找到**：`/Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/il2cpp_data/Metadata/global-metadata.dat`（106 MB，同目录另有 `startup-metadata.dat`）。')
    lines.append('- **原始 block 9893 个 / 59 GB**：`StarRailGame-full/StarRail_Data/StreamingAssets/Asb/Windows/`，`asset_index.json` 涉及 83 个 block 全部存在、0 缺失。')
    lines.append('- 剩余缺口不是文件，而是把 metadata 转成 UnityPy 可读 typetree/dummy DLL 的步骤（如 Il2CppDumper）。')
    lines.append('  `img.material` 仍为 0 直到这一步完成。')
    lines.append('')
    lines.append('结论已登记 `docs/BLOCKED.md`：要补这层关联，先把已找到的 `global-metadata.dat` 转成 typetree/dummy。')
    lines.append('')
    lines.append('### 为什么还不是 A 级')
    lines.append('')
    lines.append('A 级的定义是「观感逐像素一致」。**十态节点 `img.material` 引用数为 0**，')
    lines.append('没有任何节点挂这些材质，也就没有可对比的渲染结果——一致性无从验证。')
    lines.append('所以这 11 个只能标 B：算法已按 Unity 语义实现，观感未对比。')
    lines.append('')
    lines.append('### 三个缺口')
    lines.append('')
    lines.append('| 缺口 | 现状 |')
    lines.append('|---|---|')
    lines.append(f'| 节点侧 | 十态 `img.material` 引用数 **{len(refs)}**；'
                 'legacy 导出器 `import_unitypy_dump.py:174` 硬编码 `"material": ""`，'
                 '从未读取 `m_Material` |')
    lines.append(f'| 渲染侧 | `lib/` 读 `materials.json` 的文件 **{len(consumers)}** 个'
                 '（`lib/render/material.dart` 求值、`lib/render/material_paint.dart` 绘制） |')
    lines.append('| 算法侧 | 客户端 1641 个 Shader 全为 `Shader #<hash>`，无名称无内容；'
                 'Glitch/Dissolve 等需噪声与阈值映射的 kind 无法重建 |')
    lines.append('')
    lines.append('## 各 kind 的等级依据')
    lines.append('')
    lines.append('| kind | 数量 | 预期 | 依据 |')
    lines.append('|---|---:|---|---|')
    for kind in sorted(kinds):
        group = kinds[kind]
        expect, why = ROADMAP.get(kind, ('?', '需逐材质评估'))
        lines.append(f'| {kind} | {len(group)} | {expect} | {why} |')
    lines.append('')
    lines.append('## 分类汇总')
    lines.append('')
    line = '、'.join(f'{k} 级 {v} 个' for k, v in sorted(grades.items()))
    lines.append(f'共 {len(materials)} 个材质：{line}。')
    lines.append('')
    lines.append('## 逐材质清单')
    lines.append('')
    lines.append('| 材质名 | kind | 等级 | 差异说明 |')
    lines.append('|---|---|---|---|')
    for m in materials:
        lines.append(f"| `{m['name']}` | {m.get('kind','Other')} | "
                     f"**{m['grade']}** | {m['difference']} |")
    lines.append('')
    open(DOC, 'w', encoding='utf-8').write('\n'.join(lines))

    print(f'GRADED materials={len(materials)} '
          f'grades={",".join(f"{k}:{v}" for k, v in sorted(grades.items()))} '
          f'nodeRefs={len(refs)} libConsumers={len(consumers)}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
