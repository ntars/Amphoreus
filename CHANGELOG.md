# 更新日志

本文档记录 Amphoreus 的**对外发布说明**，格式遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循[语义化版本](https://semver.org/lang/zh-CN/)。

版本唯一真源是根目录 [`VERSION`](./VERSION)。

逐轮开发记录与当时的事实数字留在 [`docs/16-更新日志.md`](./docs/16-更新日志.md)（历史值，不随当前值校验）；本文件只写「这一次发布交付了什么」。

## [1.0.0] - 2026-12-11

首个正式发布版。

### 这个项目是什么

「如我所书」界面（下称「十态」）的 Web 复刻，以及一个可播种、可回放、可锁定的确定性世界模拟层。

它是**非官方玩家二创**与**研究性复刻**，用于学习 Flutter Web 渲染与游戏 UI 结构分析，不用于任何商业用途；与米哈游（miHoYo / HoYoverse）无隶属、赞助或背书关系。游戏素材版权归米哈游所有，**仓库不含素材二进制**，需从本机客户端解包到仓库外目录后再构建，见 [`THIRD-PARTY.md`](./THIRD-PARTY.md)。`RPG_CN.ttf` 不属于 MIT，单独声明。

### 首次发布包含的能力

- **十态界面**：10 个状态的节点树复刻，合计 **2983 个节点**，按 1920×1080 舞台等比适配。
- **自研 Canvas 渲染器**：painter / layout / loader / SDF / spine / mask 分层；文字、矩形、图片、遮罩、spine 骨骼分别有独立绘制路径与调试叠加层。
- **动画**：曲线求值与绑定，clip 与状态的迁移边一一对应，逐条可交叉验证。
- **确定性模拟层**：与 UI 解耦的 `sim/`，同一 seed 现场模拟结局唯一——**10 个种子跑 10 次结局一致**，且与 `seed_vectors.json` 逐条相符；存档字节级往返（5 种子、中途续跑、篡改可检出）。
- **PWA 离线**：`flutter build web --pwa-strategy offline-first`，预缓存清单由门禁守住体积上限。
- **可访问的构建链**：`dart run tool/build_assets.dart --src <解包目录> --out assets` 从素材源重建资产索引，产物不入库。

### 本版的可复现判据

发布时现场跑出的结果（`dart run tool/gate_all.dart`）：

- 门禁 **38 项**，其中 **37 项 PASS**，**1 项 ENV**
- `flutter test` → **225 passed**
- 状态 10、节点 2983、sprite 235（官方像素核验 181，覆盖率 77.0%，孤儿 18）
- 几何最大误差 **0.0000**（阈值 ≤1.0）

### 诚实标注：一项门禁不是通过，是「环境未就绪」

`gate_anim` 的退出码是 **2（ENV）**，不是 0（PASS），也不是 1（FAIL）：本机 `build/clips` 为空——那是导出产物、不入库，源头是压缩的 `.block`，需要先整条解包才能重建。因此「clip 是否与源头曲线一致」这一项**当前无从交叉验证**，已在 [`docs/BLOCKED.md`](./docs/BLOCKED.md)、[`TODO.md`](./TODO.md)、[`ERRORS.md`](./ERRORS.md)（R-AMP-17）三处登记。

同时**拒绝**把 `verifyStatus` 从 `verified` 降级成 `noSource` 来换一盏绿灯——那会把「验过」的记录抹掉，比红着更难发现。

### 已知限制

- 未通过 M1 的判据之前，本项目不宣称「完成」（手册第 0 章硬规则）。
- 素材需自行解包，仓库内不含二进制；`RPG_CN.ttf` 的许可与 MIT 分离。
- 官方像素核验仍有 54 个 sprite 未定论（`unresolved=54`），逐条记录在 `docs/ORPHANS.md` / `docs/UNBOUND.md`。

### 许可

MIT（代码本体）。第三方素材与字体另见 [`THIRD-PARTY.md`](./THIRD-PARTY.md)。
