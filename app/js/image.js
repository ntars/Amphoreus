// 图片渲染 (T4.4)：字段来自 dump 的 Image 组件，不手调。
//
// 顶点色语义（Unity UI Image）：color 与贴图逐像素相乘。
// CSS 没有「与背景图逐像素相乘」的能力，因此按贴图类型分三条路：
//   · tint==='mask'（灰度/白图）+ 非白顶点色：乘法 = 「贴图当形状、color 当颜色」，
//     用 background-color + mask 精确还原（九宫格走 mask-box-image）。
//   · tint==='color'（彩色图）+ 非白顶点色：乘法会改变色相，mask 会丢掉纹理，
//     只能用 canvas 逐像素乘（运行时染色 + 缓存）。UI_Noise_57 这类彩色噪声乘以
//     #0c238c 就是这样：原图是红/品红噪点，乘完才是实机那种深蓝细噪。
//   · 无顶点色或白色顶点色：贴图原样画。
const TINT_CACHE = new Map();   // "url|color" -> dataURL
const TINT_WAIT = new Map();    // "url|color" -> [el]

function ensureTint(url, color) {
  const key = `${url}|${color}`;
  if (TINT_CACHE.has(key) || TINT_WAIT.has(key)) return;
  TINT_WAIT.set(key, []);
  const im = new Image();
  im.onload = () => {
    const c = document.createElement('canvas');
    c.width = im.naturalWidth;
    c.height = im.naturalHeight;
    const g = c.getContext('2d');
    g.drawImage(im, 0, 0);
    // multiply：color × 贴图
    g.globalCompositeOperation = 'multiply';
    g.fillStyle = color;
    g.fillRect(0, 0, c.width, c.height);
    // destination-in：把结果裁回贴图 alpha，避免透明区被 color 填满
    g.globalCompositeOperation = 'destination-in';
    g.drawImage(im, 0, 0);
    const dataUrl = c.toDataURL('image/png');
    TINT_CACHE.set(key, dataUrl);
    for (const el of TINT_WAIT.get(key) || []) {
      if (el.dataset.tintBorder) el.style.borderImageSource = `url("${dataUrl}")`;
      else el.style.backgroundImage = `url("${dataUrl}")`;
      el.dataset.tinted = '1';
    }
    TINT_WAIT.delete(key);
  };
  im.onerror = () => { TINT_WAIT.delete(key); };
  im.src = url;
}

// 返回 true 表示同步就绪，false 表示已排队（加载完成后自动替换）
function applyTintedUrl(el, url, color) {
  const key = `${url}|${color}`;
  if (TINT_CACHE.has(key)) return true;
  ensureTint(url, color);
  TINT_WAIT.get(key)?.push(el);
  el.dataset.tinted = 'pending';
  return false;
}

export function applyImage(el, node, assets) {
  const img = node.img;
  if (!img) return;
  // 同 text.js：inactive 节点不要重设背景/遮罩，避免覆盖 render.js 的 display:none。
  if (!node.active) return;

  const url = img.src ? assets[img.src] : null;
  if (!url) {
    // Graphic（无 sprite 的 Image）在 Unity 里就是纯色矩形，按顶点色填充
    if (img.plain && img.color) {
      el.style.backgroundColor = img.color;
      el.style.backgroundImage = 'none';
      el.dataset.plain = '1';
      return;
    }
    el.dataset.missing = img.sprite || '(no sprite)';
    return;
  }

  const mode = img.tint;
  const hasColor = !!img.color && img.color.toLowerCase() !== '#ffffff';
  const sliced = img.slice && (img.aspect === 'slice' || img.aspect === 'tile');

  el.style.backgroundRepeat = 'no-repeat';

  if (mode === 'mask' && hasColor) {
    // 灰度/白图：贴图当形状，backgroundColor 当颜色
    el.style.backgroundColor = img.color;
    el.style.backgroundImage = 'none';
    el.dataset.tinted = 'mask';
    if (sliced) {
      const [l, b, r, t] = img.slice;
      el.style.webkitMaskBoxImage = `url("${url}") ${t} ${r} ${b} ${l} fill stretch`;
      el.style.maskBorderSource = `url("${url}")`;
      el.style.maskBorderSlice = `${t} ${r} ${b} ${l} fill`;
      el.style.maskBorderWidth = `${t}px ${r}px ${b}px ${l}px`;
      el.style.maskBorderRepeat = 'stretch';
    } else if (img.aspect === 'keep') {
      el.style.maskImage = `url("${url}")`;
      el.style.webkitMaskImage = `url("${url}")`;
      el.style.maskSize = 'contain';
      el.style.webkitMaskSize = 'contain';
      el.style.maskPosition = 'center';
      el.style.webkitMaskPosition = 'center';
      el.style.maskRepeat = 'no-repeat';
      el.style.webkitMaskRepeat = 'no-repeat';
    } else {
      el.style.maskImage = `url("${url}")`;
      el.style.webkitMaskImage = `url("${url}")`;
      el.style.maskSize = '100% 100%';
      el.style.webkitMaskSize = '100% 100%';
      el.style.maskRepeat = 'no-repeat';
      el.style.webkitMaskRepeat = 'no-repeat';
    }
    return;
  }

  // 其余情况都按原图画；彩色图的顶点色靠 canvas 染色后替换 url
  el.style.backgroundImage = `url("${url}")`;
  if (mode === 'color' && hasColor) applyTintedUrl(el, url, img.color);

  if (sliced) {
    // Unity Border(l,b,r,t) -> CSS border-image-slice(t,r,b,l)
    const [l, b, r, t] = img.slice;
    // border-image 的绘制区由 border-width 决定，必须显式给宽度（默认 medium=3px
    // 会把 0 尺寸节点撑成 6x6）。元素小于九宫格边框总和时按比例收缩，
    // 与 Unity 的「边框互相挤压」一致。
    const W = Math.max(0, node.box?.w || 0);
    const H = Math.max(0, node.box?.h || 0);
    const ky = t + b > H && t + b > 0 ? H / (t + b) : 1;
    const kx = l + r > W && l + r > 0 ? W / (l + r) : 1;
    const bt = t * ky, bb = b * ky, bl = l * kx, br = r * kx;
    el.style.borderImageSource = `url("${url}")`;
    el.style.borderImageSlice = `${t} ${r} ${b} ${l} fill`;
    el.style.borderImageWidth = `${bt}px ${br}px ${bb}px ${bl}px`;
    el.style.borderWidth = `${bt}px ${br}px ${bb}px ${bl}px`;
    el.style.borderStyle = 'solid';
    el.style.borderColor = 'transparent';
    el.style.backgroundImage = 'none';
    if (mode === 'color' && hasColor) {
      // 九宫格要把异步染色结果写到 borderImageSource，不能用 backgroundImage
      el.dataset.tintBorder = '1';
      const ready = applyTintedUrl(el, url, img.color);
      if (ready) el.style.borderImageSource = `url("${TINT_CACHE.get(`${url}|${img.color}`)}")`;
    }
    // Tiled：Unity 是九宫格中心重复，CSS 用 border-image-repeat: round 最接近
    if (img.aspect === 'tile') el.style.borderImageRepeat = 'round';
  } else if (img.aspect === 'keep') {
    el.style.backgroundSize = 'contain';
    el.style.backgroundPosition = 'center';
  } else {
    el.style.backgroundSize = '100% 100%';
  }

  // Filled Image：用 clip-path 按 fillAmount 裁切，方向和 fillMethod 对齐
  if (img.fill && img.fillAmount < 1) {
    const p = Math.max(0, Math.min(1, img.fillAmount)) * 100;
    if (img.fill === 'horizontal') el.style.clipPath = `inset(0 ${100 - p}% 0 0)`;
    else if (img.fill === 'vertical') el.style.clipPath = `inset(${100 - p}% 0 0 0)`;
    else if (img.fill === 'radial') el.style.clipPath = `circle(${p / 2}% at 50% 50%)`;
  }
}
