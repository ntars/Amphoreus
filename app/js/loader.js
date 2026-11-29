// 状态数据加载器 (T4.7) - loadState
import { STAGE_W, STAGE_H } from './stage.js';

const STATES_DIR = './data/states/';
const ASSETS_JSON = './data/assets.json';

export async function loadState(stateName) {
  const res = await fetch(`${STATES_DIR}${stateName}.json`);
  if (!res.ok) throw new Error(`State ${stateName} not found`);
  return res.json();
}

export async function loadSprites() {
  try {
    const res = await fetch(ASSETS_JSON, { cache: 'no-cache' });
    if (!res.ok) return {};
    const data = await res.json();
    // assets.json 的 sprites 以 sprite 名为键，file 为 app/assets 下的相对路径
    const map = {};
    for (const [name, entry] of Object.entries(data.sprites || {})) {
      if (entry && entry.file) map[name] = `./assets/${entry.file}`;
    }
    // SmoothMask(Texture) 的 sprite 以 pathId 序列化，反查成资产键给 mask.js 用
    map.srcByPathId = {};
    for (const [pathId, name] of Object.entries(data.spritePathIds || {})) {
      if (map[name]) map.srcByPathId[pathId] = name;
    }
    return map;
  } catch {
    return {};
  }
}

export function getURLState() {
  const params = new URLSearchParams(window.location.search);
  return params.get('state');
}
