/* VidFlow – custom video player (single persistent instance, survives page changes as a mini-player) */
(function () {
  const { ic, fmt, state, save, esc, toast } = VF;

  const root = document.createElement('div');
  root.className = 'player paused';
  root.tabIndex = 0;
  root.innerHTML = `
    <video playsinline webkit-playsinline preload="metadata"></video>
    <div class="p-shade"></div>
    <div class="p-spinner"><i></i></div>
    <div class="p-flash"></div>
    <div class="p-ripple left"><div class="p-ripple-in">${ic('prev')}<span></span></div></div>
    <div class="p-ripple right"><div class="p-ripple-in">${ic('next')}<span></span></div></div>
    <div class="p-badge"></div>
    <div class="p-error hidden"><p class="p-error-msg">This video could not be played.</p><button class="btn p-retry">${ic('replay')} Try again</button></div>
    <div class="p-upnext hidden">
      <p class="small">Up next in <b class="p-count">5</b></p>
      <div class="p-upnext-card"><img alt=""><div><b class="p-upnext-title"></b><span class="p-upnext-ch"></span></div></div>
      <div class="p-upnext-actions"><button class="btn ghost p-cancel">Cancel</button><button class="btn p-playnow">${ic('play')} Play now</button></div>
      <svg class="p-ring" viewBox="0 0 40 40"><circle cx="20" cy="20" r="18"/></svg>
    </div>
    <div class="p-top"><div class="p-title"></div></div>
    <div class="p-controls">
      <div class="p-progress" role="slider" aria-label="Seek" tabindex="-1">
        <div class="p-track"><div class="p-buf"></div><div class="p-hover"></div><div class="p-played"></div></div>
        <div class="p-handle"></div>
        <div class="p-tip">0:00</div>
      </div>
      <div class="p-row">
        <button class="p-btn p-play" title="Play (k)">${ic('play', 'i-play')}${ic('pause', 'i-pause')}${ic('replay', 'i-replay')}</button>
        <button class="p-btn p-next" title="Next (Shift+N)">${ic('next')}</button>
        <div class="p-vol">
          <button class="p-btn p-mute" title="Mute (m)">${ic('vol', 'i-vol')}${ic('volLow', 'i-low')}${ic('mute', 'i-mute')}</button>
          <input class="p-volume" type="range" min="0" max="1" step="0.02" aria-label="Volume">
        </div>
        <div class="p-time"><span class="p-cur">0:00</span> / <span class="p-dur">0:00</span></div>
        <div class="p-spacer"></div>
        <label class="p-auto" title="Autoplay next"><input type="checkbox" class="p-autoplay"><span></span></label>
        <button class="p-btn p-settings" title="Settings">${ic('gear')}</button>
        <button class="p-btn p-pip" title="Picture in picture">${ic('pip')}</button>
        <button class="p-btn p-minibtn" title="Mini player (i)">${ic('mini')}</button>
        <button class="p-btn p-theater" title="Theater mode (t)">${ic('theater')}</button>
        <button class="p-btn p-fs" title="Full screen (f)">${ic('fs', 'i-fs')}${ic('fsExit', 'i-fsx')}</button>
      </div>
    </div>
    <div class="p-menu hidden"></div>
    <div class="p-minibar">
      <div class="p-minimeta"><b class="p-minititle"></b><span class="p-minich"></span></div>
      <button class="p-btn p-miniplay" title="Play/Pause">${ic('play', 'i-play')}${ic('pause', 'i-pause')}${ic('replay', 'i-replay')}</button>
      <button class="p-btn p-expand" title="Expand">${ic('expand')}</button>
      <button class="p-btn p-close" title="Close">${ic('close')}</button>
    </div>
    <div class="p-miniprog"><i></i></div>`;

  const $ = s => root.querySelector(s);
  const video = $('video');
  const progress = $('.p-progress'), played = $('.p-played'), buf = $('.p-buf'), hover = $('.p-hover'), handle = $('.p-handle'), tip = $('.p-tip');
  const volume = $('.p-volume'), menu = $('.p-menu'), badge = $('.p-badge'), errBox = $('.p-error');

  let item = null, srcIndex = 0, hideTimer = 0, seeking = false, sleepAt = 0, sleepEnd = false, upTimer = 0, lastSave = 0;
  const api = {
    root, video,
    get item() { return item; },
    onEnded: null, getNext: null, onExpand: null, onClose: null, onTheater: null, onNavigateNext: null,
    loop: false
  };

  /* ---------- loading ---------- */
  api.load = function (v, opts = {}) {
    cancelUpNext();
    errBox.classList.add('hidden');
    if (item && item.id === v.id && video.src) {
      if (opts.start != null) video.currentTime = opts.start;
      if (opts.autoplay !== false) play();
      return;
    }
    persistProgress(true);
    item = v; srcIndex = 0;
    $('.p-title').textContent = v.title;
    $('.p-minititle').textContent = v.title;
    $('.p-minich').textContent = v.channel;
    video.poster = v.poster || '';
    root.classList.add('loading');
    setSrc();
    let start = opts.start;
    if (start == null) {
      const p = state.progress[v.id];
      const d = state.durations[v.id];
      if (p > 5 && (!d || p < d - 8)) start = p;
    }
    video.addEventListener('loadedmetadata', function once() {
      video.removeEventListener('loadedmetadata', once);
      if (start) { video.currentTime = start; showBadge('Resumed from ' + fmt.time(start)); }
      if (isFinite(video.duration)) { state.durations[v.id] = video.duration; save('durations'); }
    });
    video.playbackRate = state.settings.speed || 1;
    if (opts.autoplay !== false) play();
    state.views[v.id] = (state.views[v.id] || 0) + 1; save('views');
    setMediaSession();
    updateNextBtn();
  };

  function setSrc() {
    const s = item.src[srcIndex];
    video.src = s;
    video.load();
  }

  function play() {
    const p = video.play();
    if (p && p.catch) p.catch(err => {
      if (err && err.name === 'NotAllowedError') {
        // Autoplay with sound was blocked: start muted, user can unmute.
        video.muted = true;
        video.play().then(() => showBadge('Muted autoplay – tap 🔊 to unmute')).catch(() => {});
      }
    });
  }
  api.play = play;
  api.pause = () => video.pause();
  api.toggle = () => (video.paused || video.ended ? play() : video.pause());

  video.addEventListener('error', () => {
    if (!item) return;
    if (srcIndex < item.src.length - 1) { srcIndex++; setSrc(); play(); return; }
    root.classList.remove('loading');
    $('.p-error-msg').textContent = navigator.onLine ? 'This video could not be played. The host may be down.' : 'You are offline. Connect to the internet to play this video.';
    errBox.classList.remove('hidden');
  });
  $('.p-retry').onclick = () => { srcIndex = 0; errBox.classList.add('hidden'); root.classList.add('loading'); setSrc(); play(); };

  /* ---------- state sync ---------- */
  const setPaused = () => {
    root.classList.toggle('paused', video.paused);
    root.classList.toggle('ended', video.ended);
    if (video.paused) showControls(true); else kickHide();
    if ('mediaSession' in navigator) navigator.mediaSession.playbackState = video.paused ? 'paused' : 'playing';
  };
  video.addEventListener('play', setPaused);
  video.addEventListener('pause', () => { setPaused(); persistProgress(true); });
  video.addEventListener('waiting', () => root.classList.add('loading'));
  ['playing', 'canplay', 'seeked', 'loadeddata'].forEach(e => video.addEventListener(e, () => root.classList.remove('loading')));
  video.addEventListener('durationchange', () => { $('.p-dur').textContent = fmt.time(video.duration); });
  video.addEventListener('progress', drawBuffer);
  video.addEventListener('timeupdate', () => {
    if (!seeking) drawProgress(video.currentTime / (video.duration || 1));
    $('.p-cur').textContent = fmt.time(video.currentTime);
    $('.p-miniprog i').style.transform = `scaleX(${video.currentTime / (video.duration || 1)})`;
    drawBuffer();
    if (performance.now() - lastSave > 2500) persistProgress();
    if (sleepAt && Date.now() >= sleepAt) { sleepAt = 0; video.pause(); toast('Sleep timer: playback paused'); }
    if ('mediaSession' in navigator && navigator.mediaSession.setPositionState && isFinite(video.duration)) {
      try { navigator.mediaSession.setPositionState({ duration: video.duration, playbackRate: video.playbackRate, position: video.currentTime }); } catch (e) {}
    }
  });
  video.addEventListener('ended', () => {
    setPaused();
    if (item) { state.progress[item.id] = 0; save('progress'); }
    if (sleepEnd) { sleepEnd = false; toast('Sleep timer: stopped at end of video'); return; }
    if (api.loop) return;
    if (state.settings.autoplay && api.getNext) {
      const n = api.getNext();
      if (n) startUpNext(n);
    }
    api.onEnded && api.onEnded();
  });
  video.addEventListener('volumechange', () => {
    const v = video.muted ? 0 : video.volume;
    volume.value = v;
    volume.style.setProperty('--v', v * 100 + '%');
    root.classList.toggle('muted', v === 0);
    root.classList.toggle('low', v > 0 && v < 0.5);
    state.settings.volume = video.volume; state.settings.muted = video.muted; save('settings');
  });
  video.addEventListener('ratechange', () => { state.settings.speed = video.playbackRate; save('settings'); });

  function persistProgress(force) {
    if (!item || !isFinite(video.currentTime) || video.currentTime < 1) return;
    lastSave = performance.now();
    state.progress[item.id] = Math.floor(video.currentTime);
    save('progress');
  }

  function drawProgress(r) {
    r = Math.max(0, Math.min(1, r || 0));
    played.style.transform = `scaleX(${r})`;
    handle.style.left = r * 100 + '%';
  }
  function drawBuffer() {
    const d = video.duration; if (!d || !video.buffered.length) { buf.style.transform = 'scaleX(0)'; return; }
    let end = 0;
    for (let i = 0; i < video.buffered.length; i++) if (video.buffered.start(i) <= video.currentTime + 1) end = Math.max(end, video.buffered.end(i));
    buf.style.transform = `scaleX(${end / d})`;
  }

  /* ---------- seeking (pointer) ---------- */
  const ratioAt = e => { const r = progress.getBoundingClientRect(); return Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)); };
  progress.addEventListener('pointermove', e => {
    const r = ratioAt(e);
    hover.style.transform = `scaleX(${r})`;
    tip.textContent = fmt.time(r * (video.duration || 0));
    const w = progress.clientWidth, tw = tip.offsetWidth / 2;
    tip.style.left = Math.max(tw, Math.min(w - tw, r * w)) + 'px';
    if (seeking) { drawProgress(r); $('.p-cur').textContent = fmt.time(r * (video.duration || 0)); }
  });
  progress.addEventListener('pointerdown', e => {
    if (e.button && e.button !== 0) return;
    seeking = true; progress.setPointerCapture(e.pointerId); root.classList.add('seeking');
    drawProgress(ratioAt(e));
  });
  const endSeek = e => {
    if (!seeking) return;
    seeking = false; root.classList.remove('seeking');
    if (video.duration) video.currentTime = ratioAt(e) * video.duration;
    kickHide();
  };
  progress.addEventListener('pointerup', endSeek);
  progress.addEventListener('pointercancel', () => { seeking = false; root.classList.remove('seeking'); });

  /* ---------- controls ---------- */
  $('.p-play').onclick = e => { e.stopPropagation(); api.toggle(); };
  $('.p-miniplay').onclick = e => { e.stopPropagation(); api.toggle(); };
  $('.p-next').onclick = e => { e.stopPropagation(); const n = api.getNext && api.getNext(); if (n && api.onNavigateNext) api.onNavigateNext(n); };
  $('.p-mute').onclick = e => { e.stopPropagation(); toggleMute(); };
  volume.addEventListener('input', () => { video.volume = +volume.value; video.muted = +volume.value === 0; });
  volume.addEventListener('click', e => e.stopPropagation());
  $('.p-autoplay').checked = state.settings.autoplay;
  $('.p-autoplay').onchange = e => { state.settings.autoplay = e.target.checked; save('settings'); showBadge('Autoplay ' + (e.target.checked ? 'on' : 'off')); };
  $('.p-auto').onclick = e => e.stopPropagation();
  $('.p-fs').onclick = e => { e.stopPropagation(); toggleFs(); };
  $('.p-pip').onclick = e => { e.stopPropagation(); togglePip(); };
  $('.p-theater').onclick = e => { e.stopPropagation(); api.onTheater && api.onTheater(); };
  $('.p-minibtn').onclick = e => { e.stopPropagation(); api.onMiniRequest ? api.onMiniRequest() : (location.hash = '#/'); };
  $('.p-expand').onclick = e => { e.stopPropagation(); api.onExpand && api.onExpand(); };
  $('.p-close').onclick = e => { e.stopPropagation(); api.close(); };
  $('.p-settings').onclick = e => { e.stopPropagation(); menu.classList.contains('hidden') ? openMenu('main') : closeMenu(); };

  function toggleMute() {
    if (video.muted || video.volume === 0) { video.muted = false; if (video.volume === 0) video.volume = 0.5; }
    else video.muted = true;
    showBadge(video.muted ? 'Muted' : 'Volume ' + Math.round(video.volume * 100) + '%');
  }

  const fsEl = () => document.fullscreenElement || document.webkitFullscreenElement;
  function toggleFs() {
    if (fsEl()) { (document.exitFullscreen || document.webkitExitFullscreen).call(document); return; }
    const req = root.requestFullscreen || root.webkitRequestFullscreen;
    if (req) {
      Promise.resolve(req.call(root)).then(() => {
        if (screen.orientation && screen.orientation.lock && video.videoWidth > video.videoHeight) screen.orientation.lock('landscape').catch(() => {});
      }).catch(() => {});
    } else if (video.webkitEnterFullscreen) video.webkitEnterFullscreen(); // iOS
  }
  const onFs = () => root.classList.toggle('fs', fsEl() === root);
  document.addEventListener('fullscreenchange', onFs);
  document.addEventListener('webkitfullscreenchange', onFs);

  function togglePip() {
    if (!document.pictureInPictureEnabled) { toast('Picture-in-picture is not supported in this browser'); return; }
    if (document.pictureInPictureElement) document.exitPictureInPicture();
    else video.requestPictureInPicture().catch(() => toast('Could not start picture-in-picture'));
  }
  if (!document.pictureInPictureEnabled) $('.p-pip').style.display = 'none';

  /* ---------- settings menu ---------- */
  function openMenu(page) {
    menu.classList.remove('hidden');
    const speeds = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3];
    if (page === 'main') {
      const sleepLabel = sleepEnd ? 'End of video' : sleepAt ? Math.ceil((sleepAt - Date.now()) / 60000) + ' min' : 'Off';
      menu.innerHTML = `
        <button data-go="speed">${ic('speed')}<span>Playback speed</span><em>${video.playbackRate === 1 ? 'Normal' : video.playbackRate + 'x'}</em>${ic('chevron')}</button>
        <button data-act="loop">${ic('loop')}<span>Loop video</span><em>${api.loop ? 'On' : 'Off'}</em></button>
        <button data-go="sleep">${ic('moon')}<span>Sleep timer</span><em>${sleepLabel}</em>${ic('chevron')}</button>
        <button data-act="shot">${ic('download')}<span>Save frame (screenshot)</span></button>
        <button data-act="stats">${ic('more')}<span>Stats for nerds</span></button>`;
    } else if (page === 'speed') {
      menu.innerHTML = `<button data-go="main" class="m-head">${ic('back')}<span>Playback speed</span></button>` +
        speeds.map(s => `<button data-speed="${s}" class="${s === video.playbackRate ? 'on' : ''}">${ic('check', 'm-check')}<span>${s === 1 ? 'Normal' : s + 'x'}</span></button>`).join('');
    } else if (page === 'sleep') {
      const opts = [['off', 'Off'], ['5', '5 minutes'], ['15', '15 minutes'], ['30', '30 minutes'], ['60', '1 hour'], ['end', 'End of video']];
      menu.innerHTML = `<button data-go="main" class="m-head">${ic('back')}<span>Sleep timer</span></button>` +
        opts.map(([k, l]) => `<button data-sleep="${k}">${ic('check', 'm-check')}<span>${l}</span></button>`).join('');
    }
  }
  function closeMenu() { menu.classList.add('hidden'); }
  menu.addEventListener('click', e => {
    e.stopPropagation();
    const b = e.target.closest('button'); if (!b) return;
    if (b.dataset.go) return openMenu(b.dataset.go);
    if (b.dataset.speed) { video.playbackRate = +b.dataset.speed; showBadge(b.dataset.speed + 'x'); return closeMenu(); }
    if (b.dataset.sleep) {
      const k = b.dataset.sleep;
      sleepEnd = k === 'end'; sleepAt = k === 'off' || k === 'end' ? 0 : Date.now() + k * 60000;
      toast(k === 'off' ? 'Sleep timer off' : 'Sleep timer set'); return closeMenu();
    }
    if (b.dataset.act === 'loop') { api.loop = video.loop = !api.loop; showBadge('Loop ' + (api.loop ? 'on' : 'off')); return closeMenu(); }
    if (b.dataset.act === 'shot') { screenshot(); return closeMenu(); }
    if (b.dataset.act === 'stats') {
      closeMenu();
      const q = video.getVideoPlaybackQuality ? video.getVideoPlaybackQuality() : null;
      toast(`${video.videoWidth}×${video.videoHeight} · ${video.playbackRate}x · dropped ${q ? q.droppedVideoFrames : '?'} / ${q ? q.totalVideoFrames : '?'} frames`);
    }
  });
  document.addEventListener('click', e => { if (!root.contains(e.target)) closeMenu(); });

  function screenshot() {
    try {
      const c = document.createElement('canvas');
      c.width = video.videoWidth; c.height = video.videoHeight;
      c.getContext('2d').drawImage(video, 0, 0);
      c.toBlob(b => {
        if (!b) throw new Error();
        const a = document.createElement('a');
        a.href = URL.createObjectURL(b);
        a.download = (item ? item.title.replace(/[^\w]+/g, '-').slice(0, 40) : 'frame') + '-' + Math.floor(video.currentTime) + 's.png';
        a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 2000);
        toast('Frame saved');
      });
    } catch (e) { toast('This video does not allow screenshots'); }
  }

  /* ---------- up next countdown ---------- */
  function startUpNext(n) {
    const box = $('.p-upnext');
    box.querySelector('img').src = n.poster || '';
    box.querySelector('.p-upnext-title').textContent = n.title;
    box.querySelector('.p-upnext-ch').textContent = n.channel;
    box.classList.remove('hidden');
    root.classList.add('upnext');
    let c = 5; $('.p-count').textContent = c;
    box.querySelector('.p-ring').classList.remove('run'); void box.offsetWidth; box.querySelector('.p-ring').classList.add('run');
    upTimer = setInterval(() => {
      c--; $('.p-count').textContent = c;
      if (c <= 0) { cancelUpNext(); api.onNavigateNext && api.onNavigateNext(n); }
    }, 1000);
    box.querySelector('.p-playnow').onclick = e => { e.stopPropagation(); cancelUpNext(); api.onNavigateNext && api.onNavigateNext(n); };
    box.querySelector('.p-cancel').onclick = e => { e.stopPropagation(); cancelUpNext(); };
  }
  function cancelUpNext() { clearInterval(upTimer); upTimer = 0; $('.p-upnext').classList.add('hidden'); root.classList.remove('upnext'); }
  api.cancelUpNext = cancelUpNext;

  function updateNextBtn() { const n = api.getNext && api.getNext(); $('.p-next').style.display = n ? '' : 'none'; }
  api.updateNextBtn = updateNextBtn;

  /* ---------- controls auto-hide ---------- */
  function showControls(stay) {
    root.classList.add('show');
    clearTimeout(hideTimer);
    if (!stay) kickHide();
  }
  function kickHide() {
    clearTimeout(hideTimer);
    hideTimer = setTimeout(() => {
      if (!video.paused && !seeking && menu.classList.contains('hidden')) root.classList.remove('show');
    }, 2600);
  }
  root.addEventListener('pointermove', e => { if (e.pointerType === 'mouse') showControls(); });
  root.addEventListener('mouseleave', () => { if (!video.paused) root.classList.remove('show'); });

  /* ---------- click / tap / double tap ---------- */
  let lastTap = 0, tapTimer = 0, rippleCount = 0, rippleTimer = 0;
  root.addEventListener('click', e => {
    if (e.target.closest('.p-controls, .p-menu, .p-upnext, .p-error, .p-minibar')) return;
    if (root.classList.contains('mini')) { api.onExpand && api.onExpand(); return; }
    const now = Date.now();
    const rect = root.getBoundingClientRect();
    const x = (e.clientX - rect.left) / rect.width;
    if (now - lastTap < 300) {
      clearTimeout(tapTimer);
      if (x < 0.35) seekBy(-10, 'left');
      else if (x > 0.65) seekBy(10, 'right');
      else toggleFs();
      lastTap = now;
      return;
    }
    lastTap = now;
    const touch = e.pointerType === 'touch' || (e.sourceCapabilities && e.sourceCapabilities.firesTouchEvents) || matchMedia('(hover: none)').matches;
    tapTimer = setTimeout(() => {
      if (touch) {
        if (root.classList.contains('show') && !video.paused) root.classList.remove('show');
        else if (root.classList.contains('show') && video.paused) api.toggle();
        else showControls();
      } else { api.toggle(); flash(video.paused ? 'pause' : 'play'); }
    }, touch ? 220 : 180);
  });

  function seekBy(sec, side) {
    if (!video.duration) return;
    video.currentTime = Math.max(0, Math.min(video.duration, video.currentTime + sec));
    if (side) {
      const r = $('.p-ripple.' + side);
      rippleCount = r.classList.contains('on') ? rippleCount + Math.abs(sec) : Math.abs(sec);
      r.querySelector('span').textContent = rippleCount + ' seconds';
      r.classList.remove('on'); void r.offsetWidth; r.classList.add('on');
      clearTimeout(rippleTimer); rippleTimer = setTimeout(() => r.classList.remove('on'), 650);
    }
  }
  function flash(name) {
    const f = $('.p-flash');
    f.innerHTML = ic(name);
    f.classList.remove('on'); void f.offsetWidth; f.classList.add('on');
  }
  let badgeTimer;
  function showBadge(t) {
    badge.textContent = t; badge.classList.add('on');
    clearTimeout(badgeTimer); badgeTimer = setTimeout(() => badge.classList.remove('on'), 1200);
  }
  api.showBadge = showBadge;

  /* ---------- keyboard ---------- */
  document.addEventListener('keydown', e => {
    if (!item || !root.isConnected) return;
    const t = e.target;
    if (t && (t.tagName === 'INPUT' && t.type !== 'range' || t.tagName === 'TEXTAREA' || t.isContentEditable)) return;
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    if (document.querySelector('.modal.open') || document.body.classList.contains('route-shorts')) return;
    const k = e.key;
    let handled = true;
    switch (k) {
      case ' ': case 'k': case 'K': api.toggle(); flash(video.paused ? 'pause' : 'play'); break;
      case 'j': case 'J': seekBy(-10, 'left'); break;
      case 'l': case 'L': seekBy(10, 'right'); break;
      case 'ArrowLeft': seekBy(-5, 'left'); break;
      case 'ArrowRight': seekBy(5, 'right'); break;
      case 'ArrowUp': video.muted = false; video.volume = Math.min(1, video.volume + 0.05); showBadge(Math.round(video.volume * 100) + '%'); break;
      case 'ArrowDown': video.volume = Math.max(0, video.volume - 0.05); showBadge(Math.round(video.volume * 100) + '%'); break;
      case 'm': case 'M': toggleMute(); break;
      case 'f': case 'F': toggleFs(); break;
      case 't': case 'T': api.onTheater && api.onTheater(); break;
      case 'i': case 'I': root.classList.contains('mini') ? api.onExpand && api.onExpand() : $('.p-minibtn').click(); break;
      case 'p': case 'P': togglePip(); break;
      case 'N': { const n = api.getNext && api.getNext(); if (n && api.onNavigateNext) api.onNavigateNext(n); break; }
      case '>': video.playbackRate = Math.min(3, video.playbackRate + 0.25); showBadge(video.playbackRate + 'x'); break;
      case '<': video.playbackRate = Math.max(0.25, video.playbackRate - 0.25); showBadge(video.playbackRate + 'x'); break;
      case 'Home': video.currentTime = 0; break;
      case 'End': if (video.duration) video.currentTime = video.duration - 0.1; break;
      case 'Escape': if (!menu.classList.contains('hidden')) closeMenu(); else handled = false; break;
      default:
        if (/^[0-9]$/.test(k) && video.duration) video.currentTime = video.duration * (+k / 10);
        else handled = false;
    }
    if (handled) { e.preventDefault(); showControls(); }
  });

  /* ---------- media session (lock screen / headset controls) ---------- */
  function setMediaSession() {
    if (!('mediaSession' in navigator) || !item) return;
    try {
      const art = item.poster ? [{ src: new URL(item.poster, location.href).href, sizes: '640x360' }] : [];
      navigator.mediaSession.metadata = new MediaMetadata({ title: item.title, artist: item.channel, album: 'VidFlow', artwork: art });
      const ms = navigator.mediaSession;
      ms.setActionHandler('play', () => play());
      ms.setActionHandler('pause', () => video.pause());
      ms.setActionHandler('seekbackward', d => seekBy(-(d.seekOffset || 10)));
      ms.setActionHandler('seekforward', d => seekBy(d.seekOffset || 10));
      ms.setActionHandler('seekto', d => { video.currentTime = d.seekTime; });
      ms.setActionHandler('nexttrack', () => { const n = api.getNext && api.getNext(); if (n && api.onNavigateNext) api.onNavigateNext(n); });
    } catch (e) {}
  }

  /* ---------- placement: full / mini ---------- */
  api.mount = function (slot) {
    root.classList.remove('mini');
    if (root.parentNode !== slot) slot.appendChild(root);
  };
  api.mini = function () {
    if (!item) return;
    const dock = document.getElementById('miniDock');
    root.classList.add('mini');
    root.classList.remove('show');
    closeMenu();
    if (root.parentNode !== dock) dock.appendChild(root);
    dock.classList.add('on');
  };
  api.close = function () {
    persistProgress(true);
    video.pause();
    cancelUpNext();
    video.removeAttribute('src'); video.load();
    item = null;
    root.classList.remove('mini');
    const dock = document.getElementById('miniDock');
    dock.classList.remove('on');
    if (root.parentNode) root.parentNode.removeChild(root);
    if ('mediaSession' in navigator) navigator.mediaSession.metadata = null;
    api.onClose && api.onClose();
  };
  api.isMini = () => root.classList.contains('mini');
  api.seek = t => { video.currentTime = t; play(); root.scrollIntoView({ behavior: 'smooth', block: 'center' }); };

  // initial volume
  video.volume = state.settings.volume == null ? 1 : state.settings.volume;
  video.muted = !!state.settings.muted;
  volume.value = video.muted ? 0 : video.volume;
  volume.style.setProperty('--v', volume.value * 100 + '%');
  root.classList.toggle('muted', video.muted);

  window.addEventListener('pagehide', () => persistProgress(true));
  document.addEventListener('visibilitychange', () => { if (document.hidden) persistProgress(true); });

  VF.player = api;
})();
