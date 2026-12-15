/* spotify-no-ads — simple UI */

const IC = { patch: '\uF438', download: '\uECF0' };

const S = {
  phase: 'loading',   // loading | none | ready | patched
  busy: false,
  profile: 'stealth'
};

const $ = (s) => document.querySelector(s);

function bridge(msg) {
  if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.bridge) {
    window.webkit.messageHandlers.bridge.postMessage(msg);
  }
}

let toastTimer = null;
function toast(text, kind = '') {
  const el = $('#toast');
  el.textContent = text;
  el.className = 'show ' + kind;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.className = ''; }, 2600);
}

const VIEW = {
  loading: {
    badge: 'ok', title: 'Đang kiểm tra…', sub: 'chờ một chút',
    main: null
  },
  none: {
    badge: 'bad', title: 'Chưa có Spotify',
    sub: 'Bấm nút để tải Spotify bản Apple Silicon chính thức (~180 MB) rồi patch luôn.',
    main: { task: 'install', label: 'Tải Spotify + patch', icon: IC.download }
  },
  ready: {
    badge: 'bad', title: 'Spotify chưa patch',
    sub: 'Sửa binary + JS trên máy, không cần Premium, không giả token.',
    main: { task: 'patch', label: 'Bật chặn quảng cáo', icon: IC.patch }
  },
  patched: {
    badge: 'ok', title: 'Đã chặn quảng cáo ✓',
    sub: 'Patch xong. Mở Spotify là thấy ngay. Có thể đóng app này.',
    main: null
  }
};

function render() {
  const v = VIEW[S.phase] || VIEW.loading;

  $('#badge').className = 'badge ' + v.badge;
  $('#title').textContent = v.title;
  $('#sub').textContent = v.sub;

  const btn = $('#act');
  const label = $('#actlabel');
  const ic = $('#actic');
  const spin = $('#actspin');

  if (S.busy) {
    label.textContent = 'Đang chạy…';
    spin.hidden = false;
    ic.style.display = 'none';
    btn.disabled = true;
    btn.style.display = 'flex';
  } else if (v.main) {
    label.textContent = v.main.label;
    ic.innerHTML = v.main.icon;
    spin.hidden = true;
    ic.style.display = '';
    btn.disabled = false;
    btn.style.display = 'flex';
  } else {
    // no button needed (loading placeholder or patched state)
    btn.style.display = S.phase === 'loading' ? 'flex' : 'none';
    btn.disabled = true;
    label.textContent = S.phase === 'loading' ? 'Đang kiểm tra…' : '';
    ic.innerHTML = IC.patch;
    spin.hidden = true;
    ic.style.display = '';
  }
}

function run(task) {
  if (S.busy) return;
  S.busy = true;
  render();
  bridge({ action: 'run', task, profile: S.profile, silent: false });
}

function recheck() {
  if (S.busy) return;
  S.phase = 'loading';
  render();
  bridge({ action: 'run', task: 'info', profile: S.profile, silent: false });
}

function parseInfo(text) {
  const t = text.trim();
  if (/chưa cài/.test(t)) { S.phase = 'none'; return; }
  const m = t.match(/^state\s*:\s*(.*)$/i);
  if (m) S.phase = /sạch/i.test(m[1]) ? 'patched' : 'ready';
}

window.App = {
  line(text) {
    if (!text) return;
    if (/^(app|version|arch|profile|backup|state|daemon)\s*:/i.test(text.trim()) || /chưa cài/.test(text)) {
      parseInfo(text);
    }
  },
  done(o) {
    S.busy = false;
    const ok = o.code === 0;
    if (o.task === 'info') { render(); return; }
    if (o.task === 'install') {
      if (ok) { S.phase = 'patched'; toast('Cài xong, patch xong ✓'); }
      else toast('Cài lỗi — xem console', 'bad');
      render(); return;
    }
    if (o.task === 'patch') {
      if (ok) { S.phase = 'patched'; toast('Patch xong ✓'); }
      else toast('Patch lỗi', 'bad');
      render(); return;
    }
  },
  busy(b) { S.busy = b; render(); },
  toast
};

/* boot */

$('#btnclose').onclick = () => bridge({ action: 'close' });

$('#act').onclick = () => {
  const v = VIEW[S.phase];
  if (!v || !v.main) return;
  run(v.main.task);
};

render();
setTimeout(() => recheck(), 100);

/* drag */
(function () {
  let dragging = false, lx = 0, ly = 0;
  document.addEventListener('pointerdown', e => {
    if (!e.target.closest('#bar') || e.target.closest('button')) return;
    dragging = true; lx = e.screenX; ly = e.screenY;
  });
  document.addEventListener('pointermove', e => {
    if (!dragging) return;
    bridge({ action: 'drag', dx: e.screenX - lx, dy: e.screenY - ly });
    lx = e.screenX; ly = e.screenY;
  });
  document.addEventListener('pointerup', () => { dragging = false; });
})();

document.addEventListener('keydown', e => {
  if (e.key === 'Escape') bridge({ action: 'close' });
});
