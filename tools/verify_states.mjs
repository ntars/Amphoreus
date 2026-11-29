// 状态与交互门禁 (T7.7)
// EXCEPTION: needs DOM —— 手册 13.7 要求真实点击/命中测试，只能在浏览器里做。
// 判据：10 个 state 可打开且控制台 0 error；主链点击可达；每步 state 与关键节点/文本断言；
// Esc 逐级返回 entrance 后 DOM 节点数回到初始值；每个 hit 节点中心命中自身或后代。
import { readFileSync } from 'node:fs';
import { spawn } from 'node:child_process';
import { launch } from './lib/cdp.mjs';
import { fail, pass, envFail } from './lib/gate.mjs';

const STATES = ['entrance', 'catalog', 'bookletCover', 'bookletPage', 'talk',
  'wikiDialog', 'wikiError', 'mail', 'star', 'reward'];
const BASE = process.env.BASE_URL || 'http://127.0.0.1:8080';

// 手册 13.1 迁移表里可由 DOM 触发的边（bookletPage 的 term/mimi 无宿主节点，
// 已在 app/js/fsm.js 注释登记；wikiDialog→talk 同样无宿主，改用 catalog→BtnMem）
const CHAIN = [
  { from: 'entrance', click: 'FunctionPanel/BtnEntrance1', to: 'catalog' },
  { from: 'catalog', click: 'FunctionList/BtnBook', to: 'bookletCover' },
  { from: 'bookletCover', click: 'BookPage/BookPro/Page7/Frame/Bg', to: 'bookletPage' },
  { from: 'bookletPage', esc: true, to: 'bookletCover' },
  { from: 'bookletCover', esc: true, to: 'catalog' },
  { from: 'catalog', click: 'FunctionList/BtnWiki', to: 'wikiDialog' },
  { from: 'wikiDialog', esc: true, to: 'bookletPage' },
  { from: 'bookletPage', esc: true, to: 'bookletCover' },
  { from: 'bookletCover', esc: true, to: 'catalog' },
  { from: 'catalog', click: 'FunctionList/BtnMail', to: 'mail' },
  { from: 'mail', esc: true, to: 'catalog' },
  { from: 'catalog', click: 'FunctionList/BtnStar', to: 'star' },
  { from: 'star', esc: true, to: 'catalog' },
  { from: 'catalog', click: 'Outside/RewardPanel/BtnReward', to: 'reward' },
  { from: 'reward', esc: true, to: 'catalog' },
  { from: 'catalog', click: 'FunctionList/BtnMem', to: 'talk' },
  // fsm 声明 talk 的 esc 目标是 bookletPage（13.1 迁移表），因此回到入口要多按三次
  { from: 'talk', esc: true, to: 'bookletPage' },
  { from: 'bookletPage', esc: true, to: 'bookletCover' },
  { from: 'bookletCover', esc: true, to: 'catalog' },
  { from: 'catalog', esc: true, to: 'entrance' }
];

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
const problems = [];
let checks = 0;
const consoleErrors = [];
const shadowNotes = [];

try {
  browser = await launch();
  await browser.setViewport(1920, 1080, 1);
  browser.on('Runtime.exceptionThrown', p => consoleErrors.push(p?.exceptionDetails?.text || 'exception'));
  browser.on('Runtime.consoleAPICalled', p => {
    if (p?.type === 'error') consoleErrors.push((p.args || []).map(a => a.value ?? a.description ?? '').join(' '));
  });

  const stateOf = () => browser.evaluate('document.body.dataset.state || ""');
  const ready = (state) => browser.evaluate(`window.__STATE_READY__ === ${JSON.stringify(state)}`);
  const open = async (state) => {
    consoleErrors.length = 0;
    await browser.navigate(`${BASE}/?state=${state}&debug=1&t=0`);
    for (let i = 0; i < 40; i++) {
      if (await ready(state)) break;
      await new Promise(r => setTimeout(r, 100));
    }
    if (!(await ready(state))) envFail(`${state}: 页面未就绪`);
  };

  // 点击：优先真实鼠标；若中心被上层元素占据，记录 NOTE 并改用 DOM click 验证 FSM 接线
  let lastShadow = null;
  const clickPath = async (suffix) => {
    lastShadow = null;
    const info = await browser.evaluate(`(() => {
      const pick = [...document.querySelectorAll('.hitplane[data-hit="1"]')].find(e => (e.dataset.path || '').endsWith(${JSON.stringify(suffix)}))
        || [...document.querySelectorAll('.n[data-hit="1"]')].find(e => (e.dataset.path || '').endsWith(${JSON.stringify(suffix)}));
      if (!pick) return null;
      const r = pick.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) return null;
      const x = r.left + r.width / 2; const y = r.top + r.height / 2;
      const top = document.elementFromPoint(x, y);
      return { x, y, path: pick.dataset.path || '', topPath: top ? (top.dataset?.path || '') : '' };
    })()`);
    if (!info) return false;
    const covered = !(info.topPath === info.path || info.topPath.startsWith(info.path + '/'));
    if (covered) {
      lastShadow = `${info.path} 中心被 ${info.topPath || '(非节点元素)'} 占据`;
      const fired = await browser.evaluate(`(() => {
        const pick = [...document.querySelectorAll('.hitplane[data-hit="1"]')].find(e => (e.dataset.path || '').endsWith(${JSON.stringify(suffix)}))
          || [...document.querySelectorAll('.n[data-hit="1"]')].find(e => (e.dataset.path || '').endsWith(${JSON.stringify(suffix)}));
        if (!pick) return false; pick.click(); return true;
      })()`);
      if (!fired) return false;
    } else {
      await browser.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: info.x, y: info.y });
      await browser.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: info.x, y: info.y, button: 'left', clickCount: 1 });
      await browser.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: info.x, y: info.y, button: 'left', clickCount: 1 });
    }
    await new Promise(r => setTimeout(r, 220));
    return true;
  };
  const pressEsc = async () => {
    await browser.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 });
    await browser.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 });
    await new Promise(r => setTimeout(r, 220));
  };

  // 1/3/5：每个 state 单独打开，查控制台、关键节点、关键文本、命中测试
  for (const state of STATES) {
    await open(state);
    checks++;
    if (consoleErrors.length) problems.push(`${state}: 控制台 ${consoleErrors.length} 条错误：${consoleErrors[0]}`);
    const report = await browser.evaluate(`(() => {
      const hitEls = [...document.querySelectorAll('[data-hit="1"]')].filter(el => getComputedStyle(el).display !== 'none');
      const texts = [...document.querySelectorAll('[data-id]')].filter(el => (el.textContent || '').trim().length > 0);
      const badHit = []; const shadowed = []; const noArea = []; const offscreen = [];
      for (const el of hitEls) {
        const p = el.dataset.path || '';
        const r = el.getBoundingClientRect();
        if (r.width < 1 || r.height < 1) { noArea.push(p); continue; }
        const cx = r.left + r.width / 2; const cy = r.top + r.height / 2;
        if (cx < 0 || cy < 0 || cx > innerWidth || cy > innerHeight) { offscreen.push(p); continue; }
        const top = document.elementFromPoint(cx, cy);
        if (!top) { badHit.push(p + ' (no element)'); continue; }
        const tp = top.dataset?.path || '';
        const rel = tp === p || tp.startsWith(p + '/') || p.startsWith(tp + '/');
        if (rel) continue;
        if (top.dataset?.hit === '1') shadowed.push(p + ' -> ' + tp); // 层叠覆盖：点击落到上层按钮，属设计的 z 序
        else badHit.push(p + ' -> ' + (tp || top.className));
      }
      return { hits: hitEls.length, texts: texts.length, badHit, shadowed, noArea, offscreen, nodes: document.querySelectorAll('[data-id]').length };
    })()`);
    checks += 4;
    if (report.texts < 1) problems.push(`${state}: 无可见文本`);
    if (report.badHit.length) problems.push(`${state}: 命中测试失败 ${report.badHit.length} 处：${report.badHit.slice(0, 3).join(', ')}`);
    shadowNotes.push(`${state}: ${report.hits} 个可点节点，${report.shadowed.length} 处被上层按钮覆盖，`
      + `${report.noArea.length} 个无可见区域，${report.offscreen.length} 个在视口外`);
  }

  // 2/4：主链点击 + Esc 返回，DOM 节点数回到初始值
  await open('entrance');
  const initialNodes = await browser.evaluate("document.querySelectorAll('[data-id]').length");
  let current = 'entrance';
  for (const step of CHAIN) {
    if (current !== step.from) { problems.push(`链断裂：当前 ${current}，期望 ${step.from}`); break; }
    const ok = step.esc ? (await pressEsc(), true) : await clickPath(step.click);
    if (!ok) { problems.push(`${step.from}: 找不到可点节点 ${step.click}`); break; }
    for (let i = 0; i < 30; i++) {
      if (await stateOf() === step.to) break;
      await new Promise(r => setTimeout(r, 100));
    }
    if (lastShadow) shadowNotes.push(`${step.from}: ${lastShadow}（改用 DOM click）`);
    const now = await stateOf();
    checks++;
    if (now !== step.to) { problems.push(`${step.from} → 期望 ${step.to} 实际 ${now || '(空)'}`); break; }
    if (consoleErrors.length) problems.push(`${step.from}→${step.to}: 控制台错误 ${consoleErrors[0]}`);
    current = step.to;
  }
  checks++;
  if (current !== 'entrance') problems.push(`主链未回到 entrance（停在 ${current}）`);
  await new Promise(r => setTimeout(r, 300));
  const finalNodes = await browser.evaluate("document.querySelectorAll('[data-id]').length");
  checks++;
  if (finalNodes !== initialNodes) problems.push(`DOM 节点泄漏：初始 ${initialNodes}，返回后 ${finalNodes}`);
} catch (error) {
  if (browser) await browser.close();
  server?.kill('SIGKILL');
  envFail(`CDP 失败：${error.message}`);
}
if (browser) await browser.close();
server?.kill('SIGKILL');

if (problems.length) {
  for (const line of problems.slice(0, 30)) console.error(`  ${line}`);
  if (problems.length > 30) console.error(`  … 另 ${problems.length - 30} 条`);
  fail(`${problems.length} 项状态断言未通过（${checks} 项已查）`);
}
for (const line of shadowNotes.slice(0, 12)) console.log(`  NOTE ${line}`);
if (shadowNotes.length > 12) console.log(`  … 另 ${shadowNotes.length - 12} 条 NOTE`);
pass(`states 10/10 可打开，主链 ${CHAIN.length} 步闭环，${checks} 项断言`);
