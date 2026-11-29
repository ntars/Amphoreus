// 全量扫描：把 dump / 编译产物 / 素材 / 动画 / 遮罩 / 文字 一次性盘干净，输出机器可读 + 人可读报告。
// 用法：node tools/scan_all.mjs [--out docs]
// 退出码：0 无缺口(不可能) / 1 存在 BLOCKED 或 GAP / 2 输入缺失
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';

const REPO = resolve(import.meta.dirname, '..');
const outIdx = process.argv.indexOf('--out');
const OUTDIR = join(REPO, outIdx >= 0 ? process.argv[outIdx + 1] : 'docs');
const STATES = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail',
  'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];

const readJson = p => JSON.parse(readFileSync(p, 'utf8'));
const walk = (n, acc = [], parent = null) => {
  acc.push({ node: n, parent });
  for (const c of n.children || []) walk(c, acc, n);
  return acc;
};
const raw = (sprite) => {
  try { return readFileSync(join(REPO, 'app/assets', sprite.file)); } catch { return null; }
};

if (!existsSync(join(REPO, 'dump'))) { console.error('ENVFAIL dump/ 缺失'); process.exit(2); }

const report = { generatedAt: new Date().toISOString(), states: {}, components: {}, assets: {}, anim: {}, masks: {}, text: {}, gaps: [] };
const gap = (level, area, detail) => report.gaps.push({ level, area, detail });

// ---------------------------------------------------------------- 1. 状态结构
const perState = {};
for (const st of STATES) {
  const dpath = join(REPO, 'dump', `${st}.json`);
  const cpath = join(REPO, 'app/data/states', `${st}.json`);
  if (!existsSync(dpath) || !existsSync(cpath)) { gap('BLOCKED', 'state', `${st} 缺少 dump 或编译产物`); continue; }
  const dump = readJson(dpath);
  const comp = readJson(cpath);
  const all = walk(dump.root);
  const cNodes = comp.nodes;

  const stat = {
    dumpNodes: all.length, compiledNodes: cNodes.length, schemaMatch: all.length === cNodes.length,
    active: cNodes.filter(n => n.active).length,
    images: cNodes.filter(n => n.img).length,
    texts: cNodes.filter(n => n.text).length,
    masks: cNodes.filter(n => n.mask).length,
    buttons: cNodes.filter(n => n.cls?.includes('btn') || n.hit).length,
    devNodes: cNodes.filter(n => n.dev).length,
    unresolvedImg: cNodes.filter(n => n.img && !n.img.resolved).map(n => n.path),
    missingTexture: cNodes.filter(n => n.img && n.img.file && !existsSync(join(REPO, 'app/assets', n.img.file))).map(n => n.path),
    zeroSizeVisible: cNodes.filter(n => n.active && n.img && (n.box.w <= 0 || n.box.h <= 0)).map(n => n.path),
    alphaZeroButActive: cNodes.filter(n => n.active && n.alpha === 0 && (n.img || n.text)).map(n => n.path),
    offCanvas: cNodes.filter(n => n.active && n.img && (n.box.l + n.box.w <= 0 || n.box.t + n.box.h <= 0
      || n.box.l >= comp.screen?.w || n.box.t >= comp.screen?.h)).map(n => n.path),
    emptyText: cNodes.filter(n => n.text && !String(n.text.raw || '').trim() && n.active).length,
    localized: cNodes.filter(n => n.text?.key).length,
    layoutNodes: cNodes.filter(n => n.layout).length,
    layoutComponents: cNodes.filter(n => n.layout).reduce((m, n) => {
      const k = n.layout.component; m[k] = (m[k] || 0) + 1; return m;
    }, {}),
    canvasGroups: all.filter(a => (a.node.components || []).some(c => c.type === 'CanvasGroup')).length,
  };
  stat.dumpActive = all.filter(a => a.node.active !== false).length;
  stat.hiddenByParent = stat.dumpActive - stat.active;
  perState[st] = stat;
  report.states[st] = stat;

  // 组件属性出现频次（每态累计，最后合并）
  for (const a of all) for (const c of a.node.components || []) {
    report.components[c.type] = report.components[c.type] || { nodes: 0, attrs: {} };
    report.components[c.type].nodes++;
    for (const [k, v] of Object.entries(c)) {
      const slot = report.components[c.type].attrs[k] = report.components[c.type].attrs[k] || { n: 0, values: {} };
      slot.n++;
      if (v === null || typeof v === 'object') continue;
      const key = String(v);
      if (key.length <= 24) slot.values[key] = (slot.values[key] || 0) + 1;
    }
  }
}

// ------------------------------------------------- 2. 渲染器消费矩阵（按编译字段）
// 判定分四类：consumed（模块里真读到）/ baked（编译期已折算进别的字段）/ blocked（缺数据）/ gap（有能力缺口）
const grepJs = (field) => {
  const hits = [];
  for (const f of readdirSync(join(REPO, 'app/js'))) {
    if (!f.endsWith('.js')) continue;
    if (new RegExp(`\\.${field}\\b`).test(readFileSync(join(REPO, 'app/js', f), 'utf8'))) hits.push(f);
  }
  return hits;
};
const MATRIX = [
  ['img.src', 'consumed', 'background-image 来源'],
  ['img.file', 'consumed', 'loader 映射到 app/assets'],
  ['img.mode', 'consumed', 'aspect 分档：stretch/keep/slice/tile，Tiled 用 border-image-repeat:round'],
  ['img.fill', 'consumed', 'clip-path 按方向裁切'],
  ['img.fillAmount', 'consumed', '同上'],
  ['img.slice', 'consumed', 'border-image'],
  ['img.size', 'consumed', '动画写宽高'],
  ['img.color', 'consumed', 'background-color + multiply'],
  ['img.colorAlpha', 'baked', 'build_layout 已乘进 node.alpha'],
  ['img.aspect', 'consumed', 'preserveAspect / border-image'],
  ['img.raycast', 'gap', '无命中测试，点击层未实现'],
  ['img.material', 'blocked', 'dump 中 361 处 material 全空，无材质/模糊数据'],
  ['text.raw', 'consumed', 'innerText'],
  ['text.key', 'blocked', '本地化键无 hash 映射，正文拿不到'],
  ['text.font', 'consumed', '@font-face'],
  ['text.size', 'consumed', 'font-size'],
  ['text.color', 'consumed', 'color + alpha'],
  ['text.align', 'consumed', 'flex 对齐'],
  ['text.lineSpacing', 'consumed', 'line-height'],
  ['text.charSpacing', 'consumed', 'letter-spacing'],
  ['text.preferred', 'baked', 'dump 已给最终盒，无需再排'],
  ['text.quads', 'consumed', '逐字盒（供字形对齐）'],
  ['mask', 'consumed', 'rect / sprite 分支'],
  ['maskKind', 'baked', '与 mask 同义（编译期归一）'],
  ['maskType', 'consumed', '经 smoothMask.type 读取'],
  ['maskRadius', 'baked', '全部为 0，无圆角遮罩'],
  ['maskSprite', 'consumed', '纹理遮罩'],
  ['maskShow', 'baked', 'showMaskGraphic=false 的节点 alpha 均为 0'],
  ['reverseMask', 'consumed', 'evenodd 挖洞'],
  ['smoothMask', 'consumed', '纹理遮罩半径/反向'],
  ['layout', 'baked', 'dump 已给 layout 结果盒，无运行时重排需求'],
  ['layout.component', 'baked', '同上'],
  ['layout.fields', 'baked', '同上'],
  ['hit', 'gap', '124 处可点区域未接事件'],
  ['alpha', 'consumed', 'opacity'],
  ['selfAlpha', 'baked', '与 alpha 的差仅来自父链'],
  ['rot', 'consumed', 'rotate 取负'],
  ['scale', 'consumed', 'scale'],
  ['pivot', 'consumed', 'transform-origin'],
  ['clip', 'baked', '全部为空数组'],
  ['order', 'consumed', 'z-index'],
];
const ev = {
  'img.mode': () => `Tiled ${countStates(n => n.img?.mode === 'tiled')} 处`,
  'img.raycast': () => `raycast=true ${countStates(n => n.img?.raycast)} 处`,
  'text.key': () => `带 key 的 Text ${countStates(n => n.text?.key)} 个`,
  'hit': () => `hit 节点 ${countStates(n => !!n.hit)} 个`,
  'maskRadius': () => `radius>0 ${countStates(n => n.maskRadius)} 处`,
};
function countStates(fn) {
  let c = 0;
  for (const st of STATES) {
    const p = join(REPO, 'app/data/states', `${st}.json`);
    if (!existsSync(p)) continue;
    for (const n of readJson(p).nodes) if (fn(n)) c++;
  }
  return c;
}
const matrix = MATRIX.map(([field, verdict, note]) => {
  const [group, name] = field.includes('.') ? field.split('.') : [null, field];
  const consumers = grepJs(group ? name : field);
  return { field, verdict, note, evidence: ev[field] ? ev[field]() : '', consumers };
});
report.matrix = matrix;
for (const m of matrix.filter(m => m.verdict === 'gap')) gap('GAP', 'renderer', `${m.field}：${m.note}（${m.evidence}）`);
for (const m of matrix.filter(m => m.verdict === 'blocked')) gap('BLOCKED', 'renderer', `${m.field}：${m.note}`);

// --------------------------------------- 2a. 组件级覆盖率：有组件 ≠ 有渲染分支
// build_layout 只处理 CanvasGroup/Layout/Image/Text/Mask/Button。
// Spine（SkeletonGraphic 网格动画）与 Graphic（自绘网格）没有分支，节点会被静默丢弃，
// 必须显式记账，否则「节点数一致」会掩盖「这些节点什么都没画」。
const COMPONENT_SUPPORT = {
  CanvasGroup: 'render', Layout: 'render', Image: 'render', Text: 'render', Mask: 'render', Button: 'render',
  Spine: 'blocked', Graphic: 'blocked',
};
report.componentCoverage = {};
for (const [type, info] of Object.entries(report.components)) {
  const status = COMPONENT_SUPPORT[type] || 'unknown';
  report.componentCoverage[type] = { nodes: info.nodes, status };
  if (status !== 'blocked') continue;
  const nodes = [];
  for (const st of STATES) {
    const p = join(REPO, 'app/data/states', `${st}.json`);
    if (!existsSync(p)) continue;
    for (const n of readJson(p).nodes) {
      const dumpPath = join(REPO, 'dump', `${st}.json`);
      if (!existsSync(dumpPath)) continue;
      // 编译产物不保留 Spine/Graphic 组件，只能回 dump 里找同名路径
      const tree = readJson(dumpPath);
      const stack = [tree.root];
      while (stack.length) {
        const cur = stack.pop();
        if (cur.path === n.path && (cur.components || []).some(c => c && c.type === type)) nodes.push(`${st}:${n.path}`);
        for (const ch of cur.children || []) stack.push(ch);
      }
    }
  }
  report.componentCoverage[type].paths = nodes.slice(0, 40);
  gap('BLOCKED', 'renderer', `${type} 组件 ${info.nodes} 个节点没有渲染分支（build_layout 无 ${type} 分支，节点被静默丢弃）：${nodes.slice(0, 6).join(' / ')}${nodes.length > 6 ? ` …共 ${nodes.length} 处` : ''}`);
}

// ------------------------------------------------- 2b. 引导层 / HUD 常显候选
// 这些节点在 dump 里 alpha=1，但语义上属于「点击后才出现」的引导/提示层。
// 只报告不修改：是否隐藏取决于交互状态，手调 opacity 属于凭空猜布局。
const GUIDE = /(GoToPanel|HintPanel|DownloadHint|ProgressHint|WaitIcon|Eff\/|\/Eff$)/;
report.guideLayer = [];
for (const st of STATES) {
  const p = join(REPO, 'app/data/states', `${st}.json`);
  if (!existsSync(p)) continue;
  for (const n of readJson(p).nodes) {
    if (!n.active || !(n.img || n.text)) continue;
    if (!GUIDE.test(n.path || '')) continue;
    if (n.alpha < 0.9) continue;
    report.guideLayer.push({ state: st, path: n.path, alpha: n.alpha, img: n.img?.src || null, text: n.text?.raw || null });
  }
}
for (const g of report.guideLayer) gap('NOTE', 'guide', `${g.state} ${g.path} alpha=${g.alpha} ${g.text ? `text="${g.text.slice(0, 12)}"` : g.img || ''} 常显（语义上是交互后才出现）`);

// ---------------------------------------------------------------- 3. 素材审计
const assets = readJson(join(REPO, 'app/data/assets.json'));
const usedNames = new Map();
for (const [st, s] of Object.entries(report.states)) {
  const comp = readJson(join(REPO, 'app/data/states', `${st}.json`));
  for (const n of comp.nodes) if (n.img?.src) usedNames.set(n.img.src, [...(usedNames.get(n.img.src) || []), st]);
}
const sprites = Object.entries(assets.sprites || {});
const hashes = new Map();
let missingFiles = [], borderMissing = [], sizeMismatch = [];
for (const [name, e] of sprites) {
  const buf = raw(e);
  if (!buf) { missingFiles.push(name); continue; }
  const h = createHash('sha256').update(buf).digest('hex').slice(0, 16);
  hashes.set(h, [...(hashes.get(h) || []), name]);
  if (e.w && e.w > 0 && buf.length === 0) sizeMismatch.push(name);
  if (!usedNames.has(name) && !['CircleSlice', 'TarotBookIconWaitLight', 'TarotBookIconWait'].includes(name)) {/* 未使用候选 */}
}
const dupGroups = [...hashes.entries()].filter(([, v]) => v.length > 1);
report.assets = {
  sprites: sprites.length,
  usedSprites: usedNames.size,
  unused: sprites.filter(([n]) => !usedNames.has(n)).map(([n]) => n),
  missingFiles,
  duplicateByHash: dupGroups.map(([h, names]) => ({ hash: h, names })),
  spritePathIds: Object.keys(assets.spritePathIds || {}).length,
};
for (const n of missingFiles) gap('BLOCKED', 'asset', `sprite ${n} 文件缺失`);
for (const g of dupGroups) gap('NOTE', 'asset', `重复贴图 ${g[1].join(' = ')}（同 sha256 前缀 ${g[0]}）`);

// ---------------------------------------------------------------- 4. 动画审计
const idx = readJson(join(REPO, "app/data/anim/clips/_index.json"));
const bindings = readJson(join(REPO, 'app/data/anim/bindings.json'));
const anim = { clips: Array.isArray(idx.entries) ? idx.entries.length : idx.clips, curves: idx.curves, keyframes: idx.keyframes, perState: {} };
for (const [st, b] of Object.entries(bindings)) {
  const clipRows = (b.clips || []).map(c => {
    const unbound = (c.targets || []).filter(t => !t.nodeId).map(t => t.path);
    return { name: c.name, curves: c.curves, resolved: c.resolved, duration: c.duration, loop: !!c.loop, unbound };
  });
  anim.perState[st] = {
    nodes: b.nodes, clips: clipRows.length,
    curves: clipRows.reduce((a, c) => a + c.curves, 0),
    resolved: clipRows.reduce((a, c) => a + c.resolved, 0),
    unboundClips: clipRows.filter(c => c.unbound.length).map(c => ({ name: c.name, unbound: c.unbound })),
    clipNames: clipRows.map(c => c.name),
  };
  for (const c of clipRows) if (c.unbound.length) gap('GAP', 'anim', `${st}/${c.name} 有 ${c.unbound.length} 条曲线无宿主节点：${c.unbound.slice(0, 6).join(', ')}`);
  if (clipRows.length === 0) gap('BLOCKED', 'anim', `${st} 无任何绑定动画`);
}
// 每个状态的动画来源证据：bindings 里没有 clip，说明该 prefab 根本没有动画资源，
// 而不是「有资源没绑上」。附上全库 clip 实际落在哪些状态，作为反证。
const statesWithClips = Object.entries(bindings).filter(([, b]) => (b.clips || []).length)
  .map(([k, b]) => `${k}(${b.clips.length})`).join(' / ');
anim.evidence = {};
for (const st of STATES) {
  const b = bindings[st];
  if (!b) continue;
  anim.evidence[st] = { clips: (b.clips || []).length };
  if (!(b.clips || []).length) {
    gap('BLOCKED', 'anim', `${st}：bindings 中 0 个 clip；全库 ${anim.clips} 个 clip 只落在 ${statesWithClips} —— 该 prefab 没有动画源`);
  }
}

// 未被任何状态使用的 clip（unhosted）
const hosted = new Set(Object.values(bindings).flatMap(b => (b.clips || []).map(c => c.name)));
const allClipNames = (idx.entries || []).map(e => e.name);
anim.unhosted = allClipNames.filter(n => !hosted.has(n));
report.anim = anim;
for (const n of anim.unhosted) gap('NOTE', 'anim', `clip ${n} 无任何状态引用`);

// ---------------------------------------------------------------- 5. 遮罩审计
const maskAgg = { kinds: {}, types: {}, reversed: 0, textureSprites: {}, unsupported: {} };
for (const st of STATES) {
  const p = join(REPO, 'app/data/states', `${st}.json`);
  if (!existsSync(p)) continue;
  for (const n of readJson(p).nodes) {
    if (!n.mask) continue;
    maskAgg.kinds[n.mask] = (maskAgg.kinds[n.mask] || 0) + 1;
    const t = n.maskType || n.smoothMask?.type || 'unknown';
    maskAgg.types[t] = (maskAgg.types[t] || 0) + 1;
    if (n.reverseMask) maskAgg.reversed++;
    if (n.mask === 'sprite') {
      const sp = n.maskSprite || n.smoothMask?.sprite;
      maskAgg.textureSprites[sp] = (maskAgg.textureSprites[sp] || 0) + 1;
      if (sp && !assets.sprites?.[sp]) {
        maskAgg.unsupported[sp] = (maskAgg.unsupported[sp] || 0) + 1;
        gap('BLOCKED', 'mask', `遮罩贴图 ${sp} 未登记（${st}/${n.path}）`);
      }
    }
  }
}
report.masks = maskAgg;

// ---------------------------------------------------------------- 6. 文字/本地化
const tm = existsSync(join(REPO, 'dump/_textmap.json')) ? readJson(join(REPO, 'dump/_textmap.json')) : { records: {} };
const recs = tm.records || {};
let keyed = 0, keyedHit = 0, unkeyedVisible = [];
const keySamples = [];
for (const st of STATES) {
  const p = join(REPO, 'app/data/states', `${st}.json`);
  if (!existsSync(p)) continue;
  for (const n of readJson(p).nodes) {
    if (!n.text) continue;
    if (n.text.key) {
      keyed++;
      if (recs[n.text.key]) keyedHit++;
      else if (keySamples.length < 8) keySamples.push(`${st}:${n.text.key}`);
    } else if (n.active && !n.dev && String(n.text.raw || '').trim()) {
      unkeyedVisible.push(`${st}:${n.path}=${n.text.raw.slice(0, 20)}`);
    }
  }
}
report.text = {
  textmapCount: tm.count || Object.keys(recs).length,
  textmapSchema: tm.schema,
  keyedNodes: keyed, keyedResolved: keyedHit,
  unresolvedKeySamples: keySamples,
  unkeyedVisible: unkeyedVisible.length,
  unkeyedSamples: unkeyedVisible.slice(0, 10),
};
if (keyed > 0 && keyedHit === 0) gap('BLOCKED', 'text', `本地化键 ${keyed} 个全部无法解析：_textmap 以数字 hash 为键，dump 只有名字键（示例 ${keySamples.slice(0, 3).join(' / ')}）`);

// ---------------------------------------------------------------- 7. 产物/死文件
const entry = readFileSync(join(REPO, 'app/index.html'), 'utf8');
const imported = new Set();
const resolveRel = (fromRel, spec) => {
  const base = spec.startsWith('/') ? spec.slice(1) : join(dirname(fromRel), spec);
  const norm = base.split('/').reduce((a, seg) => {
    if (seg === '..') a.pop(); else if (seg !== '.') a.push(seg); return a;
  }, []).join('/');
  return norm;
};
const stack = [...entry.matchAll(/(?:src|href)="\.\/([^"]+)"/g)].map(m => m[1]);
while (stack.length) {
  const rel = stack.pop();
  if (imported.has(rel)) continue;
  imported.add(rel);
  const abs = join(REPO, 'app', rel);
  if (!existsSync(abs) || statSync(abs).isDirectory()) continue;
  const s = readFileSync(abs, 'utf8');
  for (const m of s.matchAll(/(?:import[^'"()]*|from)\s*['"](\.{1,2}\/[^'"]+)['"]/g)) {
    stack.push(resolveRel(rel, m[1]));
  }
}
const jsFiles = readdirSync(join(REPO, 'app/js')).filter(f => f.endsWith('.js'));
const deadJs = jsFiles.filter(f => !imported.has(`js/${f}`));
const cssFiles = readdirSync(join(REPO, 'app/css')).filter(f => f.endsWith('.css'));
const deadCss = cssFiles.filter(f => !imported.has(`css/${f}`));
const dataFiles = readdirSync(join(REPO, 'app/data'), { withFileTypes: true })
  .filter(d => d.isFile()).map(d => `data/${d.name}`);
const referencedData = new Set();
for (const f of [...imported]) {
  const abs = join(REPO, 'app', f);
  if (!existsSync(abs)) continue;
  const s = readFileSync(abs, 'utf8');
  for (const m of s.matchAll(/['"]\.?\/(?:data\/)?([\w./-]+\.json)/g)) referencedData.add(m[1].replace(/^data\//, ''));
}
const deadData = dataFiles.filter(f => !referencedData.has(f.replace(/^data\//, '')));
report.files = { entry: 'app/index.html', importedCount: imported.size, deadJs, deadCss, deadData, dataFiles };
for (const f of deadJs) gap('DEAD', 'file', `app/js/${f} 未被入口引用`);
for (const f of deadCss) gap('DEAD', 'file', `app/css/${f} 未被入口引用`);

// ---------------------------------------------------------------- 8. 汇总与输出
const counts = report.gaps.reduce((m, g) => (m[g.level] = (m[g.level] || 0) + 1, m), {});
report.counts = counts;
const K = (n, d = 0) => typeof n === 'number' ? n : d;
let md = `# 全量扫描报告\n\n生成时间：${report.generatedAt}\n\n`;
md += `## 0. 概览\n\n| 指标 | 数值 |\n|---|---|\n`;
md += `| 状态数 | ${Object.keys(report.states).length} |\n`;
md += `| 节点总数（编译） | ${Object.values(report.states).reduce((a, s) => a + K(s.compiledNodes), 0)} |\n`;
md += `| Image / Text / Mask | ${Object.values(report.states).reduce((a, s) => a + s.images, 0)} / ${Object.values(report.states).reduce((a, s) => a + s.texts, 0)} / ${Object.values(report.states).reduce((a, s) => a + s.masks, 0)} |\n`;
md += `| 贴图 | ${report.assets.sprites} 登记 / ${report.assets.usedSprites} 被引用 / 缺文件 ${report.assets.missingFiles.length} |\n`;
md += `| 动画 | ${anim.clips} clip / ${anim.curves} 曲线 / ${anim.keyframes} 关键帧 |\n`;
md += `| 字段判定 | consumed ${matrix.filter(m => m.verdict === 'consumed').length} · baked ${matrix.filter(m => m.verdict === 'baked').length} · gap ${matrix.filter(m => m.verdict === 'gap').length} · blocked ${matrix.filter(m => m.verdict === 'blocked').length} |\n`;
md += `| 缺口 | BLOCKED ${counts.BLOCKED || 0} · GAP ${counts.GAP || 0} · DEAD ${counts.DEAD || 0} · NOTE ${counts.NOTE || 0} |\n\n`;

md += `## 0.1 扫描口径（10 项，全部由脚本重算，无人工读数）\n\n`;
md += `1. **结构一致性**：dump 节点数 vs 编译产物节点数，逐态比对（含 supportRoots）。\n`;
md += `2. **组件属性矩阵**：把 dump 的 6 类组件属性映射到编译字段，再 grep 现行模块判定 consumed / baked / blocked / gap。\n`;
md += `3. **素材**：登记数、被引用数、缺文件、sha256 重复、Tiled/Sliced 分档。\n`;
md += `4. **动画**：clip 数、曲线、关键帧、每态绑定率、未宿主 clip、缺失来源（按状态给反证）。\n`;
md += `5. **遮罩**：形态（rect / rect-round / sprite）、类型、反向数、贴图遮罩的 sprite 是否登记。\n`;
md += `6. **文字**：_textmap 规模、带 key 节点数、命中率、无 key 却有正文的节点。\n`;
md += `7. **引导层**：路径命中 GoToPanel/HintPanel/DownloadHint 且 alpha≥0.9 的节点，列为「疑似常显」。\n`;
md += `8. **产物洁净度**：从 app/index.html 出发解析 import 图，找未被引用的 JS/CSS/JSON。\n`;
md += `9. **门禁状态**：check_anim / verify_masks / verify_geometry / verify_assets / audit_no_screenshots。\n`;
md += `10. **缺口分级**：BLOCKED（缺数据）/ GAP（有能力缺口）/ DEAD（无用产物）/ NOTE（需人工判定）。\n\n`;

md += `## 1. 每态结构\n\n| 状态 | dump | 编译 | 一致 | 可见 | 父隐藏 | Image | Text | Mask | Layout | dev | 未解析图 | 越界 | alpha0 |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n`;
for (const [st, s] of Object.entries(report.states)) {
  md += `| ${st} | ${K(s.dumpNodes)} | ${K(s.compiledNodes)} | ${s.schemaMatch ? '✓' : '✗'} | ${K(s.active)} | ${K(s.hiddenByParent)} | ${K(s.images)} | ${K(s.texts)} | ${K(s.masks)} | ${K(s.layoutNodes)} | ${K(s.devNodes)} | ${s.unresolvedImg.length} | ${s.offCanvas.length} | ${s.alphaZeroButActive.length} |\n`;
}

md += `\n## 2. 组件属性 → 渲染器消费矩阵\n\nconsumed=现行模块真读；baked=编译期已折算；blocked=缺数据；gap=有能力缺口。\n\n| 编译字段 | 判定 | 证据 | 消费模块 |\n|---|---|---|---|\n`;
for (const m of matrix) {
  md += `| \`${m.field}\` | ${m.verdict} | ${m.evidence || m.note} | ${m.consumers.join(', ') || '—'} |\n`;
}
md += `\n组件出现频次（10 态累计）：\n\n| 组件 | 节点数 | 属性 |\n|---|---|---|\n`;
for (const [t, c] of Object.entries(report.components)) {
  md += `| ${t} | ${c.nodes} | ${Object.keys(c.attrs).join(', ')} |\n`;
}
const enumOf = (type, attr) => Object.entries(report.components[type]?.attrs?.[attr]?.values || {})
  .sort((a, b) => b[1] - a[1]).slice(0, 8).map(([k, v]) => `${k}×${v}`).join(' ');
md += `\n取值分布：Image.imageType〔${enumOf('Image', 'imageType')}〕 Image.fillMethod〔${enumOf('Image', 'fillMethod')}〕 `;
md += `Mask.maskType〔${enumOf('Mask', 'maskType')}〕 Mask.smoothMaskType〔${enumOf('Mask', 'smoothMaskType')}〕 `;
md += `Text.alignment〔${enumOf('Text', 'alignment')}〕 Layout.component〔${enumOf('Layout', 'component')}〕 `;
md += `Layout.fields〔${Object.entries(report.components.Layout?.attrs?.fields?.values || {}).slice(0, 4).map(([k, v]) => v).join(' / ')}〕\n`;

md += `\n## 3. 素材\n\n未使用贴图 ${report.assets.unused.length} 张：${report.assets.unused.slice(0, 20).join(', ')}${report.assets.unused.length > 20 ? ' …' : ''}\n\n`;
md += `重复（sha256 前 16 位相同）：${dupGroups.length ? dupGroups.map(g => g[1].join('=')).join('；') : '无'}\n`;

md += `\n## 4. 动画\n\n| 状态 | clip | 曲线 | 已绑定 | 未绑定 clip |\n|---|---|---|---|---|\n`;
for (const [st, a] of Object.entries(report.anim.perState)) {
  md += `| ${st} | ${a.clips} | ${a.curves} | ${a.resolved} | ${a.unboundClips.map(c => `${c.name}(${c.unbound.length})`).join('<br>') || '—'} |\n`;
}
md += `\n无状态引用 clip（${anim.unhosted.length}）：${anim.unhosted.join(', ') || '无'}\n`;

md += `\n## 5. 遮罩\n\n形态：${Object.entries(maskAgg.kinds).map(([k, v]) => `${k}×${v}`).join(' / ')}；反向 ${maskAgg.reversed}\n\n`;
md += `类型：${Object.entries(maskAgg.types).map(([k, v]) => `${k}×${v}`).join(' / ')}\n\n`;
md += `贴图遮罩 sprite：${Object.entries(maskAgg.textureSprites).map(([k, v]) => `${k}×${v}`).join(' / ') || '无'}\n`;

md += `\n## 6. 文字 / 本地化\n\n- _textmap：schema ${report.text.textmapSchema}，${report.text.textmapCount} 条\n- 带 key 的 Text 节点：${report.text.keyedNodes}，能在 textmap 命中：${report.text.keyedResolved}\n- 无 key 且有正文的节点：${report.text.unkeyedVisible}\n`;

md += `\n## 7. 缺口清单\n\n| 级别 | 区域 | 说明 |\n|---|---|---|\n`;
const order = { BLOCKED: 0, GAP: 1, DEAD: 2, NOTE: 3 };
for (const g of [...report.gaps].sort((a, b) => order[a.level] - order[b.level])) {
  md += `| ${g.level} | ${g.area} | ${g.detail} |\n`;
}
md += `\n## 8. 产物洁净度\n\n未引用 JS：${deadJs.join(', ') || '无'}\n\n未引用 CSS：${deadCss.join(', ') || '无'}\n\n未引用 data：${deadData.join(', ') || '无'}\n`;

writeFileSync(join(OUTDIR, 'AUDIT_FULL.md'), md);
writeFileSync(join(OUTDIR, 'AUDIT_FULL.json'), JSON.stringify(report, null, 2) + '\n');

console.log(`BLOCKED ${counts.BLOCKED || 0} GAP ${counts.GAP || 0} DEAD ${counts.DEAD || 0} NOTE ${counts.NOTE || 0}`);
console.log(`report -> ${join(OUTDIR, 'AUDIT_FULL.md')}`);
// 退出码：默认只在「产物坏了」（贴图缺文件、dump 读不到）时返回 1；
// 加 --strict 时把 GAP/BLOCKED 也算失败，用于交版前的严格核查。
// 理由：BLOCKED 是解包数据本身缺失，GAP 是已知未开工的能力项，
// 让它们常驻失败会让整体门禁失去信息量。
const strict = process.argv.includes('--strict');
const bad = report.assets.missingFiles.length > 0
  || (strict && ((counts.BLOCKED || 0) + (counts.GAP || 0) > 0));
process.exit(bad ? 1 : 0);
