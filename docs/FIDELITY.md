# 保真度差异（§16.3，逐条）

> 「与官方一致」在哪些维度成立、哪些不成立，逐条列出。**不含「基本一致」这类词**。
>
> 三个不同层次的数字必须分清：
> - **A 层**：逐像素相同（可判定，有退出码）
> - **B 层**：同机同浏览器重渲染与自身基线一致（`gate_pixel diff=0`）——证明**确定性**，不证明与官方相同
> - **C 层**：与独立第二实现交叉验证（`render_official_ref.py --compare`）——证明**两个实现对得上**，仍不是官方对拍

## 1. 贴图：235 个引用 sprite 的逐像素核对

数据源 `assets/data/sprite_parity.json`（`gate_sprites` 校验此文件）。

| 判定 | 数量 | 含义 |
|---|---:|---|
| `identical` | 147 | 与解包原图**逐像素相同** |
| `visual_identical` | 34 | 合成后 `Δ ≤ 2/255`；差异仅在 `alpha=0` 像素的 RGB（不参与合成） |
| `unresolved` | 54 | 官方侧 bundle 不可读（`EOFError`），**无法核对**，不是「已一致」 |
| `mismatch` | 0 | — |
| `size_diff` | 0 | — |
| `project_missing` | 0 | — |
| **合计** | **235** | `verified = 147 + 34 = 181`，覆盖率 **77.0%** |

**诚实结论**：181/235 已验证（77.0%），54 个（23.0%）**未验证**。
`unresolved` 不等于通过——`gate_sprites` 的门槛是 `mismatch == 0`，
它拦的是「查出来不一致」，拦不住「查不了」。

## 2. 几何：A 层可判定

`gate_geometry` → `states=10 maxError=0.0000`（阈值 1.0px）。

十态每个节点的 AABB 与 prefab 的 `m_SizeDelta` + `m_AnchoredPosition` + 锚点解算
结果完全一致，误差 0.0000px。这是**纯数据推导**，不涉及渲染，可判定。

## 3. 动画：A 层可判定

| 项 | 数字 |
|---|---|
| `gate_anim` | `clips=83 maxError=0.0000 missingSource=0`（阈值 0.10） |
| `gate_anim_curves` | 重采样 **39** clip / **6818** 采样点 / 最大误差 **0.0000** |
| 总曲线 | 802 条，精确解析 678 |
| 未托管 clip | 18 个 / 158 曲线（见 `docs/UNBOUND.md`） |
| ACL-only clip | 214 个未解码（见 `docs/BLOCKED.md`） |

误差 0.0000 是因为本项目**重新实现了 Unity `AnimationCurve` 的 Hermite 求值**
（`m = slope * dt`，`m0 = k0.outSlope * dt`，`m1 = k1.inSlope * dt`，`Infinity` 哨兵按 0 处理），
不是拿官方播放器的输出对拍。它证明「同一套曲线公式求值一致」，不证明「官方播放器
逐帧渲染一致」。

## 4. 材质：**没有一个 A 级**

| 等级 | 数量 | 含义 |
|---|---:|---|
| A（完全一致） | **0** | — |
| B（近似，差异可描述） | 26 | 用 CSS/Canvas 近似 Unity shader，色差/边缘可测但不显著 |
| C（差异明显） | 8 | 无法近似，例如需要屏幕后处理或自定义 blend |

**34 个材质没有一个做到逐像素一致。** 这是本项目最大的保真度缺口，
比 12.1% 的覆盖率更值得注意：覆盖率低是「数量少」，无 A 级是「质量不到」。
逐条分级与差异说明见 `docs/MATERIALS.md`。

## 5. 渲染交叉验证（C 层，不是官方对拍）

`tool/render_official_ref.py` 是**第二个独立实现**（PIL + 自己的 Sprite 解析），
与本项目 Dart painter 各自从同一份 prefab + 同一批 sprite 渲染，然后比像素：

| 状态 | 与第二实现的一致率 |
|---|---:|
| `entrance` | 99.67% |
| `wikiDialog` / `wikiError` | 99.1% |
| `catalog` | 97.96% |
| `star` | 97.85% |
| `mail` | 97.84% |
| `reward` | 97.73% |
| `talk` | 97.73% |

**这不等于「与官方 97.96% 一致」。** 两个实现如果犯了同一个理解错误，会一起错，
交叉验证照样高分。已知的系统性差异来自 PIL 的整数化与 `resize` 平滑 vs 本项目
逐像素忠实的 Unity 采样语义——差异集中在高亮区，`mail` 的残差分桶实测：
0–31 → meanAbs 2.02；32–63 → 4.91；96–127 → 8.70；224–255 → 21.53。

按禁区 #3 / #7，**不为迎合第二实现去改本项目的 1:1 采样**。

## 6. 字体

`gate_font_glyphs` → `charsNeeded=173 cmapSize=41024 missingGlyphs=0`。
173 个用到的字符全部在 `RPG_CN.ttf` 的 cmap 内，无缺字。

但字形**渲染结果**用 SDF 生成，与 Unity TextMeshPro 的字形采样在 20px 下
存在亚像素差异（`mail` 左下角「点击空白处继续」曾被误判为「双行重影」，
实测只画一次：单独渲染 811 白像素，完整渲染多 865 白像素）。这是字体光栅化差异，
不是坐标或字号错误。

## 7. 性能

`gate_frame` → 十态中位耗时全部 ≤16ms（最贵 `reward` 3.95ms）。
**但这条基线不含 GPU 光栅化与纹理上传**——那部分没测，不能声称「帧率达标」。
详见 `docs/FRAME.md`。

## 8. 未验证项汇总

| 项 | 数量 | 为什么未验证 |
|---|---:|---|
| `unresolved` sprite | 54 | 官方 bundle `EOFError`，读不出来 |
| 未导出 Texture2D | 290 | 加密 bundle（格式 4/10/12/24/25 之外的变体） |
| ACL-only clip | 214 | 需解 `m_ACLClip` 压缩通道 |
| 未托管曲线 | 158（18 clip） | 宿主不在十态主 prefab 内 |
| 材质 A 级 | 34（全部） | 无官方运行时做对拍 |
| GPU 帧耗时 | 十态 | 测试环境无 GPU，需浏览器 DevTools |

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_sprites.dart --json
dart run tool/gate_geometry.dart --json
dart run tool/gate_anim.dart --json
dart run tool/gate_materials.dart --json
dart run tool/gate_font_glyphs.dart --json
dart run tool/gate_frame.dart --json
python3 tool/render_official_ref.py --state catalog --compare
```
