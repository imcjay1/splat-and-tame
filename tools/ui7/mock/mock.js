// Paintbox mockups. Usage: mock.html?screen=hud&form=phone|desktop[&zones=1]
// Sizes are DESIGN px: phone 844 x 390 at scale 1, desktop 1280 x 720 shown at scale 1.5 (1920 x 1080).
const Q = new URLSearchParams(location.search);
const FORM = Q.get('form') || 'desktop';
const SCREEN = Q.get('screen') || 'hud';
const ZONES = Q.get('zones') === '1';
const P = FORM === 'phone';
const W = P ? 844 : 1280, H = P ? 390 : 720;
const ICONS = Q.get('icons') || '../../../assets/ui7/icons/';
const PETS = Q.get('pets') || '';
const BG = Q.get('bg') || '';
const pick = (p, d) => (P ? p : d);
const root = document.getElementById('root');
root.style.width = W + 'px'; root.style.height = H + 'px';
root.style.transform = `scale(${P ? 1 : 1.5})`;

const ic = (n, s, extra = '') => `<img src="${ICONS}${n}.png" width="${s}" height="${s}" style="${extra}">`;
const pet = (n, s, extra = '') => `<img src="${PETS}${n}.png" width="${s}" height="${s}" style="${extra}">`;
const robux = (s) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><path d="M12 1.5l9 5.2v10.6l-9 5.2-9-5.2V6.7z" fill="#1B1D42"/><path d="M12 5.2l5.8 3.4v6.8L12 18.8l-5.8-3.4V8.6z" fill="#FFE76A"/><rect x="9.6" y="9.6" width="4.8" height="4.8" fill="#1B1D42"/></svg>`;

function btn(variant, label, o = {}) {
  const h = o.h || pick(52, 48), fs = o.fs || pick(20, 20);
  const ink = variant === 'gold' || variant === 'paperr';
  return `<div class="blk btn ${variant} ${o.cls || ''}" style="height:${h + 6}px;${o.w ? `width:${o.w}px;` : ''}${o.style || ''}"><div class="f" style="font-size:${fs}px">${o.pre || ''}<span class="lbl ${ink ? '' : 's'} nowrap">${label}</span>${o.post || ''}</div></div>`;
}
function chip(variant, html, o = {}) {
  const h = o.h || pick(26, 28);
  return `<div class="blk chip ${variant}" style="height:${h + 3}px;${o.style || ''}"><div class="f" style="font-size:${o.fs || pick(13, 14)}px;${variant === 'paperr' ? 'color:var(--ink)' : ''}">${html}</div></div>`;
}
function bar(variant, ratio, text, o = {}) {
  return `<div class="bar ${variant} ${o.dark ? 'dark' : ''}" style="flex:none;height:${o.h || 22}px;${o.style || ''}"><i style="width:${Math.round(ratio * 100)}%"></i><b style="font-size:${o.fs || 12}px;${o.dark ? 'color:#fff' : ''}">${text || ''}</b></div>`;
}
function hudBtn(variant, icon, cap, o = {}) {
  const s = o.s || pick(56, 68);
  return `<div class="blk hb ${variant} ${o.lock ? 'lock' : ''}" style="width:${s}px;height:${s + 5}px;${o.style || ''}"><div class="f">${ic(icon, Math.round(s * 0.66), 'margin-top:-3px')}${cap ? `<div class="cap" style="font-size:${pick(10, 11)}px">${cap}</div>` : ''}</div>
  ${o.badge ? `<div class="badge" style="right:-8px;top:-8px">${o.badge}</div>` : ''}
  ${o.lock ? `<div class="abs" style="right:-8px;top:-9px">${ic('lock', pick(24, 28))}</div>` : ''}</div>`;
}
function panel(feature, variant, title, icon, bodyHtml, o = {}) {
  const pw = o.w || pick(756, 896), ph = o.h || pick(316, 516);
  const hh = pick(46, 68), is = pick(40, 56), cs = pick(42, 52);
  const x = Math.round((W - pw) / 2), y = (P && !o.h ? 62 : Math.round((H - ph) / 2) + (o.dy || 0));
  return `<div class="blk panel" style="left:${x}px;top:${y}px;width:${pw}px;height:${ph}px"><div class="f">
    <div class="hdr ${variant}" style="height:${hh}px">
      <div style="margin-top:${-pick(4, 6)}px;margin-left:-2px;filter:drop-shadow(0 3px 0 rgba(27,29,66,.35))">${ic(icon, is)}</div>
      <div class="ttl" style="font-size:${pick(26, 34)}px">${title}</div><div class="sp"></div>${o.headerRight || ''}
      ${o.noClose ? '' : `<div class="blk btn red" style="--r:12px;width:${cs}px;height:${cs - 6}px;--e:5px"><div class="f" style="padding:0">${ic('close', cs - 20)}</div></div>`}
    </div>
    <div class="body" style="padding:${pick(9, 16)}px;gap:${pick(8, 12)}px">${bodyHtml}</div>
  </div></div>`;
}
const world = (dim) => `<div class="world" style="background-image:url('${BG}')"></div>${dim ? '<div class="scrim"></div>' : ''}`;

// Roblox's own chrome, drawn so the mock shows what we must stay clear of.
function robloxChrome() {
  const s = pick(40, 44), y = pick(8, 10);
  const pill = (x, w, inner) => `<div class="abs" style="left:${x}px;top:${y}px;width:${w}px;height:${s}px;border-radius:${s / 2}px;background:rgba(18,18,21,.86);display:flex;align-items:center;justify-content:space-evenly">${inner}</div>`;
  const g = (d) => `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round">${d}</svg>`;
  let h = pill(pick(52, 14), s, `<div style="width:18px;height:18px;background:#fff;transform:rotate(14deg);border-radius:3px"><div style="width:6px;height:6px;background:#121215;margin:6px"></div></div>`);
  h += pill(pick(52, 14) + s + 8, s * 2 + 8, g('<path d="M4 7h16M4 12h16M4 17h16"/>') + g('<path d="M4 5h16v11H9l-5 4z"/>'));
  if (P) { // touch controls: thumbstick zone and jump button
    h += `<div class="abs" style="left:54px;bottom:30px;width:112px;height:112px;border-radius:50%;background:rgba(255,255,255,.16);border:2px solid rgba(255,255,255,.35)"><div style="width:46px;height:46px;border-radius:50%;background:rgba(255,255,255,.38);margin:31px"></div></div>`;
    h += `<div class="abs" style="right:44px;bottom:34px;width:84px;height:84px;border-radius:50%;background:rgba(255,255,255,.16);border:2px solid rgba(255,255,255,.4);display:flex;align-items:center;justify-content:center">${g('<path d="M12 19V6M6 12l6-6 6 6"/>')}</div>`;
  }
  if (ZONES) {
    h += `<div class="keepout" style="left:0;top:0;right:0;height:${pick(56, 58)}px"></div><div class="note" style="left:${pick(240, 180)}px;top:${pick(20, 22)}px">Roblox top bar row: nothing of ours</div>`;
    if (P) {
      h += `<div class="keepout" style="left:0;bottom:0;width:220px;height:200px"></div><div class="note" style="left:8px;bottom:204px">thumbstick</div>`;
      h += `<div class="keepout" style="right:0;bottom:0;width:180px;height:180px"></div><div class="note" style="right:8px;bottom:184px">jump</div>`;
    }
  }
  return h;
}

// ---------------------------------------------------------------- HUD
function coinPlate(x, y, value, o = {}) {
  const w = pick(196, 250), h = pick(46, 56);
  return `<div class="abs" style="left:${x - w / 2}px;top:${y}px;width:${w}px">
    <div class="blk plate" style="height:${h + 5}px;--r:${pick(16, 18)}px"><div class="f" style="display:flex;align-items:center;justify-content:center;padding-left:${pick(34, 44)}px;padding-right:10px;gap:8px">
      <div class="t-hero" style="font-size:${pick(30, 38)}px;color:#FFD84D;-webkit-text-stroke:5px #0D0E24;paint-order:stroke fill;padding-top:5px">${value}</div>
      ${chip('green', '+14/s', { fs: pick(12, 13), h: pick(22, 24), style: '--label:var(--ink)' })}
    </div></div>
    <div class="abs" style="left:${pick(-14, -18)}px;top:${pick(-8, -9)}px;filter:drop-shadow(0 3px 0 rgba(13,14,36,.5))">${ic('coin', pick(58, 72))}</div>
    ${o.under || ''}
  </div>`;
}
function stageStrip(right, y, o = {}) {
  const w = pick(232, 300), h = pick(50, 58);
  return `<div class="abs" style="right:${right}px;top:${y}px;width:${w}px">
    <div class="blk plate" style="height:${h + 5}px"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 10px 0 6px">
      <div class="blk meadow" style="--r:12px;--e:3px;width:${h - 14}px;height:${h - 11}px;flex:none"><div class="f t-hero" style="display:flex;align-items:center;justify-content:center;font-size:${pick(20, 24)}px;color:#fff;-webkit-text-stroke:4px var(--ink);paint-order:stroke fill;padding-top:3px">2</div></div>
      <div style="flex:1;min-width:0">
        <div class="t-display" style="font-size:${pick(16, 19)}px;color:#fff">Clover Steps</div>
        <div style="display:flex;gap:3px;margin-top:${pick(4, 5)}px">${Array.from({ length: 20 }, (_, i) => `<div style="flex:1;height:${pick(6, 7)}px;border-radius:2px;background:${i < 1 ? '#8EE06C' : i === 1 ? '#FFD84D' : 'rgba(255,255,255,.16)'}"></div>`).join('')}</div>
      </div>
    </div></div>
    <div style="display:flex;justify-content:flex-end;margin-top:${pick(5, 6)}px">${chip('gold', `${ic('lock', pick(16, 18))}<span>Next gate 1.9K</span><span style="opacity:.55">|</span><span>Free egg in 3 stages</span>`, { fs: pick(11, 13), h: pick(24, 26) })}</div>
  </div>`;
}
function objective(x, y, w) {
  const h = pick(40, 48);
  return `<div class="abs blk plate" style="left:${x}px;top:${y}px;width:${w}px;height:${h + 5}px"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 12px 0 6px">
    <div class="blk gold" style="--r:10px;--e:3px;width:${h - 12}px;height:${h - 9}px;flex:none"><div class="f" style="display:flex;align-items:center;justify-content:center">${ic('star', h - 22)}</div></div>
    <div style="min-width:0"><div class="t-display nowrap" style="font-size:${pick(15, 18)}px;color:#fff">Follow the arrow</div>
    <div class="nowrap" style="font-size:${pick(11, 13)}px;color:#FFD84D;margin-top:1px">Paint Power unlocks at Clover Steps</div></div>
  </div></div>`;
}
function questCard(x, y, w) {
  const row = (t, a, b, done) => `<div style="display:flex;align-items:center;gap:8px;margin-top:7px"><div style="flex:1;min-width:0"><div class="nowrap" style="font-size:13px;color:#fff;display:flex;justify-content:space-between"><span>${t}</span><span style="color:${done ? '#8BEF5A' : '#C9CCE8'}">${done ? 'Claim' : a + ' / ' + b}</span></div>
    <div style="height:7px;border-radius:4px;background:rgba(255,255,255,.14);margin-top:3px;overflow:hidden"><div style="width:${Math.min(1, a / b) * 100}%;height:100%;background:${done ? '#8BEF5A' : '#FFB45C'}"></div></div></div></div>`;
  return `<div class="abs blk plate" style="left:${x}px;top:${y}px;width:${w}px"><div class="f" style="padding:9px 12px 11px">
    <div style="display:flex;align-items:center;gap:6px">${ic('quests', 24)}<span class="t-display" style="font-size:16px;color:#fff">Quests</span><span style="flex:1"></span><span style="font-size:12px;color:#C9CCE8">1 of 9</span></div>
    ${row('Tame a Rare or better', 0, 1)}${row('Tame 2 in the Golden Flock', 0, 2)}${row('Earn 570 coins', 570, 570, true)}
  </div></div>`;
}
function xpBar(o = {}) {
  const w = pick(280, 400), h = pick(20, 24), bs = pick(40, 48);
  return `<div class="abs" style="left:${(W - w) / 2}px;bottom:${pick(10, 14)}px;width:${w}px;height:${bs}px">
    <div class="abs" style="left:${bs - 10}px;right:0;top:${(bs - h) / 2}px">${bar('violet', 0.24, '82 / 348 XP', { dark: true, h, fs: pick(11, 12) })}</div>
    <div class="abs blk violet" style="left:0;top:0;width:${bs}px;height:${bs}px;--r:12px;--e:4px"><div class="f" style="display:flex;flex-direction:column;align-items:center;justify-content:center"><div class="t-hero" style="font-size:${pick(22, 27)}px;color:#fff;-webkit-text-stroke:5px var(--ink);paint-order:stroke fill;padding-top:4px">3</div></div></div>
    ${o.badge ? `<div class="badge" style="left:${bs - 12}px;top:-8px">2</div>` : ''}
  </div>`;
}
function tipPill(text, icon = 'stat_firerate') {
  const h = pick(36, 42);
  return `<div class="abs" style="left:0;right:0;bottom:${pick(60, 76)}px;display:flex;justify-content:center"><div class="blk plate" style="height:${h + 5}px;--r:999px"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 16px 0 8px;border-radius:999px">${ic(icon, h - 8)}<span class="t-display" style="font-size:${pick(15, 18)}px;color:#fff">${text}</span></div></div></div>`;
}
function rail(o = {}) {
  // main rail: the six things a player opens all session. 3 x 2 on phones (above the thumbstick), 2 x 3 on desktop.
  const s = pick(54, 68), g = pick(6, 10);
  const items = [['orange', 'quests', 'Quests', {}], ['pink', 'pets', 'Pets', { badge: o.petBadge }], ['violet', 'skills', 'Skills', o.skillsLocked ? { lock: 1 } : { badge: 2 }],
    ['blue', 'index', 'Index', {}], ['green', 'map', 'Map', { lock: 1 }], ['gold', 'shop', 'Shop', {}]];
  const cols = pick(3, 2);
  const x0 = pick(10, 16), y0 = pick(66, 304);
  return items.map((it, i) => {
    const lock = it[3].lock; const v = lock ? 'grey' : it[0];
    return `<div class="abs" style="left:${x0 + (i % cols) * (s + g)}px;top:${y0 + Math.floor(i / cols) * (s + 5 + g)}px">${hudBtn(v, it[1], it[2], { ...it[3], s })}</div>`;
  }).join('');
}
function utility() {
  // utility row: low-frequency buttons, smaller, no captions on phones. Desktop bottom-right; phone under the strip.
  const s = pick(44, 52), g = pick(6, 8);
  const items = [['red', 'daily', { badge: '!' }], ['teal', 'goals', {}], ['grey', 'rebirth', { lock: 1 }], ['paperr', 'settings', {}]];
  const list = P ? [...items, ['blue', 'stat_xp', { players: 1 }]] : items;
  const total = list.length * s + (list.length - 1) * g;
  const x0 = W - pick(10, 16) - total, y0 = pick(158, H - 16 - s - 5);
  return list.map((it, i) => `<div class="abs" style="left:${x0 + i * (s + g)}px;top:${y0}px">${it[2].players
    ? `<div class="blk hb blue" style="width:${s}px;height:${s + 5}px"><div class="f"><svg width="26" height="26" viewBox="0 0 24 24"><g fill="#fff" stroke="#1B1D42" stroke-width="2"><rect x="3" y="12" width="5" height="9" rx="1"/><rect x="9.5" y="5" width="5" height="16" rx="1"/><rect x="16" y="9" width="5" height="12" rx="1"/></g></svg></div></div>`
    : hudBtn(it[0], it[1], '', { ...it[2], s })}</div>`).join('');
}
function hud(o = {}) {
  let h = '';
  const top = pick(62, 72);
  h += coinPlate(W / 2, top, o.coins || '2.5K');
  h += stageStrip(pick(10, 16), top);
  if (P) {
    h += objective(W / 2 - 150, top + 58, 300);
  } else {
    h += objective(16, top, 330);
    h += questCard(16, top + 62, 250);
  }
  h += rail(o);
  h += utility();
  h += xpBar({ badge: true });
  if (o.tip) h += tipPill(o.tip);
  return h;
}

// ---------------------------------------------------------------- screens
const S = {};

S.hud = () => world(false) + robloxChrome() + hud({ tip: 'Buy Fire Rate at the stand' }) +
  (ZONES ? `<div class="note" style="right:${pick(10, 16)}px;top:${pick(214, 170)}px">${P ? 'utility row + players (touch only)' : 'our own player list opens here on Tab'}</div>` : '');

S.toast = () => {
  const top = pick(62, 72);
  const th = pick(40, 46);
  const t = (cls, icon, html, o = {}) => `<div class="blk plate" style="height:${th + 4}px;--e:4px;--r:14px;${o.style || ''}"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 14px 0 6px">
    ${icon}<span class="nowrap" style="font-size:${pick(14, 16)}px;color:#fff">${html}</span>${o.count ? `<span class="blk chip gold" style="height:23px;margin-left:2px"><span class="f" style="font-size:12px;padding:0 6px">x${o.count}</span></span>` : ''}</div></div>`;
  let h = world(false) + robloxChrome() + hud({ coins: '2.6K' });
  // the one live toast slot: directly under the objective, top centre
  h += `<div class="abs" style="left:0;right:0;top:${top + pick(112, 70)}px;display:flex;justify-content:center">${t('', pet('Clovertoe', th - 4), `<span style="color:#7CC6FF">Clovertoe</span> collected`, { count: 3 })}</div>`;
  // spec strip (not live UI): the four tones, shown once so builders can match them
  const tones = [[t('', ic('check', th - 12), 'Quest complete: Earn 570 coins'), 'Done'], [t('', ic('coin', th - 10), '<span style="color:#FFD84D">+191</span> coins'), 'Reward'],
    [t('', ic('clock', th - 12), '<span style="color:#FFB45C">Golden Flock</span> in 0:30'), 'Timer'], [t('', ic('lock', th - 12), 'Reach level 3 to open Skills'), 'Locked']];
  if (!P) {
    const sw = 1150, sh = 116;
    h += `<div class="abs blk panel" style="left:${(W - sw) / 2}px;bottom:62px;width:${sw}px;height:104px;--r:20px"><div class="f" style="flex-direction:row;align-items:center;justify-content:center;gap:14px;padding:0 10px">
      ${tones.map((x) => `<div style="text-align:center">${x[0]}<div class="faint label-u" style="font-size:11px;margin-top:6px">${x[1]}</div></div>`).join('')}</div></div>`;
  }
  h += `<div class="note" style="left:50%;transform:translateX(-50%);top:${top + pick(160, 124)}px">One toast row, top centre. Repeats merge into a count; the rest wait.</div>`;
  return h;
};

S.stage = () => {
  // The gate moment, beat 1 of 3. HUD is hidden except the coin plate (the reward flies there).
  const cw = pick(500, 700), ch = pick(198, 300);
  const x = (W - cw) / 2, y = pick(122, (H - ch) / 2 - 6);
  let h = world(false) + `<div class="abs" style="inset:0;background:radial-gradient(ellipse at 50% 48%,rgba(16,18,43,.10),rgba(16,18,43,.55))"></div>` + robloxChrome();
  h += coinPlate(W / 2, pick(62, 72), '2.5K');
  h += `<div class="rays" style="left:${W / 2 - pick(330, 460)}px;top:${H / 2 - pick(330, 470)}px;width:${pick(660, 920)}px;height:${pick(660, 920)}px"></div>`;
  h += `<div class="abs blk meadow shadow" style="left:${x}px;top:${y}px;width:${cw}px;height:${ch}px;--r:24px;--ol:5px;--e:8px"><div class="f" style="overflow:hidden">
      <div class="burst"></div>
      <div class="abs" style="left:0;right:0;top:${pick(10, 20)}px;text-align:center"><span class="blk chip gold" style="height:${pick(27, 31)}px"><span class="f label-u" style="font-size:${pick(12, 14)}px;padding:0 12px">Gate open</span></span></div>
      <div class="abs t-hero" style="left:0;right:0;top:${pick(42, 68)}px;text-align:center;font-size:${pick(46, 70)}px;color:#fff;-webkit-text-stroke:${pick(9, 11)}px var(--ink);paint-order:stroke fill;text-shadow:0 5px 0 var(--ink)">Clover Steps</div>
      <div class="abs" style="left:0;right:0;top:${pick(92, 148)}px;text-align:center;font-size:${pick(15, 19)}px;color:#fff;-webkit-text-stroke:4px var(--ink);paint-order:stroke fill">Puffmeadow &nbsp;•&nbsp; Stage 2 of 20</div>
      <div class="abs" style="left:0;right:0;bottom:${pick(12, 26)}px;display:flex;justify-content:center;gap:${pick(10, 14)}px">
        <div class="blk card" style="height:${pick(57, 73)}px"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 16px 0 8px">${ic('coin', pick(38, 50))}<div><div class="t-hero" style="font-size:${pick(22, 28)}px;color:var(--ink);padding-top:3px">+191</div><div class="faint" style="font-size:${pick(10, 12)}px;margin-top:-2px">GATE REWARD</div></div></div></div>
        <div class="blk card" style="height:${pick(57, 73)}px"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 16px 0 8px">${ic('quests', pick(38, 50))}<div><div class="t-display" style="font-size:${pick(16, 20)}px">Quests</div><div class="on orange" style="font-size:${pick(10, 12)}px">UNLOCKED</div></div></div></div>
        <div class="blk card" style="height:${pick(57, 73)}px"><div class="f" style="display:flex;align-items:center;gap:8px;padding:0 16px 0 8px">${ic('clock', pick(38, 50))}<div><div class="t-display" style="font-size:${pick(16, 20)}px">Away earnings</div><div class="on teal" style="font-size:${pick(10, 12)}px">UNLOCKED</div></div></div></div>
      </div>
    </div>
    <div class="abs" style="left:${pick(-26, -34)}px;top:${pick(-26, -34)}px"><div class="blk gold" style="--r:18px;--ol:5px;--e:6px;width:${pick(72, 92)}px;height:${pick(78, 98)}px;transform:rotate(-6deg)"><div class="f t-hero" style="display:flex;align-items:center;justify-content:center;font-size:${pick(44, 58)}px;color:#fff;-webkit-text-stroke:8px var(--ink);paint-order:stroke fill;padding-top:6px">2</div></div></div>
  </div>`;
  // beat pips + hint: the moment is ONE queue item with three beats
  h += `<div class="abs" style="left:0;right:0;top:${y + ch + pick(14, 26)}px;display:flex;flex-direction:column;align-items:center;gap:${pick(6, 8)}px">
    <div style="display:flex;gap:8px">${[1, 0, 0].map((a) => `<div style="width:${a ? 28 : 12}px;height:12px;border-radius:6px;border:3px solid var(--ink);background:${a ? '#FFD84D' : '#fff'}"></div>`).join('')}</div>
    <div style="font-size:${pick(13, 15)}px;color:#fff;-webkit-text-stroke:4px var(--ink);paint-order:stroke fill">Tap to continue &nbsp;•&nbsp; Next: Quests</div></div>`;
  return h;
};

S.welcome = () => {
  const cw = pick(560, 500), ch = pick(304, 452);
  const hh = pick(48, 60);
  const body = `<div style="flex:1;display:flex;${P ? 'flex-direction:row;gap:14px;align-items:stretch' : 'flex-direction:column;gap:12px'}">
    <div class="well" style="${P ? 'width:196px' : 'height:136px'};flex:none;background:linear-gradient(180deg,#BDF3EA,#E9FBF6)"><div class="burst" style="opacity:.9"></div>
      <div class="abs" style="left:50%;top:50%;transform:translate(-50%,-52%)">${ic('pen', pick(120, 120))}</div>
      <div class="abs" style="left:${pick(8, 118)}px;top:${pick(6, 8)}px">${pet('Puffram', pick(64, 70))}</div>
      <div class="abs" style="right:${pick(6, 118)}px;bottom:${pick(4, 2)}px">${pet('Clovertoe', pick(58, 64))}</div>
      <div class="abs" style="right:${pick(10, 150)}px;top:${pick(10, 12)}px">${ic('stat_coins', pick(40, 46))}</div>
    </div>
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:space-between;min-width:0">
      <div style="text-align:center;font-size:${pick(14, 17)}px" class="soft nowrap">Your pen kept earning while you were away</div>
      <div style="display:flex;align-items:center;gap:8px">${ic('coin', pick(50, 58))}<div class="t-hero on gold" style="font-size:${pick(48, 58)}px;padding-top:6px;color:#FFC928;-webkit-text-stroke:9px var(--ink);paint-order:stroke fill;text-shadow:0 4px 0 var(--ink)">+12,480</div></div>
      <div style="display:flex;gap:8px">${chip('teal', `${ic('clock', 18)} Away 1h 42m`)}${chip('paperr', 'Earns for up to 2h')}</div>
      ${btn('green', 'Collect', { w: pick(270, 440), h: pick(50, 56), fs: pick(22, 24) })}
    </div></div>`;
  return world(true) + robloxChrome() + (P ? '' : coinPlate(W / 2, pick(62, 72), '2.5K')) +
    `<div class="rays" style="opacity:.5;left:${W / 2 - 420}px;top:${H / 2 - 420}px;width:840px;height:840px"></div>` +
    panel('offline', 'teal', 'Welcome back!', 'clock', body, { w: cw, h: ch, dy: pick(26, 34), noClose: true });
};

// ---- skill tree
const NODES = [ // id, tier (1..6, left to right), lane (1..3), icon, state, rank, max, gate
  ['HeavyPaint', 1, 2, 'node_heavypaint', 'max', 5, 5], ['QuickTrigger', 2, 1, 'node_quicktrigger', 'own', 3, 5], ['LongBarrel', 2, 3, 'node_longbarrel', 'own', 2, 5],
  ['SplatCrit', 3, 1, 'node_splatcrit', 'open', 0, 5], ['ThickPaint', 3, 3, 'node_thickpaint', 'lock', 0, 5, 'Lv 12'],
  ['BigSplat', 4, 1, 'node_bigsplat', 'lock', 0, 5, 'Lv 16'], ['Splash', 4, 3, 'node_splash', 'lock', 0, 5, 'Lv 20'],
  ['RapidFire', 5, 2, 'node_rapidfire', 'lock', 0, 5, 'Lv 26'], ['Overcharge', 6, 2, 'node_overcharge', 'lock', 0, 1, 'Stage 30'],
];
const LINKS = [['HeavyPaint', 'QuickTrigger', 1], ['HeavyPaint', 'LongBarrel', 1], ['QuickTrigger', 'SplatCrit', 1], ['LongBarrel', 'ThickPaint', 0], ['SplatCrit', 'BigSplat', 0], ['ThickPaint', 'Splash', 0], ['BigSplat', 'RapidFire', 0], ['Splash', 'Overcharge', 0], ['RapidFire', 'Overcharge', 0]];
function treeBoard(bw, bh) {
  const ns = pick(48, 76), cs = pick(60, 96), labelH = pick(16, 24);
  const padX = pick(10, 18);
  const colW = (bw - padX * 2 - cs) / 5; // tiers 1..5 share, capstone takes the last cs
  const laneH = (bh - labelH - pick(14, 20)) / 3;
  const pos = {};
  NODES.forEach((n) => {
    const s = n[1] === 6 ? cs : ns;
    const cx = n[1] === 6 ? bw - padX - cs / 2 : padX + colW * (n[1] - 1) + colW / 2;
    const cy = labelH + pick(4, 8) + laneH * (n[2] - 1) + laneH / 2;
    pos[n[0]] = { cx, cy, s, n };
  });
  let svg = `<svg class="abs" style="left:0;top:0" width="${bw}" height="${bh}">`;
  const path = (a, b) => { if (b.n[1] === 6 && a.n[2] !== 2) return `M${a.cx + a.s / 2 - 4} ${a.cy} H${b.cx} V${b.cy + (a.n[2] === 3 ? 1 : -1) * (b.s / 2 - 4)}`; const mx = Math.round((a.cx + a.s / 2 + b.cx - b.s / 2) / 2); return `M${a.cx + a.s / 2 - 4} ${a.cy} H${mx} V${b.cy} H${b.cx - b.s / 2 + 4}`; };
  LINKS.forEach(([a, b, on]) => {
    const d = path(pos[a], pos[b]);
    svg += `<path d="${d}" fill="none" stroke="#1B1D42" stroke-width="${pick(12, 14)}" stroke-linejoin="round"/><path d="${d}" fill="none" stroke="${on ? '#FF8A1F' : '#C9BFA6'}" stroke-width="${pick(6, 8)}" stroke-linejoin="round"/>`;
    if (on) svg += `<path d="${d}" fill="none" stroke="#FFD9A8" stroke-width="2" stroke-linejoin="round" transform="translate(0,-2)"/>`;
  });
  svg += '</svg>';
  let h = `<div class="abs dots" style="inset:0"></div><div class="abs" style="inset:0;background:linear-gradient(90deg,rgba(255,138,31,.16),rgba(255,138,31,.03))"></div>`;
  h += `<div class="abs" style="right:${pick(60, 120)}px;bottom:${pick(-30, -40)}px;opacity:.10;transform:rotate(-12deg)">${ic('branch_blaster', pick(190, 300))}</div>`;
  // tier ruler along the top: fills the board and tells the player what gates each column
  const tiers = ['Tier 1', 'Tier 2', 'Tier 3', 'Tier 4', 'Tier 5', 'Capstone'];
  tiers.forEach((t, i) => {
    const x = i === 5 ? bw - padX - cs : padX + colW * i, w = i === 5 ? cs : colW;
    h += `<div class="abs label-u" style="left:${x}px;top:${pick(5, 8)}px;width:${w}px;text-align:center;font-size:${pick(9, 11)}px;color:${i < 3 ? 'var(--on)' : 'var(--inkFaint)'}">${t}</div>`;
    if (i > 0) h += `<div class="abs" style="left:${x - 1}px;top:${labelH + 2}px;bottom:8px;border-left:2px dashed rgba(27,29,66,.13)"></div>`;
  });
  h += svg;
  Object.values(pos).forEach(({ cx, cy, s, n }) => {
    const [id, tier, , icon, st, rank, max, gate] = n;
    const sel = id === 'SplatCrit';
    const v = st === 'max' ? 'gold' : st === 'own' ? 'orange' : st === 'open' ? 'paperr' : 'grey';
    const pips = max > 1 ? `<div class="abs" style="left:0;right:0;bottom:${pick(-11, -14)}px;display:flex;justify-content:center;gap:2px">${Array.from({ length: max }, (_, i) => `<div style="width:${pick(8, 10)}px;height:${pick(7, 9)}px;border:2px solid var(--ink);border-radius:3px;background:${i < rank ? (st === 'max' ? '#FFC928' : '#FF8A1F') : '#fff'}"></div>`).join('')}</div>` : '';
    h += `<div class="abs" style="left:${cx - s / 2}px;top:${cy - s / 2 - 3}px;width:${s}px">
      ${sel ? `<div class="abs" style="inset:${pick(-7, -9)}px;bottom:${pick(-12, -14)}px;border:${pick(3, 4)}px solid #2F9BFF;border-radius:${pick(18, 22)}px;box-shadow:0 0 0 3px #fff, 0 0 18px rgba(47,155,255,.9)"></div>` : ''}
      <div class="blk ${v} orange-o" style="--r:${pick(14, 18)}px;--ol:${tier === 6 ? 5 : pick(3, 4)}px;--e:${pick(4, 5)}px;height:${s + 5}px;${st === 'open' ? '--edge:#F06A00;' : ''}"><div class="f" style="display:flex;align-items:center;justify-content:center;${st === 'open' ? 'background:#fff;box-shadow:inset 0 0 0 3px #FFB45C;' : ''}">
        ${ic(icon, Math.round(s * 0.74), st === 'lock' ? 'filter:brightness(.52) saturate(.3);opacity:.8' : '')}</div></div>
      ${st === 'lock' ? `<div class="abs" style="left:50%;transform:translateX(-50%);bottom:${pick(-12, -14)}px">${chip('paperr', `${ic('lock', pick(12, 14))}${gate}`, { fs: pick(10, 12), h: pick(18, 22) })}</div>` : pips}
      ${st === 'max' ? `<div class="abs" style="right:${pick(-10, -12)}px;top:${pick(-12, -14)}px">${ic('star', pick(26, 32))}</div>` : ''}
      ${st === 'open' ? `<div class="badge" style="right:-9px;top:-10px;background:#4FD136;font-size:15px;width:24px;height:24px;padding:0">+</div>` : ''}
      ${tier === 6 ? `<div class="abs" style="left:50%;transform:translateX(-50%);top:${pick(-20, -26)}px">${ic('node_alphahunter', pick(30, 40), 'filter:brightness(.6) saturate(.3)')}</div>` : ''}
    </div>`;
  });
  return h;
}
function treeDetail(w) {
  const row = (k, a, b) => `<div style="display:flex;justify-content:space-between;align-items:center;font-size:${pick(12, 14)}px;padding:${pick(3, 5)}px 0"><span class="soft">${k}</span><span><span class="faint">${a}</span> <span style="color:var(--inkFaint)">→</span> <span class="on green">${b}</span></span></div>`;
  return `<div class="blk card" style="width:${w}px;flex:none;height:100%"><div class="f" style="padding:${pick(10, 14)}px;display:flex;flex-direction:column;gap:${pick(5, 8)}px">
    <div style="display:flex;gap:10px;align-items:center">
      <div class="blk orange" style="--r:14px;--e:4px;width:${pick(48, 64)}px;height:${pick(52, 68)}px;flex:none"><div class="f" style="display:flex;align-items:center;justify-content:center">${ic('node_splatcrit', pick(38, 50))}</div></div>
      <div style="min-width:0"><div class="t-display" style="font-size:${pick(18, 22)}px">Splat Crit</div><div class="on orange label-u" style="font-size:${pick(10, 12)}px;margin-top:2px">Rank 0 of 5</div></div>
    </div>
    <div class="soft" style="font-size:${pick(13, 15)}px;line-height:1.25">Some shots splat extra hard for double paint.</div>
    <div style="border-top:2px dashed var(--cardEdge);border-bottom:2px dashed var(--cardEdge);padding:2px 0">${row('Crit chance', '0%', '+3%')}${P ? '' : row('At max rank', '', '+15%')}</div>
    <div style="flex:1"></div>
    <div style="display:flex;align-items:center;justify-content:space-between;font-size:${pick(12, 14)}px"><span class="soft">Cost</span>${chip('violet', `${ic('skillpoint', 18)} 1 skill point`)}</div>
    ${btn('green', 'Upgrade', { h: pick(44, 52), fs: pick(20, 22) })}
  </div></div>`;
}
S.skills = () => {
  const pw = pick(756, 896), ph = pick(316, 516);
  const inner = ph - pick(46, 68) - 8 - 10 - pick(18, 32); // body height
  const branches = [['orange', 'branch_blaster', 'Blaster', '10'], ['pink', 'branch_taming', 'Taming', '0'], ['gold', 'branch_fortune', 'Fortune', '4'], ['teal', 'branch_companion', 'Companion', '0']];
  const points = `<div class="blk plate" style="--r:12px;--e:4px;height:${pick(42, 50)}px;margin-right:6px"><div class="f" style="display:flex;align-items:center;gap:6px;padding:0 12px 0 6px">${ic('skillpoint', pick(28, 34))}<span class="t-hero" style="font-size:${pick(22, 26)}px;color:#fff;padding-top:4px">2</span><span style="font-size:${pick(11, 13)}px;color:#C9CCE8">points</span></div></div>`;
  let body;
  if (P) {
    const bw = pw - 20 - 10 - 62 - 8 - 206 - 8;
    body = `<div style="width:62px;flex:none;display:flex;flex-direction:column;gap:6px">${branches.map((b, i) => `<div class="blk tab ${i ? 'idle paperr' : b[0]}" style="flex:1;${i ? 'margin-top:0;' : ''}"><div class="f" style="flex-direction:column;gap:0">${ic(b[1], 30, i ? 'opacity:.75' : '')}<span style="font-size:10px;${i ? '' : 'color:#fff;-webkit-text-stroke:3px var(--ink);paint-order:stroke fill'}">${b[2]}</span></div></div>`).join('')}</div>
      <div class="well orange" style="width:${bw}px;flex:none">${treeBoard(bw - 6, inner - 6)}</div>${treeDetail(206)}`;
  } else {
    const bw = pw - 32 - 10 - 256 - 12, tabsH = 52;
    body = `<div style="width:${bw}px;flex:none;display:flex;flex-direction:column;gap:10px">
      <div class="tabs" style="height:${tabsH}px">${branches.map((b, i) => `<div class="blk tab ${i ? 'idle paperr' : b[0]}" style="min-width:0"><div class="f" style="font-size:16px;gap:4px">${ic(b[1], 28, i ? 'opacity:.8' : '')}<span ${i ? '' : 'style="color:#fff;-webkit-text-stroke:5px var(--ink);paint-order:stroke fill"'}>${b[2]}</span>${chip(i ? 'paperr' : 'paperr', b[3], { fs: 12, h: 20 })}</div></div>`).join('')}</div>
      <div class="well orange" style="flex:1">${treeBoard(bw - 6, inner - tabsH - 10 - 6)}</div></div>
      <div style="display:flex;flex-direction:column;gap:10px;width:256px;flex:none"><div style="flex:1;min-height:0">${treeDetail(256)}</div>${btn('paperr', 'Reset skills (free)', { h: 38, fs: 15 })}</div>`;
  }
  return world(true) + robloxChrome() + panel('skills', 'violet', 'Skills', 'skills', body, { headerRight: points });
};

// ---- pets
const PETLIST = [['Puffram', 'r-uncommon', 'Puffram', 7, 1], ['Clovertoe', 'r-rare', 'Clovertoe', 5, 1], ['Gumdragon', 'r-epic', 'Gumdragon', 4, 1], ['Facetkit', 'r-rare', 'Facetkit', 3], ['Boltcub', 'r-legendary', 'Boltcub', 2],
  ['Bonkle', 'r-common', 'Bonkle', 3], ['Cupcrab', 'r-uncommon', 'Cupcrab', 2], ['Dandywing', 'r-common', 'Dandywing', 1], ['Frostfang', 'r-epic', 'Frostfang', 1], ['Gumguppy', 'r-common', 'Gumguppy', 1], ['Bloomnewt', 'r-uncommon', 'Bloomnewt', 1], ['Duskfin', 'r-rare', 'Duskfin', 1]];
function petCard(p, s, sel) {
  const [id, r, name, lv, eq] = p;
  return `<div style="position:relative;width:${s}px;flex:none">
    ${sel ? `<div class="abs" style="inset:-6px;bottom:-9px;border:3px solid #2F9BFF;border-radius:20px;box-shadow:0 0 0 3px #fff"></div>` : ''}
    <div class="blk ${r}" style="--r:14px;--ol:${r === 'r-legendary' || r === 'r-epic' ? 4 : 3}px;--e:5px;height:${s + 5}px"><div class="f" style="overflow:hidden"><div class="burst" style="opacity:.8"></div>
      <div class="abs" style="left:50%;top:46%;transform:translate(-50%,-50%)">${pet(id, Math.round(s * 0.78))}</div>
      <div class="abs nowrap" style="left:0;right:0;bottom:${pick(2, 4)}px;text-align:center;font-size:${pick(10, 12)}px;color:#fff;-webkit-text-stroke:3px var(--ink);paint-order:stroke fill">${name}</div>
    </div></div>
    <div class="abs" style="left:-5px;top:-6px">${chip('paperr', 'Lv ' + lv, { fs: pick(10, 11), h: pick(17, 19) })}</div>
    ${eq ? `<div class="abs" style="right:-7px;top:-8px">${ic('check', pick(22, 26))}</div>` : ''}
  </div>`;
}
S.pets = () => {
  const dw = pick(232, 268);
  const slot = 72;
  const team = `<div class="well" style="flex:none;padding:10px 12px;display:flex;align-items:center;gap:12px;overflow:visible">
    <div style="width:84px"><div class="t-display" style="font-size:17px">Team</div><div class="on pink" style="font-size:12px">3 of 4 out</div></div>
    ${PETLIST.slice(0, 3).map((p) => petCard(p, slot)).join('')}
    <div class="dashed" style="width:${slot}px;height:${slot + 5}px;display:flex;align-items:center;justify-content:center;font-size:34px;color:var(--inkFaint)">+</div>
    <div class="blk grey" style="--r:14px;--e:5px;width:${slot}px;height:${slot + 5}px"><div class="f" style="display:flex;flex-direction:column;align-items:center;justify-content:center">${ic('lock', 32)}<span style="font-size:11px;color:#fff;-webkit-text-stroke:3px var(--ink);paint-order:stroke fill">Lv 10</span></div></div>
    <div style="flex:1"></div>
    <div style="text-align:right"><div class="soft" style="font-size:12px">Team boost</div><div class="t-display on green" style="font-size:20px">+38% coins</div></div>
  </div>`;
  const gs = pick(66, 84);
  const grid = `<div class="well" style="flex:1;padding:${pick(12, 14)}px;display:flex;flex-wrap:wrap;align-content:flex-start;gap:${pick(13, 14)}px ${pick(11, 13)}px;overflow:hidden">${PETLIST.map((p, i) => petCard(p, gs, i === 4)).join('')}
    <div class="abs" style="right:5px;top:8px;bottom:8px;width:8px;border-radius:4px;background:rgba(27,29,66,.12)"><div style="height:${pick(70, 45)}%;border-radius:4px;background:var(--inkFaint)"></div></div></div>`;
  const stat = (icon, k, v) => `<div style="display:flex;align-items:center;gap:6px;font-size:14px;padding:3px 0">${ic(icon, 24)}<span class="soft" style="flex:1">${k}</span><span>${v}</span></div>`;
  const art = (h, ps) => `<div class="blk r-legendary" style="--r:14px;--ol:4px;--e:5px;height:${h}px;flex:none;${P ? `width:${h - 5}px;` : ''}"><div class="f" style="overflow:hidden"><div class="burst"></div>
      <div class="abs" style="left:50%;top:50%;transform:translate(-50%,-50%)">${pet('Boltcub', ps)}</div>
      ${P ? '' : `<div class="abs" style="left:6px;top:6px">${chip('r-legendary', 'Legendary', { fs: 12, h: 22 })}</div>`}
    </div></div>`;
  const lvl = btn('blue', 'Level up', { h: pick(30, 40), fs: pick(13, 15), post: `<span style="display:flex;align-items:center;gap:2px;font-size:${pick(11, 13)}px;color:#fff;-webkit-text-stroke:3px var(--ink);paint-order:stroke fill">${ic('coin', pick(16, 18))}900</span>`, style: '--e:5px' });
  const rel = btn('red', 'Release', { h: pick(30, 40), fs: pick(13, 15), style: '--e:5px' });
  const detail = P
    ? `<div class="blk card" style="width:${dw}px;flex:none"><div class="f" style="padding:8px 9px;display:flex;flex-direction:column;gap:6px">
        <div style="display:flex;gap:9px;align-items:center">${art(69, 56)}<div style="min-width:0"><div class="t-display" style="font-size:19px">Boltcub</div><div style="margin-top:3px">${chip('r-legendary', 'Legendary', { fs: 10, h: 18 })}</div><div class="soft" style="font-size:12px;margin-top:3px">Level 2</div></div></div>
        ${bar('pink', 0.6, '120 / 200 XP', { h: 16, fs: 10 })}
        <div style="display:flex;gap:6px">${chip('paperr', `${ic('stat_petpower', 16)} 1,240`, { h: 22, fs: 12 })}${chip('paperr', `${ic('stat_coins', 16)} +22%`, { h: 22, fs: 12 })}${chip('paperr', `${ic('stat_luck', 16)} +4%`, { h: 22, fs: 12 })}</div>
        <div style="flex:1"></div>
        ${btn('green', 'Equip', { h: 38, fs: 19 })}
        <div style="display:flex;gap:6px"><div style="flex:1">${lvl}</div>${rel}</div>
      </div></div>`
    : `<div class="blk card" style="width:${dw}px;flex:none"><div class="f" style="padding:12px;display:flex;flex-direction:column;gap:7px">
        ${art(128, 112)}
        <div style="display:flex;align-items:baseline;justify-content:space-between"><span class="t-display" style="font-size:22px">Boltcub</span><span class="soft" style="font-size:14px">Level 2</span></div>
        ${bar('pink', 0.6, '120 / 200 XP', { h: 20, fs: 11 })}
        <div>${stat('stat_petpower', 'Pet power', '1,240')}${stat('stat_coins', 'Coin boost', '+22%')}${stat('stat_luck', 'Trait: Lucky', '+4% luck')}</div>
        <div style="flex:1"></div>
        ${btn('green', 'Equip', { h: 48, fs: 22 })}
        <div style="display:flex;gap:6px"><div style="flex:1">${lvl}</div>${rel}</div>
      </div></div>`;
  const tabsH = pick(36, 48);
  const tabs = `<div class="tabs" style="height:${tabsH}px;width:${pick(290, 340)}px">${[['pink', 'pets', 'All pets'], ['idle paperr', 'node_forgemaster', 'Fuse'], ['idle paperr', 'egg', 'Eggs']].map((t, i) => `<div class="blk tab ${t[0]}" style="${i ? '' : 'flex:1.35'}"><div class="f nowrap" style="font-size:${pick(14, 17)}px">${ic(t[1], pick(22, 28))}<span ${i ? '' : 'style="color:#fff;-webkit-text-stroke:4px var(--ink);paint-order:stroke fill"'}>${t[2]}</span></div></div>`).join('')}</div>`;
  const body = `<div style="flex:1;display:flex;flex-direction:column;gap:${pick(7, 10)}px;min-width:0">
      <div style="display:flex;align-items:flex-end;gap:${pick(6, 10)}px">${tabs}<div style="flex:1"></div>${P ? chip('pink', 'Team 3 / 4', { h: 26 }) : chip('paperr', 'Sort: Power', { h: 30 })}${chip('paperr', '12 / 60', { h: pick(26, 30) })}</div>
      ${P ? '' : team}${grid}</div>${detail}`;
  return world(true) + robloxChrome() + panel('pets', 'pink', 'Pets', 'pets', body);
};

// ---- shop
const SHOP = [['shop_doublecoins', 'gold', '2x Coins', P ? 'Double coins, for good' : 'Double every coin you earn, for good.', 199, 'MOST POPULAR', 'red'], ['shop_autotag', 'teal', 'Auto Tag', P ? 'Tags creatures for you' : 'Tags the nearest creature for you.', 299, '', '', 1],
  ['shop_biggerpen', 'green', 'Bigger Pen', '10 more pen slots.', 149], ['shop_vip', 'violet', 'VIP', P ? 'Gold tag, paint and luck' : 'Gold tag, gold paint, extra luck.', 399, 'BEST VALUE', 'green'], ['shop_petslots', 'pink', '+2 Pet Slots', P ? 'Two more pets out' : 'Bring two more pets with you.', 249]];
function shopCard(it, w, h) {
  const [art, v, name, desc, price, tag, tagV, owned] = it;
  const artH = Math.round(h * pick(0.36, 0.46)), ph = pick(36, 46);
  return `<div style="position:relative;width:${w}px;height:${h}px;flex:none">
    <div class="blk card" style="--ol:4px;--e:6px;height:${h}px"><div class="f" style="display:flex;flex-direction:column;overflow:visible">
      <div class="${v}" style="position:relative;height:${artH}px;flex:none;border-radius:11px 11px 0 0;background:linear-gradient(180deg,var(--top),var(--base));border-bottom:3px solid var(--ink);overflow:hidden"><div class="burst"></div></div>
      <div class="abs" style="left:50%;top:${pick(-12, -18)}px;transform:translateX(-50%);filter:drop-shadow(0 5px 0 rgba(27,29,66,.28))">${ic(art, artH + pick(16, 26))}</div>
      <div style="flex:1;padding:${pick(5, 9)}px ${pick(8, 12)}px 0;text-align:center;min-height:0">
        <div class="t-display" style="font-size:${pick(16, 21)}px">${name}</div>
        <div class="soft" style="font-size:${pick(11, 13)}px;line-height:1.2;margin-top:2px;display:-webkit-box;-webkit-line-clamp:${pick(1, 2)};-webkit-box-orient:vertical;overflow:hidden">${desc}</div>
      </div>
      <div style="padding:0 ${pick(8, 12)}px ${pick(8, 12)}px">${owned
    ? `<div style="height:${ph + 6}px;border:3px solid var(--ink);border-radius:14px;background:var(--well);display:flex;align-items:center;justify-content:center;gap:6px;font-family:var(--display);font-size:${pick(16, 19)}px;color:var(--accentOn,#17701B)">${ic('check', pick(22, 26))}Owned</div>`
    : btn('gold', price, { h: ph, fs: pick(20, 24), pre: robux(pick(22, 26)) })}</div>
    </div></div>
    ${tag ? `<div class="tag ${tagV}" style="right:-8px;top:${pick(6, 10)}px;font-size:${pick(10, 12)}px">${tag}</div>` : ''}
  </div>`;
}
S.shop = () => {
  const pw = pick(756, 896), ph = pick(316, 516);
  const tabsH = pick(36, 48);
  const tabs = `<div style="display:flex;align-items:flex-end;gap:10px"><div class="tabs" style="height:${tabsH}px;width:${pick(300, 420)}px">${[['gold', 'chest', 'Passes'], ['idle paperr', 'shop_luckboost', 'Boosts'], ['idle paperr', 'egg', 'Eggs']].map((t, i) => `<div class="blk tab ${t[0]}"><div class="f" style="font-size:${pick(15, 18)}px">${ic(t[1], pick(24, 30))}<span>${t[2]}</span></div></div>`).join('')}</div>
    <div style="flex:1"></div><span class="soft" style="font-size:${pick(11, 13)}px">Passes are yours for good</span></div>`;
  const bodyH = ph - pick(46, 68) - 8 - 10 - pick(18, 32) - tabsH - pick(8, 12);
  let cards;
  if (P) {
    const cw = 158, ch = bodyH - 26;
    cards = `<div class="well" style="flex:1;display:flex;gap:12px;padding:14px 12px 6px;overflow:hidden">${SHOP.map((s) => shopCard(s, cw, ch)).join('')}
      <div class="abs" style="left:10px;right:10px;bottom:4px;height:6px;border-radius:3px;background:rgba(27,29,66,.12)"><div style="width:62%;height:100%;border-radius:3px;background:var(--inkFaint)"></div></div></div>`;
  } else {
    const cw = Math.floor((pw - 32 - 10 - 28 - 4 * 14) / 5), ch = bodyH - 44;
    cards = `<div class="well" style="flex:1;display:flex;gap:14px;padding:24px 14px 14px;overflow:hidden">${SHOP.map((s) => shopCard(s, cw, ch)).join('')}</div>`;
  }
  return world(true) + robloxChrome() + panel('shop', 'gold', 'Shop', 'shop', `<div style="flex:1;display:flex;flex-direction:column;gap:${pick(8, 12)}px;min-width:0">${tabs}${cards}</div>`,
    { headerRight: `<div class="blk plate" style="--r:12px;--e:4px;height:${pick(42, 50)}px;margin-right:6px"><div class="f" style="display:flex;align-items:center;gap:6px;padding:0 12px 0 6px">${ic('coin', pick(28, 34))}<span class="t-hero" style="font-size:${pick(20, 24)}px;color:#FFD84D;padding-top:4px">7.8K</span></div></div>` });
};

// ---- locked button states + the button family
S.locked = () => {
  let h = world(false) + robloxChrome() + hud({ skillsLocked: true, coins: '842' });
  // tapped locked button: it shakes, and one bubble explains the way in
  const s = pick(54, 68), g = pick(6, 10);
  const cols = pick(3, 2);
  const bx = pick(10, 16) + (2 % cols) * (s + g), by = pick(66, 304) + Math.floor(2 / cols) * (s + 5 + g);
  const tx = P ? bx + s + 14 : bx + s + 16, ty = P ? by - 4 : by - 6;
  h += `<div class="abs" style="left:${bx - 6}px;top:${by - 6}px;width:${s + 12}px;height:${s + 17}px;border:3px solid #fff;border-radius:22px;box-shadow:0 0 0 3px var(--ink)"></div>`;
  h += `<div class="abs blk card shadow" style="left:${tx}px;top:${ty}px;width:${pick(236, 280)}px"><div class="f" style="padding:${pick(8, 12)}px ${pick(10, 14)}px">
    <div style="display:flex;align-items:center;gap:8px">${ic('lock', pick(30, 36))}<div><div class="t-display" style="font-size:${pick(16, 19)}px">Skills are locked</div><div class="soft" style="font-size:${pick(12, 14)}px">Reach level 3 to open them</div></div></div>
    <div style="margin-top:${pick(6, 8)}px">${bar('violet', 0.67, 'Level 2 of 3', { h: pick(16, 20), fs: pick(10, 11) })}</div>
  </div><div class="abs" style="left:-11px;top:${pick(22, 28)}px;width:16px;height:16px;background:#fff;border-left:3px solid var(--ink);border-bottom:3px solid var(--ink);transform:rotate(45deg)"></div></div>`;
  // the button family, as a spec strip
  const bw = pick(128, 168), bh = pick(44, 52);
  const fam = [btn('green', 'Claim', { w: bw, h: bh }), btn('blue', 'Details', { w: bw, h: bh }), btn('gold', '199', { w: bw, h: bh, pre: robux(22) }), btn('red', 'Release', { w: bw, h: bh }),
    btn('grey', 'Level 3', { w: bw, h: bh, pre: ic('lock', 24), cls: 'pressed', style: '--p:0px' })];
  const names = ['Primary', 'Secondary', 'Premium', 'Danger', 'Locked'];
  h += `<div class="abs blk panel" style="left:${(W - pick(724, 940)) / 2}px;bottom:${pick(58, 62)}px;width:${pick(724, 940)}px;height:104px;--r:20px"><div class="f" style="flex-direction:row;align-items:center;justify-content:center;gap:${pick(12, 18)}px;padding:0 12px">
    ${fam.map((b, i) => `<div style="text-align:center">${b}<div class="faint label-u" style="font-size:${pick(10, 11)}px;margin-top:${pick(5, 7)}px">${names[i]}</div></div>`).join('')}</div></div>`;
  return h;
};

root.innerHTML = (S[SCREEN] || S.hud)();
