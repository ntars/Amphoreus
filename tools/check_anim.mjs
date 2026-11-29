// T5.4 动画门禁：真跑一次页面，读 window.__ANIM_REPORT__ 判定每个 state 的动画是否落地。
// exit 0 = 全部通过；exit 1 = 有 state 播放失败/报错；exit 2 = 环境未就绪（Chrome/服务器）。
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { join, extname, resolve } from 'node:path';
import { launch } from './lib/cdp.mjs';

const ROOT = resolve('./app');
const PORT = Number(process.env.PORT || 8712);
const STATES = process.argv.includes('--all') ? null : process.argv.slice(2).filter(a => !a.startsWith('-'));
const ALL = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail', 'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];
const targets = STATES && STATES.length ? STATES : ALL;

const MIME = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.json': 'application/json; charset=utf-8',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2',
};

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://x');
    let path = join(ROOT, decodeURIComponent(url.pathname));
    if (!path.startsWith(ROOT)) { res.writeHead(403).end(); return; }
    if (!existsSync(path) || path.endsWith('/')) path = join(ROOT, 'index.html');
    const buf = await readFile(path);
    res.writeHead(200, { 'content-type': MIME[extname(path)] || 'application/octet-stream' });
    res.end(buf);
  } catch {
    res.writeHead(404).end('not found');
  }
});

async function main() {
  await new Promise(r => server.listen(PORT, r));
  let cdp;
  try {
    cdp = await launch({ url: 'about:blank' });
  } catch (e) {
    console.error(`ENV: ${e.message}`);
    server.close();
    process.exit(2);
  }

  let failed = 0;
  const rows = [];
  for (const state of targets) {
    const url = `http://127.0.0.1:${PORT}/index.html?state=${state}`;
    const consoleErrors = [];
    cdp.on('Runtime.consoleAPICalled', p => {
      if (p.type === 'error') consoleErrors.push(p.args.map(a => a.value ?? a.description).join(' '));
    });
    cdp.on('Runtime.exceptionThrown', p => {
      consoleErrors.push(p.exceptionDetails?.exception?.description || p.exceptionDetails?.text || 'exception');
    });
    await cdp.send('Runtime.enable');

    let report = null;
    try {
      await cdp.navigate(url);
      for (let i = 0; i < 40; i++) {
        report = await cdp.evaluate('window.__ANIM_REPORT__ ? JSON.parse(JSON.stringify(window.__ANIM_REPORT__)) : null');
        if (report?.summary) break;
        await new Promise(r => setTimeout(r, 150));
      }
    } catch (e) {
      console.log(`FAIL ${state}: ${e.message}`);
      failed++;
      continue;
    }

    if (!report) { console.log(`FAIL ${state}: 无 __ANIM_REPORT__`); failed++; continue; }
    const s = report.summary || { played: 0, unsupported: 0, unbound: 0, errors: 0 };
    const errN = (s.errors || 0) + consoleErrors.length;
    const clips = report.clips ?? 0;
    const ok = errN === 0 && (s.played > 0 || clips === 0);
    rows.push({ state, clips, played: s.played, unsupported: s.unsupported, unbound: s.unbound, errors: errN });
    console.log(`${ok ? 'PASS' : 'FAIL'} ${state.padEnd(12)} clips=${String(clips).padStart(2)} played=${String(s.played).padStart(3)} unsupported=${String(s.unsupported).padStart(4)} unbound=${String(s.unbound).padStart(3)} errors=${errN}`);
    if (process.argv.includes('--verbose') && report.skipped.unsupported.length) {
      const g = {};
      for (const u of report.skipped.unsupported) {
        const attr = u.slice(u.indexOf(':') + 1);
        g[attr] = (g[attr] || 0) + 1;
      }
      console.log('     unsupported attrs:', Object.entries(g).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}×${v}`).join(' '));
    }
    if (errN) {
      for (const e of (report.errors || []).slice(0, 5)) console.log(`     err: ${e}`);
      for (const e of consoleErrors.slice(0, 5)) console.log(`     console: ${e}`);
    }
    if (!ok) failed++;
  }

  cdp.close();
  server.close();
  if (failed) { console.log(`\nfailed states: ${failed}/${targets.length}`); process.exit(1); }
  console.log('\nall animated states pass');
}
main();
