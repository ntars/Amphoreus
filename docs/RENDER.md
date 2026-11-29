# 渲染层（DOM 复刻）

本文件记录 `app/js/{render,image,text,mask}.js` 如何把 `app/data/states/*.json` 还原成 DOM。
所有取值只来自 `dump/`，出现数据缺口时记账或标 BLOCKED，不用截图/肉眼反推。

## 1. 布局：扁平挂载 + 绝对坐标

`dump` 的 `stage.aabb` 是**屏幕空间绝对矩形**，DOM 若按层级嵌套会二次累加父坐标（早期版本整页被压到左上 200px）。

- `tools/build_layout.mjs` 直接把 `finalBox` 写成绝对值（`node.box` / `node.abs` 各存一份）。
- `#stage` 尺寸 1920×1080，子节点全部 `position:absolute`，用 `left/top/width/height` 落位。
- 绘制顺序用 `z-index = node.order`（`order` = 前序遍历序号，等价 Unity 的 sibling 次序）。
- 层级只保留语义（`node.parent`），用于遮罩、动画绑定与可访问性，不影响坐标。

## 2. 层级与可见性

编译期 `flatten()` 沿着树传递两个继承量：

| 继承量 | 规则 | 落点字段 |
|---|---|---|
| 可见性 | `visible = parentVisible && (node.active !== false)` | `active`（含继承）/ `selfActive`（自身） |
| 透明度 | `alpha = parentAlpha × 自身 CanvasGroup/Graphic alpha` | `alpha`（含继承）/ `selfAlpha`（自身） |

`parent` 字段必须是 `n-XXXX` 原值，**不能再次加前缀**（历史 bug：写出 `n-n-0000`，导致父子链全断、遮罩子树为空）。

## 3. 图片

`app/js/image.js`：

- `img.src` 是 sprite **名**，`app/data/assets.json` 的 `sprites[name].file` 指向 `app/assets/...`。
- `imageType` → `aspect`：`stretch | keep(contain) | slice`；`slice` 走 `border-image`，Unity `Border(l,b,r,t)` 映射 `border-image-slice(t r b l) fill`。
- 顶点色非白：`background-color: <color>` + `background-blend-mode: multiply`（Unity 顶点色是乘算到贴图）。
- `filled` 用 `clip-path` 按 `fillAmount`/`fillMethod` 裁切。

## 4. 文字

`app/js/text.js`：`{raw,font,size,color,align,lineSpacing,charSpacing,quads}`。
Unity `TextAnchor` 的 `upper|middle|lower` × `Left|Center|Right` 映射到 flex 的 `align-items/justify-content` 与 `text-align`。
字体 `app/assets/fonts/RPG_CN.ttf`（`assets.json.fonts` 登记，`css/app.css` 有 `@font-face`）。

## 5. 遮罩

`app/js/mask.js` 在**所有元素生成后**统一计算（依赖祖先链与绝对坐标）。

编译期字段（`build_layout` 输出，`verify_masks.mjs` 校验）：

| 字段 | 取值 |
|---|---|
| `mask` | `rect`（Mask/RectMask2D）· `rect-round`（SmoothMask Rectangle）· `sprite`（SmoothMask Texture） |
| `maskKind` | `Mask` · `RectMask2D` · `SmoothMask` |
| `maskType` | `Rectangle` · `Texture` · `Mask` · `RectMask2D` |
| `reverseMask` / `smoothMaskReverse` | 反相遮罩 |
| `maskRadius` | 圆角半径（当前只用于记账） |
| `smoothMask.source.spritePathId` | Texture 遮罩的 sprite（经 `assets.spritePathIds` 反查资产键） |

运行时映射：

- 正向矩形 → `clip-path: inset(...)`（相对节点自身盒）。
- 反相矩形 → `clip-path: path(evenodd, "外框 + 洞")`。`Bg/ScreenBg/RevertMask` 就靠它把壁纸抠到画框**外部**。
- Texture → `mask-image: url(sprite)` + `mask-mode: luminance` + `mask-size: 100% 100%`，逐后代挂载。

统计入口：`window.__MASK_REPORT__ = { clipped, reversed, texture, unsupported }`。

## 6. 动画

见 [ANIM.md](ANIM.md)。两条本层必须遵守的补充规则：

1. `m_Color.r/g/b` 只动单分量时，缺省分量回落到节点自身顶点色（`data-color`），否则会退化成黑块。
2. clip 时长取 `max(m_StopTime, 最长关键帧时间)`。部分 clip 的 `m_StopTime` 是旧状态值（如 1s，而曲线延伸到 13s），只按 `m_StopTime` 归一化会把所有关键帧压到 offset 1，取到错误末值。

## 7. 门禁

```
node tools/verify_geometry.mjs <state>   # 逐节点 aabb 与 dump 对比，1px 内
node tools/verify_masks.mjs              # SmoothMask 记录数与编译字段契约
node tools/check_anim.mjs                # 10 state 动画报告
node tools/smoke.mjs --state <state> --allow-missing
```

当前结果：`verify_geometry` catalog 457/457、bookletCover 410/410、star 147/147 在 1px 内；
`verify_masks` PASS（145 records, Texture=133, Rectangle=12, reverse=7）；`check_anim` 10/10 PASS。

## 8. 已知缺口（数据不足，不臆造）

- `DesktopPanel/Bg` = `WhiteBG` 纯白、`material` 字段为空、`alpha=1`：编译结果即白色面板。实机若有运行时模糊/代码驱动 alpha，dump 未导出，标 BLOCKED。
- `ComCircle30`（`GoToPanel/HintPanel/BtnPanel/BtnGo/.../Mask`）贴图在 `hsr-ui-extract` 中不存在，遮罩退化为不裁剪并记 `unsupported`。
- `Outside/PageInfo` 等在 1920 舞台外（`box.l` 达 2214），属于滑动面板的屏外部分，保留但不隐式裁切。
- `star` 态只抓到 147 节点（面板关闭态），`Root/CenterPanel/Content/StarContent` 不存在，StarPanel FadeIn/FadeOut 19 条曲线只绑到 3 条。
