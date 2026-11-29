// 全量门禁 (14.3 / 17.16)：几何 → 冒烟 → 动画/遮罩/素材 → 状态与交互 → 文档与规范
// 每个子门禁的 exit 码原样上抛；子门禁失败时打印其 stderr，禁止 catch { exit(0) }。
import { spawnSync } from 'node:child_process';

const STEPS = [
  { name: 'geometry', args: ['tools/verify_geometry.mjs', '--all', '--strict'] },
  { name: 'smoke', args: ['tools/smoke.mjs', '--state', 'catalog', '--allow-missing'] },
  { name: 'anim', args: ['tools/check_anim.mjs'] },
  { name: 'masks', args: ['tools/verify_masks.mjs'] },
  { name: 'assets', args: ['tools/verify_assets.mjs'] },
  { name: 'coverage', args: ['tools/verify_render_coverage.mjs'] },
  { name: 'visibility', args: ['tools/verify_visibility.mjs'] },
  { name: 'spine-refs', args: ['tools/verify_spine_state_refs.mjs'] },
  { name: 'states', args: ['tools/verify_states.mjs'] },
  { name: 'pwa', args: ['tools/verify_pwa.mjs'] },
  { name: 'docs', args: ['tools/verify_docs.mjs'] },
  { name: 'materials', args: ['tools/verify_materials.mjs'] },
  { name: 'subset', args: ['tools/verify_subset.mjs'] }
];

let failed = 0;
let ran = 0;
for (const step of STEPS) {
  console.log(`\n=== ${step.name} ===`);
  const r = spawnSync(process.execPath, step.args, { stdio: 'inherit' });
  ran += 1;
  if (r.status !== 0) {
    failed += 1;
    console.error(`  ✗ ${step.name} 退出码 ${r.status === null ? `信号 ${r.signal}` : r.status}`);
  }
}

console.log(`\n=== Summary ===`);
console.log(`PASS: ${ran - failed}/${ran} checks passed`);
if (failed) {
  console.error('SOME GATES FAILED — see above for details');
  process.exit(1);
}
console.log('ALL GATES PASSED');
