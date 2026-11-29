// 主入口 (T4.8 / T7.1)：渲染 + 交互路由
import { createStage } from './stage.js';
import { renderState } from './render.js';
import { loadState, loadSprites, getURLState } from './loader.js';
import { mountAnimations } from './anim.js';
import { bindInteraction } from './router.js';
import { mountButtonStates } from './input.js';
import { mountSpine } from './spine_render.js';

const stageEl = document.getElementById('stage');
const bootEl = document.getElementById('boot');
const params = new URLSearchParams(location.search);
const animOff = params.get('anim') === 'off';
let stageApi = null;

async function show(stateName) {
  bootEl.hidden = false;
  bootEl.textContent = `加载 ${stateName}…`;
  try {
    const [stateData, assets] = await Promise.all([loadState(stateName), loadSprites()]);
    if (!stageApi) stageApi = createStage(stageEl, stateData.canvas);
    else stageApi.layout();
    const els = renderState(stageEl, stateData, assets);
    if (!animOff) await mountAnimations(els, stateName);
    // Spine 层：skeletonDataPathId 来自 dump 的 SkeletonGraphic 组件
    const t = Number(params.get('t'));
    await mountSpine(stageEl, stateData, Number.isFinite(t) && params.has('t') ? { freezeAt: t / 1000 } : {});
    mountButtonStates(stageEl, stateData.nodes);
    // 就绪标记必须晚于事件接线：门禁一看到 state 就会点，先置标记会点到没有监听器的元素
    bindInteraction(stageEl, stateName, show);
    document.body.dataset.state = stateName;
    stageEl.dataset.state = stateName;
    bootEl.hidden = true;
    window.__STATE_READY__ = stateName;
  } catch (e) {
    bootEl.textContent = `错误: ${e.message}`;
    console.error(e);
    throw e;
  }
}

const start = getURLState();
if (!start) {
  bootEl.hidden = false;
  bootEl.textContent = '请指定 ?state=<id>';
} else {
  show(start).catch(() => {});
}

window.addEventListener('popstate', () => {
  const next = getURLState();
  if (next) show(next).catch(() => {});
});
