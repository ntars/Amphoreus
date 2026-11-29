// PWA 门禁 (T9.3 / 23.4A)
// EXCEPTION: needs DOM —— manifest 解析、SW 注册、离线重载都只能在浏览器里判定。
// 判据六条：manifest 字段齐全且 0 error；sw.js 有 install/activate/fetch；
// index.html 有 rel=manifest 与 serviceWorker.register；已注册且受控；
// 断网重载后 10 个 state 仍可渲染；无占位文案。
import { readFileSync } from 'node:fs';
import { spawn } from 'node:child_process';
import { launch } from './lib/cdp.mjs';
import { fail, pass, envFail } from './lib/gate.mjs';

const BASE = process.env.BASE_URL || 'http://127.0.0.1:8080';
const STATES = ['entrance', 'catalog', 'bookletCover', 'bookletPage', 'talk',
  'wikiDialog', 'wikiError', 'mail', 'star', 'reward'];
const PLACEHOLDER = /lorem ipsum|TODO:|FIXME|占位文案|待填|placeholder text/i;

const alive = await fetch(BASE, { signal: AbortSignal.timeout(400) }).then(r => r.ok).catch(() => false);
let server = null;
if (!alive) {
  server = spawn(process.execPath, ['tools/serve.mjs'], { stdio: 'ignore' });
  await new Promise(r => setTimeout(r, 600));
  const ok = await fetch(BASE, { signal: AbortSignal.timeout(2000) }).then(r => r.ok).catch(() => false);
  if (!ok) envFail(`${BASE} 未就绪`);
}

const problems = [];
let browser;
try {
  // 1. 静态文件层（不依赖浏览器）
  const html = readFileSync('app/index.html', 'utf8');
  const sw = readFileSync('app/sw.js', 'utf8');
  const mf = JSON.parse(readFileSync('app/manifest.webmanifest', 'utf8'));
  for (const key of ['name', 'short_name', 'start_url']) {
    if (!mf[key]) problems.push(`manifest 缺 ${key}`);
  }
  if (mf.display !== 'standalone') problems.push(`manifest display=${mf.display}`);
  if (!Array.isArray(mf.icons) || mf.icons.length < 1) problems.push('manifest 无 icons');
  for (const icon of mf.icons || []) {
    const abs = `app/${String(icon.src).replace(/^\.\//, '')}`;
    try { readFileSync(abs); } catch { problems.push(`icon 文件不存在 ${icon.src}`); }
  }
  for (const hook of ['install', 'activate', 'fetch']) {
    if (!sw.includes(`'${hook}'`)) problems.push(`sw.js 缺 ${hook} 监听`);
  }
  if (!/rel="manifest"/.test(html)) problems.push('index.html 缺 rel="manifest"');
  if (!/serviceWorker\.register/.test(html)) problems.push('index.html 缺 serviceWorker.register');

  // 2. 浏览器层
  browser = await launch();
  await browser.setViewport(1920, 1080, 1);
  await browser.send('Page.enable');
  await browser.navigate(`${BASE}/?state=entrance`);
  for (let i = 0; i < 40; i++) {
    if (await browser.evaluate('window.__STATE_READY__ === "entrance"')) break;
    await new Promise(r => setTimeout(r, 100));
  }
  const manifestInfo = await browser.send('Page.getAppManifest');
  const manifestErrors = (manifestInfo.errors || []).filter(e => e.critical !== false);
  if (manifestErrors.length) problems.push(`manifest 解析错误 ${manifestErrors.length} 条`);
  if (!manifestInfo.url) problems.push('Chrome 未关联 manifest');

  const reg = await browser.evaluate(`(async () => {
    const r = await navigator.serviceWorker.getRegistration();
    if (!r) return { ok: false };
    if (!navigator.serviceWorker.controller) {
      await new Promise(res => {
        const t = setTimeout(res, 4000);
        navigator.serviceWorker.addEventListener('controllerchange', () => { clearTimeout(t); res(); }, { once: true });
      });
    }
    return { ok: true, scope: r.scope, active: !!(r.active || r.installing || r.waiting), controlled: !!navigator.serviceWorker.controller };
  })()`);
  if (!reg.ok) problems.push('service worker 未注册');
  if (reg.ok && !reg.controlled) problems.push('页面不受 service worker 控制（断网无法兜底）');

  // 3. 断网重载：Network 离线后逐 state 打开，仍要渲染出节点
  await browser.send('Network.enable');
  await browser.send('Network.emulateNetworkConditions', {
    offline: true, latency: 0, downloadThroughput: 0, uploadThroughput: 0
  });
  const offlineBad = [];
  for (const state of STATES) {
    await browser.navigate(`${BASE}/?state=${state}&debug=1&t=0`);
    let ok = false;
    for (let i = 0; i < 40; i++) {
      if (await browser.evaluate(`window.__STATE_READY__ === ${JSON.stringify(state)}`)) { ok = true; break; }
      await new Promise(r => setTimeout(r, 100));
    }
    const nodes = ok ? await browser.evaluate("document.querySelectorAll('[data-id]').length") : 0;
    if (!ok || nodes < 50) offlineBad.push(`${state}(${nodes})`);
  }
  if (offlineBad.length) problems.push(`断网后无法渲染：${offlineBad.join(', ')}`);
  await browser.send('Network.emulateNetworkConditions', {
    offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1
  });

  // 4. 占位文案
  const placeholder = await browser.evaluate(`(() => {
    const text = document.body.innerText || '';
    const m = text.match(${PLACEHOLDER}.source ? new RegExp(${JSON.stringify(PLACEHOLDER.source)}, 'i') : null);
    return m ? m[0] : '';
  })()`).catch(() => '');
  if (placeholder) problems.push(`发现占位文案 ${placeholder}`);
} catch (error) {
  if (browser) await browser.close();
  server?.kill('SIGKILL');
  envFail(`PWA 检查失败：${error.message}`);
}
if (browser) await browser.close();
server?.kill('SIGKILL');

if (problems.length) {
  for (const line of problems.slice(0, 20)) console.error(`  ${line}`);
  fail(`${problems.length} 项 PWA 断言未通过`);
}
pass(`PWA 6 条：manifest 字段/图标、sw 三监听、index 注册语句、已受控、断网 10/10 渲染、无占位文案`);
