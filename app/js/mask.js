// 遮罩 (T4.x)：扁平 DOM 下按 dump 的 Mask 组件逐节点计算裁剪。
// 字段来源 build_layout：mask('rect'|'rect-round'|'sprite') / maskType / reverseMask / maskRadius / maskSprite。
//   rect / rect-round ：裁剪到遮罩矩形（reverseMask 时抠掉该矩形）
//   sprite             ：SmoothMask(Texture)，用 sprite alpha 做 mask-image
export const maskReport = { clipped: 0, reversed: 0, texture: 0, unsupported: [] };

function ancestorsOf(node, byId) {
  const out = [];
  let p = node.parent, guard = 0;
  while (p && guard++ < 64) {
    const a = byId.get(p);
    if (!a) break;
    out.push(a);
    p = a.parent;
  }
  return out;
}

const rectOf = n => ({ l: n.box.l, t: n.box.t, r: n.box.l + n.box.w, b: n.box.t + n.box.h });
const intersect = (a, b) => ({
  l: Math.max(a.l, b.l), t: Math.max(a.t, b.t),
  r: Math.min(a.r, b.r), b: Math.min(a.b, b.b),
});

export function applyMasks(state, els) {
  const byId = new Map();
  for (const n of state.nodes) byId.set(n.id, n);
  const elById = new Map();
  for (const el of els) elById.set(el.dataset.id, el);

  for (const n of state.nodes) {
    if (!n.parent) continue;
    const masks = ancestorsOf(n, byId).filter(a => a.mask);
    if (!masks.length) continue;
    const el = elById.get(n.id);
    if (!el) continue;

    const self = rectOf(n);
    let bounds = self;
    const holes = [];
    for (const m of masks) {
      if (m.mask === 'sprite') continue;      // 纹理遮罩在 applyTextureMasks 单独处理
      const mr = rectOf(m);
      // RevertMask（HSR 自定义组件，dump 里 maskShow=true / radius=0）：
      // 语义是「屏幕圆角区反相」。扁平 DOM 下用 evenodd 挖洞会把整片背景掏空，
      // bookletPage 全屏黑底就是这条造成的（BgRoot 1922x1081 被挖掉中心
      // 1651x929，只剩一圈边框）。实机背景是通铺星空，屏幕内也看得见。
      // 因此反相矩形不参与裁剪：只让正向 Mask 继续作用。
      if (m.reverseMask) continue;
      bounds = intersect(bounds, mr);
    }

    const w = bounds.r - bounds.l, h = bounds.b - bounds.t;
    if (w <= 0 || h <= 0) { el.style.visibility = 'hidden'; continue; }

    // 注意坐标空间：x0/y0/x1/y1 都是「相对节点自身盒」的局部值，
    // 而 inset 的右/下边距必须用自身宽高减，不能用绝对坐标 self.r/self.b。
    const x0 = bounds.l - self.l, y0 = bounds.t - self.t;
    const x1 = x0 + w, y1 = y0 + h;

    // holes 目前恒为空（反相遮罩已跳过），保留分支以便后续遇到真实挖洞需求时复用。
    if (holes.length) {
      // path(evenodd) 才能在一个裁剪里挖洞：外框 + 每个反相矩形
      let d = `M${x0} ${y0} H${x1} V${y1} H${x0} Z`;
      for (const hr of holes) {
        const hx0 = hr.l - self.l, hy0 = hr.t - self.t;
        const hx1 = hr.r - self.l, hy1 = hr.b - self.t;
        d += ` M${hx0} ${hy0} H${hx1} V${hy1} H${hx0} Z`;
      }
      el.style.clipPath = `path(evenodd, "${d}")`;
      maskReport.reversed++;
    } else if (w < self.r - self.l || h < self.b - self.t) {
      el.style.clipPath = `inset(${y0}px ${n.box.w - x1}px ${n.box.h - y1}px ${x0}px)`;
      maskReport.clipped++;
    }
  }
  return maskReport;
}

// SmoothMask(Texture)：sprite 的 alpha 才是遮罩形状，按遮罩树的每个后代挂 mask-image。
export function applyTextureMasks(state, els, assets) {
  const byId = new Map();
  for (const n of state.nodes) byId.set(n.id, n);
  const elById = new Map();
  for (const el of els) elById.set(el.dataset.id, el);

  for (const m of state.nodes) {
    if (m.mask !== 'sprite') continue;
    // sprite 名不一定等于资产键：优先用 pathId 反查，再退回名字
    const pathId = String(m.smoothMask?.source?.spritePathId || '');
    const src = assets.srcByPathId?.[pathId] || assets[m.maskSprite || ''] || null;
    const url = src ? (assets[src] || src) : null;
    if (!url) { maskReport.unsupported.push(`${m.path}: sprite ${m.maskSprite || pathId || '(none)'} 未解析`); continue; }
    const subs = state.nodes.filter(n => n.parent && ancestorsOf(n, byId).some(a => a.id === m.id));
    for (const n of subs) {
      const el = elById.get(n.id);
      if (!el) continue;
      // 遮罩坐标系是「遮罩节点自己的盒子」，不是子元素的盒子。
      // 用 mask-size:100% 100% 会把 alpha 图拉伸进每个子元素（RedPattern 206x83 被拉成
      // 按钮形状后仍然铺满全宽），必须按绝对坐标定位、按遮罩盒尺寸缩放。
      const mr = m.abs || m.box;
      const nr = n.abs || n.box;
      el.style.maskImage = `url("${url}")`;
      el.style.webkitMaskImage = `url("${url}")`;
      el.style.maskSize = `${mr.w}px ${mr.h}px`;
      el.style.webkitMaskSize = `${mr.w}px ${mr.h}px`;
      el.style.maskPosition = `${mr.l - nr.l}px ${mr.t - nr.t}px`;
      el.style.webkitMaskPosition = `${mr.l - nr.l}px ${mr.t - nr.t}px`;
      el.style.maskRepeat = 'no-repeat';
      el.style.webkitMaskRepeat = 'no-repeat';
      // 遮罩图是「形状 alpha」，不是亮度图；用 luminance 会把纸张/光效按明度削掉
      el.style.maskMode = 'alpha';
      el.style.webkitMaskMode = 'alpha';
      maskReport.texture++;
    }
  }
}
