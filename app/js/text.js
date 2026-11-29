// 文本渲染 (T4.5)：字段来自 dump 的 Text 组件。
const V = { upper: 'flex-start', middle: 'center', lower: 'flex-end' };
const H = { left: 'flex-start', center: 'center', right: 'flex-end' };

export function applyText(el, node) {
  const t = node.text;
  if (!t) return;

  el.textContent = t.raw || '';
  el.style.display = 'flex';
  el.style.color = t.color || '#ffffff';
  el.style.fontFamily = `"${t.font || 'RPG_CN'}", sans-serif`;
  el.style.fontSize = `${t.size || 20}px`;
  el.style.lineHeight = String(t.lineSpacing || 1);
  if (t.charSpacing) el.style.letterSpacing = `${t.charSpacing}px`;
  el.style.whiteSpace = 'pre-wrap';

  // Unity TextAnchor: lowerCenter / middleRight / upperLeft ...
  const m = /^(upper|middle|lower)(Left|Center|Right)$/.exec(t.align || '');
  if (m) {
    el.style.alignItems = V[m[1]] || 'center';
    el.style.justifyContent = H[m[2].toLowerCase()] || 'center';
    el.style.textAlign = m[2].toLowerCase();
  }
  el.style.overflow = 'visible';

  // 逐字 quad（若 dump 提供）优先于纯文本排版
  if (t.quads && t.quads.length) {
    el.textContent = '';
    for (const q of t.quads) {
      const span = document.createElement('span');
      span.style.position = 'absolute';
      span.style.left = `${q.x}px`;
      span.style.top = `${q.y}px`;
      span.style.width = `${q.w}px`;
      span.style.height = `${q.h}px`;
      span.textContent = q.c || '';
      el.appendChild(span);
    }
  }
}
