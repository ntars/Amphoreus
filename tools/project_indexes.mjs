// 把 8M 行的全量资产索引「投影」成塔罗书那一小块，作为删除原解包后的唯一 pathId→文件映射。
//
// 为什么不整份留：`hsr_all_assets.sqlite3` 5.1GB、`animestudio/out-fullmap/hsr_all.json` 3.5GB、
// `out-hitmap/hsr_hits.json` 139MB，它们覆盖整部游戏，跟本书无关；但删掉后又无法复原
// pathId ↔ container ↔ block 的对应关系。所以按三个键筛出子集，其余丢弃：
//   1. 名字命中 TAROT 词表；
//   2. 容器路径命中 tarotbook / spine_tarobook / tarot-ui；
//   3. pathId 命中我们数据里真实引用过的 pathId（dump/_sprites.json 的键、spine skeletonDataPathId）。
//
// 用法：node tools/project_indexes.mjs [--out DIR] [--dry]
// 退出码：0 正常；2 源索引缺失。
import { createReadStream, createWriteStream, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { execFileSync } from 'node:child_process';
import { join } from 'node:path';

const EXTRACT = process.env.EXTRACT_DIR || '/Users/ntars/Temp/hsr-ui-extract';
const SUBSET = process.env.SUBSET_DIR || '/Users/ntars/Temp/amphoreus-src';
const REPO = process.cwd();
const argOut = process.argv.indexOf('--out');
const OUT = argOut > -1 ? process.argv[argOut + 1] : join(SUBSET, 'indexes');
const DRY = process.argv.includes('--dry');

const SQLITE = join(EXTRACT, 'hsr_all_assets.sqlite3');
const FULLMAP = join(EXTRACT, 'animestudio/out-fullmap/hsr_all.json');
const HITMAP = join(EXTRACT, 'animestudio/out-hitmap/hsr_hits.json');

// 词表与 tools/inventory_extract.mjs 的 TAROT 正则保持一致，避免两处口径漂移。
const WORDS = ['tarot', 'booklet', 'bookspine', 'starpanel', 'mimi', 'wiki'];

// 真实引用过的 pathId：sprite 索引 + spine 骨架。
const referencedIds = new Set();
if (existsSync(join(REPO, 'dump/_sprites.json'))) {
  for (const k of Object.keys(JSON.parse(readFileSync(join(REPO, 'dump/_sprites.json'), 'utf8')))) referencedIds.add(String(k));
}
const STATES = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail', 'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];
for (const st of STATES) {
  const p = join(REPO, 'dump', `${st}.json`);
  if (!existsSync(p)) continue;
  const stack = [JSON.parse(readFileSync(p, 'utf8')).root];
  while (stack.length) {
    const n = stack.pop();
    for (const c of n.components || []) {
      if (c?.skeletonDataPathId) referencedIds.add(String(c.skeletonDataPathId));
      if (c?.spritePathId) referencedIds.add(String(c.spritePathId));
      if (c?.source?.spritePathId) referencedIds.add(String(c.source.spritePathId));
    }
    for (const ch of n.children || []) stack.push(ch);
  }
}

const blockHash = (p) => String(p || '').split(/[\\/]/).filter(Boolean).pop()?.replace(/\.block$/i, '') || '';
const keepRow = (name, container, pathid) => {
  const n = String(name || '').toLowerCase();
  const c = String(container || '').toLowerCase();
  if (WORDS.some((w) => n.includes(w))) return 'name';
  if (/tarotbook|spine_tarobook|tarot-ui/.test(c)) return 'container';
  if (pathid != null && referencedIds.has(String(pathid))) return 'pathid';
  return null;
};

if (!DRY && !existsSync(OUT)) mkdirSync(OUT, { recursive: true });
const stats = {};

// ---------------------------------------------------------------- 1. sqlite 投影
if (existsSync(SQLITE)) {
  const like = WORDS.map((w) => `lower(name) like '%${w}%' or lower(container) like '%${w}%'`).join(' or ');
  const sql = `select id,name,container,source,source_file,type,pathid,hash,offset from assets where ${like} or lower(container) like '%tarotbook%' or lower(container) like '%spine_tarobook%';`;
  const csv = execFileSync('sqlite3', ['-csv', SQLITE, sql], { maxBuffer: 1 << 30 }).toString();
  const HEADER = 'id,name,container,source,source_file,type,pathid,hash,offset';
  const lines = [HEADER, ...csv.trim().split('\n')];
  stats.sqliteRows = lines.length - 1;
  // 同时把被引用 pathId 的行补齐（可能名字不含词表，如通用 ComCircle30）。
  const ids = [...referencedIds].filter((x) => /^-?\d+$/.test(x));
  let extra = 0;
  if (ids.length) {
    for (let i = 0; i < ids.length; i += 500) {
      const chunk = ids.slice(i, i + 500).join(',');
      const more = execFileSync('sqlite3', ['-csv', SQLITE, `select id,name,container,source,source_file,type,pathid,hash,offset from assets where pathid in (${chunk});`], { maxBuffer: 1 << 28 }).toString().trim();
      if (!more) continue;
      for (const l of more.split('\n')) { lines.push(l); extra++; }
    }
  }
  const uniq = [HEADER, ...new Set(lines.slice(1))];
  stats.sqliteRowsWithRefs = uniq.length - 1;
  stats.sqliteRefRowsAdded = extra;
  if (!DRY) writeFileSync(join(OUT, 'assets_tarot.csv'), `${uniq.join('\n')}\n`);
  console.log(`sqlite: ${stats.sqliteRows} 词表命中 + ${extra} pathId 补行 → ${uniq.length - 1} 行数据`);
} else {
  console.warn('WARN: 缺 hsr_all_assets.sqlite3，跳过 sqlite 投影');
}

// ---------------------------------------------------------------- 2. animestudio JSON 流式投影
// 文件是 "AssetEntries": [ {...}, ... ]，每个条目 8 个字段各占一行；用行状态机抽块，避免整体 JSON.parse。
function projectJson(src, dstName) {
  return new Promise((resolve, reject) => {
    if (!existsSync(src)) { console.warn(`WARN: 缺 ${src}`); return resolve(0); }
    const outPath = join(OUT, dstName);
    const out = DRY ? null : createWriteStream(outPath);
    const rl = createInterface({ input: createReadStream(src, { highWaterMark: 1 << 22 }), crlfDelay: Infinity });
    let buf = [];
    let depth = 0;
    let kept = 0;
    let seen = 0;
    let parseFail = 0;
    rl.on('line', (line) => {
      const t = line.trim();
      // 只有两种行携带花括号：对象开的 `{` 与对象闭的 `},` / `}`；字段值里不会出现裸花括号。
      const opens = t === '{' || t === '{,';
      const closes = t === '},' || t === '}';
      if (!opens && !closes && depth === 0) return;   // 文件头 "GameType"/"AssetEntries": [ 之类
      if (opens) {
        depth++;
        if (depth <= 2) buf = depth === 2 ? [line] : [];  // 条目的对象才是要收集的单位
        else buf.push(line);
        return;
      }
      if (closes) {
        depth--;
        if (depth === 0) {
          // 顶层对象收尾（AssetEntries 结束），丢弃
          buf = [];
          return;
        }
        buf.push(line);
        if (depth === 1) {
          seen++;
          const obj = buf.join('\n');
          const name = /"Name":\s*"([^"]*)"/.exec(obj)?.[1];
          const container = /"Container":\s*"([^"]*)"/.exec(obj)?.[1];
          const pathid = /"PathID":\s*(-?\d+)/.exec(obj)?.[1];
          const why = keepRow(name, container, pathid);
          if (why) {
            kept++;
            if (out) {
              // 不能 JSON.parse 再 stringify：PathID 是 64 位整数，超过 2^53 会掉精度
              // （-3054312952161686798 会变成 -3054312952161687000）。原文保真 + 压成一行即可。
              const flat = obj.replace(/\s*\n\s*/g, ' ').trim().replace(/,\s*$/, '');
              if (!flat.startsWith('{') || !flat.endsWith('}')) { parseFail++; kept--; }
              else out.write(`{"_why":"${why}",${flat.slice(1)}\n`);
            }
          }
          buf = [];
        }
        return;
      }
      if (depth >= 2) buf.push(line);
    });
    rl.on('close', () => {
      if (out) out.end();
      stats[dstName] = { seen, kept };
      console.log(`${dstName}: 扫描 ${seen} 条，保留 ${kept}`);
      resolve(kept);
    });
    rl.on('error', reject);
  });
}

const keptFull = await projectJson(FULLMAP, 'hsr_all_tarot.jsonl');
const keptHits = await projectJson(HITMAP, 'hsr_hits_tarot.jsonl');

if (!DRY) {
  writeFileSync(join(OUT, '_README.md'), [
    '# 全量索引投影',
    '',
    '由 `tools/project_indexes.mjs` 从原解包的全量索引中筛出塔罗书相关行，原解包删除后凭这里复原 pathId↔文件映射。',
    '',
    `- \`assets_tarot.csv\`：来自 \`hsr_all_assets.sqlite3\`（${stats.sqliteRows ?? 0} 词表行 + ${stats.sqliteRefRowsAdded ?? 0} pathId 补行），表头见 \`assets(id,name,name_l,container,container_l,source,source_file,type,pathid,hash,offset)\` 的子集。`,
    `- \`hsr_all_tarot.jsonl\`：来自 \`animestudio/out-fullmap/hsr_all.json\`，${keptFull} / ${stats['hsr_all_tarot.jsonl']?.seen ?? 0} 条。`,
    `- \`hsr_hits_tarot.jsonl\`：来自 \`animestudio/out-hitmap/hsr_hits.json\`，${keptHits} / ${stats['hsr_hits_tarot.jsonl']?.seen ?? 0} 条。`,
    '',
    `筛选键：名字命中 ${WORDS.join('/')}；容器命中 tarotbook|spine_tarobook|tarot-ui；pathId 命中 ${referencedIds.size} 个真实引用 id。`,
    '',
    '未保留：整表的其余 800 万行（其它模块），原解包删除后不可再得，但对本书无引用。',
  ].join('\n'));
}

writeFileSync(join(REPO, 'docs/INDEX_PROJECTION.json'), JSON.stringify({ generatedAt: new Date().toISOString(), extract: EXTRACT, out: OUT, referencedIds: referencedIds.size, stats }, null, 1));
console.log(`-> ${OUT}`);
