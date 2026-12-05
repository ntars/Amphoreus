#!/usr/bin/env node
/**
 * audit_no_screenshots.mjs —— R-AMP-14 / 手册 §2.4 / §0.7 审计。
 *
 * 铁律：**屏幕截图不得作为渲染源，只有解包数据可以驱动渲染。**
 * 此前这条规则没有机器判定（手册点名的本脚本并不存在），完全靠自觉。
 *
 * 审计四项：
 *   1. 渲染代码不引用截图/marker 产物
 *      （`lib/` 里不得出现 `docs/shots`、`screenshot`、`official_ref`、`render_probe`）。
 *   2. 渲染数据不指向截图
 *      （十态 JSON 的 `img.file` 必须落在 `app/assets/sprites/`）。
 *   3. 每个 sprite 必须有解包溯源
 *      （`app/data/assets.json` 里有 `textureSize` + `rect` + `sourceBlock`）。
 *      截图裁出来的图没有这些字段——这一条是判定「是不是截图」的核心。
 *   4. 大尺寸图的 rect 必须落在官方 textureSize 内
 *      （宽高 ≥ 1280×720 的 sprite，`rect` 必须完整落在 `textureSize` 里。
 *       atlas 裁切是正常做法（如 8007 从 2048² 裁 2022×1972），
 *       截图则没有可对上的 textureSize——差别在这里，不在「是否覆盖全纹理」。）
 *
 * 用法：
 *   node tool/audit_no_screenshots.mjs [--json]
 * 退出码：0 通过 / 1 违规 / 2 环境未就绪。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const jsonOut = process.argv.includes('--json');

/** 截图/marker 产物的路径特征。 */
const SCREENSHOT_TOKENS = [
  'docs/shots',
  'screenshot',
  'official_ref',
  'render_probe',
];

const problems = [];
const metrics = {
  libFiles: 0,
  stateFiles: 0,
  spriteRefs: 0,
  traced: 0,
  fullscreen: 0,
  violations: 0,
};

function walk(dir, ext, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, ext, out);
    else if (e.name.endsWith(ext)) out.push(p);
  }
  return out;
}

// ── 1. 渲染代码不得引用截图产物 ────────────────────────────────
for (const file of walk(path.join(ROOT, 'lib'), '.dart')) {
  metrics.libFiles++;
  const text = fs.readFileSync(file, 'utf8');
  // 去掉行注释，避免把「不许用 docs/shots」这类说明算成违规。
  const code = text
    .split('\n')
    .map((l) => l.replace(/\/\/.*$/, ''))
    .join('\n');
  for (const token of SCREENSHOT_TOKENS) {
    if (code.includes(token)) {
      problems.push(`lib 引用截图产物 '${token}'：${path.relative(ROOT, file)}`);
    }
  }
}

// ── 读取溯源与十态 ────────────────────────────────────────────
const assetsPath = path.join(ROOT, 'app', 'data', 'assets.json');
if (!fs.existsSync(assetsPath)) {
  console.error('缺少 app/data/assets.json');
  process.exit(2);
}
const assets = JSON.parse(fs.readFileSync(assetsPath, 'utf8'));
const sprites = assets.sprites || {};

const statesDir = path.join(ROOT, 'app', 'data', 'states');
const stateFiles = fs.existsSync(statesDir)
  ? fs.readdirSync(statesDir).filter((f) => f.endsWith('.json') && !f.startsWith('_'))
  : [];
metrics.stateFiles = stateFiles.length;
if (metrics.stateFiles === 0) {
  console.error('缺少 app/data/states/*.json');
  process.exit(2);
}

// ── 2 & 3. 每个渲染引用都要落在 sprites/ 且有溯源 ─────────────
const seen = new Set();
for (const sf of stateFiles) {
  const doc = JSON.parse(fs.readFileSync(path.join(statesDir, sf), 'utf8'));
  for (const node of doc.nodes || []) {
    const img = node.img;
    if (!img || !img.file) continue;
    metrics.spriteRefs++;
    if (!img.file.startsWith('sprites/')) {
      problems.push(`${sf}:${node.id} img.file 不在 sprites/：${img.file}`);
      continue;
    }
    const key = img.sprite || img.src;
    if (!key || seen.has(key)) continue;
    seen.add(key);
    const rec = sprites[key];
    if (!rec) {
      problems.push(`${sf} 引用 ${key} 在 assets.json 无溯源记录`);
      continue;
    }
    if (!rec.textureSize || !rec.rect || !rec.sourceBlock) {
      problems.push(`${key} 缺 textureSize/rect/sourceBlock（截图嫌疑）`);
      continue;
    }
    metrics.traced++;
  }
}

// ── 4. 全屏尺寸图必须对上官方 Texture2D ──────────────────────
for (const [key, rec] of Object.entries(sprites)) {
  const w = Number(rec.w) || 0;
  const h = Number(rec.h) || 0;
  if (w < 1280 || h < 720) continue;
  metrics.fullscreen++;
  const ts = rec.textureSize;
  const rect = rec.rect;
  if (!Array.isArray(ts) || ts.length < 2 || !Array.isArray(rect) || rect.length < 4) {
    problems.push(`${key} 全屏尺寸但缺 textureSize/rect`);
    continue;
  }
  // 尺寸必须与 rect 的宽高一致（证明这张 PNG 就是该 rect 的裁切结果）。
  if (rect[2] !== w || rect[3] !== h) {
    problems.push(`${key} 尺寸 ${w}x${h} 与 rect 宽高 ${rect[2]}x${rect[3]} 不符`);
  }
  // rect 必须完整落在官方纹理内。
  if (rect[0] < 0 || rect[1] < 0 || rect[0] + rect[2] > ts[0] || rect[1] + rect[3] > ts[1]) {
    problems.push(
      `${key} rect ${rect.join(',')} 越出 textureSize ${ts[0]}x${ts[1]}——按截图嫌疑处理`,
    );
  }
}

metrics.violations = problems.length;
const ok = problems.length === 0;

if (jsonOut) {
  console.log(
    JSON.stringify({
      gate: 'audit_no_screenshots',
      ok,
      metrics,
      detail: ok
        ? `R-AMP-14 无反截图：${metrics.spriteRefs} 个渲染引用全部来自解包素材，` +
          `${metrics.traced} 个唯一 sprite 有 textureSize/rect/sourceBlock 溯源，` +
          `全屏图 ${metrics.fullscreen} 个均对上官方 Texture2D`
        : problems.slice(0, 5).join('; '),
    }),
  );
} else {
  for (const p of problems) console.log(`  VIOLATION ${p}`);
  console.log(
    `${ok ? 'PASS' : 'FAIL'} audit_no_screenshots lib=${metrics.libFiles} ` +
      `refs=${metrics.spriteRefs} traced=${metrics.traced} ` +
      `fullscreen=${metrics.fullscreen} violations=${metrics.violations}`,
  );
}
process.exit(ok ? 0 : 1);
