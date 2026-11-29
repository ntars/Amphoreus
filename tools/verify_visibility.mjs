// 可见性门禁：整枝被 alpha=0 透明掉是真实发生过的缺陷（bookletPage 的
// PagePanel/PageFrame 在 FadeIn 起点被 dump 采样成 alpha 0，整本书消失）。
// 几何门禁只看 rect，元素 0 透明度也有 rect，因此抓不到；这里补一条：
// 每态取面积最大的若干 active 节点，断言其在浏览器里确实可见（含祖先 opacity 链），
// 且带 Image 的节点背景图已解析。
// 用法：node tools/verify_visibility.mjs [--all]
import { readFileSync } from 'node:fs';
import { spawn } from 'node:child_process';
import { launch } from './lib/cdp.mjs';
import { fail, pass, envFail } from './lib/gate.mjs';

const STATES = ['entrance', 'catalog', 'bookletCover', 'bookletPage', 'talk',
  'wikiDialog', 'wikiError', 'mail', 'star', 'reward'];
const BASE = process.env.BASE_URL || 'http://127.0.0.1:8080';
const TOP_N = 6;
// 面积占比门槛：小到 1.5% 才值得断言（按钮级 40x40 面积 0.08%，会淹没噪声）
const AREA_RATIO = 0.015;
// 豁免：这些节点在 dump 里本就是 0/极低 alpha，且没有 FadeIn 曲线可还原
// （alpha 由运行时脚本/顶点色控制，dump 抓到的就是静置值）——不是渲染缺陷。
// 新增豁免必须在这里写明数据出处，禁止用豁免掩盖 alpha=0 之类的采样 bug。
const ALLOW_INVISIBLE = new Set([
  // wikiDialog/wikiError: DetailPanel/RightPanel/Bg/BgGlow，CanvasGroup.alpha=0（dump 原值，无动画曲线）
  'TarotBookWikiDialog/Root/Contents/DetailPanel/RightPanel/Bg/BgGlow',
  // reward: Bg/Patten 是 3% 顶点色的纸纹叠加（img.colorAlpha=0.03）
  'TarotBookQuestRewardPage/Bg/Patten'
]);

async function ensureServer() {
  const alive = await fetch(BASE, { signal: AbortSignal.timeout(400) }).then(r => r.ok).catch(() => false);
  if (alive) return null;
  const child = spawn(process.execPath, ['tools/serve.mjs'], { stdio: 'ignore' });
  await new Promise(resolve => setTimeout(resolve, 600));
  const ok = await fetch(BASE, { signal: AbortSignal.timeout(2000) }).then(r => r.ok).catch(() => false);
  if (!ok) { child.kill('SIGKILL'); envFail(`${BASE} 未就绪`); }
  return child;
}

function topNodes(dump) {
  const area = (a) => Math.max(0, a[2] - a[0]) * Math.max(0, a[3] - a[1]);
  const limit = Number(dump.screen?.w || 1920) * Number(dump.screen?.h || 1080) * AREA_RATIO;
  const out = [];
  (function walk(node, parentActive) {
    const active = parentActive && node.active !== false;
    const a = node.stage?.aabb;
    if (active && a && area(a) >= limit) out.push({ path: node.path, area: area(a), hasImage: !!node.components?.some(c => c.type === 'Image' || c.type === 'Graphic') });
    for (const c of node.children || []) walk(c, active);
  })(dump.root, true);
  return out.sort((x, y) => y.area - x.area).slice(0, TOP_N);
}

const server = await ensureServer();
let browser;
const failures = [];
const summary = [];

try {
  browser = await launch();
  await browser.setViewport(1920, 1080, 1);
  for (const state of STATES) {
    const dump = JSON.parse(readFileSync(`dump/${state}.json`, 'utf8'));
    const wanted = topNodes(dump);
    await browser.navigate(`${BASE}/?state=${state}&debug=1&anim=off&t=0`);
    await new Promise(resolve => setTimeout(resolve, 260));
    const report = await browser.evaluate(`(() => {
      const out = {};
      for (const el of document.querySelectorAll('[data-id]')) {
        const p = el.dataset.path; if (!p) continue;
        const cs = getComputedStyle(el);
        let eff = 1, node = el;
        while (node && node !== document.documentElement) { eff *= Number(getComputedStyle(node).opacity || 1); node = node.parentElement; }
        const bg = cs.backgroundImage || 'none';
        // 顶点色染色分两路：彩色图走 canvas 逐像素 multiply，白/灰度图走
        // background-color + mask-image（app/js/image.js 的 tint==='mask' 分支）。
        // 只看 backgroundImage 会把 mask 染色节点误判成「没画任何东西」。
        const mask = cs.maskImage || cs.webkitMaskImage || 'none';
        out[p] = {
          eff,
          hidden: cs.display === 'none' || cs.visibility === 'hidden',
          bgIsNone: bg === 'none',
          hasCanvas: !!el.querySelector('canvas'),
          hasMask: mask !== 'none'
        };
      }
      return out;
    })()`);
    let checked = 0;
    for (const node of wanted) {
      const r = report[node.path];
      if (!r) { failures.push(`${state} ${node.path} 未渲染到 DOM`); continue; }
      if (ALLOW_INVISIBLE.has(node.path)) continue;
      checked++;
      if (r.hidden) failures.push(`${state} ${node.path} display/visibility 隐藏（面积 ${(node.area / 1000).toFixed(0)}k）`);
      else if (r.eff < 0.05) failures.push(`${state} ${node.path} 有效透明度 ${r.eff.toFixed(2)}（面积 ${(node.area / 1000).toFixed(0)}k）`);
      else if (node.hasImage && r.bgIsNone && !r.hasCanvas && !r.hasMask) failures.push(`${state} ${node.path} 带 Image 但无背景图/canvas/mask`);
    }
    summary.push(`${state}: top${wanted.length} checked=${checked}`);
  }
} catch (error) {
  if (browser) await browser.close();
  server?.kill('SIGKILL');
  envFail(`CDP 失败：${error.message}`);
}
if (browser) await browser.close();
server?.kill('SIGKILL');

for (const line of summary) console.log(`  ${line}`);
if (failures.length) {
  for (const line of failures.slice(0, 40)) console.error(`  ${line}`);
  if (failures.length > 40) console.error(`  … 另 ${failures.length - 40} 条`);
  fail(`${failures.length} 处大面积节点不可见（${STATES.length} state）`);
}
pass(`visibility ${STATES.length} states, top-${TOP_N} 面积节点全部可见`);
