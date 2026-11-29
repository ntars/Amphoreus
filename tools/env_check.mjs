import { execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { envFail, pass } from './lib/gate.mjs';
import { findChrome } from './lib/cdp.mjs';

const version = process.versions.node.split('.').map(Number);
if (version[0] < 22) envFail(`Node ${process.version} < 22`);
let python = 'unknown';
try { python = execFileSync('python3', ['-V'], { encoding: 'utf8' }).trim(); }
catch (error) { envFail(`python3 不可用：${error.message}`); }
let chrome = 'unknown';
try { chrome = findChrome(); }
catch (error) { envFail(error.message); }
// 素材真值源二选一：原始解包（临时）或已分离的最小素材集（长期）。
// 原解包会被删除，所以只要子集在，环境就算就绪；两者都没有才拦。
const SUBSET = process.env.SUBSET_DIR || '/Users/ntars/Temp/amphoreus-src';
const RAW_COPY = `${process.env.HOME}/Downloads/hsr-ui-extract`;
if (!existsSync(SUBSET) && !existsSync(RAW_COPY)) {
  envFail(`素材源缺失：${SUBSET} 与 ${RAW_COPY} 都不存在`);
}
const source = existsSync(SUBSET) ? `subset=${SUBSET}` : `raw=${RAW_COPY}`;
pass(`node=${process.version} python=${python} chrome=${chrome} ${source}`);
