// 材质 / 组件源验证 (T2.3 / T6.x)
// 判据：真源目录存在（缺失才算环境未就绪）；10 个 P0 状态用到的组件脚本 JSON 齐全；
// 目录下每个 .json 都能被 JSON.parse（转换产物不应有半截文件）。
import { readFileSync, existsSync, readdirSync } from 'node:fs';
import { fail, pass, envFail } from './lib/gate.mjs';

// 手册 2.0：唯一真源 /Users/ntars/Temp/amphoreus-src，转换产物在 raw/exports/convert-all 下
const SUBSET = process.env.SUBSET_DIR || '/Users/ntars/Temp/amphoreus-src';
const MATERIALS_DIR = `${SUBSET}/raw/exports/convert-all/assets/asbres/ui/tarotbook`;

if (!existsSync(MATERIALS_DIR)) envFail(`素材目录不存在 ${MATERIALS_DIR}`);

const all = readdirSync(MATERIALS_DIR);
const files = all.filter(f => f.endsWith('.json'));
if (files.length === 0) fail(`${MATERIALS_DIR} 下没有 JSON`);

// 这五个组件是 tarotbook 界面实际依赖的脚本定义，缺一个就说明转换产物不完整
const REQUIRED = ['SmoothMask.json', 'RectMask2D.json', 'Mask.json', 'AnimatorButton.json', 'BookletFlippableView.json'];
const missing = REQUIRED.filter(name => !files.includes(name));
if (missing.length) fail(`缺少组件 JSON：${missing.join(', ')}`);

let broken = 0;
for (const name of files) {
  try {
    JSON.parse(readFileSync(`${MATERIALS_DIR}/${name}`, 'utf8'));
  } catch {
    broken += 1;
  }
}
if (broken) fail(`${broken} 个 JSON 无法解析`);

const fbx = all.filter(f => f.endsWith('.fbx')).length;
pass(`materials ${files.length} 个组件 JSON（必需 5/5）+ ${fbx} 个 fbx，全部可解析`);
