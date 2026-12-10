# Amphoreus · 翁法罗斯「如我所书」

![version](https://img.shields.io/badge/version-1.0.0-blue)
![platform](https://img.shields.io/badge/platform-Web%20(Flutter)-blue)
![license](https://img.shields.io/badge/license-MIT-green)

「如我所书」界面（下称「十态」）的 Web 复刻，以及一个可播种、可回放、可锁定的世界模拟层。

## 声明

- 本项目是**非官方玩家二创**作品。
- 本项目是**研究性复刻**，用于学习 Flutter Web 渲染与游戏 UI 结构分析。
- 本项目**不用于任何商业用途**。
- 本项目与米哈游（miHoYo / HoYoverse）**无隶属、赞助或背书关系**。
- 游戏素材版权归**米哈游**所有；仓库不含素材二进制，见 [THIRD-PARTY.md](THIRD-PARTY.md)。
- `RPG_CN.ttf` **不属于 MIT** 许可，单独声明于 [THIRD-PARTY.md](THIRD-PARTY.md)。

## 状态

当前阶段与断点见 [PROGRESS.md](PROGRESS.md)；任务树见 [TODO.md](TODO.md)；已知阻塞见 [ERRORS.md](ERRORS.md)。

**M1 未通过之前，本项目不宣称「完成」**，也不进入 M3/M4（手册第 0 章硬规则）。

## 快速开始

```bash
# 1. 依赖
flutter pub get

# 2. 素材：从本机游戏客户端解包到仓库外目录（仓库不含素材）
#    源目录见 docs/COVERAGE.md；解包器见 tools/hsrext/（Python 包，用法见 docs/21-素材来源与授权.md）
dart run tool/build_assets.dart --src "$AMPHOREUS_SRC" --out assets

# 3. 门禁（全绿才算可交付）
dart run tool/gate_all.dart

# 4. 运行
flutter run -d chrome

# 5. 发布构建
flutter build web --release --pwa-strategy offline-first
python3 -m http.server 8080 --directory build/web
```

## 目录

```
lib/            Flutter 应用（13 个子目录）
├── anim/       动画曲线求值与绑定
├── assets/     资源加载
├── data/       资产索引、材质、泰坦
├── dev/        日志
├── fsm/        状态机迁移
├── game/       星位收集
├── input/      命中测试与手势
├── models/     JSON 模型（node / box / image / text / mask / spine / layout）
├── pwa/        PWA 与预缓存
├── render/     Canvas 绘制（painter / layout / loader / sdf / spine / debug）
├── sim/        确定性世界模拟（与 UI 解耦）
├── stage/      1920×1080 舞台
└── states/     生成的状态数据（GENERATED CODE）
tool/           35 个门禁脚本 + 生成/对账脚本
tools/hsrext/   Unity bundle 解包器（Python 包：ENCR + Oodle + Mr0k + AES）
test/           225 个测试（含渲染探针与帧耗时探针）  # 当前 215 通过 / 10 失败（render_probe 十态探针待修复）
web/            PWA shell
app/data/       十态 JSON、动画曲线、材质、关于页（入库）
app/assets/     本机素材源（不入库，git ls-files 为 0）
sprites/        运行时素材镜像（由 sync_runtime_assets 生成）
attic/          历史实现归档，不参与构建、不改
docs/           设计文档与覆盖率台账（含 22 份编号文档）
```

## 门禁

35 个门禁脚本、38 项调用，一次跑完：

```bash
dart run tool/gate_all.dart 2>&1 | tail -1
# ALL PASS gates=38 failed=0

dart run tool/acceptance.dart --verify   # 台账校验（防改门禁与断言）
dart run tool/gate_all.dart --list       # 逐条指标
```

覆盖：素材溯源、版本单一源、canon 档位、种子确定性、存档往返、几何 AABB、
动画曲线、迁移边出处、逐像素基线、PWA 闭包、覆盖率、字体字形、模拟不变性、
材质分级、帧耗时、文档完整性、TODO 格式、返工三元组、文档路径存在性。

退出码：`0` 通过 / `1` 断言失败 / `2` 环境未就绪。**环境未就绪不许改业务代码。**

`gate_acceptance` 排第一：门禁脚本或测试断言被改过而未重封台账时，
后续所有 PASS 都不作数（手册 §0A.6）。

## 许可

本项目采用 **MIT 许可**，全文见 [LICENSE](LICENSE)。全部原创代码与文档统一适用，不按目录区分，不存在第二套许可。

| 层 | 许可 | 文件 |
|---|---|---|
| 原创代码 `lib/` `tool/` `test/` `web/` 与文档 | **MIT** | [LICENSE](LICENSE) |
| 游戏素材、`RPG_CN.ttf` | 版权归米哈游，不属于本项目许可 | [THIRD-PARTY.md](THIRD-PARTY.md) |
