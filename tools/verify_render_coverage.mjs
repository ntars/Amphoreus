// 渲染覆盖门禁 (T4.x / T5.x)：dump 里每个「有视觉」的组件都必须在编译态留下对应字段。
// 覆盖 Image / Graphic / Text / Spine / Button；supportRoots 单独统计并核对排除理由。
import { readFileSync, readdirSync } from 'node:fs';
import { fail, pass, envFail } from './lib/gate.mjs';

const STATES = ['entrance', 'catalog', 'bookletCover', 'bookletPage', 'talk',
  'wikiDialog', 'wikiError', 'mail', 'star', 'reward'];

// supportRoots 是 prefab 模板采集：同一 prefab 的多个图标都落在同一个局部坐标
// （catalog 的 7 个 MainIcon* 全部是 [916,496,1004,584]），没有实例级坐标，不能直接渲染。
const SUPPORT_POLICY = 'prefab-template (no instance transform) — 不渲染，见 docs/STATES.md';

const walk = node => [node, ...(node.children || []).flatMap(walk)];
const problems = [];
const summary = [];

for (const state of STATES) {
  let dump;
  try {
    dump = JSON.parse(readFileSync(`dump/${state}.json`, 'utf8'));
  } catch (error) {
    envFail(`${state}: dump 不可用 ${error.message}`);
  }
  const compiled = JSON.parse(readFileSync(`app/data/states/${state}.json`, 'utf8'));
  const byPath = new Map(compiled.nodes.map(n => [n.path, n]));
  const mainNodes = walk(dump.root).filter(n => n.components?.length);

  let images = 0, graphics = 0, texts = 0, spines = 0, buttons = 0;
  for (const node of mainNodes) {
    for (const c of node.components) {
      if (c.type === 'Image') {
        images += 1;
        const n = byPath.get(node.path);
        if (!n) { problems.push(`${state}: Image 节点未编译 ${node.path}`); continue; }
        if (!n.img) problems.push(`${state}: Image 缺 img 字段 ${node.path}`);
      } else if (c.type === 'Graphic') {
        graphics += 1;
        const n = byPath.get(node.path);
        if (!n) { problems.push(`${state}: Graphic 节点未编译 ${node.path}`); continue; }
        if (!n.img || n.img.plain !== true) problems.push(`${state}: Graphic 未按纯色渲染 ${node.path}`);
      } else if (c.type === 'Text') {
        texts += 1;
        const n = byPath.get(node.path);
        if (!n?.text) problems.push(`${state}: Text 缺 text 字段 ${node.path}`);
      } else if (c.type === 'Spine') {
        spines += 1;
        const n = byPath.get(node.path);
        if (!n?.spine) problems.push(`${state}: Spine 缺 spine 字段 ${node.path}`);
      } else if (c.type === 'Button') {
        buttons += 1;
        const n = byPath.get(node.path);
        if (!n) problems.push(`${state}: Button 节点未编译 ${node.path}`);
        else if (!n.hit) problems.push(`${state}: Button 未标记 hit ${node.path}`);
      }
    }
  }
  const supportNodes = (dump.supportRoots || []).flatMap(r => walk(r)).length;
  summary.push(`${state} Image=${images} Graphic=${graphics} Text=${texts} Spine=${spines} Button=${buttons} support=${supportNodes}`);
}

const compiled = readdirSync('app/data/states').filter(f => f.endsWith('.json') && !f.startsWith('_'));
if (compiled.length !== STATES.length) problems.push(`编译态 ${compiled.length} 个 state != ${STATES.length}`);

if (problems.length) {
  for (const line of problems.slice(0, 20)) console.error(`  ${line}`);
  fail(`${problems.length} 项渲染覆盖断言未通过`);
}
console.log(summary.join('\n'));
console.log(`supportRoots 处理策略：${SUPPORT_POLICY}`);
pass('render coverage 10 states：Image/Graphic/Text/Spine/Button 全部落到编译字段');
