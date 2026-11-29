// 把复刻真正需要的那一小部分素材/源码从 ~/Temp/hsr-ui-extract 分离到一个独立目录。
// 产物：/Users/ntars/Temp/amphoreus-src
//   dump/       10 个状态的节点树 + _sprites/_masks/_fonts/_textmap
//   anim/       tarotbook 下的 Unity .anim（FloatCurve 源）
//   atlas/      atlasroot 图集描述
//   assignment/ 图集分配表
//   materials/  材质描述（当前全空，保留证据）
//   textures/   被 assets.json 引用的全部贴图（原尺寸 PNG）
//   fonts/      实际使用的字体
//   manifest.json  每个文件的 sha256 / 字节数 / 被哪些状态引用
// 用法：node tools/export_subset.mjs [--out DIR] [--dry]
import { createHash } from 'node:crypto';
import { closeSync, copyFileSync, existsSync, mkdirSync, openSync, readFileSync, readdirSync, readSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { basename, dirname, join, relative, resolve } from 'node:path';

const EXTRACT = (() => {
  // 解包随时可能被删；删了就退回最小子集里的 raw/ 镜像（相对路径与原解包一致）。
  if (process.env.EXTRACT_DIR) return process.env.EXTRACT_DIR;
  const raw = '/Users/ntars/Temp/hsr-ui-extract';
  if (existsSync(raw)) return raw;
  return '/Users/ntars/Temp/amphoreus-src/raw';
})();
const REPO = resolve(import.meta.dirname, '..');
const args = process.argv.slice(2);
const outArg = args.indexOf('--out');
const OUT = outArg >= 0 ? resolve(args[outArg + 1]) : '/Users/ntars/Temp/amphoreus-src';
const DRY = args.includes('--dry');

const STATES = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail',
  'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];

// 网盘同步残留（.baiduyun.uploading.cfg）不是素材，镜像时一律跳过。
const JUNK = /(\.DS_Store|\.baiduyun\.uploading\.cfg)$/;
const sha = buf => createHash('sha256').update(buf).digest('hex');
// 大文件（图集页可达上百 MB）不能整体读进内存：分块读 + 分块算 sha256。
function shaFile(p, size) {
  const h = createHash('sha256');
  const fd = openSync(p, 'r');
  const CH = 4 << 20;
  const buf = Buffer.allocUnsafe(CH);
  let left = size;
  try {
    while (left > 0) {
      const n = readSync(fd, buf, 0, Math.min(CH, left), null);
      if (n <= 0) break;
      h.update(buf.subarray(0, n));
      left -= n;
    }
  } finally { closeSync(fd); }
  return h.digest('hex');
}
const entries = [];
let bytes = 0;

function put(srcPath, relPath, usedBy) {
  if (!existsSync(srcPath)) return false;
  const size = statSync(srcPath).size;
  const dst = join(OUT, relPath);
  if (!DRY) {
    mkdirSync(dirname(dst), { recursive: true });
    copyFileSync(srcPath, dst);
  }
  entries.push({ path: relPath, bytes: size, sha256: shaFile(srcPath, size), usedBy: usedBy || [] });
  bytes += size;
  return true;
}

// ---- 1. 状态 dump -----------------------------------------------------------
const usage = new Map();            // sprite 名 -> 状态列表
const dumpFiles = [];
for (const st of STATES) {
  const abs = join(REPO, 'dump', `${st}.json`);
  if (!existsSync(abs)) { console.warn('missing dump', st); continue; }
  dumpFiles.push(abs);
  const compiledPath = join(REPO, 'app/data/states', `${st}.json`);
  const data = JSON.parse(readFileSync(compiledPath, 'utf8'));
  for (const n of data.nodes) {
    const src = n.img?.src;
    if (!src) continue;
    if (!usage.has(src)) usage.set(src, new Set());
    usage.get(src).add(st);
  }
}
for (const f of dumpFiles) put(f, join('dump', basename(f)), ['state-tree']);
for (const aux of ['_sprites.json', '_masks.json', '_fonts.json', '_textmap.json']) {
  put(join(REPO, 'dump', aux), join('dump', aux), ['auxiliary']);
}

// ---- 2. 动画源码 -------------------------------------------------------------
const animRoots = [
  'source-dump/tarot-source/assets/asbres/ui/animation/tarotbook',
  'source-dump/block-346e1042a7f55e1526f23bb56a4e20a7/assets/asbres/ui/animation/tarotbook',
];
// 两份目录有 10 个同名 clip，先出现的（tarot-source）为准，避免清单里重复计数。
const animSeen = new Set();
for (const root of animRoots) {
  const abs = join(EXTRACT, root);
  if (!existsSync(abs)) { console.warn('missing anim dir', root); continue; }
  for (const f of readdirSync(abs)) {
    if (!f.endsWith('.anim') || animSeen.has(f)) continue;
    animSeen.add(f);
    put(join(abs, f), join('anim', f), ['clips']);
  }
}

// ---- 3. 图集 / 分配 / 材质 ---------------------------------------------------
for (const [dir, rel] of [
  ['source-dump/block-346e1042a7f55e1526f23bb56a4e20a7/assets/asbres/ui/atlas', 'atlas'],
  ['source-dump/block-346e1042a7f55e1526f23bb56a4e20a7/assets/asbres/ui/assignment', 'assignment'],
  ['source-dump/block-346e1042a7f55e1526f23bb56a4e20a7/assets/asbres/ui/materials', 'materials'],
]) {
  const abs = join(EXTRACT, dir);
  if (!existsSync(abs)) continue;
  const stack = [abs];
  while (stack.length) {
    const cur = stack.pop();
    for (const name of readdirSync(cur)) {
      const p = join(cur, name);
      const s = statSync(p);
      if (s.isDirectory()) { stack.push(p); continue; }
      put(p, join(rel, relative(abs, p)), ['atlas-data']);
    }
  }
}

// ---- 4. 实际用到的贴图 -------------------------------------------------------
const assets = JSON.parse(readFileSync(join(REPO, 'app/data/assets.json'), 'utf8'));
for (const [name, entry] of Object.entries(assets.sprites || {})) {
  const src = join(REPO, 'app/assets', entry.file);
  put(src, join('textures', `${name}.png`), [...(usage.get(name) || [])]);
}

// ---- 5. 字体 ---------------------------------------------------------------
for (const font of ['RPG_CN.ttf']) {
  put(join(EXTRACT, 'fonts', font), join('fonts', font), ['typography']);
}
// TextMeshPro 的 SDF 图集：游戏里正文是 SDF 渲染（pointSize 52/300/340…），
// 每个字号一张 1024² 图集 + dump/_fonts.json 里的 glyph 表才是原始排版依据。
// ttf 只是回退方案，不能因为「页面看起来能显示字」就把这 8 张图丢掉。
const fontAtlasDir = join(REPO, 'app/assets/fonts');
if (existsSync(fontAtlasDir)) {
  for (const name of readdirSync(fontAtlasDir)) {
    if (!name.endsWith('.png')) continue;
    put(join(fontAtlasDir, name), join('fonts', name), ['sdf-atlas']);
  }
}

// ---- 5b. 非贴图素材（spine 纹理、噪点图）------------------------------------
// app/assets 下的每一类都要在子集里有对应，否则删解包后「重新打包 app」会缺件。
// spine 纹理对应 dump/_sprites.json 之外的骨架贴图，2 张各约 1MB。
const ASSET_EXTRA = [
  ['app/assets/spine', 'spine'],
];
for (const [dir, group] of ASSET_EXTRA) {
  const abs = join(REPO, dir);
  if (!existsSync(abs)) continue;
  for (const name of readdirSync(abs)) {
    if (JUNK.test(name)) continue;
    put(join(abs, name), join(group, name), ['spine-texture']);
  }
}
put(join(REPO, 'app/assets/noise-256.png'), join('misc', 'noise-256.png'), ['noise-texture']);

// ---- 6. 原始树镜像 -----------------------------------------------------------
// 原解包即将删除。上面几组按用途重排并改了名（textures/<SpriteName>.png），
// 这里再把「塔罗书域」的原始目录**原样镜像**一份，保留原始相对路径与文件名：
// 派生组用来跑渲染，镜像组用来反证派生没有改内容，也保住 atlas/materials/spine 的原始形态。
const MIRROR_WHOLE = [
  'exports/tarot-ui-all-blocks',
  'tarot-export-full',
  'tarot-out',
  'dump',                                             // blk_*.dec + starpanelpage-raw/probe/fulljson
  'source-dump/tarot-source',
  'source-dump/tarot-main-json',
  'source-dump/tarot-animators',
  'source-dump/probe-prefab-json',
  'source-dump/block-346e1042a7f55e1526f23bb56a4e20a7',
];
const mirrorSeen = new Set();
const mirrorPut = (abs, rel) => {
  const dst = join('raw', rel);
  if (mirrorSeen.has(dst)) return;
  mirrorSeen.add(dst);
  put(abs, dst, ['mirror']);
};
function mirrorDir(relRoot) {
  const abs = join(EXTRACT, relRoot);
  if (!existsSync(abs)) { console.warn('missing mirror dir', relRoot); return; }
  const stack = [abs];
  while (stack.length) {
    const cur = stack.pop();
    for (const name of readdirSync(cur)) {
      if (JUNK.test(name)) continue;
      const p = join(cur, name);
      const st = statSync(p);
      if (st.isDirectory()) { stack.push(p); continue; }
      mirrorPut(p, join(relRoot, relative(abs, p)));
    }
  }
}
for (const r of MIRROR_WHOLE) mirrorDir(r);

// 其余目录（全游戏 convert-all、同批次的其它 block）只镜像清点出来的相关文件。
// 清单来自 tools/inventory_extract.mjs，缺失时退化为「不镜像」，并在 verify 里报 FAIL。
const invPath = join(REPO, 'docs/EXTRACT_INVENTORY.json');
if (existsSync(invPath)) {
  const inv = JSON.parse(readFileSync(invPath, 'utf8'));
  let n = 0;
  for (const k of inv.keep) {
    if (MIRROR_WHOLE.some((r) => k.rel === r || k.rel.startsWith(`${r}/`))) continue;
    if (!k.rel.startsWith('exports/convert-all/') && !k.rel.startsWith('source-dump/')) continue;
    const abs = join(EXTRACT, k.rel);
    if (!existsSync(abs)) continue;
    mirrorPut(abs, k.rel);
    n++;
  }
  console.log(`mirror: 域目录整树 + 清点清单补 ${n} 个文件`);
} else {
  console.warn('WARN: 缺 docs/EXTRACT_INVENTORY.json，convert-all 相关文件未镜像');
}

// ---- 7. 索引投影（由 tools/project_indexes.mjs 产出）--------------------------
// 8M 行的全量索引不能整份留，投影后放在 indexes/；此处仅登记进 manifest，不复制。
let indexFiles = 0;
if (existsSync(join(OUT, 'indexes'))) {
  for (const name of readdirSync(join(OUT, 'indexes'))) {
    const p = join(OUT, 'indexes', name);
    const st = statSync(p);
    if (!st.isFile()) continue;
    entries.push({ path: `indexes/${name}`, bytes: st.size, sha256: shaFile(p, st.size), usedBy: ['index-projection'] });
    bytes += st.size;
    indexFiles++;
  }
}

// ---- 8. 清单 + 说明 ---------------------------------------------------------
const manifest = {
  schema: 'amphoreus-subset/1',
  generatedAt: new Date().toISOString(),
  source: EXTRACT,
  states: STATES,
  totalFiles: entries.length,
  totalBytes: bytes,
  groups: entries.reduce((acc, e) => {
    const g = e.path.split('/')[0];
    acc[g] = acc[g] || { files: 0, bytes: 0 };
    acc[g].files++; acc[g].bytes += e.bytes;
    return acc;
  }, {}),
  entries,
};
writeFileSync(join(OUT, 'manifest.json'), `${JSON.stringify(manifest, null, 2)}\n`);

writeFileSync(join(OUT, 'README.md'), `# amphoreus-src（塔罗书复刻素材集）

由 \`node tools/export_subset.mjs\` 从 \`${EXTRACT}\` 生成。

原解包（约 73GB / 12.7 万文件）删除后，**这里就是唯一素材真值源**。
所有工具在 \`EXTRACT_DIR\` 未设置且原解包不存在时，会自动回退到本目录的 \`raw/\`。

| 目录 | 内容 | 用途 |
|---|---|---|
| \`dump/\` | 10 个状态的节点树 + \`_sprites/_masks/_fonts/_textmap\` | 几何、遮罩、文字、动画绑定的唯一真值 |
| \`anim/\` | tarotbook 下 ${entries.filter(e => e.path.startsWith('anim/')).length} 个 Unity \`.anim\` | FloatCurve 源，可重跑 \`tools/build_clips.mjs\` |
| \`atlas/\` \`assignment/\` \`materials/\` | 图集描述、图集分配表、材质 | 贴图切分与材质证据（\`materials/\` 近乎为空：dump 里 Image.material 全为空串） |
| \`textures/\` | ${entries.filter(e => e.path.startsWith('textures/')).length} 张被引用的原尺寸贴图 | 与 \`app/assets/sprites\` 同源，删 app 后仍可重建 |
| \`fonts/\` | \`RPG_CN.ttf\` + ${entries.filter(e => e.path.startsWith('fonts/') && e.path.endsWith('.png')).length} 张 SDF 图集 | 排版；SDF 图集才是游戏内 TextMeshPro 的原始字形 |
| \`spine/\` | ${entries.filter(e => e.path.startsWith('spine/')).length} 张 spine 纹理 | 书页翻页的顶点网格贴图（骨架见 \`raw/dump/starpanelpage-probe\`） |
| \`raw/\` | ${entries.filter(e => e.path.startsWith('raw/')).length} 个文件，**保留原始相对路径** | 反证派生组没改内容；atlas/materials/spine 的原始形态 |
| \`indexes/\` | ${entries.filter(e => e.path.startsWith('indexes/')).length} 个文件 | 从 8M 行全量索引投影出的塔罗书部分（pathId ↔ 文件） |

\`manifest.json\` 记录每个文件的 sha256、字节数、被哪些状态引用。
\`node tools/verify_subset.mjs\` 会逐字节比对 \`raw/\` 与原解包（解包已删则退化为清单自洽 + 关键样本）。

## 原解包里没有的东西

43 个 \`textureContainer\` 路径在解包内**全盘不存在**（解包本身不完整），
它们的像素只以 \`app/assets/sprites/<Name>.png\` 的形态存在，已收进 \`textures/\`。
清单见 \`references/EXTRACT_INVENTORY.md\`（仓库 \`docs/\` 内）。
`);
// 历史运行留下的网盘同步残留：只按文件名精确匹配删除，不动其它任何文件。
let pruned = 0;
(function prune(cur) {
  for (const name of readdirSync(cur)) {
    const p = join(cur, name);
    const st = statSync(p);
    if (st.isDirectory()) { prune(p); continue; }
    if (JUNK.test(name) && !DRY) { unlinkSync(p); pruned++; }
  }
})(OUT);
if (pruned) console.log(`pruned junk: ${pruned}`);

console.log(`subset -> ${OUT}`);
console.log(`files=${entries.length} bytes=${(bytes / 1048576).toFixed(1)}MB`);
for (const [g, v] of Object.entries(manifest.groups)) {
  console.log(`  ${g.padEnd(11)} ${String(v.files).padStart(4)} files  ${(v.bytes / 1048576).toFixed(1)}MB`);
}
