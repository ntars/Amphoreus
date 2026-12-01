# Amphoreus · 翁法罗斯「如我所书」

![version](https://img.shields.io/badge/version-0.0.1-blue)
![platform](https://img.shields.io/badge/platform-Web%20(Flutter)-blue)
![license](https://img.shields.io/badge/code-Apache--2.0-green)
![docs](https://img.shields.io/badge/docs-MIT-green)

「如我所书」界面（下称「十态」）的 Web 复刻，以及一个可播种、可回放、可锁定的世界模拟层。

## 声明

- 本项目是**非官方玩家二创**作品。
- 本项目是**研究性复刻**，用于学习 Flutter Web 渲染与游戏 UI 结构分析。
- 本项目**不用于任何商业用途**。
- 本项目与米哈游（miHoYo / HoYoverse）**无隶属、赞助或背书关系**。
- 游戏素材版权归**米哈游**所有；仓库不含素材二进制，见 [NOTICE](NOTICE)。
- `RPG_CN.ttf` **不属于 MIT** 许可，单独声明于 [NOTICE](NOTICE)。

## 状态

当前阶段与断点见 [PROGRESS.md](PROGRESS.md)；任务树见 [TODO.md](TODO.md)；已知阻塞见 [ERRORS.md](ERRORS.md)。

**M1 未通过之前，本项目不宣称「完成」**，也不进入 M3/M4（手册第 0 章硬规则）。

## 快速开始

```bash
# 1. 依赖
flutter pub get

# 2. 素材：从本机游戏客户端解包到仓库外目录（仓库不含素材）
#    源目录见 docs/COVERAGE.md 与 tool/hsrext/README.md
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
lib/            Flutter 应用（features/ stage/ states/ theme/ data/ util/）
tool/           构建、校验、门禁、验收脚本（Dart CLI）
test/           单元 / 组件 / 像素基准
web/            PWA shell
assets/         素材输出（sprites fonts spine data），二进制不入库
app/data/       M1 输入：旧管线 dump 的十态节点树与清单（入库）
app/assets/     本机素材（不入库）
attic/          历史实现归档，不参与构建、不改
docs/           设计文档与覆盖率台账
```

## 门禁

```bash
dart run tool/gate_all.dart          # assets → notice → seed → save → geometry → anim → nav → pixel → pwa
dart run tool/acceptance.dart --verify
```

退出码：`0` 通过 / `1` 断言失败 / `2` 环境未就绪。环境未就绪不许改业务代码。

## 许可

| 层 | 许可 | 文件 |
|---|---|---|
| 代码 `lib/` `tool/` `test/` | Apache-2.0 | [LICENSE](LICENSE) |
| 原创文档 | MIT | [LICENSE-MIT](LICENSE-MIT) |
| 游戏素材、`RPG_CN.ttf` | 版权归米哈游，非上述许可 | [NOTICE](NOTICE) |
