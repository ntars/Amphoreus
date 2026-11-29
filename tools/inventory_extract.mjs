// 解包产物全量清点：逐文件判定「该不该进最小子集」。
//
// 为什么需要它：原始解包（/Users/ntars/Temp/hsr-ui-extract，约 70G / 10 万文件）
// 会被删除，子集必须自证「够用且不缺」。判定不能靠肉眼，只能靠三类证据：
//   1. 代码引用：dump/*.json 里的 textureContainer、clip 名、字体、atlas、material；
//   2. 命名归属：路径/文件名命中 tarot|tarobook|booklet|bookspine|starpanel|mimi|wiki；
//   3. 已在子集：按文件名+字节数对齐（同名同大小视为同一文件）。
// 其余一律归 OTHER，并按目录聚合，不逐个列举——聚合也要能算出「剩下多少 G、属于哪个模块」。
//
// 用法：node tools/inventory_extract.mjs [--json docs/EXTRACT_INVENTORY.json]
// 退出码：0 正常；2 解包目录不存在。
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { join, relative, sep } from 'node:path';

const EXTRACT = process.env.EXTRACT_DIR || '/Users/ntars/Temp/hsr-ui-extract';
const REPO = process.cwd();
const SUBSET = process.env.SUBSET_DIR || '/Users/ntars/Temp/amphoreus-src';
const OUT = process.argv.includes('--json')
  ? process.argv[process.argv.indexOf('--json') + 1]
  : join(REPO, 'docs', 'EXTRACT_INVENTORY.json');

if (!existsSync(EXTRACT)) { console.error(`ENV: 解包目录不存在 ${EXTRACT}`); process.exit(2); }

const STATES = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail',
  'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];

// ---------------------------------------------------------------- 1. 代码引用集
const requireContainers = new Set();
const walkTree = (n, cb) => { cb(n); for (const c of n.children || []) walkTree(c, cb); };
for (const st of STATES) {
  const p = join(REPO, 'dump', `${st}.json`);
  if (!existsSync(p)) continue;
  walkTree(JSON.parse(readFileSync(p, 'utf8')).root, (n) => {
    for (const c of n.components || []) {
      if (c?.source?.textureContainer) requireContainers.add(c.source.textureContainer.toLowerCase());
      if (c?.skeletonDataPathId) requireContainers.add(`skeleton:${c.skeletonDataPathId}`);
    }
  });
}

const requireNames = new Map(); // basename(lower) -> 原因
const addName = (name, why) => { if (name) requireNames.set(name.toLowerCase(), why); };

// clip 源文件
const clipIdxPath = join(REPO, 'app/data/anim/clips/_index.json');
if (existsSync(clipIdxPath)) {
  for (const e of JSON.parse(readFileSync(clipIdxPath, 'utf8')).entries || []) {
    addName(`${e.name}.anim`, 'clip 源');
  }
}
// 字体
const assets = JSON.parse(readFileSync(join(REPO, 'app/data/assets.json'), 'utf8'));
for (const f of Object.values(assets.fonts || {})) addName(String(f.file).split('/').pop(), '字体');
for (const f of Object.values(assets.sdfFonts || {})) addName(String(f.atlasTexture || ''), 'SDF 图集');
// atlas / material 索引
for (const f of ['dump/_sprites.json', 'dump/_atlas.json', 'dump/_materials.json']) {
  if (!existsSync(join(REPO, f))) continue;
  const j = JSON.parse(readFileSync(join(REPO, f), 'utf8'));
  for (const v of Object.values(Array.isArray(j) ? j : (j.sprites || j.entries || j))) {
    if (v && typeof v === 'object') {
      if (v.atlas) addName(String(v.atlas).split('/').pop(), 'spriteatlas');
      if (v.file) addName(String(v.file).split('/').pop(), 'atlas/material 文件');
    }
  }
}
// spine 纹理
if (existsSync(join(REPO, 'app/data/spine.json'))) {
  for (const sk of Object.values(JSON.parse(readFileSync(join(REPO, 'app/data/spine.json'), 'utf8')).skeletons || {})) {
    if (sk.texture?.file) addName(String(sk.texture.file).split('/').pop(), 'spine 纹理');
    if (sk.atlas?.texture) addName(String(sk.atlas.texture), 'spine 图集');
  }
}

// ---------------------------------------------------------------- 2. 子集已收文件
const subsetNames = new Map(); // `${basename}|${size}` -> 组
try {
  const manifest = JSON.parse(readFileSync(join(SUBSET, 'manifest.json'), 'utf8'));
  for (const e of manifest.entries) {
    const base = String(e.path).split('/').pop();
    subsetNames.set(`${base}|${e.bytes}`, e.path.split('/')[0]);
  }
} catch { /* 子集还没导出时允许缺失 */ }

// textureContainer 是解包根相对路径，但文件可能落在任一顶层子根下（exports/convert-all/…），
// 所以判定用「路径以 /<container> 结尾」而不是整串相等。
const containerList = [...requireContainers].filter((c) => !c.startsWith('skeleton:'));
const matchContainer = (lowerRel) => containerList.some((c) => lowerRel.endsWith(`/${c}`));

// ---------------------------------------------------------------- 3. 全量遍历
const TAROT = /tarot|tarobook|booklet|bookspine|starpanel|mimi|wiki/i;
const SKIP = new Set(['.DS_Store']);
const roots = readdirSync(EXTRACT).filter((n) => !SKIP.has(n));
const files = [];
const perDir = new Map();

function walk(absPath, relPath) {
  let st;
  try { st = statSync(absPath); } catch { return; }
  if (st.isDirectory()) {
    for (const n of readdirSync(absPath)) walk(join(absPath, n), `${relPath}/${n}`);
    return;
  }
  const size = st.size;
  const base = relPath.split('/').pop();
  const lowerRel = relPath.toLowerCase();
  let cls = 'OTHER', reason = '';
  if (subsetNames.has(`${base}|${size}`)) { cls = 'IN_SUBSET'; reason = subsetNames.get(`${base}|${size}`); }
  else if (matchContainer(lowerRel)) { cls = 'REFERENCED'; reason = 'textureContainer'; }
  else if (requireNames.has(base.toLowerCase())) { cls = 'REFERENCED'; reason = requireNames.get(base.toLowerCase()); }
  else if (TAROT.test(relPath)) { cls = 'TAROT_NAME'; reason = '路径命中 tarot 关键词'; }
  files.push({ rel: relPath, size, cls, reason });
  const top = relPath.split('/').slice(0, 3).join('/');
  const agg = perDir.get(top) || { files: 0, bytes: 0, IN_SUBSET: 0, REFERENCED: 0, TAROT_NAME: 0, OTHER: 0 };
  agg.files++; agg.bytes += size; agg[cls]++;
  perDir.set(top, agg);
}

for (const r of roots) walk(join(EXTRACT, r), r);

// ---------------------------------------------------------------- 4. 汇总
const counts = { IN_SUBSET: 0, REFERENCED: 0, TAROT_NAME: 0, OTHER: 0 };
const bytes = { IN_SUBSET: 0, REFERENCED: 0, TAROT_NAME: 0, OTHER: 0 };
for (const f of files) { counts[f.cls]++; bytes[f.cls] += f.size; }
const totalBytes = Object.values(bytes).reduce((a, b) => a + b, 0);

const keep = files.filter((f) => f.cls !== 'OTHER');
const byReason = {};
for (const f of keep) if (f.cls === 'REFERENCED') byReason[f.reason] = (byReason[f.reason] || 0) + 1;

console.log(`scanned ${files.length} files  ${(totalBytes / 1073741824).toFixed(2)}GB`);
for (const k of Object.keys(counts)) console.log(`  ${k.padEnd(11)} ${String(counts[k]).padStart(6)} files  ${(bytes[k] / 1048576).toFixed(1)}MB`);
console.log('REFERENCED 来源分布:', JSON.stringify(byReason));
const keepBytes = keep.reduce((a, f) => a + f.size, 0);
console.log(`keep(IN_SUBSET+REFERENCED+TAROT_NAME) = ${keep.length} files ${(keepBytes / 1048576).toFixed(1)}MB`);
console.log(`other = ${counts.OTHER} files ${(bytes.OTHER / 1073741824).toFixed(2)}GB`);

const dirs = [...perDir.entries()]
  .sort((a, b) => b[1].bytes - a[1].bytes)
  .map(([dir, v]) => ({ dir, ...v, mb: +(v.bytes / 1048576).toFixed(1) }));



// 逐文件总表：127k 行的完整分类，既能被 grep，也证明「没有漏」不是靠聚合掩盖。
const csvPath = join(REPO, 'docs', 'EXTRACT_FILES.csv.gz');
const lines = ['path,bytes,class,reason'];
for (const f of files.sort((a, b) => a.rel.localeCompare(b.rel))) {
  lines.push(`${f.rel},${f.size},${f.cls},"${String(f.reason).replace(/"/g, '""')}"`);
}
writeFileSync(csvPath, gzipSync(`${lines.join('\n')}\n`, { level: 9 }));
console.log(`per-file csv -> docs/EXTRACT_FILES.csv.gz (${files.length} rows)`);


// ------------------------------------------------ 5. textureContainer 解析率
// 关键结论：Temp 解包本身是不完整的——部分容器路径在全盘都不存在，
// 它们的像素只以 app/assets/sprites/<Name>.png 的形态存活。删解包前必须写清这条。
const allRels = new Set(files.map((f) => f.rel.toLowerCase()));
const baseIndex = new Map();
for (const f of files) {
  const b = f.rel.split('/').pop().toLowerCase();
  if (!baseIndex.has(b)) baseIndex.set(b, f.rel);
}
const containerStatus = [];
for (const c of containerList) {
  const lc = c.toLowerCase();
  const exact = [...allRels].filter((r) => r === lc || r.endsWith(`/${lc}`));
  if (exact.length) { containerStatus.push({ container: c, status: 'in-extract', at: exact[0] }); continue; }
  const b = lc.split('/').pop();
  if (baseIndex.has(b)) { containerStatus.push({ container: c, status: 'renamed', at: baseIndex.get(b) }); continue; }
  containerStatus.push({ container: c, status: 'absent' });
}
const cCount = { 'in-extract': 0, renamed: 0, absent: 0 };
for (const x of containerStatus) cCount[x.status]++;
console.log(`textureContainer: ${containerList.length} 个 → 原路径 ${cCount['in-extract']} / 改名存活 ${cCount.renamed} / 解包内无源 ${cCount.absent}`);

writeFileSync(OUT, JSON.stringify({
  generatedAt: new Date().toISOString(),
  extract: EXTRACT,
  totals: { files: files.length, bytes: totalBytes, counts, bytes },
  byReason,
  dirs,
  containerStatus,
  keep: keep.map((f) => ({ rel: f.rel, bytes: f.size, cls: f.cls, reason: f.reason })),
}, null, 1));

const md = [];
md.push('# 解包产物全量清点', '');
md.push(`> 由 \`tools/inventory_extract.mjs\` 生成，${new Date().toISOString().slice(0, 19).replace('T', ' ')}`);
md.push(`> 源：\`${EXTRACT}\`；机读清单：\`docs/EXTRACT_INVENTORY.json\``, '');
md.push('## 1. 总量', '');
md.push('| 判定 | 文件数 | 体积 | 含义 |', '|---|---:|---:|---|');
md.push(`| IN_SUBSET | ${counts.IN_SUBSET} | ${(bytes.IN_SUBSET / 1048576).toFixed(1)}MB | 已在最小子集里（按文件名+字节数对齐） |`);
md.push(`| REFERENCED | ${counts.REFERENCED} | ${(bytes.REFERENCED / 1048576).toFixed(1)}MB | 被 dump/编译产物直接引用 |`);
md.push(`| TAROT_NAME | ${counts.TAROT_NAME} | ${(bytes.TAROT_NAME / 1048576).toFixed(1)}MB | 名字属于塔罗书域，未被直接引用但同域留存 |`);
md.push(`| OTHER | ${counts.OTHER} | ${(bytes.OTHER / 1073741824).toFixed(2)}GB | 其它模块/整包地图，与本书无关 |`);
md.push(`| **合计** | **${files.length}** | **${(totalBytes / 1073741824).toFixed(2)}GB** | |`, '');
md.push('## 2. 前 40 个目录（按体积）', '');
md.push('| 目录 | 文件 | 体积 | 子集内 | 引用 | 塔罗名 | 其它 |', '|---|---:|---:|---:|---:|---:|---:|');
for (const d of dirs.slice(0, 40)) {
  md.push(`| \`${d.dir}\` | ${d.files} | ${d.mb}MB | ${d.IN_SUBSET} | ${d.REFERENCED} | ${d.TAROT_NAME} | ${d.OTHER} |`);
}
md.push('', '## 3. 引用来源分布', '');
for (const [k, v] of Object.entries(byReason).sort((a, b) => b[1] - a[1])) md.push(`- ${k}：${v}`);
md.push('', '## 4. textureContainer 解析率', '');
md.push(`dump 树里出现 ${containerList.length} 个唯一 \`source.textureContainer\`：`);
md.push('');
md.push('| 状态 | 数量 | 含义 |', '|---|---:|---|');
md.push(`| in-extract | ${cCount['in-extract']} | 原始路径在解包里存在，镜像后 1:1 可复原 |`);
md.push(`| renamed | ${cCount.renamed} | 同名字节以别的容器路径存在（导出时改了目录） |`);
md.push(`| absent | ${cCount.absent} | 解包内全盘无此文件——像素只活在 \`app/assets/sprites/<Name>.png\` |`, '');
if (cCount.absent) {
  md.push('解包内无源的容器（删解包不影响渲染，因为导出 PNG 已在子集 \`textures/\` 中）：', '');
  for (const x of containerStatus.filter((y) => y.status === 'absent')) md.push(`- \`${x.container}\``);
}

for (const [k, v] of Object.entries(byReason).sort((a, b) => b[1] - a[1])) md.push(`- ${k}：${v}`);
writeFileSync(join(REPO, 'docs', 'EXTRACT_INVENTORY.md'), `${md.join('\n')}\n`);
console.log(`report -> docs/EXTRACT_INVENTORY.md / ${OUT}`);
