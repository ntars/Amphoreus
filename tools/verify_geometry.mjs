// 几何门禁 (T4.9 / T4.10)
// EXCEPTION: needs DOM —— 手册 17.16 允许 verify_geometry 起浏览器，因为必须读 getBoundingClientRect()。
// 判据来源：manual 14.2（dump stage.aabb vs 渲染 AABB，≤1.0px；旋转节点 ≤1.5px）。
// 用法：node tools/verify_geometry.mjs --state catalog [--strict] | --all [--strict]
import { readFileSync } from 'node:fs';
import { spawn } from 'node:child_process';
import { launch } from './lib/cdp.mjs';
import { fail, pass, envFail } from './lib/gate.mjs';

const STATES = ['entrance', 'catalog', 'bookletCover', 'bookletPage', 'talk',
  'wikiDialog', 'wikiError', 'mail', 'star', 'reward'];
const BASE = process.env.BASE_URL || 'http://127.0.0.1:8080';
const args = process.argv.slice(2);
const all = args.includes('--all');
const strict = args.includes('--strict');
const stateArg = args.includes('--state') ? args[args.indexOf('--state') + 1] : null;
const tolerance = strict ? 1.0 : 2.0;
const rotTolerance = strict ? 1.5 : 3.0;

if (!all && !stateArg) envFail('用法：--state <id> [--strict] | --all [--strict]');
const states = all ? STATES : [stateArg];
if (stateArg && !STATES.includes(stateArg)) envFail(`未知 state：${stateArg}`);

function flatten(root, screenH = 1080) {
  const out = [];
  const seen = new Map();
  // dump 的 stage.aabb 是 Unity 坐标（Y 向上、原点左下）；浏览器 rect 是 CSS
  // 坐标（Y 向下、原点左上）。这里翻成 CSS 再比，否则两边错得一样反而「通过」。
  const toCss = (a) => (a ? [a[0], screenH - a[3], a[2], screenH - a[1]] : null);
  (function walk(node, parentActive) {
    const base = node.path || node.name || '';
    const n = seen.get(base) || 0;
    seen.set(base, n + 1);
    // activeSelf 只在自身生效；父不可见时整枝都没有 rect（手册 14.2 豁免条件）
    const active = parentActive && node.active !== false;
    out.push({ key: n ? `${base}#${n}` : base, aabb: toCss(node.stage?.aabb), active, rot: node.rt?.localEuler?.[2] || 0 });
    for (const child of node.children || []) walk(child, active);
  })(root, true);
  return out;
}

async function ensureServer() {
  const alive = await fetch(BASE, { signal: AbortSignal.timeout(400) }).then(r => r.ok).catch(() => false);
  if (alive) return null;
  const child = spawn(process.execPath, ['tools/serve.mjs'], { stdio: 'ignore' });
  await new Promise(resolve => setTimeout(resolve, 600));
  const ok = await fetch(BASE, { signal: AbortSignal.timeout(2000) }).then(r => r.ok).catch(() => false);
  if (!ok) { child.kill('SIGKILL'); envFail(`${BASE} 未就绪`); }
  return child;
}

const server = await ensureServer();
let browser;
let worst = 0;
const failures = [];
const summary = [];
try {
  browser = await launch();
  await browser.setViewport(1920, 1080, 1);
  for (const state of states) {
    const dump = JSON.parse(readFileSync(`dump/${state}.json`, 'utf8'));
    const expected = flatten(dump.root, Number(dump.screen?.h) || 1080);
    const byKey = new Map(expected.map(item => [item.key, item]));
    // anim=off 才真正跳过动画层（main.js 只识别 anim=off），几何门禁测静态构图
    await browser.navigate(`${BASE}/?state=${state}&debug=1&anim=off&t=0`);
    await new Promise(resolve => setTimeout(resolve, 260));
    const rendered = await browser.evaluate(`(() => {
      const stage = document.getElementById('stage');
      if (!stage) return { error: 'no stage' };
      const scale = Number(stage.dataset.scale || 1);
      const out = {};
      const seen = new Map();
      for (const el of document.querySelectorAll('[data-id]')) {
        // 被判定为「无底装饰纹理」而主动隐藏的 Mask 子树没有 rect（见 render.js
        // orphanMaskChildren）；它们不是几何偏差，跳过而非豁免计数
        if (el.dataset.maskOrphan === '1') continue;
        const path = el.dataset.path || '';
        const n = seen.get(path) || 0;
        seen.set(path, n + 1);
        const key = n ? path + '#' + n : path;
        const r = el.getBoundingClientRect();
        out[key] = [r.left / scale, r.top / scale, r.right / scale, r.bottom / scale];
      }
      return { scale, out };
    })()`);
    if (!rendered || rendered.error) envFail(`${state}: ${rendered?.error || 'evaluate 失败'}`);
    if (Math.abs(rendered.scale - 1) > 0.001) envFail(`${state}: stage scale=${rendered.scale}，应 1.0`);
    let stateWorst = 0;
    let compared = 0;
    let exempt = 0;
    for (const [key, rect] of Object.entries(rendered.out)) {
      const want = byKey.get(key);
      if (!want) { failures.push(`${state} ${key} 不在 dump 中`); continue; }
      if (!want.active) { exempt++; continue; }
      const got = [rect[0], rect[1], rect[2], rect[3]];
      const tol = Math.abs(want.rot) > 0.01 ? rotTolerance : tolerance;
      for (let i = 0; i < 4; i++) {
        const err = Math.abs(got[i] - want.aabb[i]);
        if (!Number.isFinite(err)) { failures.push(`${state} ${key} edge${i} NaN`); continue; }
        stateWorst = Math.max(stateWorst, err);
        if (err > tol) failures.push(`${state} ${key} edge${i} 期望 ${want.aabb[i].toFixed(2)} 实际 ${got[i].toFixed(2)} err=${err.toFixed(2)}`);
      }
      compared++;
    }
    const missing = expected.filter(item => item.active && !(item.key in rendered.out)).length;
    worst = Math.max(worst, stateWorst);
    summary.push(`${state}: nodes=${expected.length} compared=${compared} exempt=${exempt} notRendered=${missing} maxAabb=${stateWorst.toFixed(2)}px`);
  }
} catch (error) {
  if (browser) await browser.close();
  server?.kill('SIGKILL');
  envFail(`CDP 失败：${error.message}`);
}
if (browser) await browser.close();
server?.kill('SIGKILL');

for (const line of summary) console.log(`  ${line}`);
console.log(`  tolerance=${tolerance}px (rot ${rotTolerance}px) worst=${worst.toFixed(2)}px`);
if (failures.length) {
  for (const line of failures.slice(0, 40)) console.error(`  ${line}`);
  if (failures.length > 40) console.error(`  … 另 ${failures.length - 40} 条`);
  fail(`${failures.length} 处几何超差（${states.length} state）`);
}
pass(`geometry ${states.length} states, worst=${worst.toFixed(2)}px`);
