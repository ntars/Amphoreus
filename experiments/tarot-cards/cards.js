/* 闪卡复现：渲染 + 倾斜视差 + 五星章节点亮
   资料依据见 docs/REFS.md：
   - 闪卡分层/箔光/倾斜系数：xi-kari/delta-me13-skill cards.html（community）
   - 五星随章节点亮、满五星火种燃起：《如我所书》系统规则（Fandom / BWIKI）
   所有几何来自 assets/geo.js 的 GEO（层高 + 徽记盒），不手调坐标。 */
(function () {
  'use strict';

  // 展示顺序与编号照官方日历顺序（Amphoreus' Calendar），开拓者两张为首尾
  var CARDS = [
    { k: 'trailblazer-stelle', n: '开拓者·星', t: '创世的著者' },
    { k: 'tribbie', n: '缇宝', t: '命运的三子' },
    { k: 'cerydra', n: '刻律德菈', t: '执棋的君主' },
    { k: 'march7th', n: '三月七', t: '隐秘的陌客' },
    { k: 'terrae', n: '丹恒', t: '掣地的伏龙' },
    { k: 'hysilens', n: '海瑟音', t: '奏浪的剑骑' },
    { k: 'hyacine', n: '风堇', t: '摇光的医师' },
    { k: 'phainon', n: '白厄', t: '负火的囚徒' },
    { k: 'anaxa', n: '那刻夏', t: '殁世的学士' },
    { k: 'aglaea', n: '阿格莱雅', t: '黄金的织者' },
    { k: 'mydei', n: '万敌', t: '亡国的王储' },
    { k: 'castorice', n: '遐蝶', t: '死荫的侍女' },
    { k: 'cipher', n: '赛飞儿', t: '捷足的羁客' },
    { k: 'cyrene', n: '昔涟', t: '无瑕的真我' },
    { k: 'trailblazer-caelus', n: '开拓者·穹', t: '创世的著者' }
  ];

  var MAX_TILT = 13;          // 资料值
  var STORE_KEY = 'amphoreus.tarotcards.stars';
  var STAR_PATH = 'M12 2.6l2.9 5.9 6.5.95-4.7 4.6 1.1 6.5L12 17.5l-5.8 3.05 1.1-6.5-4.7-4.6 6.5-.95z';

  var lit = load();
  var grid = document.getElementById('grid');
  var overlay = document.getElementById('overlay');
  var stage = document.getElementById('stage');

  function load() {
    try {
      var raw = JSON.parse(localStorage.getItem(STORE_KEY) || '{}');
      return raw && typeof raw === 'object' ? raw : {};
    } catch (e) { return {}; }
  }
  function save() {
    try { localStorage.setItem(STORE_KEY, JSON.stringify(lit)); } catch (e) { /* 隐私模式下忽略 */ }
  }
  function starsOf(k) {
    var v = Number(lit[k]) || 0;
    return Math.max(0, Math.min(5, v));
  }

  var pct = function (v) { return (v * 100).toFixed(3) + '%'; };

  function starBar(k) {
    var on = starsOf(k);
    var out = '<div class="starbar" data-k="' + k + '" role="group" aria-label="章节点亮">';
    for (var i = 0; i < 5; i++) {
      out += '<button class="star' + (i < on ? ' on' : '') + '" data-i="' + (i + 1) + '"' +
        ' aria-label="点亮第 ' + (i + 1) + ' 个章节" aria-pressed="' + (i < on) + '">' +
        '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + STAR_PATH + '"/></svg></button>';
    }
    return out + '</div>';
  }

  function cardHTML(c, i, eager) {
    var g = GEO[c.k];
    if (!g) return '';
    var box = g.c, lz = eager ? '' : ' loading="lazy"';
    var base = 'assets/layers/' + c.k;
    return '' +
      '<div class="hcard" data-k="' + c.k + '" tabindex="0" role="button"' +
      ' aria-label="' + c.n + '「' + c.t + '」闪卡，点击放大" style="aspect-ratio:768/' + g.h + '">' +
        '<div class="sway"><div class="tilt">' +
          '<img class="l back" src="' + base + '-back.webp" alt="" decoding="async"' + lz + '>' +
          '<img class="l front" src="' + base + '-front.webp" alt="' + c.n + '「' + c.t + '」卡面" decoding="async"' + lz + '>' +
          '<div class="crestw"><img src="' + base + '-crest.webp" alt="" decoding="async"' + lz +
            ' style="left:' + pct(box[0]) + ';top:' + pct(box[1]) + ';width:' + pct(box[2]) + ';height:' + pct(box[3]) + '"></div>' +
          '<div class="l foil"></div><div class="l spark"></div><div class="l glare"></div><div class="l rim"></div>' +
          '<div class="spark-once"></div>' +
          starBar(c.k) +
        '</div></div>' +
      '</div>';
  }

  grid.innerHTML = CARDS.map(function (c, i) {
    return '<div class="slot" style="--i:' + i + '">' + cardHTML(c, i, i < 4) +
      '<div class="cap"><div class="no">N°' + String(i).padStart(2, '0') + '</div>' +
      '<div class="nm">' + c.n + '<small>' + c.t + '</small></div>' +
      '<span class="lit-n" data-lit="' + c.k + '"></span></div></div>';
  }).join('');

  // ---------- 点亮状态 ----------
  function paint(card) {
    var k = card.dataset.k, n = starsOf(k);
    card.style.setProperty('--lit', (n / 5).toFixed(2));
    card.classList.toggle('full', n >= 5);
    card.querySelectorAll('.star').forEach(function (b, idx) {
      var on = idx < n;
      b.classList.toggle('on', on);
      b.setAttribute('aria-pressed', String(on));
    });
    var label = card.parentElement.querySelector('[data-lit]');
    if (label) label.textContent = n === 0 ? '未点亮章节' : '已点亮 ' + n + '/5 章' + (n >= 5 ? ' · 火种已燃' : '');
  }

  function setStars(card, n) {
    var k = card.dataset.k;
    var prev = starsOf(k);
    lit[k] = n; save();
    paint(card);
    if (n === 5 && prev < 5) {
      card.classList.remove('ignite');
      void card.offsetWidth;             // 重排以重启动画
      card.classList.add('ignite');
    }
  }

  grid.addEventListener('click', function (e) {
    var star = e.target.closest('.star');
    if (star) {
      e.stopPropagation();
      var card = star.closest('.hcard');
      var want = Number(star.dataset.i);
      // 点已点亮的星 = 回落（再点同一颗收回到上一档）
      setStars(card, starsOf(card.dataset.k) === want ? want - 1 : want);
      return;
    }
    var c = e.target.closest('.hcard');
    if (c) openOverlay(c.dataset.k);
  });

  grid.addEventListener('keydown', function (e) {
    if (e.key !== 'Enter' && e.key !== ' ') return;
    var c = e.target.closest('.hcard');
    if (!c) return;
    e.preventDefault();
    openOverlay(c.dataset.k);
  });

  // ---------- 倾斜与箔光 ----------
  var ro = new ResizeObserver(function (entries) {
    entries.forEach(function (en) { en.target.style.setProperty('--u', (en.contentRect.width / 100) + 'px'); });
  });
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (en) { en.target.classList.toggle('still', !en.isIntersecting); });
  }, { rootMargin: '90px' });

  function bindTilt(card) {
    var raf = 0, cx = 0, cy = 0;
    ro.observe(card);
    io.observe(card);
    function apply() {
      raf = 0;
      var r = card.getBoundingClientRect();          // 每帧至多读一次
      var px = (cx - r.left) / r.width, py = (cy - r.top) / r.height;
      var dx = (px - 0.5) * 2, dy = (py - 0.5) * 2;
      card.style.setProperty('--ry', (dx * MAX_TILT) + 'deg');
      card.style.setProperty('--rx', (-dy * MAX_TILT) + 'deg');
      card.style.setProperty('--dx', dx.toFixed(3));
      card.style.setProperty('--dy', dy.toFixed(3));
      card.style.setProperty('--mx', (px * 100) + '%');
      card.style.setProperty('--my', (py * 100) + '%');
      card.style.setProperty('--fx', (30 + dx * 55) + '%');
      card.style.setProperty('--fy', (30 + dy * 55) + '%');
      card.style.setProperty('--o', Math.min(1, Math.hypot(dx, dy) * 1.2 + 0.12).toFixed(3));
    }
    card.addEventListener('pointermove', function (e) {
      if (document.body.classList.contains('explode')) return;
      cx = e.clientX; cy = e.clientY;
      card.classList.add('live');
      if (!raf) raf = requestAnimationFrame(apply);
    });
    card.addEventListener('pointerleave', function () {
      if (raf) { cancelAnimationFrame(raf); raf = 0; }
      card.classList.remove('live');
      ['--rx', '--ry', '--dx', '--dy', '--o'].forEach(function (v) { card.style.removeProperty(v); });
    });
  }

  grid.querySelectorAll('.hcard').forEach(function (card) {
    bindTilt(card);
    paint(card);
  });

  // ---------- 放大 ----------
  function openOverlay(k) {
    var card = grid.querySelector('.hcard[data-k="' + k + '"]');
    var item = CARDS.filter(function (c) { return c.k === k; })[0];
    if (!card || !item) return;
    stage.innerHTML = cardHTML(item, 0, true) +
      '<div class="cap" style="text-align:center;color:#fff"><div class="nm" style="color:#fff">' +
      item.n + '<small style="color:#ffd873">' + item.t + '</small></div></div>';
    var clone = stage.querySelector('.hcard');
    clone.style.cursor = 'default';
    bindTilt(clone);
    paint(clone);
    clone.addEventListener('click', function (e) {
      var star = e.target.closest('.star');
      if (star) {
        e.stopPropagation();
        var want = Number(star.dataset.i);
        setStars(clone, starsOf(k) === want ? want - 1 : want);
        // 同步网格里的同款卡
        var origin = grid.querySelector('.hcard[data-k="' + k + '"]');
        if (origin) { lit[k] = starsOf(k); paint(origin); }
        save();
        return;
      }
      e.stopPropagation();
    });
    overlay.classList.add('on');
  }
  function closeOverlay() { overlay.classList.remove('on'); stage.innerHTML = ''; }
  overlay.addEventListener('click', function (e) { if (e.target === overlay) closeOverlay(); });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') closeOverlay(); });

  // ---------- 工具按钮 ----------
  var eb = document.getElementById('explodeBtn');
  eb.addEventListener('click', function () {
    var on = document.body.classList.toggle('explode');
    eb.classList.toggle('on', on);
    eb.setAttribute('aria-pressed', String(on));
  });
  document.getElementById('resetBtn').addEventListener('click', function () {
    lit = {}; save();
    grid.querySelectorAll('.hcard').forEach(paint);
  });
  document.getElementById('allBtn').addEventListener('click', function () {
    CARDS.forEach(function (c) { lit[c.k] = 5; });
    save();
    grid.querySelectorAll('.hcard').forEach(function (card) {
      card.classList.remove('ignite'); void card.offsetWidth; card.classList.add('ignite');
      paint(card);
    });
  });

  window.__CARDS_READY__ = CARDS.length;
})();
