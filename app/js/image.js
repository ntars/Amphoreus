// 图片渲染 (T4.4)：字段来自 dump 的 Image 组件，不手调。
export function applyImage(el, node, assets) {
  const img = node.img;
  if (!img) return;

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

  el.style.backgroundImage = `url("${url}")`;
  el.style.backgroundRepeat = 'no-repeat';

  if (img.slice && (img.aspect === 'slice' || img.aspect === 'tile')) {
    // Unity Border(l,b,r,t) -> CSS border-image-slice(t,r,b,l)
    const [l, b, r, t] = img.slice;
    el.style.borderImageSource = `url("${url}")`;
    el.style.borderImageSlice = `${t} ${r} ${b} ${l} fill`;
    el.style.borderImageWidth = `${t}px ${r}px ${b}px ${l}px`;
    el.style.borderStyle = 'solid';
    el.style.borderColor = 'transparent';
    el.style.backgroundImage = 'none';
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

  // 顶点色：Unity 是乘算到贴图，用 background-color + multiply 还原
  if (img.color && img.color.toLowerCase() !== '#ffffff') {
    el.style.backgroundColor = img.color;
    el.style.backgroundBlendMode = 'multiply';
  }
}
