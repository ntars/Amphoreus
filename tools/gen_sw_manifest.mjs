// PWA 预缓存清单 (23.4A)：把 app/ 的代码、数据、图标文件列成 sw-manifest.json。
// 只收录首屏必需的小文件；贴图/字体由 sw 的 runtime cache 在首次使用时补缓存。
import { readdirSync, writeFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = 'app';
const out = new Set(['./', './index.html']);

function walk(dir, filter) {
  for (const name of readdirSync(join(ROOT, dir), { withFileTypes: true })) {
    const rel = `${dir}/${name.name}`;
    if (name.isDirectory()) walk(rel, filter);
    else if (filter(name.name)) out.add(`./${rel}`);
  }
}

walk('css', n => n.endsWith('.css'));
walk('js', n => n.endsWith('.js'));
walk('data', n => n.endsWith('.json'));
walk('icons', n => n.endsWith('.png'));

const list = [...out].sort();
for (const rel of list) {
  const abs = join(ROOT, rel.replace(/^\.\//, ''));
  if (rel !== './' && statSync(abs).size === 0) throw new Error(`空文件 ${rel}`);
}
writeFileSync(join(ROOT, 'sw-manifest.json'), JSON.stringify(list, null, 2) + '\n');
console.log(`PASS sw-manifest ${list.length} 个文件`);
