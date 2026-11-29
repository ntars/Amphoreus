# Amphoreus 塔罗书 UI — 使用手册

本文件对应交付检查单 23.5。手册原件（唯一事实来源）位于
`/Users/ntars/Temp/开发手册/Amphoreus-开发手册.md`；可用 `MANUAL_PATH` 指向其它副本。

## 1. 运行环境

- Node.js ≥ 22（实测 v26.13.1）
- Python ≥ 3.9（仅门禁脚本里的图片/文本工具会用到）
- Chrome / Chromium（`CHROME_PATH` 可覆盖；默认按 macOS Chrome → Chromium → `google-chrome` 顺序查找）
- 零依赖：仓库内没有 `package.json`、没有 `node_modules`，不需要 `npm install`

自检：

```bash
node tools/env_check.mjs          # 期望 exit 0，输出 node=/python=/chrome=/subset=
```

## 2. 本地运行

```bash
node tools/serve.mjs              # 默认 http://127.0.0.1:8080 ，PORT 可覆盖
```

浏览器打开 `http://127.0.0.1:8080/` 后：

- `?state=<id>` 直接打开某个状态；不带参数时提示选择状态
- `?debug=1` 显示节点 id 与几何框
- `?anim=off` 关闭动画（门禁与静态截图比对使用）
- `?t=<ms>` 把动画定位到指定时刻

十个 P0 状态：`entrance` `catalog` `bookletCover` `bookletPage` `talk`
`wikiDialog` `wikiError` `mail` `star` `reward`。

交互：点击按钮 / 书页切换状态，`Esc` 逐级返回；顶部 `devnav` 条可直接跳转状态。

## 3. 门禁

```bash
node tools/run_all.mjs                     # 全量门禁，最后一行应为 ALL GATES PASSED
node tools/verify_geometry.mjs --all --strict   # L1 几何，逐 state 对比 dump stage.aabb
node tools/verify_states.mjs               # 10 状态可打开 + 主链点击 + 命中测试
node tools/verify_assets.mjs               # L2 贴图同名同图
node tools/verify_masks.mjs                # SmoothMask 记录
node tools/verify_render_coverage.mjs      # Image/Graphic/Text/Spine/Button 是否都落到编译字段
node tools/verify_spine_state_refs.mjs     # Spine 骨架引用与源布局元数据（含已知缺口白名单）
node tools/verify_pwa.mjs                  # manifest / Service Worker / 离线 10 态
node tools/check_anim.mjs                  # 动画 clip 绑定
node tools/verify_subset.mjs               # 素材子集完整性
node tools/verify_docs.mjs                 # 文档与任务卡一致性
node tools/verify_materials.mjs            # 材质 JSON 源
node tools/audit_gates.mjs                 # 门禁脚本自身规范
node tools/audit_no_screenshots.mjs        # 禁止截图替代素材
node tools/lint_tasks.mjs tasks.json       # 任务卡 schema
node tools/perf.mjs --state=catalog        # 帧率 / p95
node tools/smoke_matrix.mjs                # 4 组视口
```

门禁脚本只输出 `PASS <n> 项` / `FAIL <n> 项`，退出码 0/1/2（0 通过，1 断言失败，2 环境未就绪）。

## 4. 目录

| 路径 | 内容 |
| --- | --- |
| `app/` | 可直接由静态服务器托管的前端（无构建步骤） |
| `app/data/states/*.json` | 编译后的状态图（节点、几何、贴图、文本、命中） |
| `app/data/clips/` | CSS 关键帧（由 Unity 曲线编译） |
| `app/assets/` | 官方素材（贴图、图集、字体、spine） |
| `dump/` | Unity 采集的节点树（几何事实源） |
| `tools/` | 采集、编译、门禁脚本 |
| `docs/` | 基线、保真度、状态、决策、验收文档 |

## 5. 已知缺口

- M1 布局采集不可复现（原解包已删），`dump/` 作为历史事实源冻结使用。
- Spine 7 节点 / Graphic 35 节点尚未渲染（见 `docs/FIDELITY.md`）。
- `bookletPage` 的 `click:term` / `click:mimi` 在源 prefab 里没有宿主按钮，
  改用 `catalog` 的 `BtnWiki` / `BtnMem` 进入（见 `app/js/fsm.js` 注释）。
