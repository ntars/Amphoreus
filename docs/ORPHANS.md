# 孤儿 PNG（§16.3）

> **18 个**。口径：`app/assets/sprites/` 磁盘 253 个，十态状态 JSON 的节点
> 实际引用 235 个，差集 18。
>
> 这个数字此前一直算错成 **35**，原因是 `tool/orphan_audit.dart` 扫的是
> `assets/sprites/`（276 个文件的遗留目录，不被运行时使用），而不是
> `app/assets/sprites/`（253 个，pubspec 的 `sprites/` 从这里镜像）。
> 同时它按 `app/data/assets.json` 的 241 项算「已引用」，比真正参与渲染的 235
> 多 6 项——两个口径都不对，误差叠加。已修正，并顺手修掉该脚本里
> `sublist(0, 20)` 在孤儿少于 20 时崩溃的潜伏 bug。

## 三类，各 6 个

### ① 遮罩图（6）

| 文件 | 用途 | 为什么没引用 |
|---|---|---|
| `circleslice-mask.png` | 圆形裁切遮罩 | 状态 JSON 里这些节点只存了 `sprite` 名，遮罩走 UGUI `Mask` 组件而非 `Image`——本项目 painter 未实现 `Mask` 通道 |
| `tarot-book-chart-cata-tab-bg-mask.png` | 图表页签底遮罩 | 同上 |
| `tarot-book-collect-reward-mask-mask.png` | 收集奖励遮罩 | 同上（注意双 `-mask` 后缀是官方原名，不是本项目拼错） |
| `tarot-book-reward-avatar-mask-mask.png` | 奖励头像遮罩 | 同上 |
| `tarotbookiconwait-mask.png` | 等待图标遮罩 | 同上 |
| `tarotbookiconwaitlight-mask.png` | 等待高亮遮罩 | 同上 |

**成因统一**：`Mask` 是渲染通道，不是贴图节点。这 6 张在官方 prefab 里作为
`Mask.alphaCutoff` 的纹理来源存在，但十态静帧的最终视觉已由父节点的合成结果体现，
单独贴出来反而错。属于「解包得到但设计上不单独绘制」。

### ② 按钮装饰（6）

| 文件 | 用途 |
|---|---|
| `tarotbookbtncomdecoicon1-610d2a1c.png` | 通用按钮装饰图标 1 |
| `tarotbookbtncomdecoicon2-f782bbf1.png` | 通用按钮装饰图标 2 |
| `tarotbookbtndecoicon-055e0fe5.png` | 按钮装饰图标 |
| `tarotbookbtndecopattern-c955eefb.png` | 按钮装饰花纹 |
| `tarotbookbtnpattern-598be4f6.png` | 按钮花纹 |
| `tbbtncloseicon-bf42ffc5.png` | 关闭按钮图标 |

**成因**：这些属于 `Normal`/`Highlighted`/`Pressed` 的**按钮态切换**视觉，
与 `docs/UNBOUND.md` 里 5 个按钮态 clip 同一根源。十态主 prefab 只存静态终态，
按钮在未交互时不显示装饰层。

### ③ 图标与图案（6）

| 文件 | 用途 |
|---|---|
| `tarotbookbookdecoitem-6be4a46f.png` | 书页装饰件 |
| `tarotbookicon-323386a3.png` | 通用图标 |
| `tarotbookiconwaitprogress-e0c0a002.png` | 等待进度条 |
| `tarotbookmailstaricon-f14cf64f.png` | 邮件星标 |
| `tarotbooktoasticon-6b76701d.png` | Toast 图标 |
| `tbenergyhintbgpattern-fdbed0cf.png` | 体力提示底纹 |

**成因**：Toast / 进度条 / 体力提示都是**运行时弹出层**，十态静帧里没有它们的
挂载点。`tarotbookmailstaricon` 属未读角标，同理。

## 处置决定

**保留，不删。** 理由：

1. 它们全部来自 `app/assets/sprites/`——即官方 bundle 的解包产物，**不是占位图、
   不是截图、不是手工裁图**，符合判据 3（贴图全原名原图）；
2. 删掉它们不减少任何渲染输出，反而会让后续补 `Mask` 通道 / 按钮态 / Toast 时
   重新解包一遍；
3. 它们是「解包有、十态用不到」，不是「应该用却没接上」——这个区别写在
   `docs/BLOCKED.md` 之外，因为这里没有阻塞，只是范围差。

## 遗留目录 `assets/sprites/`（276 个）

与运行时无关。里面多出的 23 个文件是**开发早期的手工素材与操作截图**
（`official_home_2560.png`、`screen.png`、`click_path.png`、`hover_path.png`、
`after_esc.png`、`dbl_path.png` 等）。

它们不被任何状态引用，也未被 pubspec 映射，因此不违反 R-AMP-14（该门禁校验的是
**被引用的** sprite 有无解包溯源，`gate_screenshots` 报 `traced=235 violations=0`）。

**未被任何代码读取**，逐处核对过：

| 出现位置 | 是物理路径还是 URL |
|---|---|
| `pubspec.yaml` | `- sprites/` → 根目录 `sprites/`，与 `assets/sprites/` 无关 |
| `tool/gen_precache_manifest.py:52` | 读 `app/assets/sprites/`（物理），输出 `assets/sprites/<fn>`（**URL 前缀**） |
| `tool/gate_pwa.dart:95` | 统计 `assets/sprites/` 开头的 **URL** 数量 |
| `tool/orphan_audit.dart` | 已从 `assets/sprites/` 改为 `app/assets/sprites/` |

即 `assets/sprites/` 这个物理目录是**历史残留**：Flutter Web 编译后的资源 URL 形如
`assets/sprites/x.png`，早期误把它当物理目录建了一份。现不删（无版本控制保护，
删除不可逆），但已确认不参与构建、不参与渲染、不参与门禁。

多出的 23 个文件名：

```
after_esc  book_after  book_enter  click_path  dbl_path  dbl_path_after
enter_left  focus_left  hover_path  input_enter  menu_crop  host_menu_crop
focus_left_crop  game_launch  game_launch4  nav_LEFT  nav_RIGHT  nav_UP
nav_TAB_TAB_ENTER  official_home_2560  path_native_window  screen  tab2
```

名字即证据：`official_home_2560`、`screen`、`click_path`、`hover_path` 是操作截图，
`nav_LEFT`/`nav_UP`/`nav_RIGHT` 是早期手工裁的导航图标。**它们从未进入
`app/assets/sprites/`，也从未被引用于任何状态 JSON。**

## 复现

```bash
cd /Users/ntars/Documents/Github/Amphoreus
dart run tool/orphan_audit.dart
# ORPHAN_AUDIT referenced=235 disk=253 orphans=18
```
