// 文本渲染 (T4.5)：字段来自 dump 的 Text 组件。
const V = { upper: 'flex-start', middle: 'center', lower: 'flex-end' };
const H = { left: 'flex-start', center: 'center', right: 'flex-end' };

export function applyText(el, node) {
  const t = node.text;
  if (!t) return;
  // 父链 inactive 时 render.js 已把节点设为 display:none；这里若继续写 display:flex
  // 会把整枝重新点亮（BottomBar/BtnPanel 等 inactive 分支的文案就是这样漏出来的）。
  if (!node.active) { el.textContent = ''; return; }

  // fontSize=0 的 Text 在 Unity 里不产生任何字形（DecoText 用它做「有节点无显示」），
  // 旧实现 `t.size || 20` 把 0 变成 20px，于是 "Previous Section"/"Next Section"/"Flip Page"
  // 这些英文 DecoText 全被画出来盖住中文按钮名。0 就是不可见，别兜底。
  const size = Number.isFinite(t.size) ? t.size : 20;
  if (!(size > 0)) {
    // Unity 里 fontSize=0 的 Text 仍有 RectTransform 尺寸，只是不生成任何字形。
    // 这里保留 rect（几何门禁要拿它跟 dump 的 aabb 比），只让字形不可见。
    el.textContent = '';
    el.style.color = 'transparent';
    el.dataset.textHidden = 'size0';
    return;
  }

  el.textContent = t.raw || '';
  el.style.display = 'flex';
  el.style.color = t.color || '#ffffff';
  el.style.fontFamily = `"${t.font || 'RPG_CN'}", sans-serif`;
  el.style.fontSize = `${size}px`;
  el.style.lineHeight = String(t.lineSpacing || 1);
  if (t.charSpacing) el.style.letterSpacing = `${t.charSpacing}px`;
  // Unity Text 默认 horizontalOverflow=Overflow：不按 rect 宽度折行，
  // 文本可以溢出 rect（"点击书页继续" 6 字 120px 被塞进 103px 的 rect 里，
  // pre-wrap 会折成多行，实机永远是一行）。
  el.style.whiteSpace = 'pre';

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
