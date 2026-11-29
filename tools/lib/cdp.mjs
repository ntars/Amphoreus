// 零依赖 Chrome DevTools Protocol 驱动 (T0.8)
// 规范来源：手册 6.5（五条硬约束）
// 1) profile 每次新建、名字带 amphoreus- 前缀；2) 只用 --remote-debugging-port=0；
// 3) 每个 send 15s 超时；4) 清理失败不改退出码；5) 不实现 Page.captureScreenshot。
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const CANDIDATES = [
  process.env.CHROME_PATH,
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome',
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser'
].filter(Boolean);

export function findChrome() {
  const hit = CANDIDATES.find(existsSync);
  if (!hit) throw new Error('找不到 Chrome，用 CHROME_PATH 指定');
  return hit;
}

export function listProfiles() {
  try {
    return readdirSync(tmpdir()).filter(name => name.startsWith('amphoreus-'));
  } catch { return []; }
}

export async function launch({ headless = true, url = null } = {}) {
  if (typeof WebSocket === 'undefined') {
    throw new Error('需要 Node ≥ 22（内置 WebSocket）');
  }
  const profile = mkdtempSync(join(tmpdir(), 'amphoreus-chrome-'));
  const child = spawn(findChrome(), [
    headless ? '--headless=new' : '--new-window',
    '--no-sandbox', '--disable-gpu', '--remote-debugging-port=0',
    '--no-first-run', '--no-default-browser-check',
    '--hide-scrollbars', '--force-device-scale-factor=1',
    `--user-data-dir=${profile}`
  ], { stdio: ['ignore', 'ignore', 'pipe'] });

  const wsUrl = await new Promise((resolve, reject) => {
    let buf = '';
    const timer = setTimeout(() => reject(new Error('Chrome 启动超时')), 20000);
    child.stderr.on('data', (chunk) => {
      buf += chunk.toString();
      const m = /DevTools listening on (ws:\/\/\S+)/.exec(buf);
      if (m) { clearTimeout(timer); resolve(m[1]); }
    });
    child.on('error', (error) => { clearTimeout(timer); reject(new Error(`Chrome 不可用：${error.message}`)); });
  });

  const sock = new WebSocket(wsUrl);
  let id = 0;
  const pending = new Map();
  const listeners = new Map();

  sock.addEventListener('message', (event) => {
    const msg = JSON.parse(event.data);
    if (msg.id && pending.has(msg.id)) {
      const { ok, fail } = pending.get(msg.id);
      pending.delete(msg.id);
      msg.error ? fail(new Error(msg.error.message)) : ok(msg.result);
      return;
    }
    if (msg.method && listeners.has(msg.method)) {
      for (const cb of listeners.get(msg.method)) cb(msg.params, msg.sessionId);
    }
  });
  await new Promise((resolve, reject) => {
    sock.addEventListener('open', resolve, { once: true });
    sock.addEventListener('error', () => reject(new Error('CDP WebSocket 连接失败')), { once: true });
  });

  const send = (method, params = {}, sessionId) => new Promise((resolve, reject) => {
    const mid = ++id;
    const timer = setTimeout(() => {
      pending.delete(mid);
      reject(new Error(`CDP 超时：${method}`));
    }, 15000);
    pending.set(mid, {
      ok: (value) => { clearTimeout(timer); resolve(value); },
      fail: (error) => { clearTimeout(timer); reject(error); }
    });
    sock.send(JSON.stringify({ id: mid, method, params, sessionId }));
  });

  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const attached = await send('Target.attachToTarget', { targetId, flatten: true });
  const sessionId = attached.sessionId;
  await send('Page.enable', {}, sessionId);
  await send('Runtime.enable', {}, sessionId);

  const browser = {
    on(method, cb) {
      if (!listeners.has(method)) listeners.set(method, new Set());
      listeners.get(method).add(cb);
    },
    send: (method, params) => send(method, params, sessionId),
    targetId,
    async setViewport(width, height, deviceScaleFactor = 1) {
      await send('Emulation.setDeviceMetricsOverride',
        { width, height, deviceScaleFactor, mobile: false }, sessionId);
    },
    async navigate(target) {
      await send('Page.navigate', { url: target }, sessionId);
      await new Promise(resolve => setTimeout(resolve, 150)); // 让首帧提交
    },
    async evaluate(expression) {
      const r = await send('Runtime.evaluate',
        { expression, returnByValue: true, awaitPromise: true }, sessionId);
      if (r.exceptionDetails) {
        throw new Error(r.exceptionDetails.text || r.exceptionDetails.exception?.description || 'evaluate failed');
      }
      return r.result?.value;
    },
    async getBoundingClientRect(selector) {
      return browser.evaluate(`(() => {
        const el = document.querySelector(${JSON.stringify(selector)});
        if (!el) return null;
        const r = el.getBoundingClientRect();
        return { left: r.left, top: r.top, width: r.width, height: r.height };
      })()`);
    },
    async close() {
      try { sock.close(); } catch { /* 已关 */ }
      try { child.kill('SIGKILL'); } catch { /* 已退 */ }
      await new Promise(resolve => setTimeout(resolve, 120));
      try { rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 }); }
      catch { console.warn(`临时目录未清理：${profile}`); }
    }
  };

  if (url) await browser.navigate(url);
  return browser;
}
