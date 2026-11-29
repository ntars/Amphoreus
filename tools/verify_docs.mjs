import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { fail, pass } from './lib/gate.mjs';

// 手册 23.5：手册原件在 /Users/ntars/Temp/开发手册/，可用 MANUAL_PATH 覆盖
const manualPath = process.env.MANUAL_PATH || '/Users/ntars/Temp/开发手册/Amphoreus-开发手册.md';
if (!existsSync(manualPath)) fail(`手册不可用: ${manualPath}`);
if (!existsSync('docs/MANUAL.md')) fail('docs/MANUAL.md 缺失（23.5）');
const manual = readFileSync(manualPath, 'utf8');
const tasks = JSON.parse(readFileSync('tasks.json', 'utf8')).tasks;
// 手册 2956 行版把「WBS 任务表」从 §16 移走了：§16 现在是交付清单，
// 逐卡任务表在 §4「全周期任务卡」（ID 形如 T-M5-04，40 张卡）。
// tasks.json 是流水线执行单元（T0.1 风格，M0–M10 共 78 条），两套编号不同代际，
// 因此这里校验「两边各自自洽 + 阶段范围不越界」，不再做 1:1 ID 对应。
const wbsSection = manual.slice(manual.indexOf('## 16. WBS 任务表'), manual.indexOf('## 17.'));
const hasWbsTable = wbsSection.includes('| T');
const cardSection = manual.slice(
  manual.indexOf('## 4. 全周期任务卡'),
  manual.indexOf('## 5.'));
if (!manual.includes('## 4. 全周期任务卡')) fail('手册缺少 §4 全周期任务卡');
const cardIds = [...new Set([...cardSection.matchAll(/\|\s*(T-M\d+-\d+)\s*\|/g)].map(m => m[1]))];
if (cardIds.length < 40) fail(`§4 任务卡数 ${cardIds.length} < 40`);
const taskIds = new Set(tasks.map(t => t.id));
if (taskIds.size !== tasks.length) fail('tasks.json 存在重复 id');
for (const task of tasks) {
  if (!task.id || !task.phase || !task.title || !task.accept) fail(`tasks.json 任务字段不全: ${task.id || '(no id)'}`);
  if (!/^M\d+$/.test(String(task.phase))) fail(`${task.id}: phase 非法 ${task.phase}`);
}
const phases = [...new Set(tasks.map(t => t.phase))];
const autoCount = tasks.filter(x => x.auto !== false).length;
const manualCount = tasks.filter(x => x.auto === false).length;
for (const task of tasks) {
  for (const file of task.files || []) {
    if (task.auto === false || /^T1\./.test(task.id)) continue;
    if (!existsSync(file)) fail(`${task.id}: 文件不存在 ${file}`);
  }
}
const appendixCount = Number((manual.match(/附录 C 共\s*(\d+)\s*个 clip/) || [])[1]);
if (appendixCount && appendixCount !== 47) fail(`附录 C 计数 ${appendixCount} != 47`);
// The manual mentions Playwright only in deprecation context; runtime and
// tools must not depend on it. Check our own code instead.
const banned = ['app', 'tools'].flatMap(dir =>
  readdirSync(dir).filter(name => name.endsWith('.mjs') || name.endsWith('.js'))
    .map(name => `${dir}/${name}`));
for (const file of banned) {
  if (/from\s+['"]playwright/.test(readFileSync(file, 'utf8'))) fail(`${file}: playwright import`);
}
pass(`docs verified: §4 ${cardIds.length} 张任务卡 / tasks.json ${tasks.length} 条（M 阶段 ${phases.join('/')}，auto ${autoCount} + 人工 ${manualCount}）`);
