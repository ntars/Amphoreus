# API 与模块说明

## 分层

```
lib/
├── main.dart            入口
├── app.dart             MaterialApp + 字体注册 + 版本号镜像
├── stage/stage.dart     舞台与页面切换
├── render/              Canvas 绘制
├── anim/                动画求值与绑定
├── fsm/                 状态机迁移
├── input/               命中测试与手势
├── sim/                 确定性世界模拟（与 UI 无关）
├── states/              生成的状态数据（GENERATED CODE）
├── models/              JSON 模型
├── data/                资产索引、材质、泰坦
└── dev/log.dart         日志
```

## 核心 API

### 渲染

```dart
NodePainter(
  nodes: nodes,          // 已按 order 排序
  imageCache: images,    // filename -> ui.Image
  wireframe: false,
  showText: true,
).paint(canvas, const Size(1920, 1080));
```

绘制顺序 = 层级 DFS 序 = JSON `order` 字段。`layer`/`depth` **不参与排序**。

### 模型

| 类型 | 文件 | 关键字段 |
|---|---|---|
| `Node` | `models/node.dart` | `id` `order` `box` `img` `text` `mask` `spine` |
| `Box` | `models/box.dart` | 锚点解算后的矩形 |
| `ImageComp` | `models/image_comp.dart` | `mode` `slice` `fill` `tint` `file` |
| `TextComp` | `models/text_comp.dart` | `content` `font` `size` `color` `align` |

### 动画

```dart
// Hermite 求值，与 Unity AnimationCurve 同公式
double evaluate(double t);
```

`m = slope * dt`；`m0 = k0.outSlope * dt`；`m1 = k1.inSlope * dt`；
`Infinity` 哨兵按 0 处理。

### 模拟

```dart
// 纯函数：同 (seed, cycle, tick) 必得同一 state
WorldState simulate(int seed, int cycle, int tick, SimParams params);
```

`lib/sim/` 不 import 任何 `lib/render/` 或 `lib/stage/`——`gate_seed --frozen` 强制。

### 存档

```dart
String encode(SaveFile save);      // -> JSON，含 checksum
SaveFile decode(String json);      // 校验 checksum，篡改抛异常
```

## 状态数据 schema

```jsonc
{
  "schema": 1,
  "state": "catalog",
  "canvas": { "refW": 1920, "refH": 1080, "match": 0.5 },
  "rootId": "n-0000",
  "nodes": [ /* 见 models/node.dart */ ],
  "supportRoots": [ /* 附属 prefab 模板，不渲染 */ ]
}
```

生成器：`dart run tool/build_states.dart`。生成文件头部有 `GENERATED CODE` 标记，
`gate_lint` 校验。
