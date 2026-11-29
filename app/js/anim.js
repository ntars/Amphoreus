// 动画运行时：读取已编译的 clip + bindings，用 Web Animations API 驱动节点。
// 不猜测目标：只有 bindings 里由 prefab 宿主判定为可解析的曲线才会播放；
// 未解析的曲线与不支持的属性都记账到 window.__ANIM_REPORT__，供门禁读取。
const clipCache = new Map();
let bindingsPromise = null;

export function loadBindings() {
  if (!bindingsPromise) {
    bindingsPromise = fetch('./data/anim/bindings.json', { cache: 'no-cache' })
      .then(r => (r.ok ? r.json() : Promise.reject(new Error(`bindings ${r.status}`))));
  }
  return bindingsPromise;
}

export async function loadClip(name) {
  if (clipCache.has(name)) return clipCache.get(name);
  const r = await fetch(`./data/anim/clips/${encodeURIComponent(name)}.json`, { cache: 'no-cache' });
  if (!r.ok) throw new Error(`clip ${name}: HTTP ${r.status}`);
  const clip = await r.json();
  clipCache.set(name, clip);
  return clip;
}

// Unity -> CSS 的属性映射。返回 null 表示 v1 不支持（记账，不假装）。
function mapAttribute(attribute, classId) {
  switch (attribute) {
    case 'm_Alpha': return 'opacity';   // CanvasGroup 与 Graphic 的 alpha 都可映射到 opacity
    case 'm_Color.a': return 'opacity';
    case '_TargetAlpha': return 'opacity';   // 效果材质的目标透明度，v1 用节点 opacity 近似
    case 'm_Color.r': return 'cr';
    case 'm_Color.g': return 'cg';
    case 'm_Color.b': return 'cb';
    case 'm_AnchoredPosition.x': return 'tx';
    case 'm_AnchoredPosition.y': return 'ty';
    case 'm_LocalScale.x': return 'sx';
    case 'm_LocalScale.y': return 'sy';
    case 'm_LocalEulerAngles.z': return 'rz';
    case 'm_LocalEulerAnglesRaw.z': return 'rz';
    case 'm_SizeDelta.x': return 'w';
    case 'm_SizeDelta.y': return 'h';
    case 'm_Enabled': return 'visible';
    case 'm_IsActive': return 'visible';
    default: return null;
  }
}

function indexElements(els) {
  const byId = new Map();
  for (const el of els) if (el.dataset.id) byId.set(el.dataset.id, el);
  return byId;
}

// 把同一节点上的多条曲线合成一组 keyframes：时间轴取并集，逐属性线性插值。
function hexToRgb(hex) {
  const m = /^#?([0-9a-f]{6})$/i.exec(String(hex || '').trim());
  if (!m) return null;
  const n = parseInt(m[1], 16);
  return { r: ((n >> 16) & 255) / 255, g: ((n >> 8) & 255) / 255, b: (n & 255) / 255 };
}

function buildFrames(curves, duration, baseColor = null, baseRotation = 0) {
  const series = new Map(); // key -> [{t,v}]
  for (const { attribute, classId, keyframes } of curves) {
    const key = mapAttribute(attribute, classId);
    if (!key) continue;
    const list = keyframes.map(k => ({ t: k.t, v: k.v })).sort((a, b) => a.t - b.t);
    if (list.length) series.set(key, list);
  }
  if (!series.size) return null;

  const times = new Set([0]);
  for (const list of series.values()) for (const k of list) times.add(Number(k.t.toFixed(6)));
  const sorted = [...times].sort((a, b) => a - b);
  const end = duration > 0 ? duration : sorted[sorted.length - 1];

  const sample = (list, t) => {
    if (t <= list[0].t) return list[0].v;
    const last = list[list.length - 1];
    if (t >= last.t) return last.v;
    for (let i = 0; i < list.length - 1; i++) {
      const a = list[i], b = list[i + 1];
      if (t >= a.t && t <= b.t) {
        const span = b.t - a.t;
        return span === 0 ? b.v : a.v + ((t - a.t) / span) * (b.v - a.v);
      }
    }
    return last.v;
  };

  const frames = [];
  for (const t of sorted) {
    const offset = end > 0 ? Math.max(0, Math.min(1, t / end)) : 0;
    const f = { offset };
    let tx = null, ty = null, sx = null, sy = null, rz = null;
    let cr = null, cg = null, cb = null;
    for (const [key, list] of series) {
      const v = sample(list, t);
      if (key === 'opacity') f.opacity = String(Math.max(0, Math.min(1, v)));
      else if (key === 'tx') tx = v;
      else if (key === 'ty') ty = v;
      else if (key === 'sx') sx = v;
      else if (key === 'sy') sy = v;
      else if (key === 'rz') rz = v;
      else if (key === 'cr') cr = v;
      else if (key === 'cg') cg = v;
      else if (key === 'cb') cb = v;
      else if (key === 'w') f.width = `${v}px`;
      else if (key === 'h') f.height = `${v}px`;
      else if (key === 'visible') f.visibility = v >= 0.5 ? 'visible' : 'hidden';
    }
    // Unity 的 y 轴向上，CSS 向下；绕 z 轴也是反向。
    // 曲线里没有旋转时用节点静置旋转（render 写入 dataset.baseRot），
    // 否则静态帧会把带倾角的子件拉正（catalog 图标 8~26px 误差的根因）。
    const parts = [];
    parts.push(`translate3d(${(tx ?? 0).toFixed(3)}px, ${(-(ty ?? 0)).toFixed(3)}px, 0)`);
    if (sx !== null || sy !== null) parts.push(`scale(${(sx ?? 1).toFixed(4)}, ${(sy ?? 1).toFixed(4)})`);
    const rotDeg = rz !== null ? rz : Number(baseRotation || 0);
    if (rotDeg) parts.push(`rotate(${(-rotDeg).toFixed(3)}deg)`);
    if (parts.length > 1 || tx !== null || ty !== null) f.transform = parts.join(' ');
    // Unity 的顶点色是乘算到贴图上的：用 background-color + multiply 混合还原，
    // 比 filter 近似更接近原语义（值取自曲线，不是手调）。
    if (cr !== null || cg !== null || cb !== null) {
      // 曲线可能只动某一分量：缺省分量回落到节点自身顶点色，不能默认 0（会变黑块）
      const b = baseColor || { r: 1, g: 1, b: 1 };
      const to = x => Math.round(Math.max(0, Math.min(1, x)) * 255);
      f.backgroundColor = `rgb(${to(cr ?? b.r)} ${to(cg ?? b.g)} ${to(cb ?? b.b)})`;
    }
    frames.push(f);
  }
  // 只有 1 个关键帧 = 常量，不生成动画，直接当静态值应用，避免误记成「不支持」。
  if (frames.length === 1) return { staticFrame: frames[0] };
  return frames.length > 1 ? { frames } : null;
}

export async function mountAnimations(els, stateName) {
  const report = { state: stateName, played: [], skipped: { unsupported: [], unbound: [] }, errors: [] };
  window.__ANIM_REPORT__ = report;

  let bindings;
  try {
    bindings = await loadBindings();
  } catch (e) {
    report.errors.push(String(e.message || e));
    return report;
  }
  const entry = bindings[stateName];
  if (!entry) { report.summary = { played: 0, unsupported: 0, unbound: 0, errors: 0, clips: 0 }; return report; }
  report.clips = entry.clips.length;

  const byId = indexElements(els);

  for (const clipRef of entry.clips) {
    let clip;
    try {
      clip = await loadClip(clipRef.name);
    } catch (e) {
      report.errors.push(String(e.message || e));
      continue;
    }
    const curvesById = new Map();
    for (const c of clip.curves) {
      for (const target of clipRef.targets) {
        if (target.path !== c.path || target.attribute !== c.attribute) continue;
        const el = byId.get(target.nodeId);
        if (!el) continue;
        if (!curvesById.has(target.nodeId)) curvesById.set(target.nodeId, []);
        curvesById.get(target.nodeId).push(c);
      }
    }
    for (const [nodeId, curves] of curvesById) {
      const el = byId.get(nodeId);
      const built = buildFrames(curves, clip.duration, hexToRgb(el?.dataset?.color), Number(el?.dataset?.baseRot || 0));
      if (!built) {
        report.skipped.unsupported.push(...curves.map(c => `${clip.name}:${c.attribute}`));
        continue;
      }
      if (built.staticFrame) {
        const f = built.staticFrame;
        if (f.opacity !== undefined) el.style.opacity = f.opacity;
        if (f.visibility) el.style.visibility = f.visibility;
        if (f.width) el.style.width = f.width;
        if (f.height) el.style.height = f.height;
        if (f.transform) el.style.transform = f.transform;
        if (f.backgroundColor) { el.classList.add('tint'); el.style.backgroundColor = f.backgroundColor; }
        report.played.push({ clip: clip.name, nodeId, curves: curves.length, duration: 0, static: true });
        continue;
      }
      const frames = built.frames;
      try {
        if (frames.some(f => f.backgroundColor)) el.classList.add('tint');
        const anim = el.animate(frames, {
          duration: Math.max(1, clip.duration * 1000),
          iterations: clip.loop ? Infinity : 1,
          fill: 'both',
          easing: 'linear',
        });
        report.played.push({ clip: clip.name, nodeId, curves: curves.length, duration: clip.duration });
        if (!clip.loop) anim.finished.catch(() => {});
      } catch (e) {
        report.errors.push(`${clip.name}/${nodeId}: ${e.message}`);
      }
    }
    for (const p of clipRef.unresolved || []) {
      if (p !== '(root)') report.skipped.unbound.push(`${clip.name}:${p}`);
    }
  }

  report.summary = {
    clips: entry.clips.length,
    played: report.played.length,
    unsupported: report.skipped.unsupported.length,
    unbound: new Set(report.skipped.unbound).size,
    errors: report.errors.length,
  };
  return report;
}
