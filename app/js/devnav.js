// 开发预览用 state 切换条（不影响渲染数据，仅改 URL 参数）
const STATES = [
  ['entrance', '入口'], ['catalog', '主界面'], ['bookletCover', '册封页'],
  ['bookletPage', '册页'], ['star', '星'], ['talk', '对话'],
  ['mail', '邮件'], ['reward', '奖励'], ['wikiDialog', '图鉴'], ['wikiError', '图鉴错误'],
];

export function mountDevNav() {
  if (document.getElementById('devnav')) return;
  const params = new URLSearchParams(location.search);
  const cur = params.get('state') || '';
  if (params.get('dev') === '1') document.body.classList.add('dev-on');
  const nav = document.createElement('nav');
  nav.id = 'devnav';
  nav.innerHTML = STATES.map(([id, label]) =>
    `<a href="?state=${id}" class="${id === cur ? 'on' : ''}">${label}<i>${id}</i></a>`).join('');
  document.body.appendChild(nav);
}

if (document.readyState === 'loading') addEventListener('DOMContentLoaded', mountDevNav);
else mountDevNav();
