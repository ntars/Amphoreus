# 未绑定曲线归类（§16.3）

> 数据源：`app/data/anim/_coverage.json`。该文件有三个字段，**口径不同，
> 不能互相加减**（读错就会得出「124 条未绑定」或「158 条未绑定」两种说法，
> 都不是事实）：
>
> | 字段 | 值 | 定义 |
> |---|---:|---|
> | `curves` | 802 | 全部 `AnimationClip` 的曲线总数 |
> | `resolved` | 678 | 成功映射到「节点属性」的曲线数，**按状态累加**——同一 clip 被多个状态托管时会各自计一次 |
> | `unhosted[].curves` 求和 | 158 | **完全找不到宿主 prefab** 的 18 个 clip 所含曲线数（这些曲线一条都没绑上） |
>
> 因此 `802 − 678 = 124` 只是「未精确解析」的粗略差，它**不等于** 158，
> 也不该被当成「124 条未绑定」。真正的未绑定项是下面这张 18 个 clip 的表。
> 上一版本文在这里写了「124 = 802 − 678，158 含重复绑定」，那是没查生成脚本的猜测，
> 已按 `attic/legacy-2026-11/tools/build_bindings.mjs:133`（`unhosted.push`）
> 与 `:140`（按 `hostStates` 循环累加 `resolved`）的实际逻辑更正。

## 未托管的 18 个 clip

| clip | 宿主 prefab | 曲线数 | 归类 |
|---|---|---:|---|
| `Disabled` | `Disabled` | 8 | **按钮态**：UGUI `Selectable` 的四态之一，作用于交互态而非内容动画 |
| `Highlighted` | `Highlighted` | 8 | 按钮态 |
| `Normal` | `Normal` | 8 | 按钮态 |
| `Pressed` | `Pressed` | 8 | 按钮态 |
| `Selected` | `Selected` | 8 | 按钮态 |
| `TBBookletCatalogContent_FadeIn` | `TBBookletCatalogContent` | 18 | **页面淡入**：宿主是独立内容 prefab，非十态主 prefab |
| `TBBookletCatalogContent_FadeOut` | `TBBookletCatalogContent` | 17 | 页面淡出 |
| `TBBookletCoverPageContent_FadeIn` | `TBBookletCoverPageContent` | 18 | 页面淡入 |
| `TBBookletCoverPageContent_FadeOut` | `TBBookletCoverPageContent` | 17 | 页面淡出 |
| `TarotBookBookletBtn_FadeIn` | `TarotBookBookletBtn` | 3 | 按钮淡入 |
| `TarotBookBookletPageRefresh_FadeIn` | `TarotBookBookletPageRefresh` | 5 | 刷新动画 |
| `TarotBookBookletPageRefresh_FadeOut` | `TarotBookBookletPageRefresh` | 5 | 刷新动画 |
| `TarotBookBookletTopBtn_FadeIn` | `TarotBookBookletTopBtn` | 3 | 按钮淡入 |
| `TarotBookMailHintLoop` | `TarotBookMailHintLoop` | 2 | 循环提示 |
| `TarotBookRealMainPageIcon_Loop5` | `TarotBookRealMainPageIcon` | 5 | 图标循环 |
| `TarotBookRealMainPageIcon_Loop6` | `TarotBookRealMainPageIcon` | 5 | 图标循环 |
| `TarotBookSignLongPressNew` | `TarotBookSignLongPressNew` | 21 | 长按反馈（本项目最长未绑定 clip） |
| `TarotBookStoryStarShow` | `TarotBookStoryStarShow` | 2 | 星级展示 |

## 三类成因

| 类别 | 数量 | 为什么没绑上 |
|---|---:|---|
| ① 按钮交互态（`Normal`/`Highlighted`/`Pressed`/`Disabled`/`Selected`） | 5 clip / 40 曲线 | 宿主是 `Selectable` 的状态机，不是节点路径。十态主 prefab 里没有对应节点可挂 |
| ② 独立内容 prefab 的淡入淡出 | 8 clip / 96 曲线 | 宿主 prefab（如 `TBBookletCatalogContent`）只作为 `supportRoots` 出现，不参与十态主 prefab 渲染 |
| ③ 局部反馈动画（长按/刷新/循环/星级） | 5 clip / 22 曲线 | 宿主是独立小组件，主 prefab 里只有静态终态 |

**没有一条是「解析失败」。** 全部是宿主不在十态主 prefab 内，属图层划分问题，
不是解码问题——这与 290 个 Texture2D 的加密 bundle 限制性质完全不同。

## 已绑定的 678 条分布

| 状态 | 曲线数 |
|---|---:|
| `catalog` | 528 |
| `bookletCover` | 72 |
| `bookletPage` | 72 |
| `star` | 6 |
| 其余七态 | 0 |

`entrance` / `mail` / `reward` / `talk` / `wikiDialog` / `wikiError` 为 0——
这六态的动画全部来自 `m_ACLClip` 压缩通道，不在 `m_ClipBindingConstant` 曲线内，
另有 214 个 ACL-only clip 待解码，见 `docs/BLOCKED.md`。

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/gate_anim.dart --json    # clips=83 maxError=0.0000 missingSource=0
python3 tool/verify_anim_curves.py
cat app/data/anim/_coverage.json | head -40
```
