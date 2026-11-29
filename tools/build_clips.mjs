// T5.1 动画编译：把 Unity 的 .anim（YAML AnimationClip）编译成运行时 JSON。
// Unity 的 FloatCurve 条目顺序是 curve(关键帧) -> attribute -> path -> classID，
// 因此必须按条目切块，不能按 attribute 行切段（会整体错一格）。
import { existsSync, readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = process.cwd();
const EXTRACT = (() => {
  // 解包随时可能被删；删了就退回最小子集里的 raw/ 镜像（相对路径与原解包一致）。
  if (process.env.EXTRACT_DIR) return process.env.EXTRACT_DIR;
  const raw = '/Users/ntars/Temp/hsr-ui-extract';
  if (existsSync(raw)) return raw;
  return '/Users/ntars/Temp/amphoreus-src/raw';
})();
// 塔罗书动画分散在两个 block 里：tarot-source 有 Panel/Booklet 转场，
// block-346e… 有按钮态与 Hint/Waiting 循环。只读其中一个会漏掉 12 个 clip。
const ANIM_DIRS = [
  `${EXTRACT_DIR}/source-dump/tarot-source/assets/asbres/ui/animation/tarotbook`,
  `${EXTRACT_DIR}/source-dump/block-346e1042a7f55e1526f23bb56a4e20a7/assets/asbres/ui/animation/tarotbook`,
];
const OUT_DIR = join(ROOT, 'app', 'data', 'anim', 'clips');

const ENTRY = /^  - curve:$/m;
const NUM = /^\s+(-?[\d.]+(?:e[-+]?\d+)?)$/;

function parseClip(file) {
  const txt = readFileSync(file, 'utf-8');
  const name = (txt.match(/^\s*m_Name:\s*(.+)$/m) || [, ''])[1].trim();
  const sampleRate = Number((txt.match(/^\s*m_SampleRate:\s*([\d.]+)$/m) || [, '60'])[1]);
  const stopTime = Number((txt.match(/^\s*m_StopTime:\s*([\d.]+)$/m) || [, '0'])[1]);
  const loopTime = /^\s*m_LoopTime:\s*1$/m.test(txt);

  // 只切 m_FloatCurves 段，避免把 m_PositionCurves 等其它段混进来
  const start = txt.indexOf('m_FloatCurves:');
  if (start < 0) return { name, curves: [], sampleRate, stopTime, loopTime };
  let body = txt.slice(start + 'm_FloatCurves:'.length);
  const tail = body.search(/^\s{2}m_[A-Za-z]+:/m); // 下一个同级字段
  if (tail > 0) body = body.slice(0, tail);

  const offsets = [];
  const re = /^  - curve:$/gm;
  let m;
  while ((m = re.exec(body)) !== null) offsets.push(m.index);
  offsets.push(body.length);

  const curves = [];
  for (let i = 0; i < offsets.length - 1; i++) {
    const block = body.slice(offsets[i], offsets[i + 1]);
    const attribute = (block.match(/^ {4}attribute:[ \t]*(.+)$/m) || [, ''])[1].trim();
    const path = ((block.match(/^ {4}path:[ \t]*(.*)$/m) || [, ''])[1] || '').trim();
    const classId = Number((block.match(/^ {4}classID:[ \t]*(\d+)$/m) || [, '0'])[1]);
    if (!attribute) continue;

    const times = [...block.matchAll(/^\s+time:\s*(-?[\d.e+-]+)$/gm)].map(x => Number(x[1]));
    const values = [...block.matchAll(/^\s+value:\s*(-?[\d.e+-]+)$/gm)].map(x => Number(x[1]));
    const n = Math.min(times.length, values.length);
    if (!n) continue;

    const keyframes = [];
    for (let k = 0; k < n; k++) keyframes.push({ t: times[k], v: values[k] });

    const attrName = /^(\d+)$/.test(attribute) ? `attr:${attribute}` : attribute;
    curves.push({ attribute: attrName, path, classId, keyframes });
  }

  // m_StopTime 可能是 Playable/State 上的旧值（有的 clip 只有 1s，
  // 但曲线实际延伸到 13s）。以「曲线最长关键帧」为准，避免时间归一化后
  // 所有关键帧被压到 offset 1 而取错末值。
  const lastT = curves.reduce((mx, c) => Math.max(mx, c.keyframes.at(-1)?.t ?? 0), 0);
  const duration = Math.max(stopTime, lastT);

  return { name, curves, sampleRate, stopTime, duration, loopTime };
}

function main() {
  const dirs = ANIM_DIRS.filter(d => existsSync(d));
  if (!dirs.length) {
    console.error(`ENV: animation directories missing: ${ANIM_DIRS.join(', ')}`);
    process.exit(2);
  }
  // 同名文件以先出现的目录为准；并集去重后排序，保证输出稳定。
  const fileMap = new Map();
  for (const d of dirs) for (const f of readdirSync(d)) if (f.endsWith('.anim')) {
    if (!fileMap.has(f)) fileMap.set(f, d);
  }
  const files = [...fileMap.keys()].sort();

  mkdirSync(OUT_DIR, { recursive: true });
  const summary = [];
  let ok = 0, skipped = 0;

  for (const file of files) {
    let clip;
    try {
      clip = parseClip(join(fileMap.get(file), file));
    } catch (e) {
      console.error(`SKIP ${file}: ${e.message}`);
      skipped++;
      continue;
    }
    if (!clip.curves.length) {
      console.log(`SKIP ${file}: no float curves`);
      skipped++;
      continue;
    }
    const out = {
      name: clip.name || file.replace(/\.anim$/, ''),
      source: file,
      duration: Number(clip.duration.toFixed(6)),
      sampleRate: clip.sampleRate,
      loop: clip.loopTime,
      curves: clip.curves,
    };
    writeFileSync(join(OUT_DIR, `${out.name}.json`), JSON.stringify(out, null, 1), 'utf-8');
    const kf = clip.curves.reduce((s, c) => s + c.keyframes.length, 0);
    summary.push({ name: out.name, curves: clip.curves.length, keyframes: kf, duration: out.duration, loop: out.loop });
    ok++;
  }

  const totalCurves = summary.reduce((s, x) => s + x.curves, 0);
  const totalKf = summary.reduce((s, x) => s + x.keyframes, 0);
  const index = { clips: summary.length, curves: totalCurves, keyframes: totalKf, entries: summary };
  // clips/_index.json 是运行时会用到的（按名取 clip 的目录），
  // 上一级 _index.json 是工具/报告读的汇总；两处必须同源，否则报告读到旧数。
  writeFileSync(join(OUT_DIR, '_index.json'), JSON.stringify(index, null, 1), 'utf-8');
  writeFileSync(join(OUT_DIR, '..', '_index.json'), JSON.stringify(index, null, 1), 'utf-8');

  console.log(`clips=${ok} skipped=${skipped} curves=${totalCurves} keyframes=${totalKf}`);
}
main();
