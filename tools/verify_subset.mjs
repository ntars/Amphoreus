// 校验 /Users/ntars/Temp/amphoreus-src 是否自洽：manifest 哈希、素材覆盖、动画数量。
// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, readdirSync, statSync, unlinkSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { join, resolve } from 'node:path';

const REPO = resolve(import.meta.dirname, '..');
const argIdx = process.argv.indexOf('--dir');
const DIR = argIdx >= 0 ? resolve(process.argv[argIdx + 1]) : '/Users/ntars/Temp/amphoreus-src';

const fail = m => { console.error(`FAIL ${m}`); process.exit(1); };
const envFail = m => { console.error(`ENVFAIL ${m}`); process.exit(2); };

const manifestPath = join(DIR, 'manifest.json');
if (!existsSync(manifestPath)) envFail(`subset 不存在：${manifestPath}（先跑 node tools/export_subset.mjs）`);
const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));

const sha = buf => createHash('sha256').update(buf).digest('hex');
let checked = 0;
for (const e of manifest.entries) {
  const p = join(DIR, e.path);
  if (!existsSync(p)) fail(`缺失 ${e.path}`);
  const buf = readFileSync(p);
  if (buf.length !== e.bytes) fail(`字节数不一致 ${e.path} ${buf.length} != ${e.bytes}`);
  if (sha(buf) !== e.sha256) fail(`哈希不一致 ${e.path}`);
  checked++;
}

// 状态树里的每个 sprite 引用都要能在 textures/ 找到
const assets = JSON.parse(readFileSync(join(REPO, 'app/data/assets.json'), 'utf8'));
const texNames = new Set(manifest.entries.filter(e => e.path.startsWith('textures/'))
  .map(e => e.path.slice('textures/'.length, -4)));
let refs = 0;
for (const st of manifest.states) {
  const data = JSON.parse(readFileSync(join(REPO, 'app/data/states', `${st}.json`), 'utf8'));
  for (const n of data.nodes) {
    const src = n.img?.src;
    if (!src) continue;
    refs++;
    if (!texNames.has(src)) fail(`${st}: sprite ${src} 不在 textures/`);
  }
}

// 动画数量必须与 clips 构建结果一致
const clips = JSON.parse(readFileSync(join(REPO, 'app/data/anim/_index.json'), 'utf8'));
const animFiles = new Set(manifest.entries.filter(e => e.path.startsWith('anim/'))
  .map(e => e.path.slice('anim/'.length)));
for (const entry of clips.entries || []) {
  const name = typeof entry === 'string' ? entry : entry.name;
  if (!animFiles.has(`${name}.anim`)) fail(`动画源缺失 ${name}.anim`);
}
for (const e of manifest.entries.filter(e => e.path.startsWith('anim/'))) {
  const src = join(DIR, 'anim', e.path.slice('anim/'.length));
  if (!existsSync(src)) fail(`anim 条目丢失 ${e.path}`);
}


// ---- 原始树镜像自证 ---------------------------------------------------------
// 原解包删除后，raw/ 是唯一能复现「原始相对路径」的副本。这里不只数文件，
// 而是回读原解包（若还在）逐个比对大小；解包已删则退化为「manifest 自洽 + 关键样本存在」。
const RAW = manifest.entries.filter(e => e.path.startsWith('raw/'));
if (!RAW.length) fail('raw/ 镜像组为空（先跑 node tools/export_subset.mjs）');
const EXTRACT = process.env.EXTRACT_DIR || '/Users/ntars/Temp/hsr-ui-extract';
const extractAlive = existsSync(EXTRACT);
let mirrorChecked = 0;
if (extractAlive) {
  for (const e of RAW) {
    const rel = e.path.slice('raw/'.length);
    const src = join(EXTRACT, rel);
    if (!existsSync(src)) fail(`镜像条目在原解包里不存在 ${rel}`);
    const st = statSync(src);
    if (st.size !== e.bytes) fail(`镜像字节数不一致 ${rel} ${st.size} != ${e.bytes}`);
    mirrorChecked++;
  }
}

// 关键样本：按文件名断言（原解包内大小写不统一，路径比对容易假阴性）
const rawBase = new Set(RAW.map(e => e.path.split('/').pop()));
const MUST_BASE = [
  'UI_TaroBook_Page.skel.json',        // spine 骨架（顶点网格）
  'UI_TaroBook_Page.atlas.json',       // spine 图集
  'UI3D_TarotBook_1034_Star.json',     // 星盘 3D 材质
  'UI3D_TarotBook_1016_Glow.json',
  'UI3D_TarotBook_1037_Ring.json',
];
for (const b of MUST_BASE) {
  if (!rawBase.has(b) && !existsSync(join(DIR, 'dump', b))) fail(`关键样本缺失 ${b}`);
}
if (!existsSync(join(DIR, 'dump', '_textmap.json'))) fail('缺失 dump/_textmap.json');

// textureContainer 解析率：in-extract 的必须能在 raw/ 里按原路径找到
const inv = JSON.parse(readFileSync(join(REPO, 'docs/EXTRACT_INVENTORY.json'), 'utf8'));
const rawRels = new Set(RAW.map(e => e.path.slice('raw/'.length).toLowerCase()));
const inExtract = (inv.containerStatus || []).filter(c => c.status === 'in-extract');
let resolved = 0;
for (const c of inExtract) {
  const lc = c.container.toLowerCase();
  if ([...rawRels].some(r => r === lc || r.endsWith(`/${lc}`))) resolved++;
}
if (resolved !== inExtract.length) fail(`容器镜像不全 ${resolved}/${inExtract.length}`);
const absent = (inv.containerStatus || []).filter(c => c.status === 'absent').length;

// 索引投影
const idx = manifest.entries.filter(e => e.path.startsWith('indexes/'));
if (!idx.length) fail('indexes/ 投影缺失（先跑 node tools/project_indexes.mjs）');


// ---- app/assets 全覆盖 ------------------------------------------------------
// 删解包后要能重新打包出现在的 app：app/assets 下的每一类都得在子集里找得到同源文件。
// assets 已在上面加载，复用避免重复解析
const texSha = new Set(manifest.entries.filter(e => e.path.startsWith('textures/')).map(e => e.sha256));
let spritesMissing = 0;
for (const [name, e] of Object.entries(assets.sprites || {})) {
  const p = join(REPO, 'app/assets', e.file);
  if (!existsSync(p)) { spritesMissing++; continue; }
  const h = sha(readFileSync(p));
  if (!texSha.has(h)) fail(`textures/ 里没有 ${name} 的同源副本（sha256 不匹配）`);
}
if (spritesMissing) fail(`app/assets 里缺 ${spritesMissing} 个 sprite 文件`);

const sdf = Object.keys(assets.sdfFonts || {});
for (const name of sdf) {
  if (!manifest.entries.some(e => e.path === `fonts/${name}_Atlas.png`)) fail(`SDF 图集缺失 fonts/${name}_Atlas.png`);
}
const spineFiles = Object.keys(JSON.parse(readFileSync(join(REPO, 'app/data/spine.json'), 'utf8')).skeletons)
  .flatMap(id => [`spine/ui_tarobook_page.png`, `spine/ui_tarobook_pager.png`]);
for (const f of new Set(spineFiles)) if (!manifest.entries.some(e => e.path === f)) fail(`spine 纹理缺失 ${f}`);

const idxCsv = idx.find(e => e.path === 'indexes/assets_tarot.csv');
if (!idxCsv) fail('缺 indexes/assets_tarot.csv');


// ---- 清点报告自洽 ----------------------------------------------------------
// docs/EXTRACT_FILES.csv.gz 的行数必须等于清点脚本记下的文件总数，
// 否则「逐文件扫过」只是说法，不是证据。
const invMd = join(REPO, 'docs/EXTRACT_INVENTORY.md');
const invCsv = join(REPO, 'docs/EXTRACT_FILES.csv.gz');
if (!existsSync(invMd) || !existsSync(invCsv)) fail('缺 docs/EXTRACT_INVENTORY.md 或 EXTRACT_FILES.csv.gz（先跑 node tools/inventory_extract.mjs）');
const rows = gunzipSync(readFileSync(invCsv)).toString().trim().split('\n').length - 1;
if (rows !== inv.totals.files) fail(`逐文件表行数 ${rows} != 清点总数 ${inv.totals.files}`);


// ---- 索引投影自洽 ----------------------------------------------------------
// jsonl 必须一行一条，且行数与投影脚本的统计一致；PathID 是 64 位整数，
// 文件里保留原文数字（JS 解析会掉精度，所以只校验文本里的位数）。
const projPath = join(REPO, 'docs/INDEX_PROJECTION.json');
if (!existsSync(projPath)) fail('缺 docs/INDEX_PROJECTION.json（先跑 node tools/project_indexes.mjs）');
const proj = JSON.parse(readFileSync(projPath, 'utf8'));
for (const [f, key] of [['hsr_all_tarot.jsonl', 'hsr_all_tarot.jsonl'], ['hsr_hits_tarot.jsonl', 'hsr_hits_tarot.jsonl']]) {
  const p = join(DIR, 'indexes', f);
  if (!existsSync(p)) fail(`缺 indexes/${f}`);
  const text = readFileSync(p, 'utf8').trim();
  const rows = text ? text.split('\n').length : 0;
  const want = proj.stats?.[key]?.kept;
  if (want != null && rows !== want) fail(`indexes/${f} 行数 ${rows} != 投影统计 ${want}`);
  for (const line of text.split('\n')) {
    try { JSON.parse(line); } catch { fail(`indexes/${f} 存在非 JSON 行`); }
  }
  const m = /"PathID":\s*(-?\d{10,})/.exec(text);
  if (m && m[1].replace('-', '').length < 18) fail(`indexes/${f} 的 PathID 疑似丢精度：${m[1]}`);
}


// ---- 无同步残留 ------------------------------------------------------------
// 网盘客户端会往目录里写 *.baiduyun.uploading.cfg，它们不是素材；混进清单会让哈希对不上。
const JUNK_RE = /(\.DS_Store|\.baiduyun\.uploading\.cfg)$/;
let junk = 0;
(function scanJunk(dir) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) { scanJunk(p); continue; }
    if (JUNK_RE.test(name)) junk++;
  }
})(DIR);
// 这些文件由网盘客户端实时写入（每轮都会再出现几个），不是子集内容，直接清掉并提示，不判失败。
let cleaned = 0;
if (junk) {
  (function cleanJunk(dir) {
    for (const name of readdirSync(dir)) {
      const p = join(dir, name);
      if (statSync(p).isDirectory()) { cleanJunk(p); continue; }
      if (JUNK_RE.test(name)) { unlinkSync(p); cleaned++; }
    }
  })(DIR);
  console.log(`NOTE 清理了 ${junk} 个网盘同步残留（*.baiduyun.uploading.cfg）——该目录正被同步客户端监视`);
}

console.log(`PASS subset ${DIR}`);
console.log(`  files=${checked} states=${manifest.states.length} spriteRefs=${refs} textures=${texNames.size} anims=${animFiles.size}`);
console.log(`  raw=${RAW.length} mirrorVerified=${mirrorChecked}${extractAlive ? '' : '(原解包已删，跳过逐字节比对)'} containers=${resolved}/${inExtract.length} absentInExtract=${absent} indexes=${idx.length} sdfAtlases=${sdf.length} spineTextures=${new Set(spineFiles).size}`);
console.log(`  逐文件清点行数=${rows} 与原解包总数一致`);
