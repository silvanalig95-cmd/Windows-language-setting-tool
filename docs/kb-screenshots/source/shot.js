// Renders html/*.html to png/ (plain) and png-ann/ (with numbered highlight frames and labels).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

// Annotations per screen. Targets: css (union of matches), seq (panel rows starting at a text, count rows),
// range (panel rows from a text up to, not including, another text). pos: where the label goes.
const ANN = {
  '0-launcher': [{ n: 1, css: '#ann-wait', label: 'Wait: the window opens in a few seconds', pos: 'b' }],
  '1-configure': [
    { n: 1, css: '#ann-std', label: 'One click: the standard setup', pos: 'l' },
    { n: 2, css: '#ann-steps', label: 'Where you are, and what to do next', pos: 'b', x: 400 },
    { n: 3, css: '#ann-applyto', label: 'Who gets changed', pos: 'tr' },
    { n: 4, css: '#ann-unbox', label: 'On by default: removes these language packs (whole PC)', pos: 'l', wrap: 230 },
    { n: 5, css: '#ann-ready', label: 'Live check: OK / AUTOMATIC / WARNING / BLOCKED', pos: 'l', wrap: 230 },
    { n: 6, css: '#ann-next', label: 'Step by step: preview first', pos: 'l' },
  ],
  '2-preview': [
    { n: 1, range: ['CONTOSO\\j.doe', 'Language packs'], label: 'Every change, per account: SET / REMOVE / UNCHANGED', pos: 'r', wrap: 260, x: 985, pad: 2 },
    { n: 2, range: ['Language packs', 'Afterwards'], label: 'Language packs to uninstall', pos: 'r', x: 985, pad: 2 },
    { n: 3, css: '#ann-back', label: 'Change something first', pos: 'b' },
    { n: 4, css: '#ann-apply', label: 'Apply when the list looks right', pos: 'l' },
  ],
  '3-confirm': [
    { n: 1, css: '#ann-who', label: 'Who is changed', pos: 'r' },
    { n: 2, css: '#ann-un', label: 'Language packs that get uninstalled', pos: 'r', wrap: 220 },
    { n: 3, css: '#ann-yesno', label: 'No = nothing is changed', pos: 'b' },
  ],
  '4-restart': [
    { n: 1, css: '#ann-why', label: 'Why a restart is needed', pos: 'r', dy: 46 },
    { n: 2, css: '#ann-later', label: 'Default (Enter / Esc): restart later', pos: 'b' },
    { n: 3, css: '#ann-now', label: 'Closes programs WITHOUT saving', pos: 'l' },
    { n: 4, css: '#ann-banner', label: 'Stays visible: restart from here later', pos: 'b', x: 985 },
  ],
  '5-status': [
    { n: 1, css: '#ann-refresh', parent: true, label: 'Read-only: re-reads the PC', pos: 'r' },
    { n: 2, seq: ['Language settings sync is not disabled', 3], label: 'Why layouts come back on this PC', pos: 'r', x: 1000, pad: 2 },
    { n: 3, seq: ['Differs from the selected profile', 1], label: 'What Apply would change', pos: 'r', x: 1000, pad: 2 },
  ],
};

async function annotate(page, items) {
  await page.evaluate((items) => {
    const shot = document.getElementById('shot');
    const base = shot.getBoundingClientRect();
    const COLOR = '#E5004F';
    const tight = (el) => { const r = document.createRange(); r.selectNodeContents(el); return r.getBoundingClientRect(); };
    const key = (el) => ((el.querySelector('.main') || el).textContent || '').replace(/\s+/g, ' ').trim();
    const rows = () => Array.from(document.querySelectorAll('.panel > div')).filter((d) => !d.classList.contains('vscroll'));
    const union = (rects) => rects.reduce((a, r) => ({ left: Math.min(a.left, r.left), top: Math.min(a.top, r.top), right: Math.max(a.right, r.right), bottom: Math.max(a.bottom, r.bottom) }),
      { left: 1e9, top: 1e9, right: -1e9, bottom: -1e9 });
    const clampToScroll = (el, r) => {
      let p = el.parentElement;
      while (p && p !== shot) {
        const cs = getComputedStyle(p);
        if (cs.overflow !== 'visible') {
          const c = p.getBoundingClientRect();
          r = { left: Math.max(r.left, c.left), top: Math.max(r.top, c.top), right: Math.min(r.right, c.right - 16), bottom: Math.min(r.bottom, c.bottom - 4) };
        }
        p = p.parentElement;
      }
      return r;
    };
    for (const it of items) {
      let els = [];
      if (it.css) els = Array.from(document.querySelectorAll(it.css)).map((x) => (it.parent ? x.parentElement : x));
      if (it.seq) { const all = rows(); const i = all.findIndex((d) => key(d).startsWith(it.seq[0])); els = all.slice(i, i + it.seq[1]); }
      if (it.range) {
        const all = rows();
        const i = all.findIndex((d) => key(d).startsWith(it.range[0]));
        let j = all.findIndex((d, k) => k > i && key(d).startsWith(it.range[1]));
        if (j < 0) j = all.length;
        els = all.slice(i, j);
      }
      if (!els.length) throw new Error('annotation target not found: ' + JSON.stringify(it));
      const useTight = !!(it.seq || it.range || it.parent || (it.css && it.css.startsWith('#ann-who')) || it.css === '#ann-un' || it.css === '#ann-wait');
      let r = union(els.map((el) => clampToScroll(el, useTight ? tight(el) : el.getBoundingClientRect())));
      const pad = typeof it.pad === 'number' ? it.pad : 5;
      r = { left: r.left - pad - base.left, top: r.top - pad - base.top, right: r.right + pad - base.left, bottom: r.bottom + pad - base.top };
      const box = document.createElement('div');
      Object.assign(box.style, { position: 'absolute', left: r.left + 'px', top: r.top + 'px', width: (r.right - r.left) + 'px', height: (r.bottom - r.top) + 'px',
        border: `3px solid ${COLOR}`, borderRadius: '7px', boxShadow: '0 0 0 2px rgba(255,255,255,.85), 0 2px 10px rgba(229,0,79,.35)', zIndex: 50, pointerEvents: 'none' });
      shot.appendChild(box);
      const dot = document.createElement('div');
      Object.assign(dot.style, { position: 'absolute', left: (r.left - 12) + 'px', top: (r.top - 12) + 'px', width: '24px', height: '24px', borderRadius: '50%', background: COLOR, color: '#fff',
        font: '700 13px/24px Inter, sans-serif', textAlign: 'center', zIndex: 52, boxShadow: '0 0 0 2px #fff' });
      dot.textContent = it.n;
      shot.appendChild(dot);
      const lab = document.createElement('div');
      Object.assign(lab.style, { position: 'absolute', background: COLOR, color: '#fff', font: '600 13px/1.3 Inter, sans-serif', padding: '5px 11px 5px 5px', borderRadius: '15px',
        display: 'flex', alignItems: 'center', gap: '7px', zIndex: 51, boxShadow: '0 0 0 2px #fff, 0 3px 10px rgba(0,0,0,.25)', maxWidth: (it.wrap || 420) + 'px' });
      const num = document.createElement('span');
      Object.assign(num.style, { background: '#fff', color: COLOR, borderRadius: '50%', width: '20px', height: '20px', flex: 'none', textAlign: 'center', font: '700 12px/20px Inter, sans-serif' });
      num.textContent = it.n;
      const txt = document.createElement('span');
      txt.textContent = it.label;
      lab.append(num, txt);
      shot.appendChild(lab);
      const w = lab.offsetWidth, h = lab.offsetHeight, gap = 10;
      let x = r.left, y = r.bottom + gap;
      switch (it.pos) {
        case 'r': x = r.right + gap; y = (r.top + r.bottom) / 2 - h / 2; break;
        case 'l': x = r.left - gap - w; y = (r.top + r.bottom) / 2 - h / 2; break;
        case 't': x = r.left; y = r.top - gap - h; break;
        case 'tr': x = r.right - w; y = r.top - gap - h; break;
        case 'br': x = r.right - w; y = r.bottom + gap; break;
        default: x = r.left; y = r.bottom + gap;
      }
      if (typeof it.x === 'number') x = it.x;
      if (typeof it.dy === 'number') y += it.dy;
      const maxX = shot.clientWidth - w - 4, maxY = shot.clientHeight - h - 4;
      lab.style.left = Math.max(4, Math.min(x, maxX)) + 'px';
      lab.style.top = Math.max(4, Math.min(y, maxY)) + 'px';
    }
  }, items);
}

(async () => {
  const dir = __dirname;
  const htmlDir = path.join(dir, 'html');
  for (const d of ['png', 'png-ann']) fs.mkdirSync(path.join(dir, d), { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1400, height: 1000 }, deviceScaleFactor: 1.5 });
  for (const f of fs.readdirSync(htmlDir).filter((x) => x.endsWith('.html')).sort()) {
    const name = f.replace('.html', '');
    await page.goto('file://' + path.join(htmlDir, f));
    await page.evaluate(() => document.fonts.ready);
    await (await page.$('#shot')).screenshot({ path: path.join(dir, 'png', name + '.png'), omitBackground: true });
    if (ANN[name]) {
      await annotate(page, ANN[name]);
      await (await page.$('#shot')).screenshot({ path: path.join(dir, 'png-ann', name + '.png'), omitBackground: true });
    }
    console.log('wrote', name);
  }
  await browser.close();
})();
