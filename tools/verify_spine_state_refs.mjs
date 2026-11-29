import { readFileSync, readdirSync } from 'node:fs';
import { fail, pass, envFail } from './lib/gate.mjs';

const expected = new Map([
  ['bookletCover', new Set(['8451025478121060839', '-348631082036145761'])],
  ['bookletPage', new Set(['8451025478121060839', '-348631082036145761'])],
  ['talk', new Set(['8451025478121060839', '-348631082036145761'])],
]);
for (const [state, wanted] of expected) {
  let data;
  try { data = JSON.parse(readFileSync(`app/data/states/${state}.json`, 'utf8')); }
  catch (error) { envFail(`${state}: compiled state unavailable: ${error.message}`); }
  const found = new Set(data.nodes.filter(node => node.spine).map(node => String(node.spine.skeletonDataPathId)));
  for (const pathId of wanted) {
    if (!found.has(pathId)) fail(`${state}: missing Spine reference ${pathId}`);
  }
}
let dump;
try { dump = JSON.parse(readFileSync('dump/bookletPage.json', 'utf8')); }
catch (error) { envFail(`dump/bookletPage.json unavailable: ${error.message}`); }
const walk = node => [node, ...(node.children || []).flatMap(walk)];
const spineComponents = [dump.root, ...(dump.supportRoots || [])].filter(Boolean).flatMap(walk)
  .flatMap(node => node.components || []).filter(component => component.type === 'Spine');
for (const component of spineComponents) {
  const pathId = String(component.skeletonDataPathId);
  if (!/^-?\d+$/.test(pathId)) fail(`Spine PathID is not decimal string: ${pathId}`);
  const source = component.source || {};
  if (source.layoutScaleMode !== 3) fail(`Spine layoutScaleMode ${source.layoutScaleMode} != source value 3`);
  if (!Array.isArray(source.referenceSize) || !(source.referenceScale > 0)) fail(`Spine reference layout missing for ${pathId}`);
}
for (const pointer of ['8451025478121060839', '-348631082036145761']) {
  if (!spineComponents.some(component => String(component.skeletonDataPathId) === pointer)) {
    fail(`dump/bookletPage.json: missing Spine pointer ${pointer}`);
  }
}
// 数据边界：talk 的 MimiDeco/Fill/Spine 引用 skeleton 2396551397568449043，
// 该 skeleton 的 .skel/atlas 不在真源 spine 目录（只有 ui_tarobook_page/pager 两套），
// 因此没有可解码的网格数据。登记为已知缺口，数据补齐后这里会失败并提示移除白名单。
const KNOWN_MISSING_SKELETONS = new Set(['2396551397568449043']);
{
  const spineData = JSON.parse(readFileSync('app/data/spine.json', 'utf8'));
  const referenced = new Set();
  for (const file of readdirSync('app/data/states').filter(f => f.endsWith('.json') && !f.startsWith('_'))) {
    const data = JSON.parse(readFileSync(`app/data/states/${file}`, 'utf8'));
    for (const node of data.nodes.filter(n => n.spine)) referenced.add(String(node.spine.skeletonDataPathId));
  }
  const missing = [...referenced].filter(id => !spineData.skeletons[id]);
  for (const id of missing) {
    if (!KNOWN_MISSING_SKELETONS.has(id)) fail(`unknown missing Spine skeleton ${id}`);
  }
  for (const id of KNOWN_MISSING_SKELETONS) {
    if (!missing.includes(id)) fail(`Spine skeleton ${id} 已可解码，请从已知缺口白名单移除`);
  }
}
pass('Spine state references and source layout metadata verified（已知缺口 1 个 skeleton）');
