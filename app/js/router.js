// 交互路由 (T7.1–T7.4)：只做手册 13.1 迁移表里声明过的事件，不猜点击语义。
import { eventForNode, navigate } from './fsm.js';

let keyHandler = null;

export function bindInteraction(stageEl, stateName, rerender) {
  if (keyHandler) {
    window.removeEventListener('keydown', keyHandler);
    keyHandler = null;
  }
  for (const el of stageEl.querySelectorAll('[data-hit="1"]')) {
    el.addEventListener('click', (ev) => {
      ev.preventDefault();
      ev.stopPropagation();
      const event = eventForNode(el, stateName);
      if (!event) return;
      const to = navigate(stateName, event);
      if (to !== stateName) rerender(to);
    });
  }
  keyHandler = (ev) => {
    if (ev.key !== 'Escape') return;
    const to = navigate(stateName, 'esc');
    if (to !== stateName) rerender(to);
  };
  window.addEventListener('keydown', keyHandler);
}
