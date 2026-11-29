// T5.2 动画绑定：把 clip 的曲线路径解析到各 state 的真实节点。
// clip 的 path 是相对其 prefab 根的；dump 的 path 是相对 UIRoot 的完整路径。
// 解析规则（按优先级）：绝对拼接 -> 完整路径相等；否则按路径后缀匹配，
// 多条命中时取 depth 最小（最浅）的一条，并记 ambiguous 计数。
import { readFileSync, writeFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = process.cwd();
const STATES = ['bookletCover', 'bookletPage', 'catalog', 'entrance', 'mail',
  'reward', 'star', 'talk', 'wikiDialog', 'wikiError'];
const ANIM_DIR = join(ROOT, 'app', 'data', 'anim', 'clips');
const OUT_DIR = join(ROOT, 'app', 'data', 'anim');

const SUFFIX = /_(FadeIn|FadeOut)(All|3|_Error|_FirstTime|_Switch)?$|_Loop\d+$|_Refresh_(FadeIn|FadeOut)$|_Show$/;

function prefabHint(clipName) {
  return clipName.replace(SUFFIX, '');
}

function loadState(name) {
  const p = join(ROOT, 'app', 'data', 'states', `${name}.json`);
  if (!existsSync(p)) return null;
  const d = JSON.parse(readFileSync(p, 'utf-8'));
  const byPath = new Map();
  const bySuffix = new Map();
  for (const n of d.nodes) {
    const path = n.path || '';
    if (!path) continue;
    byPath.set(path, n);
    const parts = path.split('/');
    for (let i = 1; i < parts.length; i++) {
      const suf = parts.slice(i).join('/');
      const cur = bySuffix.get(suf);
      if (!cur || n.depth < cur.depth) bySuffix.set(suf, n);
    }
  }
  return { data: d, byPath, bySuffix };
}

function resolve(curvePath, hint, state) {
  const p = curvePath;
  if (!p) {
    const rootNode = state.byPath.get(hint);
    return rootNode ? { node: rootNode, how: 'prefab-root' } : null;
  }
  const abs = state.byPath.get(`${hint}/${p}`);
  if (abs) return { node: abs, how: 'absolute' };
  const exact = state.byPath.get(p);
  if (exact) return { node: exact, how: 'exact' };
  const suf = state.bySuffix.get(p);
  if (suf) {
    const hits = [...state.byPath.values()].filter(n => (n.path || '').endsWith(`/${p}`));
    return { node: suf, how: hits.length > 1 ? `suffix(ambiguous:${hits.length})` : 'suffix' };
  }
  return null;
}

function main() {
  if (!existsSync(ANIM_DIR)) { console.error('ENV: app/data/anim/clips missing'); process.exit(2); }
  const clipFiles = readdirSync(ANIM_DIR).filter(f => f.endsWith('.json')
    && !f.startsWith('_') && f !== 'bindings.json');
  if (!clipFiles.length) { console.error('ENV: no clips compiled'); process.exit(2); }

  const clips = clipFiles.map(f => JSON.parse(readFileSync(join(ANIM_DIR, f), 'utf-8')));
  const states = {};
  for (const s of STATES) {
    const st = loadState(s);
    if (st) states[s] = st;
  }

  const bindings = {};
  for (const s of Object.keys(states)) bindings[s] = { nodes: states[s].data.nodes.length, clips: [] };

  const totals = { curves: 0, resolved: 0, byState: {}, unhosted: [] };

  // prefab 宿主判定：clip 的 prefab 名必须作为某个 state 内真实节点路径的前缀出现。
  function hostsOf(hint, st) {
    const out = [];
    if (!hint) return out;
    if (st.byPath.has(hint)) out.push(hint);
    for (const path of st.byPath.keys()) {
      if (path.startsWith(`${hint}/`)) { out.push(hint); break; }
    }
    return out;
  }

  // 相对宿主：clip 名对不上 prefab 时（Hint/Icon 之类挂在子节点上的动画），
  // 用「把每条曲线路径拼到候选节点下都能严格命中」反推宿主，
  // 且只接受全曲线命中且全局唯一的候选，避免误绑。
  function relativeHost(clip) {
    const cands = [];
    for (const [s, st] of Object.entries(states)) {
      for (const n of st.data.nodes) {
        if (!n.path) continue;
        let hit = 0;
        for (const c of clip.curves) {
          if (!c.path) { hit++; continue; }
          if (st.byPath.has(`${n.path}/${c.path}`)) hit++;
        }
        if (hit === clip.curves.length) cands.push({ state: s, node: n });
      }
    }
    if (!cands.length) return null;
    // 有多解时只保留最深的（最具体的宿主），仍不唯一则放弃
    const maxDepth = Math.max(...cands.map(c => c.node.depth));
    const deep = cands.filter(c => c.node.depth === maxDepth);
    // 只在全局唯一时接受：多解说明 clip 属于同构兄弟（六个功能图标各一份），
    // 按深度挑一个等于随机绑定，宁可留 UNHOSTED 并记账。
    return cands.length === 1 ? deep[0] : null;
  }

  function bindRelative(clip, cand) {
    const st = states[cand.state];
    const targets = [];
    for (const c of clip.curves) {
      const node = c.path ? st.byPath.get(`${cand.node.path}/${c.path}`) : cand.node;
      if (node) targets.push({ path: c.path, nodeId: node.id, attribute: c.attribute, how: 'relative' });
    }
    bindings[cand.state].clips.push({
      name: clip.name, duration: clip.duration, loop: clip.loop,
      curves: clip.curves.length, resolved: targets.length,
      host: cand.node.path, targets, unresolved: [],
    });
    totals.resolved += targets.length;
    totals.byState[cand.state] = (totals.byState[cand.state] || 0) + targets.length;
    console.log(`${clip.name.padEnd(44)} curves=${String(clip.curves.length).padStart(3)} state=${cand.state} resolved=${targets.length} via=relative host=${cand.node.path.split('/').slice(-2).join('/')}`);
  }

  for (const clip of clips) {
    const hint = prefabHint(clip.name);
    totals.curves += clip.curves.length;
    const hostStates = Object.keys(states).filter(s => hostsOf(hint, states[s]).length);
    if (!hostStates.length) {
      const cand = relativeHost(clip);
      if (cand) { bindRelative(clip, cand); continue; }
      totals.unhosted.push({ clip: clip.name, prefab: hint, curves: clip.curves.length });
      console.log(`${clip.name.padEnd(44)} curves=${String(clip.curves.length).padStart(3)} UNHOSTED prefab=${hint}`);
      continue;
    }
    for (const s of hostStates) {
      const st = states[s];
      const hits = [];
      const unresolved = [];
      let resolved = 0;
      for (const c of clip.curves) {
        const r = resolve(c.path, hint, st);
        if (r) {
          resolved++;
          hits.push({ path: c.path, nodeId: r.node.id, attribute: c.attribute, how: r.how });
        } else {
          unresolved.push(c.path || '(root)');
        }
      }
      bindings[s].clips.push({
        name: clip.name, duration: clip.duration, loop: clip.loop,
        curves: clip.curves.length, resolved,
        targets: hits,
        unresolved: [...new Set(unresolved)].slice(0, 16),
      });
      totals.resolved += resolved;
      console.log(`${clip.name.padEnd(44)} curves=${String(clip.curves.length).padStart(3)} state=${s} resolved=${resolved}`);
    }
  }

  for (const s of Object.keys(bindings)) {
    totals.byState[s] = bindings[s].clips.reduce((a, c) => a + c.resolved, 0);
  }
  writeFileSync(join(OUT_DIR, 'bindings.json'), JSON.stringify(bindings, null, 1), 'utf-8');
  writeFileSync(join(OUT_DIR, '_coverage.json'), JSON.stringify(totals, null, 1), 'utf-8');
  console.log(`\ntotal curves=${totals.curves} best-state resolved=${totals.resolved}`);
  console.log('per state:', JSON.stringify(totals.byState));
}
main();
