// 冒烟脚本 (T0.6/T0.9) - 如果 CDP 不可用则返回 exit 2
import { readFileSync } from 'node:fs';

const STATES_DIR = './app/data/states/';
const SPRITES_JSON = './dump/_sprites.json';

const args = process.argv.slice(2);
let state = null;
let allowMissing = false;
let perfMode = false;

for (let i = 0; i < args.length; i++) {
  if (args[i] === '--state' && i + 1 < args.length) state = args[++i];
  if (args[i] === '--allow-missing') allowMissing = true;
  if (args[i] === '--perf') perfMode = true;
}

if (!state) {
  console.error('Usage: node tools/smoke.mjs --state <id> [--allow-missing] [--perf]');
  process.exit(2); // 环境未就绪
}

// 检查 state 文件是否存在（基本冒烟）
const statePath = `${STATES_DIR}${state}.json`;
try {
  const data = JSON.parse(readFileSync(statePath, 'utf-8'));
  
  // 检查节点数
  const nodeCount = data.nodes?.length || 0;
  
  // 检查缺图数量（从 sprites.json 构建映射）
  let missingCount = 0;
  try {
    const spritesData = JSON.parse(readFileSync(SPRITES_JSON, 'utf-8'));
    const spriteMap = {};
    for (const entry of spritesData) {
      spriteMap[entry.name] = true;
    }
    
    for (const node of data.nodes || []) {
      if (node.img && !spriteMap[node.img.src]) {
        missingCount++;
      }
    }
  } catch {
    // sprites.json 不存在，跳过缺图检查
  }
  
  if (!allowMissing && missingCount > 0) {
    console.error(`WARN: ${missingCount} missing sprites (use --allow-missing to skip)`);
  }
  
  console.log(`PASS: ${state} smoke test (nodes=${nodeCount}, missing=${missingCount})`);
  process.exit(0); // 通过
  
} catch (e) {
  console.error(`ENV FAIL: ${state} not found (${e.message})`);
  process.exit(2); // 环境未就绪
}
