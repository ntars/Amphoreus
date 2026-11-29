// 补齐「被遮罩引用、但不在 Image 引用集里」的贴图。
// assets.json 原本只按 Image.sprite 生成，SmoothMask(Texture) 用的 sprite 会漏登记。
// 做法：扫编译产物里的 maskSprite / smoothMask.sprite，缺的按名字去导出目录找 PNG，
// 复制到 app/assets/sprites 并登记尺寸。找不到的留在报告里（当前只剩 ComCircle30）。
// 用法：node tools/add_mask_sprites.mjs [--dry]
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const REPO = resolve(import.meta.dirname, '..');
const EXTRACT = (() => {
  // 解包随时可能被删；删了就退回最小子集里的 raw/ 镜像（相对路径与原解包一致）。
  if (process.env.EXTRACT_DIR) return process.env.EXTRACT_DIR;
  const raw = '/Users/ntars/Temp/hsr-ui-extract';
  if (existsSync(raw)) return raw;
  return '/Users/ntars/Temp/amphoreus-src/raw';
})();
const SEARCH_DIRS = [
  `${EXTRACT}/exports/tarot-ui-all-blocks/assets/asbres/spriteoutput/ui/tarotbook`,
  `${EXTRACT}/exports/tarot-ui-all-blocks/assets/asbres/ui/ui_texture/frame`,
  `${EXTRACT}/exports/tarot-ui-all-blocks/assets/asbres/ui/ui_texture/com`,
];
const DRY = process.argv.includes('--dry');
const STATES = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail',
  'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];

const pngSize = (buf) => ({ w: buf.readUInt32BE(16), h: buf.readUInt32BE(20) });
const slug = (name) => name.replace(/[A-Z]/g, (m, i) => (i ? '-' : '') + m.toLowerCase()).replace(/[-_]+/g, '-');

const assetsPath = join(REPO, 'app/data/assets.json');
const assets = JSON.parse(readFileSync(assetsPath, 'utf8'));

// 1. 收集遮罩引用的 sprite 名
const needed = new Set();
for (const st of STATES) {
  const p = join(REPO, 'app/data/states', `${st}.json`);
  if (!existsSync(p)) continue;
  for (const n of JSON.parse(readFileSync(p, 'utf8')).nodes) {
    if (!n.mask) continue;
    const name = n.maskSprite || n.smoothMask?.sprite;
    if (name) needed.add(name);
  }
}

// 2. 找缺失并登记
const index = new Map();
for (const d of SEARCH_DIRS) {
  if (!existsSync(d)) continue;
  for (const f of readdirSync(d)) if (f.endsWith('.png')) {
    const name = f.slice(0, -4);
    if (!index.has(name)) index.set(name, join(d, f));
  }
}

let added = 0;
const missing = [];
for (const name of [...needed].sort()) {
  if (assets.sprites[name]) continue;
  const src = index.get(name);
  if (!src) { missing.push(name); continue; }
  const buf = readFileSync(src);
  const { w, h } = pngSize(buf);
  const file = `sprites/${slug(name)}-mask.png`;
  if (!DRY) {
    copyFileSync(src, join(REPO, 'app/assets', file));
    assets.sprites[name] = {
      file, w, h, border: [0, 0, 0, 0], texture: name, textureSize: [w, h],
      rect: [0, 0, w, h], sourceBlock: 'mask-texture',
      sha1: createHash('sha1').update(buf).digest('hex'),
    };
  }
  console.log(`${DRY ? 'DRY ' : ''}ADD ${name.padEnd(30)} ${w}x${h} <- ${src.replace(EXTRACT, '…')}`);
  added++;
}

if (!DRY && added) writeFileSync(assetsPath, `${JSON.stringify(assets, null, 1)}\n`);
console.log(`added=${added} stillMissing=${missing.length}${missing.length ? ` (${missing.join(', ')})` : ''}`);
process.exit(missing.length ? 1 : 0);
