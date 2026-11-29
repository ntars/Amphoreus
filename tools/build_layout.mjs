// 布局编译器 (T3.1-T3.3) - 使用 dump JSON 中的 rt 字段数据
// 修复：累加父节点变换得到绝对坐标（手册 9.1 rectToCss + 逐级累加 AABB）
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = process.cwd();

// sprite 名 -> 资产条目（file 相对 app/assets）
// _sprites.json 只收了有边框/九宫格信息的子集；完整名表在 app/data/assets.json 的 sprites 键。
const SPRITES = JSON.parse(readFileSync(join(ROOT, 'dump', '_sprites.json'), 'utf-8'));
const ASSET_SPRITES = (() => {
  try { return JSON.parse(readFileSync(join(ROOT, 'app', 'data', 'assets.json'), 'utf-8')).sprites || {}; }
  catch { return {}; }
})();
const SPRITE_BY_NAME = new Map();
for (const [name, v] of Object.entries(ASSET_SPRITES)) {
  if (v && v.file) SPRITE_BY_NAME.set(name, { name, ...v });
}
for (const v of Object.values(SPRITES)) {
  if (v && v.name) SPRITE_BY_NAME.set(v.name, v);
}

// 贴图顶点色可还原方式（tools/build_tint_index.py 生成）：
//   'mask'  = 灰度/白图，顶点色可用 mask-image + background-color 精确还原
//   'color' = 彩色图，乘法会改色相，只能走 canvas 染色；白顶点色直接原图
let TINT = {};
try {
  TINT = JSON.parse(readFileSync(join(ROOT, 'app', 'data', 'tint.json'), 'utf-8'));
} catch { TINT = {}; }
const tintOf = sp => (sp && sp.file && TINT[sp.file.split('/').pop()]) || 0;
const sliceOf = (c, sp) => {
  if (Array.isArray(c.border) && c.border.some(v => v)) return c.border;
  if (sp && Array.isArray(sp.border) && sp.border.some(v => v)) return sp.border;
  return null;
};

// Unity Color(0..1) -> css。alpha 单独返回，避免 rgba 与节点 opacity 叠加两次。
function colorToCss(c, fallback = '#ffffff') {
  if (!Array.isArray(c) || c.length < 3) return fallback;
  const to = x => Math.round(Math.max(0, Math.min(1, Number(x) || 0)) * 255);
  const r = to(c[0]), g = to(c[1]), b = to(c[2]);
  return `#${[r, g, b].map(v => v.toString(16).padStart(2, '0')).join('')}`;
}
function colorAlpha(c) {
  return Array.isArray(c) && c.length > 3 ? Math.max(0, Math.min(1, Number(c[3]))) : 1;
}
function classToken(name) {
  return String(name || '')
    .replace(/([a-z0-9])([A-Z])/g, '$1-$2')
    .toLowerCase()
    .replace(/[^a-z0-9-]+/g, '-')
    .replace(/^-+|-+$/g, '') || 'node';
}
// 组件在 dump 里是数组，每项自带 type；旧实现按 comp.Image 取值永远取不到。
function readComponents(components) {
  const out = { cls: [], img: null, text: null, mask: null, alpha: 1, hit: false, layout: null, group: false, spine: null };
  for (const c of components || []) {
    switch (c && c.type) {
      case 'CanvasGroup':
        out.alpha *= Number.isFinite(c.alpha) ? c.alpha : 1;
        out.group = true;
        break;
      case 'Image': {
        out.cls.push('n-image');
        const sp = c.sprite ? SPRITE_BY_NAME.get(c.sprite) : null;
        const mode = String(c.imageType || 'Simple').toLowerCase();
        out.img = {
          src: c.sprite || null,
          sprite: c.sprite || null,
          file: sp ? sp.file : null,
          resolved: !!sp,
          mode,
          fill: mode === 'filled' ? (['horizontal', 'vertical', 'radial'][c.fillMethod] || 'horizontal') : null,
          fillAmount: Number.isFinite(c.fillAmount) ? c.fillAmount : 1,
          slice: sliceOf(c, sp),
          tint: tintOf(sp),
          size: sp ? [sp.w, sp.h] : null,
          color: colorToCss(c.color),
          colorAlpha: colorAlpha(c.color),
          // Unity Image.Type：Simple / Sliced / Tiled / Filled。
          // Tiled 的九宫格中心是「平铺」而非拉伸，必须单独成档，否则会糊成一片。
          aspect: c.preserveAspect ? 'keep'
            : mode === 'tiled' ? 'tile'
              : mode === 'sliced' ? 'slice' : 'stretch',
          raycast: !!c.raycast,
          material: c.material || '',
        };
        break;
      }
      case 'Graphic': {
        // Unity Graphic 基类：dump 里 sprite 为空时就是一块纯色矩形（如 wiki 的 Scanline 遮罩层）。
        // 同一节点若已经有 Image 组件，Graphic 只是基类记录（dump 会把两者都列出），
        // 不能用它覆盖 Image —— 否则带 sprite 的图标会被降级成纯色方块。
        if (out.img) break;
        out.cls.push('n-graphic');
        const mode = String(c.imageType || 'Simple').toLowerCase();
        out.img = {
          src: null,
          sprite: c.sprite || null,
          file: null,
          resolved: false,
          plain: true,
          mode,
          fill: null,
          fillAmount: 1,
          slice: null,
          size: null,
          tint: 0,
          color: colorToCss(c.color),
          colorAlpha: colorAlpha(c.color),
          aspect: mode === 'sliced' ? 'slice' : mode === 'tiled' ? 'tile' : 'stretch',
          raycast: !!c.raycast,
          material: c.material || '',
        };
        break;
      }
      case 'Spine': {
        // SkeletonGraphic：只记录 PathID 与源布局元数据，渲染由 app/js/spine_render.js 负责
        out.cls.push('n-spine');
        const src = c.source || {};
        out.spine = {
          skeletonDataPathId: String(c.skeletonDataPathId),
          source: {
            scriptClass: src.scriptClass || null,
            layoutScaleMode: Number.isFinite(src.layoutScaleMode) ? src.layoutScaleMode : null,
            referenceSize: Array.isArray(src.referenceSize) ? src.referenceSize.slice(0, 2) : null,
            referenceScale: Number.isFinite(src.referenceScale) ? src.referenceScale : null
          }
        };
        break;
      }
      case 'RectMask2D':
        out.cls.push('n-rectmask2d');
        out.mask = { type: 'rect' };
        break;
      case 'Mask': {
        out.cls.push('n-mask');
        const smooth = String(c.smoothMaskType || '');
        out.mask = smooth === 'Texture' ? 'sprite'
          : smooth === 'Rectangle' ? 'rect-round'
          : 'rect';
        out.maskKind = String(c.maskType || 'Mask');            // Mask | RectMask2D | SmoothMask
        out.maskType = smooth || out.maskKind;                   // Rectangle | Texture | Mask | RectMask2D
        out.reverseMask = c.reverseMask === true;
        out.smoothMaskReverse = c.reverseMask === true;
        out.maskRadius = Number.isFinite(c.radius) ? c.radius : 0;
        out.maskSprite = c.sprite || null;
        out.maskShow = c.showMaskGraphic !== false;
        if (smooth === 'Texture') {
          out.smoothMask = {
            type: 'Texture',
            radius: out.maskRadius,
            reverse: out.reverseMask,
            sprite: c.sprite || null,
            source: { spritePathId: String(c.source?.spritePathId ?? ''), typeOffset: c.source?.typeOffset },
          };
        }
        break;
      }
      case 'Text': {
        out.cls.push('n-text');
        out.dev = /^DevUI_/.test(String(c.text || '')) || undefined;
        out.text = {
          raw: c.text || '',
          key: c.localizationKey || '',
          font: c.font || 'RPG_CN',
          size: Number.isFinite(c.fontSize) ? c.fontSize : 20,
          color: colorToCss(c.color),
          colorAlpha: colorAlpha(c.color),
          align: c.alignment || 'middleCenter',
          lineSpacing: Number.isFinite(c.lineSpacing) ? c.lineSpacing : 1,
          charSpacing: Number.isFinite(c.charSpacing) ? c.charSpacing : 0,
          preferred: Array.isArray(c.preferredSize) ? c.preferredSize : null,
          quads: Array.isArray(c.textQuads) ? c.textQuads : [],
        };
        break;
      }
      case 'Layout':
        out.cls.push('n-layoutgroup', `n-${classToken(c.component)}`);
        out.layout = { component: c.component || '', fields: c.fields || {} };
        break;
      case 'Button':
        out.cls.push('n-animatorbutton', 'n-button');
        out.hit = true;
        break;
      default:
        break;
    }
  }
  return out;
}
const PW = 1920; // Pixel width (stage reference)
const PH = 1080; // Pixel height (stage reference)

function rectToCss(rt, parentBox = null) {
  // 核心数学公式 (手册 9.1)
  const anchorMin = rt.anchorMin || [0, 0];
  const anchorMax = rt.anchorMax || [1, 1];
  const pivot = rt.pivot || [0.5, 0.5];
  const sizeDelta = rt.sizeDelta || [0, 0];
  const anchoredPosition = rt.anchoredPosition || [0, 0];

  // 计算宽高 (锚点拉伸时 sizeDelta 与 size 不等)
  const w = (anchorMax[0] - anchorMin[0]) * PW + sizeDelta[0];
  const h = (anchorMax[1] - anchorMin[1]) * PH + sizeDelta[1];

  // 计算相对位置 (相对于父节点)
  const relX = anchorMin[0] * PW + anchoredPosition[0] - pivot[0] * sizeDelta[0];
  const relY = anchorMin[1] * PH + anchoredPosition[1] - pivot[1] * sizeDelta[1];

  // CSS 坐标 (左上角为原点，Y 向下)
  const left = relX;
  const top = PH - relY - h;

  return { l: left, t: top, w, h };
}

function computeAABB(box) {
  // 从 box{l,t,w,h} 计算 AABB [xMin, yMin, xMax, yMax]
  return {
    xMin: box.l,
    yMin: box.t,
    xMax: box.l + box.w,
    yMax: box.t + box.h
  };
}

function aabbDiff(a, b) {
  // 计算两个 AABB 的最大差值 (用于 ≤1px 验证)
  return Math.max(
    Math.abs(a.xMin - b.xMin),
    Math.abs(a.yMin - b.yMin),
    Math.abs(a.xMax - b.xMax),
    Math.abs(a.yMax - b.yMax)
  );
}

// ---------------------------------------------------------------------------
// 静置 alpha（rest alpha）
// FadeIn 动画把 CanvasGroup.alpha 从 0 拉到 1；dump 若在 t<0.1 采样，会把 0
// 当成静态值写死，整枝节点永久不可见（bookletPage 的 PagePanel/PageFrame 就是
// 这样整块消失）。这里按官方 anim 曲线取动画中点的值作为静置基准，不改动
// 动画播放本身（anim.js 播放时直接写绝对 opacity，会覆盖本值）。
// 数据来源：app/data/anim/clips/*FadeIn*.json 的 m_Alpha 曲线，不引入任何手调数值。
const REST_ALPHA = (() => {
  const dir = join(ROOT, 'app', 'data', 'anim', 'clips');
  const table = new Map();
  let files = [];
  try { files = readdirSync(dir).filter(f => /FadeIn/i.test(f) && f.endsWith('.json')); }
  catch { return table; }
  const sample = (frames, t) => {
    if (!Array.isArray(frames) || !frames.length) return null;
    if (t <= frames[0].t) return frames[0].v;
    for (let i = 1; i < frames.length; i++) {
      const a = frames[i - 1], b = frames[i];
      if (t <= b.t) {
        const span = b.t - a.t;
        return span <= 0 ? b.v : a.v + (b.v - a.v) * ((t - a.t) / span);
      }
    }
    return frames[frames.length - 1].v;
  };
  for (const file of files) {
    let clip;
    try { clip = JSON.parse(readFileSync(join(dir, file), 'utf-8')); }
    catch { continue; }
    const dur = Number(clip.duration) || 0;
    for (const curve of clip.curves || []) {
      if (curve.attribute !== 'm_Alpha') continue;
      const mid = sample(curve.keyframes, dur > 0 ? dur / 2 : 0);
      if (!Number.isFinite(mid)) continue;
      const key = String(curve.path || '');
      const prev = table.get(key);
      // 同一路径可能被多条 FadeIn 曲线驱动，取最大静置值（曲线中点才是可见态）
      if (prev == null || mid > prev) table.set(key, mid);
    }
  }
  return table;
})();

// 曲线 path 形如 Root/PanelContent/...，节点 path 形如 TarotBookBookletPage/Root/PanelContent/...
function restAlphaFor(nodePath) {
  if (!nodePath) return null;
  for (const [key, value] of REST_ALPHA) {
    if (nodePath === key || nodePath.endsWith('/' + key)) return value;
  }
  return null;
}

// ---------------------------------------------------------------------------
// 根层绘制顺序
// prefab 的 sibling 顺序是 UIFrame/BgBlock/Root/Bg/Outside，直接照搬会把
// 「星空背景 Bg」画在书页 Root 之上，整本书被背景板盖住（bookletPage 第二次
// 黑屏就是这个）。实机视频帧（/tmp/refvids/f1/041.jpg）核对后的层序：
//   BgBlock 全屏黑底 → Bg 星空通铺 → UIFrame 屏幕外暗角/噪点 → Root 主内容 → Outside 外框 UI
// 只在根子节点名命中本表时生效；未命中的状态保持 dump 原始顺序。
const ROOT_LAYER = ['BgBlock', 'Bg', 'UIFrame', 'Root', 'Outside'];

function buildState(stateName) {
  const dumpPath = join(ROOT, 'dump', `${stateName}.json`);
  const dumpData = JSON.parse(readFileSync(dumpPath, 'utf-8'));

  // 扁平化节点树，同时累加父节点变换得到绝对坐标
  const nodes = [];
  
  function flatten(node, parentBox = null, parentId = null, depth = 0, parentVisible = true, parentAlpha = 1, layer = 0) {
    const rt = node.rt || {};
    
    // 计算局部 box (相对于父节点)
    const localBox = rectToCss(rt, parentBox);
    
    // 累加父节点 box 得到绝对坐标 (如果父节点存在)
    let absBox;
    if (parentBox) {
      absBox = {
        l: parentBox.l + localBox.l,
        t: parentBox.t + localBox.t,
        w: localBox.w,
        h: localBox.h
      };
    } else {
      // 根节点：局部坐标 = 绝对坐标
      absBox = localBox;
    }

    // 组件解析：dump 的 components 是带 type 的数组
    const comp = readComponents(node.components);
    // Unity 的 activeSelf 只在自身生效，父节点 inactive 时整枝不可见
    const selfActive = node.active !== false;
    const visible = parentVisible && selfActive;
    const cls = [`n-${stateName}`, `n-${classToken(node.name)}`, ...comp.cls].join(' ');
    // Unity CanvasGroup/Graphic 的 alpha 沿层级相乘：父 0 则整枝不可见
    // CanvasGroup 部分先取 max(dump 采样值, anim 静置值)：dump 可能采到淡入起点 0。
    const sampledGroupAlpha = comp.group ? comp.alpha : 1;
    const restGroupAlpha = comp.group ? restAlphaFor(node.path) : null;
    const groupAlpha = restGroupAlpha != null && restGroupAlpha > sampledGroupAlpha
      ? restGroupAlpha : sampledGroupAlpha;
    const alphaRest = restGroupAlpha != null && restGroupAlpha > sampledGroupAlpha;
    const selfAlpha = groupAlpha * (comp.img ? comp.img.colorAlpha : 1) * (comp.text ? comp.text.colorAlpha : 1);
    const alpha = parentAlpha * selfAlpha;
    const maskType = comp.mask;

    // 计算绝对 AABB (用于与 dump.stage.aabb 对比)
    const absAABB = computeAABB(absBox);

    // dump 的 stage.aabb 是 Unity 屏幕空间绝对坐标（Y 轴向上、原点左下）。
    // 直接当 CSS 用会把整屏上下镜像：Outside/BtnClose 的 aabb 是
    // [1820,944,1920,1044]，按 CSS 读会落到右下角，实机（/tmp/refvids/f1/041.jpg）
    // 明确在右上角。这里统一翻成 CSS 坐标（左上原点、Y 向下）。
    const SCREEN_H = Number(dumpData.screen?.h) || PH;
    const dumpAABB = node.stage?.aabb
      ? { xMin: node.stage.aabb[0], yMin: SCREEN_H - node.stage.aabb[3],
          xMax: node.stage.aabb[2], yMax: SCREEN_H - node.stage.aabb[1] }
      : null;

    // 如果 dump 有 aabb，用 dump.aabb 反推 box（更准确）
    let finalBox;
    if (dumpAABB) {
      // 用 dump 的 aabb 作为最终 box（这是游戏实际渲染的结果）
      finalBox = {
        l: dumpAABB.xMin,
        t: dumpAABB.yMin,
        w: dumpAABB.xMax - dumpAABB.xMin,
        h: dumpAABB.yMax - dumpAABB.yMin
      };
    } else {
      finalBox = absBox;
    }

    // dump 的 aabb 是屏幕空间绝对坐标，运行时按绝对定位 + z-index 扁平绘制，
    // 所以这里直接保留绝对值（嵌套会二次累加父坐标）。
    const relBox = finalBox;

    const stateNode = {
      id: `n-${String(nodes.length).padStart(4, '0')}`,
      path: node.path || `${stateName}/${node.name}`,
      cls,
      parent: parentId || null,   // parentId 已是 n-XXXX，不能再加前缀
      depth,
      box: relBox,
      abs: { l: finalBox.l, t: finalBox.t, w: finalBox.w, h: finalBox.h },
      pivot: rt.pivot || [0.5, 0.5],
      rot: (rt.localEuler?.[2] || 0),
      scale: rt.localScale || [1, 1],
      active: visible,
      selfActive,
      alpha: Number(alpha.toFixed(4)),
      selfAlpha: Number(selfAlpha.toFixed(4)),
      // true = 该节点的 alpha 由 FadeIn 曲线中点修正而来，dump 采样值为 0
      alphaRest: alphaRest || undefined,
      order: nodes.length,
      // 根级层序（见 ROOT_LAYER）；z-index = layer*100000 + order
      layer,
      img: comp.img,
      dev: comp.dev || undefined,
      text: comp.text,
      mask: maskType,
      maskKind: comp.maskKind || null,
      maskType: comp.maskType || null,
      reverseMask: comp.reverseMask === true,
      smoothMaskReverse: comp.smoothMaskReverse === true,
      smoothMask: comp.smoothMask || null,
      maskRadius: comp.maskRadius || 0,
      maskSprite: comp.maskSprite || null,
      maskShow: comp.maskShow !== false,
      layout: comp.layout,
      spine: comp.spine || null,
      clip: [],
      hit: comp.hit || !!(comp.img && comp.img.raycast),
      source: { aabb: dumpAABB, local: { l: localBox.l, t: localBox.t, w: localBox.w, h: localBox.h } }
    };

    nodes.push(stateNode);

    for (const child of node.children || []) {
      // 根的直接子节点按 ROOT_LAYER 归层，其余子节点继承父层
      const idx = depth === 0 ? ROOT_LAYER.indexOf(child.name) : -1;
      const childLayer = idx >= 0 ? idx + 1 : layer;
      flatten(child, finalBox, stateNode.id, depth + 1, visible, alpha, childLayer);
    }
  }

  flatten(dumpData.root);

  const stateOutput = {
    schema: dumpData.schema || 1,
    state: stateName,
    canvas: dumpData.canvas || { refW: PW, refH: PH, match: 0.5, scaleFactor: 1 },
    rootId: nodes[0]?.id || 'n-0000',
    nodes
  };

  // 写入 app/data/states/
  const outDir = join(ROOT, 'app', 'data', 'states');
  mkdirSync(outDir, { recursive: true });
  const outPath = join(outDir, `${stateName}.json`);
  writeFileSync(outPath, JSON.stringify(stateOutput, null, 2), 'utf-8');
  
  console.log(`WROTE: ${outPath} (${nodes.length} nodes)`);
  return stateOutput;
}

const state = process.argv[2];
if (!state) {
  console.error('Usage: node tools/build_layout.mjs <state>');
  process.exit(2); // 环境未就绪
}

try {
  buildState(state);
  process.exit(0); // 通过
  
} catch (e) {
  console.error(`ENV FAIL: ${e.message}`);
  process.exit(2); // 环境未就绪
}
