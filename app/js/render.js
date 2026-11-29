// 状态渲染器 (T4.6) - renderState
import { applyImage } from './image.js';
import { applyText } from './text.js';
import { applyMasks, applyTextureMasks, maskReport } from './mask.js';

// 编译产物 box 已是 dump 的 stage.aabb（含 localScale 与旋转后的外接盒，见 tools/build_layout.mjs）。
// 因此：旋转为 0 时直接按 box 摆放，不再二次 scale（否则缩放节点被放大两次，几何门禁必炸）；
// 旋转非 0 时由 AABB 反解未旋转边长，再绕 pivot 旋转并平移回 AABB 左上角（手册 9.2）。
// source: dump/<state>.json#stage.aabb + rt.pivot / rt.localEuler
function layoutOf(n) {
  const rot = Number(n.rot) || 0;
  const pivot = n.pivot || [0.5, 0.5];
  if (Math.abs(rot) < 0.0001) {
    return { left: n.box.l, top: n.box.t, w: n.box.w, h: n.box.h, rot: 0, origin: null };
  }
  const rad = rot * Math.PI / 180;
  const c = Math.abs(Math.cos(rad));
  const s = Math.abs(Math.sin(rad));
  // 45° 时 AABB 反解矩阵奇异（det=0），改用长宽比 + 缩放比唯一求解：
  // AABBw = a*c + b*s，其中 a=W*sx、b=H*sy，a/b=(localW*sx)/(localH*sy)
  const local = n.source && n.source.local;
  const sc = n.scale || [1, 1];
  let w = n.box.w;
  let h = n.box.h;
  if (local && local.w > 0 && local.h > 0) {
    const ratio = (local.w * sc[0]) / (local.h * sc[1]);
    const denom = ratio * c + s;
    if (Math.abs(denom) > 1e-6) {
      w = ratio * (n.box.w / denom);
      h = n.box.w / denom;
      // 用另一个方向校验，偏差大说明数据不是纯 2D 旋转，退回行列式解
      if (Math.abs(w * s + h * c - n.box.h) > 0.5) {
        const det = c * c - s * s;
        if (Math.abs(det) > 1e-3) {
          w = (n.box.w * c - n.box.h * s) / det;
          h = (n.box.h * c - n.box.w * s) / det;
        }
      }
    }
  }
  // CSS 原点在左上，Unity pivot 的 y 自下而上 → 取 1 - pivot.y
  const px = pivot[0] * w;
  const py = (1 - pivot[1]) * h;
  const a = -rad; // Unity 逆时针，CSS 顺时针 → 取负
  const ca = Math.cos(a);
  const sa = Math.sin(a);
  const corners = [[0, 0], [w, 0], [0, h], [w, h]].map(([x, y]) => {
    const dx = x - px;
    const dy = y - py;
    return [px + dx * ca - dy * sa, py + dx * sa + dy * ca];
  });
  const minX = Math.min(...corners.map(p => p[0]));
  const minY = Math.min(...corners.map(p => p[1]));
  return { left: n.box.l - minX, top: n.box.t - minY, w, h, rot, origin: `${pivot[0] * 100}% ${(1 - pivot[1]) * 100}%` };
}

// 命中面：子树（path 前缀）内所有可见 box 的并集，覆盖 0×0 容器按钮
function addHitPlanes(stage, state) {
  const nodes = state.nodes;
  for (const n of nodes) {
    if (!n.hit || !n.active) continue;
    const base = n.path || '';
    if (!base) continue;
    let l = Infinity, t = Infinity, r = -Infinity, b = -Infinity;
    for (const m of nodes) {
      if (!m.active || !m.box) continue;
      const p = m.path || '';
      if (p !== base && !p.startsWith(base + '/')) continue;
      if (!(m.box.w > 0 && m.box.h > 0)) continue;
      l = Math.min(l, m.box.l); t = Math.min(t, m.box.t);
      r = Math.max(r, m.box.l + m.box.w); b = Math.max(b, m.box.t + m.box.h);
    }
    if (!(r > l && b > t)) continue;
    const plane = document.createElement('div');
    plane.className = 'hitplane';
    plane.dataset.path = base;
    plane.dataset.hit = '1';
    plane.dataset.hitFor = base;
    plane.style.cssText = `position:absolute;left:${l}px;top:${t}px;width:${r - l}px;height:${b - t}px;`
      + `z-index:${(Number(n.layer) || 0) * 100000 + (Number(n.order) || 0) + 0.5};pointer-events:auto;background:transparent`;
    stage.appendChild(plane);
  }
}

// 遮罩子层（Mask/Pattern、Mask/Bg、Mask/PatternDeco）是叠在 Frame/Bg 磨砂底上的
// 装饰纹理。dump 里按钮处于「未启用」态时 Frame/Bg 是 active=false，纹理就裸露成
// 一整块饱和色（bookletPage 底部两个橙块就是这么来的）。规则：Mask 的兄弟节点
// Frame/Bg 不可见时，Mask 子树整体不绘制——装饰没有底就不该出现，不是手调颜色。
function orphanMaskChildren(nodes) {
  const skip = new Set();
  const byId = new Map(nodes.map(n => [n.id, n]));
  const kidsOf = new Map();
  for (const n of nodes) {
    if (!n.parent) continue;
    if (!kidsOf.has(n.parent)) kidsOf.set(n.parent, []);
    kidsOf.get(n.parent).push(n);
  }
  for (const n of nodes) {
    if (n.mask !== 'sprite' || !n.parent) continue;
    const siblings = kidsOf.get(n.parent) || [];
    const base = siblings.find(s => s !== n && (s.path || '').endsWith('/Bg'));
    if (!base || base.active) continue;
    for (const m of nodes) {
      if (m.path === n.path || (m.path || '').startsWith(n.path + '/')) skip.add(m.id);
    }
  }
  return skip;
}

export function renderState(stage, state, assets) {
  const els = new Array(state.nodes.length);
  const frag = document.createDocumentFragment();

  const orphanMask = orphanMaskChildren(state.nodes);
  for (let i = 0; i < state.nodes.length; i++) {
    const n = state.nodes[i];
    const d = document.createElement('div');
    d.className = 'n ' + n.cls;
    d.dataset.id = n.id;
    d.dataset.path = n.path || '';  // 添加 path 属性供动画系统使用
    d.dataset.depth = String(n.depth);
    d.dataset.order = String(n.order);
    d.dataset.layer = String(n.layer || 0);
    d.dataset.hit = n.hit ? '1' : '0'; // 13.2/13.7 命中测试与门禁都读这一位

    const s = d.style;
    const lay = layoutOf(n);
    s.left = lay.left + 'px';
    s.top = lay.top + 'px';
    // Unity 的九宫格边框画在 rect 内部；CSS 默认 content-box 会让 border-image 的
    // border-width 把 rect 撑大（Scrollbar Handle 这种 0 高节点会被撑成 6px，
    // 几何门禁 edge3 差 6px 即此）。
    s.boxSizing = 'border-box';
    s.width = lay.w + 'px';
    s.height = lay.h + 'px';

    // box 已含 localScale（取自 dump stage.aabb），这里只还原旋转，不再二次 scale
    if (lay.rot) {
      s.transformOrigin = lay.origin;
      s.transform = `rotate(${-lay.rot}deg)`;
      // 动画层会重写 transform（translate/scale 来自曲线），基底旋转必须留痕才能复合
      d.dataset.baseRot = String(lay.rot);
    }
    // 用 display:none 而不是 continue 跳过：els 按下标与 nodes 一一对应，
    // 留空洞会让后面的 anim/router 拿到 undefined。
    if (orphanMask.has(n.id)) d.dataset.maskOrphan = '1';
    if (!n.active || orphanMask.has(n.id)) s.display = 'none';
    if (n.alpha < 1) s.opacity = String(n.alpha);
    if (n.mask === 'rect') s.overflow = 'hidden';

    if (n.img) d.dataset.color = n.img.color || '';
    if (n.spine) d.dataset.spine = n.spine.skeletonDataPathId;
    if (n.dev) d.classList.add('n-dev');
    if (n.img) applyImage(d, n, assets);
    else if (n.mask === 'sprite' && n.smoothMask && n.smoothMask.sprite) {
      // PageFrame/Left 只有 SmoothMask(Texture) 没有 Image：纸本体该由 SpinePge
      // 的 skeleton 画，但采集里没有 .skel（见 docs/STATES.md 数据缺口）。遮罩
      // 贴图本身就是这张纸的 alpha 轮廓，用它当底板，比留白更接近实机。
      applyImage(d, { ...n, img: { src: n.smoothMask.sprite, sprite: n.smoothMask.sprite, plain: false } }, assets);
      d.dataset.maskBase = '1';
    }
    if (n.text) applyText(d, n);

    els[i] = d;
  }

  // 坐标是 dump 的屏幕空间绝对值，因此扁平挂载 + z-index 还原绘制顺序。
  // （嵌套会让子节点相对父节点二次偏移；mask 的裁剪能力见 docs/ANIM.md 已知缺口）
  for (const el of els) {
    // 根级层序（BgBlock<Bg<UIFrame<Root<Outside）由 build_layout 的 layer 给出，
    // 只照 dump 的 order 会把背景画到内容之上。
    // Button（Image.raycastTarget 派生的命中节点）必须压在视觉内容之上，否则
    // 「点击书页继续」「回到目录」这类覆盖层会被同 panel 的纸面盖住、点不到也看不见。
    // 手册 13.2：命中区域要真实可点；这里把 hit 整枝提到所在 layer 的顶部区段。
    const layerZ = (Number(el.dataset.layer) || 0) * 100000;
    const orderZ = Number(el.dataset.order) || 0;
    el.style.zIndex = String(el.dataset.hit === '1' ? layerZ + 90000 + orderZ : layerZ + orderZ);
    frag.appendChild(el);
  }
  stage.innerHTML = '';
  stage.appendChild(frag);

  // 13.2 命中面：Button 的 hit 节点常是 0×0 容器，真正可点区域是子树并集。
  // 扁平挂载下没有 DOM 父子可供冒泡，因此为每个 hit 节点补一张透明命中面。
  addHitPlanes(stage, state);

  // 遮罩依赖祖先链与绝对坐标，必须在所有元素生成后统一计算
  applyMasks(state, els);
  applyTextureMasks(state, els, assets);
  window.__MASK_REPORT__ = maskReport;

  return els;
}
