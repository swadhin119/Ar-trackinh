/* Bhasha Group — Admin app */
(function () {
  const { icon, esc, money, fmtWhen, fmtDate, avatar, objList, toast } = UI;
  const CFG = window.APP_CONFIG;
  const app = document.getElementById('app');
  const view = document.getElementById('view');

  const SAMPLE_NAMES = ['Aarav Sharma', 'Vivaan Gupta', 'Aditya Verma', 'Vihaan Singh', 'Arjun Patel', 'Sai Kumar', 'Reyansh Joshi', 'Krishna Iyer', 'Ishaan Mehta', 'Shaurya Rao',
    'Ananya Das', 'Diya Kapoor', 'Aadhya Nair', 'Saanvi Reddy', 'Pari Malhotra', 'Anika Chauhan', 'Myra Bose', 'Navya Pillai', 'Kiara Saxena', 'Riya Mishra',
    'Rohan Yadav', 'Kabir Khanna', 'Ayaan Ali', 'Dev Thakur', 'Kunal Jain', 'Rahul Pandey', 'Neha Agarwal', 'Pooja Tiwari', 'Sneha Kulkarni', 'Kavya Menon',
    'Aman Chaudhary', 'Nikhil Bhatt', 'Siddharth Ghosh', 'Varun Sinha', 'Yash Desai', 'Tanvi Shetty', 'Meera Rathore', 'Simran Kaur', 'Harpreet Gill', 'Zoya Khan',
    'Farhan Qureshi', 'Imran Shaikh', 'Priya Dubey', 'Anjali Rawat', 'Sakshi Bansal', 'Manish Dutta', 'Gaurav Sethi', 'Ritika Arora', 'Payal Soni', 'Abhishek Mohanty'];

  let config = {}, personas = {}, users = {}, threads = {}, groupMeta = null;
  let pend = { subs: 0, dep: 0, wd: 0 };
  let tabsCtl;

  UI.applyTheme();
  UI.scriptBackground();
  DB.onError = () => { };

  // ---------------- login ----------------
  function showLogin() {
    app.style.display = 'none';
    const box = document.createElement('div'); box.className = 'login';
    box.innerHTML = '<div class="logo-big">🛡</div><h1>Admin Panel</h1><p class="sub">' + esc(config.groupName || CFG.appName) + '</p>' +
      '<div class="field"><label>Admin password</label><input class="input" type="password" data-p></div>' +
      '<button class="btn block" data-go>Login →</button>' +
      '<p class="small muted" style="text-align:center;margin-top:18px"><a data-srv style="color:var(--accent)">⚙ Server settings</a> · ' + (DB.cloud ? 'Online' : 'Demo mode (server set nahi hai)') + '</p>';
    document.body.appendChild(box);
    box.querySelector('[data-srv]').onclick = serverSettings;
    box.querySelector('[data-go]').onclick = async () => {
      const p = box.querySelector('[data-p]').value;
      try {
        const c = (await DB.get('config')) || {};
        if (p !== (c.adminPassword || CFG.defaultAdminPassword)) return toast('Galat password');
        localStorage.setItem('bg_admin_ok', '1');
        box.remove(); start();
      } catch (e) { toast(e.message); }
    };
  }

  function serverSettings() {
    UI.form('Server (Firebase)', [{ k: 'url', label: 'Firebase Realtime Database URL', value: DB.url, placeholder: 'https://xxxx-default-rtdb.firebaseio.com' }], 'Save & connect').then(async r => {
      if (!r) return;
      const old = DB.url; DB.setUrl(r.url);
      try { await DB.test(); toast('✔ ' + (DB.cloud ? 'Connected' : 'Demo mode')); setTimeout(() => location.reload(), 600); }
      catch (e) { DB.setUrl(old); toast('✖ ' + e.message); }
    });
  }

  async function firstRunSetup() {
    if (!config || !config.createdAt) {
      config = Object.assign({ groupName: CFG.appName, userPassword: CFG.defaultUserPassword, adminPassword: CFG.defaultAdminPassword, upiId: '', upiName: '', minWithdraw: 0, notice: 'Welcome to the group! 🙏', createdAt: Date.now() }, config || {});
      await DB.set('config', config);
    }
    const ps = await DB.get('personas');
    if (!ps) await seedNames();
  }
  async function seedNames() {
    const up = {};
    SAMPLE_NAMES.forEach((n, i) => { up['personas/' + DB.key() + i] = { name: n, color: UI.colorFor(n), at: Date.now() }; });
    await DB.update('', up);
  }

  // ---------------- main ----------------
  async function start() {
    app.style.display = '';
    try { config = (await DB.get('config')) || {}; await firstRunSetup(); } catch (e) { toast(e.message); }
    document.getElementById('gname').textContent = (config.groupName || CFG.appName) + ' · Admin';
    document.getElementById('themeBtn').innerHTML = icon('moon');
    document.getElementById('themeBtn').onclick = UI.toggleTheme;
    document.getElementById('lockBtn').innerHTML = icon('logout');
    document.getElementById('lockBtn').onclick = async () => { if (await UI.confirm('Admin se logout karein?', 'Logout')) { localStorage.removeItem('bg_admin_ok'); location.reload(); } };

    tabsCtl = UI.tabs([
      { id: 'dash', icon: 'chart', label: 'Dashboard', render: renderDash },
      { id: 'req', icon: 'inbox', label: 'Requests', render: renderRequests },
      { id: 'chats', icon: 'chat', label: 'Chats', render: renderChats },
      { id: 'tasks', icon: 'tasks', label: 'Tasks', render: renderTasks },
      { id: 'more', icon: 'more', label: 'More', render: renderMore }
    ], document.getElementById('tabs'), view);
    UI.onRootBack = () => { if (tabsCtl.current !== 'dash') { tabsCtl.go('dash'); return true; } return false; };

    DB.watch('config', v => { config = v || {}; document.getElementById('gname').textContent = (config.groupName || CFG.appName) + ' · Admin'; }, 20000);
    DB.watch('personas', v => { personas = v || {}; }, 15000);
    DB.watch('users', v => { users = v || {}; }, 10000);
    DB.watch('groupMeta', v => { groupMeta = v; }, 6000);
    DB.watch('threads', v => {
      threads = v || {};
      let n = 0; Object.values(threads).forEach(x => n += Number(x.ua) || 0);
      tabsCtl.badge('chats', n);
      if (tabsCtl.current === 'chats' && !document.querySelector('.sheet')) softChats && softChats();
    }, 4000);
    const countPending = () => {
      tabsCtl.badge('req', pend.subs + pend.dep + pend.wd);
    };
    DB.watch('subs', v => { pend.subs = objList(v).filter(x => x.status === 'pending').length; countPending(); }, 8000);
    DB.watch('deposits', v => { pend.dep = objList(v).filter(x => x.status === 'pending').length; countPending(); }, 8000);
    DB.watch('withdraws', v => { pend.wd = objList(v).filter(x => x.status === 'pending').length; countPending(); }, 8000);

    [personas, users] = await Promise.all([DB.get('personas').then(v => v || {}), DB.get('users').then(v => v || {})]);
    tabsCtl.go('dash');
  }

  function stat(k, v, color, a) {
    return '<div class="stat"' + (a ? ' data-a="' + a + '" style="cursor:pointer"' : '') + '><div class="k"><span class="dot" style="background:' + color + '"></span>' + esc(k) + '</div><div class="v">' + esc(v) + '</div></div>';
  }
  const sum = (arr, f) => arr.reduce((s, x) => s + (Number(f ? f(x) : x.amount) || 0), 0);

  // ---------------- DASHBOARD ----------------
  async function renderDash(el, scope) {
    el.innerHTML = '<div class="empty">Loading…</div>';
    const [u, dep, wd, subs, tasks, trf] = await Promise.all(['users', 'deposits', 'withdraws', 'subs', 'tasks', 'transfers'].map(p => DB.get(p)));
    const TR = objList(trf), trIn = sum(TR.filter(x => x.dir === 'out')), trOut = sum(TR.filter(x => x.dir === 'in'));
    const us = objList(u), D = objList(dep), W = objList(wd), S = objList(subs), T = objList(tasks);
    const depOk = D.filter(x => x.status === 'approved'), wdOk = W.filter(x => x.status === 'approved');
    const totalDep = sum(depOk), totalWd = sum(wdOk);
    const payouts = sum(us, x => x.earned);
    const walletSum = sum(us, x => x.wallet);
    const net = totalDep - totalWd;
    const d0 = new Date(); d0.setHours(0, 0, 0, 0);
    const todayDep = sum(depOk.filter(x => x.at >= d0.getTime()));
    const online = us.filter(x => Date.now() - (x.lastSeen || 0) < 3 * 60e3).length;
    el.innerHTML =
      '<div class="card hero" data-script="₹"><div class="label">Total earning (Jama − Nikasi)</div><div class="big">' + money(net) + '</div>' +
      '<div class="small" style="opacity:.92">Aaj jama: <b>' + money(todayDep) + '</b> · Users ke wallet me: <b>' + money(walletSum) + '</b></div></div>' +
      '<div class="card hero money" data-script="₹" data-a="trf" style="cursor:pointer"><div class="label">💸 Money transfers (users ne aapke naamo ko bheje)</div><div class="big">' + money(trIn) + '</div>' +
      '<div class="small" style="opacity:.92">Aapne users ko bheje: <b>' + money(trOut) + '</b> · Users ke Money Wallet me: <b>' + money(sum(us, x => x.money)) + '</b></div></div>' +
      '<div class="grid2">' +
      stat('Total users', us.length + (online ? '  · ' + online + ' online' : ''), 'var(--accent2)', 'users') +
      stat('Total jama (deposits)', money(totalDep), 'var(--ok)', 'earn') +
      stat('Withdraw paid', money(totalWd), 'var(--danger)', 'earn') +
      stat('Task payouts', money(payouts), 'var(--accent)', 'earn') +
      stat('Active tasks', T.filter(x => x.active !== false).length + ' / ' + T.length, 'var(--accent3)', 'tasks') +
      stat('Pending requests', (pend.subs + pend.dep + pend.wd) || (S.filter(x => x.status === 'pending').length + D.filter(x => x.status === 'pending').length + W.filter(x => x.status === 'pending').length), 'var(--accent)', 'req') +
      '</div>' +
      '<div class="sec-title">Deposits · last 7 days</div><div class="card">' + UI.bars(UI.last7(depOk, x => x.at, x => x.amount)) + '</div>' +
      '<div class="sec-title">Top earners</div><div class="list">' +
      (us.sort((a, b) => (b.earned || 0) - (a.earned || 0)).slice(0, 5).map(x => '<div class="item" data-u="' + esc(x.id) + '">' + avatar(x.name, 'sm') + '<div class="grow"><b class="ellipsis">' + esc(x.name) + '</b><div class="muted small">Wallet ' + money(x.wallet) + '</div></div><b class="pos">' + money(x.earned) + '</b></div>').join('') || '<div class="empty">Abhi koi user nahi</div>') + '</div>' +
      '<div class="sec-title">Quick actions</div><div class="grid2">' +
      '<button class="btn" data-a="newtask">＋ New task</button><button class="btn ghost" data-a="newchat">💬 New chat</button>' +
      '<button class="btn ghost" data-a="calc">🧮 Calculator</button><button class="btn ghost" data-a="settings">⚙ Settings</button></div>';
    el.querySelectorAll('[data-a]').forEach(b => b.onclick = () => {
      const a = b.dataset.a;
      if (a === 'users') usersPage(); else if (a === 'earn') earningsPage(); else if (a === 'newtask') editTask(); else if (a === 'trf') transfersPage();
      else if (a === 'newchat') newChat(); else if (a === 'calc') calcPage(); else if (a === 'settings') settingsPage();
      else tabsCtl.go(a);
    });
    el.querySelectorAll('[data-u]').forEach(b => b.onclick = () => userPage(b.dataset.u));
  }

  // ---------------- REQUESTS ----------------
  let reqTab = 'subs';
  function renderRequests(el, scope) {
    const labels = { subs: 'Task proofs', dep: 'Add money', wd: 'Withdraw' };
    el.innerHTML = '<div class="chips">' + Object.keys(labels).map(k => '<button class="chip' + (k === reqTab ? ' on' : '') + '" data-t="' + k + '">' + labels[k] + (pend[k] ? ' (' + pend[k] + ')' : '') + '</button>').join('') + '</div><div class="list" data-l><div class="empty">…</div></div>';
    el.querySelectorAll('[data-t]').forEach(c => c.onclick = () => { reqTab = c.dataset.t; renderRequests(el, scope); });
    const L = el.querySelector('[data-l]');
    const path = { subs: 'subs', dep: 'deposits', wd: 'withdraws' }[reqTab];
    scope.watch(path, v => {
      const arr = objList(v).sort((a, b) => (a.status === 'pending') === (b.status === 'pending') ? b.at - a.at : (a.status === 'pending' ? -1 : 1)).slice(0, 150);
      L.innerHTML = arr.length ? arr.map(x => {
        const title = reqTab === 'subs' ? esc(x.title) : reqTab === 'dep' ? 'Add money' + (x.utr ? ' · UTR ' + esc(x.utr) : '') : 'Withdraw → ' + esc(x.upi);
        return '<div class="item" data-id="' + x.id + '">' + avatar(x.uname, 'sm') + '<div class="grow"><b class="ellipsis" style="display:block">' + esc(x.uname) + '</b><div class="muted small ellipsis">' + title + '</div><div class="muted small">' + fmtWhen(x.at) + (x.hasImg ? ' · 📷' : '') + '</div></div>' +
          '<div style="text-align:right"><b>' + money(reqTab === 'subs' ? x.price : x.amount) + '</b><br><span class="pill ' + x.status + '">' + x.status + '</span></div></div>';
      }).join('') : '<div class="empty"><div class="e">📭</div>Koi request nahi</div>';
      L.querySelectorAll('[data-id]').forEach(i => i.onclick = () => openRequest(reqTab, arr.find(x => x.id === i.dataset.id), () => renderRequests(el, UI.scope())));
    }, 6000);
  }

  async function openRequest(kind, x, after) {
    if (!x) return;
    const img = x.hasImg ? await DB.get('proofImgs/' + x.id) : null;
    let html = '<div class="row" style="margin-bottom:12px">' + avatar(x.uname) + '<div class="grow"><b>' + esc(x.uname) + '</b><div class="muted small">+' + esc(x.uid) + ' · ' + fmtDate(x.at) + ' ' + UI.fmtTime(x.at) + '</div></div><span class="pill ' + x.status + '">' + x.status + '</span></div>';
    if (kind === 'subs' && x.auto) html += '<div class="card"><b>⚡ Auto task — sawaal</b><div style="white-space:pre-wrap;margin-top:6px;font-family:monospace;font-size:13px">' + esc(x.desc) + '</div><div class="divider"></div><b style="color:var(--ok)">✓ Sahi jawab</b><div style="white-space:pre-wrap;margin-top:6px;font-family:monospace;font-size:13px">' + esc(x.answer) + '</div></div>';
    if (kind === 'subs') html += '<div class="card"><b>' + esc(x.title) + '</b><div class="task-price" style="margin:6px 0">' + money(x.price) + '</div><div style="white-space:pre-wrap">' + esc(x.proof || '(no text)') + '</div>' + (img ? '<img class="thumb" src="' + esc(img) + '">' : '') + '</div>';
    if (kind === 'dep') html += '<div class="card"><div class="task-price">' + money(x.amount) + '</div><div>UTR / Txn: <b>' + esc(x.utr || '-') + '</b></div>' + (img ? '<img class="thumb" src="' + esc(img) + '">' : '') + '</div>';
    if (kind === 'wd') html += '<div class="card"><div class="task-price">' + money(x.amount) + '</div><div>UPI: <b>' + esc(x.upi) + '</b></div><div class="muted small" style="margin-top:6px">Amount user ke wallet se already hold ho gaya hai. Approve karne se pehle UPI pe pay karo. Reject karne par wapas wallet me aa jayega.</div>' +
      '<a class="btn ghost block" style="margin-top:10px;text-decoration:none" href="upi://pay?pa=' + encodeURIComponent(x.upi) + '&pn=' + encodeURIComponent(x.uname) + '&am=' + x.amount + '&cu=INR">📲 Pay via UPI app</a></div>';
    if (x.note) html += '<div class="muted small">Note: ' + esc(x.note) + '</div>';
    if (x.status === 'pending') {
      html += (kind === 'subs' ? '<div class="field"><label>Reward amount (change kar sakte ho)</label><input class="input" type="number" data-amt value="' + esc(x.price) + '"></div>' : '') +
        '<div class="field"><label>Note (optional)</label><input class="input" data-note></div><div class="grid2"><button class="btn bad" data-r>✕ Reject</button><button class="btn ok" data-ok>✓ Approve</button></div>';
    }
    UI.sheet(kind === 'subs' ? 'Task proof' : kind === 'dep' ? 'Add money request' : 'Withdraw request', html, (sh, close) => {
      const go = async (approve) => {
        const fresh = await DB.get({ subs: 'subs/', dep: 'deposits/', wd: 'withdraws/' }[kind] + x.id);
        if (!fresh || fresh.status !== 'pending') { toast('Already processed'); close(); return; }
        const note = sh.querySelector('[data-note]').value.trim();
        const at = Date.now(), uid = x.uid, up = {};
        if (kind === 'subs') {
          const amt = Number(sh.querySelector('[data-amt]').value) || 0;
          up['subs/' + x.id + '/status'] = approve ? 'approved' : 'rejected';
          up['subs/' + x.id + '/note'] = note;
          up['userSubs/' + uid + '/' + x.id + '/status'] = approve ? 'approved' : 'rejected';
          up['userSubs/' + uid + '/' + x.id + '/note'] = note;
          if (approve) {
            up['subs/' + x.id + '/price'] = amt;
            up['users/' + uid + '/wallet'] = DB.inc(amt);
            up['users/' + uid + '/earned'] = DB.inc(amt);
            up['users/' + uid + '/tasksDone'] = DB.inc(1);
            up['txns/' + uid + '/' + x.id] = { type: 'task', amount: amt, note: 'Task: ' + x.title, at };
          }
        } else if (kind === 'dep') {
          up['deposits/' + x.id + '/status'] = approve ? 'approved' : 'rejected';
          up['deposits/' + x.id + '/note'] = note;
          up['userReqs/' + uid + '/' + x.id + '/status'] = approve ? 'approved' : 'rejected';
          up['userReqs/' + uid + '/' + x.id + '/note'] = note;
          if (approve) {
            up['users/' + uid + '/wallet'] = DB.inc(x.amount);
            up['users/' + uid + '/deposited'] = DB.inc(x.amount);
            up['txns/' + uid + '/' + x.id] = { type: 'deposit', amount: Number(x.amount), note: 'Money added' + (x.utr ? ' · ' + x.utr : ''), at };
          }
        } else {
          up['withdraws/' + x.id + '/status'] = approve ? 'approved' : 'rejected';
          up['withdraws/' + x.id + '/note'] = note;
          up['userReqs/' + uid + '/' + x.id + '/status'] = approve ? 'approved' : 'rejected';
          up['userReqs/' + uid + '/' + x.id + '/note'] = note;
          if (approve) up['users/' + uid + '/withdrawn'] = DB.inc(x.amount);
          else {
            up['users/' + uid + '/wallet'] = DB.inc(x.amount);
            up['txns/' + uid + '/' + x.id + 'r'] = { type: 'refund', amount: Number(x.amount), note: 'Withdraw rejected — refund', at };
          }
        }
        try { await DB.update('', up); toast(approve ? '✓ Approved' : '✕ Rejected'); close(); after && after(); }
        catch (e) { toast(e.message); }
      };
      const ok = sh.querySelector('[data-ok]'), r = sh.querySelector('[data-r]');
      if (ok) ok.onclick = () => go(true);
      if (r) r.onclick = () => go(false);
    });
  }

  // ---------------- CHATS ----------------
  let softChats = null, chatFilter = '', chatSearch = '';
  function renderChats(el, scope) {
    const draw = () => {
      const list = objList(threads).sort((a, b) => (b.at || 0) - (a.at || 0));
      const usedP = [...new Set(list.map(x => x.pid))].filter(id => personas[id]);
      const q = chatSearch.toLowerCase();
      const arr = list.filter(x => (!chatFilter || x.pid === chatFilter) && (!q || (String(x.uname) + ' ' + String(x.pname)).toLowerCase().includes(q)));
      const gUnread = groupMeta && groupMeta.by !== 'admin' && groupMeta.at > Number(localStorage.getItem('bg_admin_group_seen') || 0);
      el.innerHTML =
        '<div class="row" style="margin-bottom:12px"><div class="grow" style="position:relative"><input class="input" data-q placeholder="Search user / naam…" value="' + esc(chatSearch) + '" style="padding-left:42px"><span style="position:absolute;left:14px;top:13px;width:18px;color:var(--muted)">' + icon('search') + '</span></div><button class="btn" data-new style="padding:13px 15px">＋</button></div>' +
        '<div class="chips"><button class="chip' + (!chatFilter ? ' on' : '') + '" data-f="">All (' + list.length + ')</button>' + usedP.map(id => '<button class="chip' + (chatFilter === id ? ' on' : '') + '" data-f="' + id + '">' + esc(personas[id].name) + '</button>').join('') + '</div>' +
        '<div class="item" data-g style="margin-bottom:10px;border-color:var(--accent)"><div class="avatar" style="background:var(--grad)">' + icon('group').replace('<svg', '<svg style="width:24px;height:24px"') + '</div><div class="grow"><b>Group chat · ' + esc(config.groupName || CFG.appName) + '</b><div class="muted small ellipsis">' + esc(groupMeta ? groupMeta.name + ': ' + groupMeta.last : 'Sab users ke saath') + '</div></div>' + (gUnread ? '<span class="unread">•</span>' : '') + '</div>' +
        '<div class="list">' + (arr.length ? arr.map(x => {
          const p = personas[x.pid] || { name: x.pname };
          return '<div class="item" data-c="' + esc(x.id) + '">' + avatar(p.name, '', p.color) + '<div class="grow"><div class="row between"><b class="ellipsis">' + esc(p.name) + ' <span class="muted" style="font-weight:400">↔ ' + esc(x.uname) + '</span></b><span class="muted small">' + fmtWhen(x.at) + '</span></div><div class="row between"><span class="muted small ellipsis">' + (x.by === 'a' ? 'You: ' : '') + esc(x.last || '') + '</span>' + (x.ua ? '<span class="unread">' + x.ua + '</span>' : '') + '</div></div></div>';
        }).join('') : '<div class="empty"><div class="e">💬</div>Koi chat nahi. ＋ dabao aur kisi bhi naam se user ko message karo.</div>') + '</div>';
      const qi = el.querySelector('[data-q]');
      qi.oninput = () => { chatSearch = qi.value; const pos = qi.selectionStart; draw(); const n = el.querySelector('[data-q]'); n.focus(); n.setSelectionRange(pos, pos); };
      el.querySelectorAll('[data-f]').forEach(c => c.onclick = () => { chatFilter = c.dataset.f; draw(); });
      el.querySelector('[data-new]').onclick = newChat;
      el.querySelector('[data-g]').onclick = openGroup;
      el.querySelectorAll('[data-c]').forEach(i => i.onclick = () => { const x = threads[i.dataset.c]; openThread(x.pid, x.uid); });
    };
    softChats = () => { if (tabsCtl.current === 'chats' && document.activeElement !== el.querySelector('[data-q]')) { const st = view.scrollTop; draw(); view.scrollTop = st; } };
    draw();
  }

  async function newChat(presetUid) {
    const ps = objList(personas).sort((a, b) => a.name.localeCompare(b.name));
    const us = objList(await DB.get('users')).sort((a, b) => String(a.name).localeCompare(b.name));
    if (!ps.length) return toast('Pehle More → Names me naam add karo');
    if (!us.length) return toast('Abhi koi user join nahi hua');
    const r = await UI.form('New chat', [
      { k: 'pid', label: 'Kis naam se message bhejna hai', type: 'select', options: ps.map(p => ({ v: p.id, t: p.name })) },
      { k: 'uid', label: 'Kis user ko', type: 'select', value: presetUid || '', options: us.map(u => ({ v: u.id, t: u.name + ' (+' + u.id + ')' })) }
    ], 'Open chat');
    if (r) openThread(r.pid, r.uid);
  }

  function openThread(pid, uid) {
    const p = personas[pid] || { name: (threads[pid + '__' + uid] || {}).pname || 'Name' };
    const u = users[uid] || { name: (threads[pid + '__' + uid] || {}).uname || uid };
    const cid = pid + '__' + uid;
    UI.page({
      titleHtml: '<span class="row" style="gap:10px">' + avatar(p.name, 'sm', p.color) + '<span style="min-width:0"><span class="ellipsis" style="display:block;font-size:15px">' + esc(p.name) + '</span><span class="muted small ellipsis" style="display:block;font-weight:400">to ' + esc(u.name) + '</span></span></span>',
      render: (pg) => {
        pg.actions.innerHTML = '<button class="iconbtn" data-pay style="color:var(--ok);font-weight:800">₹</button><button class="iconbtn" data-u>' + icon('users') + '</button><button class="iconbtn" data-del style="color:var(--danger)">' + icon('trash') + '</button>';
        pg.actions.querySelector('[data-pay]').onclick = () => adminSendMoney(pid, uid, () => w.now());
        pg.actions.querySelector('[data-u]').onclick = () => userPage(uid);
        pg.actions.querySelector('[data-del]').onclick = async () => {
          if (!await UI.confirm('Ye poora chat (' + p.name + ' ↔ ' + u.name + ') dono taraf se delete karein?', 'Delete chat')) return;
          await DB.update('', { ['msgs/' + cid]: null, ['threads/' + cid]: null, ['userThreads/' + uid + '/' + pid]: null });
          delete threads[cid]; toast('Chat deleted'); pg.close();
        };
        msgActions(pg, 'msgs/' + cid, () => w);
        const c = UI.chatPage(pg, async (text, img) => {
          const at = Date.now(), last = img ? '📷 Photo' : text.slice(0, 80);
          await DB.push('msgs/' + cid, { by: 'a', text, img: img || '', at });
          await DB.update('', {
            ['threads/' + cid + '/pid']: pid, ['threads/' + cid + '/uid']: uid, ['threads/' + cid + '/uname']: u.name, ['threads/' + cid + '/pname']: p.name,
            ['threads/' + cid + '/last']: last, ['threads/' + cid + '/at']: at, ['threads/' + cid + '/by']: 'a', ['threads/' + cid + '/ua']: 0, ['threads/' + cid + '/uu']: DB.inc(1),
            ['userThreads/' + uid + '/' + pid + '/last']: last, ['userThreads/' + uid + '/' + pid + '/at']: at, ['userThreads/' + uid + '/' + pid + '/uu']: DB.inc(1)
          });
          w.now();
        }, true);
        c.setPlaceholder('Message as ' + p.name + '…');
        const w = pg.scope.list('msgs/' + cid, list => {
          c.draw(UI.renderMessages(list, m => m.by === 'a'));
          if (threads[cid] && threads[cid].ua) { threads[cid].ua = 0; DB.update('threads/' + cid, { ua: 0 }).catch(() => { }); }
        }, 2500);
        DB.update('threads/' + cid, { ua: 0 }).catch(() => { });
      }
    });
  }

  function openGroup() {
    localStorage.setItem('bg_admin_group_seen', Date.now());
    UI.page({
      title: 'Group · ' + (config.groupName || CFG.appName),
      render: (pg) => {
        const ps = objList(personas).sort((a, b) => a.name.localeCompare(b.name));
        let asId = localStorage.getItem('bg_group_as') || 'admin';
        pg.actions.innerHTML = '<select class="input" style="padding:8px 10px;max-width:150px;font-size:13px" data-as><option value="admin">As: Admin</option>' + ps.map(p => '<option value="' + p.id + '"' + (p.id === asId ? ' selected' : '') + '>As: ' + esc(p.name) + '</option>').join('') + '</select>';
        pg.actions.insertAdjacentHTML('beforeend', '<button class="iconbtn" data-clr style="color:var(--danger)">' + icon('trash') + '</button>');
        pg.actions.querySelector('[data-clr]').onclick = async () => {
          if (!await UI.confirm('Poora group chat clear karein? Sab messages sabke liye hat jayenge.', 'Clear')) return;
          await DB.update('', { group: null, groupMeta: null }); w.clear(); toast('Group chat cleared');
        };
        msgActions(pg, 'group', () => w);
        const sel = pg.actions.querySelector('[data-as]');
        sel.onchange = () => { asId = sel.value; localStorage.setItem('bg_group_as', asId); };
        const c = UI.chatPage(pg, async (text, img) => {
          const at = Date.now();
          const name = asId === 'admin' ? 'Admin' : (personas[asId] || {}).name || 'Admin';
          await DB.push('group', { by: 'a', pid: asId, name, text, img: img || '', at });
          await DB.set('groupMeta', { last: img ? '📷 Photo' : text.slice(0, 80), name, by: 'admin', at });
          localStorage.setItem('bg_admin_group_seen', at);
          w.now();
        }, true);
        const w = pg.scope.list('group', list => {
          c.draw(UI.renderMessages(list, m => m.by === 'a', m => m.name + (m.by === 'u' ? ' · +' + m.uid : '')));
          localStorage.setItem('bg_admin_group_seen', Date.now());
        }, 2500);
      }
    });
  }

  /** Tap any message in an admin chat to copy or delete it (deletes for everyone). */
  function msgActions(pg, path, getW) {
    pg.body.addEventListener('click', (e) => {
      const m = e.target.closest('.msg'); if (!m || !m.dataset.mid) return;
      const id = m.dataset.mid;
      UI.sheet('Message', '<div class="list"><div class="item" data-a="copy">📋<span class="grow">Copy text</span></div><div class="item" data-a="del" style="color:var(--danger)">' + icon('trash') + '<span class="grow">Delete for everyone</span></div></div>', (sh, close) => {
        sh.querySelectorAll('[data-a]').forEach(b => b.onclick = async () => {
          close();
          if (b.dataset.a === 'copy') { try { await navigator.clipboard.writeText(m.childNodes[m.querySelector('.who') ? 1 : 0].textContent || ''); toast('Copied'); } catch (x) { toast('Copy nahi hua'); } return; }
          await DB.remove(path + '/' + id); getW().drop(id); toast('Deleted');
        });
      });
    });
  }

  /** Admin sends money to a user, shown in the chat as coming from the chat name. */
  async function adminSendMoney(pid, uid, after) {
    const p = personas[pid] || { name: 'Admin' };
    const u = (await DB.get('users/' + uid)) || {};
    const r = await UI.form('Send money: ' + p.name + ' → ' + (u.name || uid), [
      { k: 'w', label: 'User ke kis wallet me', type: 'select', value: 'money', options: [{ v: 'money', t: 'Money Wallet · ' + money(u.money) }, { v: 'wallet', t: 'Wallet · ' + money(u.wallet) }] },
      { k: 'amt', label: 'Amount', type: 'number' }, { k: 'note', label: 'Message (optional)' }], 'Send ✓');
    if (!r || !(Number(r.amt) > 0)) return;
    const a = Math.round(Number(r.amt) * 100) / 100, wk = r.w === 'wallet' ? 'wallet' : 'money';
    const k = DB.key(), at = Date.now(), cid = pid + '__' + uid, last = '💸 ' + money(a) + (r.note ? ' · ' + r.note : '');
    await DB.update('', {
      ['users/' + uid + '/' + wk]: DB.inc(a),
      ['txns/' + uid + '/' + k]: { type: 'received', amount: a, wallet: wk, note: 'Received from ' + p.name, at },
      ['transfers/' + k]: { uid, uname: u.name || uid, pid, pname: p.name, amount: a, src: wk, dir: 'in', note: r.note || '', at },
      ['msgs/' + cid + '/' + k]: { by: 'a', pay: true, amount: a, src: wk, text: r.note || '', at },
      ['threads/' + cid + '/pid']: pid, ['threads/' + cid + '/uid']: uid, ['threads/' + cid + '/uname']: u.name || uid, ['threads/' + cid + '/pname']: p.name,
      ['threads/' + cid + '/last']: last, ['threads/' + cid + '/at']: at, ['threads/' + cid + '/by']: 'a', ['threads/' + cid + '/uu']: DB.inc(1),
      ['userThreads/' + uid + '/' + pid + '/last']: last, ['userThreads/' + uid + '/' + pid + '/at']: at, ['userThreads/' + uid + '/' + pid + '/uu']: DB.inc(1)
    });
    toast('✓ ' + money(a) + ' bhej diye'); after && after();
  }

  function transfersPage() {
    UI.page({
      title: 'Money transfers', render: (pg) => {
        let f = 'out';
        const draw = (v) => {
          const all = objList(v).sort((a, b) => b.at - a.at);
          const arr = all.filter(x => x.dir === f);
          pg.body.innerHTML = '<div class="chips"><button class="chip' + (f === 'out' ? ' on' : '') + '" data-f="out">Users ne bheje (' + money(sum(all.filter(x => x.dir === 'out'))) + ')</button><button class="chip' + (f === 'in' ? ' on' : '') + '" data-f="in">Aapne bheje (' + money(sum(all.filter(x => x.dir === 'in'))) + ')</button></div><div class="list">' +
            (arr.map(x => '<div class="item" data-c="' + esc(x.pid) + '|' + esc(x.uid) + '">' + avatar(f === 'out' ? x.uname : x.pname, 'sm') + '<div class="grow"><b class="ellipsis" style="display:block">' + esc(f === 'out' ? x.uname + ' → ' + x.pname : x.pname + ' → ' + x.uname) + '</b><div class="muted small ellipsis">' + fmtWhen(x.at) + ' · ' + (x.src === 'money' ? 'Money Wallet' : 'Wallet') + (x.note ? ' · ' + esc(x.note) : '') + '</div></div><b class="' + (f === 'out' ? 'pos' : 'neg') + '">' + money(x.amount) + '</b></div>').join('') || '<div class="empty"><div class="e">💸</div>Koi transfer nahi</div>') + '</div>';
          pg.body.querySelectorAll('[data-f]').forEach(c => c.onclick = () => { f = c.dataset.f; draw(v); });
          pg.body.querySelectorAll('[data-c]').forEach(i => i.onclick = () => { const [pid, uid] = i.dataset.c.split('|'); openThread(pid, uid); });
        };
        pg.scope.watch('transfers', draw, 6000);
      }
    });
  }

  // ---------------- TASKS ----------------
  function renderTasks(el, scope) {
    el.innerHTML = '<button class="btn block" data-add style="margin-bottom:14px">＋ Naya task add karo</button><div class="list" data-l><div class="empty">…</div></div>';
    el.querySelector('[data-add]').onclick = () => editTask();
    const ac = AutoTask.cfgOf(config);
    el.querySelector('[data-add]').insertAdjacentHTML('afterend', '<div class="item" data-auto style="margin-bottom:14px;border-color:' + (ac.on ? 'var(--ok)' : 'var(--card-b)') + '"><div class="avatar" style="background:var(--grad);font-size:22px">⚡</div><div class="grow"><b>Auto tasks · ' + (ac.on ? '<span class="pos">ON</span>' : '<span class="muted">OFF</span>') + '</b><div class="muted small">Har ' + ac.every + ' sec naya task · ' + money(ac.min) + '–' + money(ac.max) + ' · ' + esc(ac.amounts) + '</div></div><span class="muted">›</span></div>');
    el.querySelector('[data-auto]').onclick = autoTaskPage;
    const L = el.querySelector('[data-l]');
    let tasks = [], subs = [];
    const draw = () => {
      const arr = tasks.sort((a, b) => (b.createdAt || 0) - (a.createdAt || 0));
      L.innerHTML = arr.length ? arr.map(x => {
        const ss = subs.filter(s => s.tid === x.id);
        return '<div class="item" data-id="' + x.id + '" style="' + (x.active === false ? 'opacity:.55' : '') + '"><div class="grow"><b class="ellipsis" style="display:block">' + esc(x.title) + '</b><div class="muted small ellipsis">' + esc(x.desc || '') + '</div>' +
          '<div class="small" style="margin-top:5px"><span class="pill approved">✓ ' + ss.filter(s => s.status === 'approved').length + '</span> <span class="pill pending">⏳ ' + ss.filter(s => s.status === 'pending').length + '</span> ' + (x.active === false ? '<span class="pill rejected">Hidden</span>' : '<span class="pill">Live</span>') + ' <span class="pill" style="color:var(--accent3)">' + (isPersonal(x) ? '👤 ' + assignedCount(x) + ' user' : '👥 Sab') + '</span></div></div>' +
          '<div class="task-price">' + money(x.price) + '</div></div>';
      }).join('') : '<div class="empty"><div class="e">📝</div>Abhi koi task nahi</div>';
      L.querySelectorAll('[data-id]').forEach(i => i.onclick = () => taskMenu(tasks.find(x => x.id === i.dataset.id)));
    };
    scope.watch('tasks', v => { tasks = objList(v); draw(); }, 8000);
    scope.watch('subs', v => { subs = objList(v); draw(); }, 10000);
  }

  function taskMenu(x) {
    UI.sheet(x.title, '<div class="task-price" style="margin-bottom:10px">' + money(x.price) + '</div><div class="list">' +
      '<div class="item" data-a="edit">' + icon('edit') + '<span class="grow">Edit (naam, detail, price)</span></div>' +
      '<div class="item" data-a="who">' + icon('users') + '<span class="grow">Kisko dikhe: <b>' + (isPersonal(x) ? assignedCount(x) + ' chune hue user' : 'Sab users') + '</b></span><span class="muted">›</span></div>' +
      '<div class="item" data-a="toggle">' + icon(x.active === false ? 'check' : 'x') + '<span class="grow">' + (x.active === false ? 'Users ko dikhao (Live)' : 'Users se chhupao (Hide)') + '</span></div>' +
      '<div class="item" data-a="del" style="color:var(--danger)">' + icon('trash') + '<span class="grow">Delete task</span></div></div>', (sh, close) => {
      sh.querySelectorAll('[data-a]').forEach(b => b.onclick = async () => {
        close();
        const a = b.dataset.a;
        if (a === 'edit') editTask(x);
        if (a === 'who') {
          const r = await UI.form('Kisko dikhe', [{ k: 'who', label: x.title, type: 'select', value: isPersonal(x) ? 'some' : 'all', options: [{ v: 'all', t: '👥 Sab users ko' }, { v: 'some', t: '👤 Sirf chune hue users ko' }] }], 'Next');
          if (!r) return;
          if (r.who === 'all') await DB.update('tasks/' + x.id, { assign: 'all', users: null });
          else { const picked = await pickUsers(x.users); if (!picked) return; await DB.update('tasks/' + x.id, { assign: 'some', users: picked }); }
          toast('✓ Updated'); tabsCtl.go('tasks');
        }
        if (a === 'toggle') { await DB.update('tasks/' + x.id, { active: x.active === false }); toast('Updated'); tabsCtl.go('tasks'); }
        if (a === 'del' && await UI.confirm('"' + x.title + '" delete karein?', 'Delete')) { await DB.remove('tasks/' + x.id); toast('Deleted'); tabsCtl.go('tasks'); }
      });
    });
  }

  // ---- auto task generator ----
  function autoTaskPage() {
    UI.page({
      title: '⚡ Auto tasks', render: (pg) => {
        const c = AutoTask.cfgOf(config);
        let users = c.users || null;
        const f = (k, label, val, type, ph) => '<div class="field"><label>' + label + '</label>' + (type === 'textarea' ? '<textarea class="input" data-k="' + k + '" rows="5">' + esc(val || '') + '</textarea>' : '<input class="input" data-k="' + k + '" type="' + (type || 'text') + '" value="' + esc(val == null ? '' : val) + '" placeholder="' + esc(ph || '') + '">') + '</div>';
        const sw = (k, label, sub) => '<div class="item" style="cursor:default;margin-bottom:10px"><div class="grow"><b>' + label + '</b><div class="muted small">' + sub + '</div></div><label class="switch"><input type="checkbox" data-sw="' + k + '"' + (c[k] ? ' checked' : '') + '><span></span></label></div>';
        pg.body.innerHTML =
          sw('on', 'Auto tasks chalu', 'Har kuch second me apne aap naya task aayega') +
          '<div class="card" data-prev><b>Live preview</b><div class="muted small">…</div></div>' +
          '<div class="card"><h3>Timing aur price</h3><div class="grid2">' + f('every', 'Har kitne second me', c.every, 'number') + f('show', 'User ko ek saath kitne dikhe', c.show, 'number') +
          f('min', 'Min price (₹)', c.min, 'number') + f('max', 'Max price (₹)', c.max, 'number') + '</div>' +
          sw('decimals', 'Paise me bhi price (jaise ₹111.92)', 'Band = sirf poore rupaye (jaise ₹112)') + '</div>' +
          '<div class="card"><h3>Calculation</h3>' + f('amounts', 'Amounts (ye kabhi nahi badlenge)', c.amounts, 'text', '10000,5000,30000,21000') +
          '<div class="grid2">' + f('people', 'Ek task me kitne naam', c.people, 'text', '2-4') + f('items', 'Har naam me kitne amount', c.items, 'text', '1-3') +
          f('qty', 'Quantity (× kitna)', c.qty, 'text', '1-24') + '<div class="field"><label>Nishan</label><select class="input" data-k="sym"><option value="*"' + (c.sym === '*' ? ' selected' : '') + '>10000*12</option><option value="x"' + (c.sym === 'x' ? ' selected' : '') + '>10000x12</option></select></div></div>' +
          f('names', 'Apne naam bhi daalo (optional, ek line me ek) — warna apne aap alag alag naam banenge', c.names, 'textarea') + '</div>' +
          '<div class="card"><h3>Task ka title</h3>' + f('titles', 'Ek line me ek title. {to} = kisko bhejna hai, {money} = random amount', c.titles, 'textarea') +
          f('to', '{to} ke naam (ek line me ek)', c.to, 'textarea') + '<button class="btn ghost block sm" data-fillto>Chat names se bharo</button></div>' +
          '<div class="card"><h3>Kisko milein</h3>' + sw('perUser', 'Har user ko alag task', 'Band = sab users ko ek jaisa task') +
          '<div class="field"><label>Users</label><select class="input" data-k="assign"><option value="all"' + (c.assign !== 'some' ? ' selected' : '') + '>👥 Sab users</option><option value="some"' + (c.assign === 'some' ? ' selected' : '') + '>👤 Sirf chune hue users</option></select></div>' +
          '<button class="btn ghost block sm" data-pick>Users chuno (' + Object.keys(users || {}).length + ')</button></div>' +
          '<button class="btn block" data-save>Save</button><button class="btn ghost block" data-seed style="margin-top:10px">🔀 Sab naye tasks (naya sequence)</button>';
        const read = () => {
          const o = Object.assign({}, c);
          pg.body.querySelectorAll('[data-k]').forEach(i => o[i.dataset.k] = i.value.trim());
          pg.body.querySelectorAll('[data-sw]').forEach(i => o[i.dataset.sw] = i.checked);
          ['every', 'show', 'min', 'max'].forEach(k => o[k] = Number(o[k]) || AutoTask.DEFAULTS[k]);
          o.every = Math.max(5, o.every);
          o.users = users;
          return o;
        };
        const P = pg.body.querySelector('[data-prev]');
        const preview = () => {
          const o = read(); o.on = true; o.startAt = o.startAt || Date.now() - 3600e3;
          const every = Math.max(5, o.every), left = every - Math.floor(Date.now() / 1000) % every;
          const tk = AutoTask.latest({ autoTask: o }, (objList(users || {})[0] || {}).id || 'preview', 2);
          P.innerHTML = '<div class="row between"><b>Live preview</b><span class="pill pending">Agla task ' + left + 's me</span></div>' + tk.map(x => '<div class="divider"></div><div class="row between"><b class="ellipsis">' + esc(x.title) + '</b><b class="pos">' + money(x.price) + '</b></div><div style="white-space:pre-wrap;font-family:monospace;font-size:12.5px;margin-top:6px">' + esc(x.desc) + '</div><div class="muted small" style="margin-top:4px">' + esc(x.answer.split('\n').pop()) + '</div>').join('');
        };
        preview(); pg.scope.every(preview, 1000);
        pg.body.querySelector('[data-fillto]').onclick = () => { pg.body.querySelector('[data-k="to"]').value = objList(personas).map(p => p.name).sort().join('\n'); };
        pg.body.querySelector('[data-pick]').onclick = async () => { const r = await pickUsers(users || {}, 'Auto tasks kisko milein?'); if (r) { users = r; pg.body.querySelector('[data-pick]').textContent = 'Users chuno (' + Object.keys(r).length + ')'; pg.body.querySelector('[data-k="assign"]').value = 'some'; } };
        const save = async (o, msg) => {
          if (o.min > o.max) return toast('Min price, max se zyada nahi ho sakta');
          if (o.on && !c.on) o.startAt = Date.now();
          if (!o.on) o.startAt = null;
          if (o.on && !o.startAt) o.startAt = Date.now();
          await DB.update('config', { autoTask: o }); config.autoTask = o; Object.assign(c, o); toast(msg || '✓ Saved — users ke app me ~20 sec me lagega');
        };
        pg.body.querySelector('[data-save]').onclick = () => save(read());
        pg.body.querySelector('[data-seed]').onclick = async () => { const o = read(); o.seed = Math.floor(Math.random() * 1e9); o.startAt = Date.now(); await save(o, '✓ Naya sequence shuru'); preview(); };
      }
    });
  }

  /** Who can see a task: everyone, or only the chosen users. */
  const isPersonal = x => x.assign === 'some';
  const assignedCount = x => Object.keys(x.users || {}).length;

  /** Checkbox list of users with search; resolves to {uid:true,...} or null if cancelled. */
  async function pickUsers(selected, title) {
    const us = objList(await DB.get('users')).sort((a, b) => String(a.name).localeCompare(b.name));
    if (!us.length) { toast('Abhi koi user join nahi hua'); return null; }
    const sel = Object.assign({}, selected || {});
    return new Promise(res => {
      let done = false;
      UI.sheet(title || 'Kis user ko task dena hai?',
        '<input class="input" data-q placeholder="Search naam / mobile…" style="margin-bottom:10px">' +
        '<div class="row between" style="margin-bottom:8px"><span class="muted small" data-n></span><button class="btn ghost sm" data-all>Sab chuno</button></div>' +
        '<div class="list" data-l style="max-height:46vh;overflow-y:auto"></div><button class="btn block" data-ok style="margin-top:12px">✓ Done</button>', (sh, close) => {
          const L = sh.querySelector('[data-l]'), N = sh.querySelector('[data-n]');
          let q = '';
          const vis = () => us.filter(u => !q || (u.name + ' ' + u.id).toLowerCase().includes(q));
          const draw = () => {
            L.innerHTML = vis().map(u => '<label class="item" style="gap:12px"><input type="checkbox" data-u="' + esc(u.id) + '"' + (sel[u.id] ? ' checked' : '') + ' style="width:20px;height:20px;accent-color:var(--accent)">' + avatar(u.name, 'sm') + '<div class="grow"><b class="ellipsis" style="display:block">' + esc(u.name) + '</b><div class="muted small">+' + esc(u.id) + '</div></div></label>').join('');
            N.textContent = Object.keys(sel).length + ' chune gaye';
            L.querySelectorAll('[data-u]').forEach(c => c.onchange = () => { if (c.checked) sel[c.dataset.u] = true; else delete sel[c.dataset.u]; N.textContent = Object.keys(sel).length + ' chune gaye'; });
          };
          sh.querySelector('[data-q]').oninput = e => { q = e.target.value.toLowerCase(); draw(); };
          sh.querySelector('[data-all]').onclick = () => { const v = vis(); const all = v.every(u => sel[u.id]); v.forEach(u => { if (all) delete sel[u.id]; else sel[u.id] = true; }); draw(); };
          sh.querySelector('[data-ok]').onclick = () => { if (!Object.keys(sel).length) return toast('Kam se kam ek user chuno'); done = true; close(); res(sel); };
          draw();
          const iv = setInterval(() => { if (!document.body.contains(sh)) { clearInterval(iv); if (!done) res(null); } }, 300);
        });
    });
  }

  async function editTask(x, presetUid) {
    const who = x ? (isPersonal(x) ? 'some' : 'all') : (presetUid ? 'some' : 'all');
    const r = await UI.form(x ? 'Edit task' : 'New task', [
      { k: 'title', label: 'Task ka naam', value: x && x.title, placeholder: 'e.g. Video like + share karo' },
      { k: 'desc', label: 'Detail / instructions', type: 'textarea', value: x && x.desc },
      { k: 'link', label: 'Link (optional)', value: x && x.link, placeholder: 'https://…' },
      { k: 'price', label: 'Price / Paisa (' + CFG.currency + ')', type: 'number', value: x ? x.price : '', placeholder: '50' },
      { k: 'who', label: 'Ye task kisko dikhe', type: 'select', value: who, options: [{ v: 'all', t: '👥 Sab users ko' }, { v: 'some', t: '👤 Sirf chune hue users ko' }] }
    ], x ? 'Save' : (presetUid ? 'Next: user chuno →' : 'Add task'));
    if (!r) return;
    if (!r.title || !(Number(r.price) >= 0) || r.price === '') return toast('Naam aur price dono bharo');
    const data = { title: r.title, desc: r.desc, link: r.link, price: Number(r.price), assign: r.who === 'some' ? 'some' : 'all', users: null };
    if (data.assign === 'some') {
      const pre = (x && x.users) || (presetUid ? { [presetUid]: true } : {});
      const picked = await pickUsers(pre);
      if (!picked) return toast('Cancel — task save nahi hua');
      data.users = picked;
    }
    try {
      if (x) await DB.update('tasks/' + x.id, data);
      else await DB.push('tasks', Object.assign(data, { active: true, createdAt: Date.now() }));
      toast('✓ Saved' + (data.assign === 'some' ? ' · ' + Object.keys(data.users).length + ' user(s) ko diya' : ''));
      if (!presetUid) tabsCtl.go('tasks');
    } catch (e) { toast(e.message); }
  }

  // ---------------- MORE ----------------
  function renderMore(el) {
    const items = [
      ['control', 'gear', 'App control', 'Features on/off, maintenance, sabko logout'],
      ['broadcast', 'send', 'Broadcast message', 'Ek naam se sab users ko message'],
      ['users', 'users', 'Users', 'Sab members, dono wallet ka balance, block, delete'],
      ['trf', 'wallet', 'Money transfers', 'Users ne kisko kitne bheje'],
      ['names', 'chat', 'Chat names (' + Object.keys(personas).length + ')', '50+ naam jinse aap message karte ho'],
      ['earn', 'chart', 'Total earning', 'Jama, nikasi, payouts ka hisaab'],
      ['calc', 'calc', 'Calculator', ''],
      ['settings', 'gear', 'Settings', 'Group naam, UPI, password, notice, server'],
      ['theme', 'moon', 'Light / Dark theme', ''],
      ['data', 'trash', 'Data tools', 'Chats / requests saaf karo, reset']
    ];
    el.innerHTML = '<div class="list">' + items.map(i => '<div class="item" data-a="' + i[0] + '"><div class="avatar sm" style="background:var(--card);color:var(--accent)">' + icon(i[1]).replace('<svg', '<svg style="width:20px;height:20px"') + '</div><div class="grow"><b>' + esc(i[2]) + '</b>' + (i[3] ? '<div class="muted small">' + esc(i[3]) + '</div>' : '') + '</div><span class="muted">›</span></div>').join('') + '</div>' +
      '<p class="muted small" style="text-align:center;margin-top:20px">' + (DB.cloud ? '🟢 Online · ' + esc(DB.url.replace(/^https:\/\//, '')) : '🟡 Demo mode — Settings me Firebase URL daalo') + '</p>';
    el.querySelectorAll('[data-a]').forEach(b => b.onclick = () => {
      const a = b.dataset.a;
      if (a === 'users') usersPage(); else if (a === 'names') namesPage(); else if (a === 'earn') earningsPage();
      else if (a === 'calc') calcPage(); else if (a === 'settings') settingsPage(); else if (a === 'theme') UI.toggleTheme();
      else if (a === 'trf') transfersPage();
      else if (a === 'control') controlPage(); else if (a === 'broadcast') broadcastPage(); else if (a === 'data') dataPage();
    });
  }

  function calcPage() { UI.page({ title: 'Calculator', render: pg => UI.calculator(pg.body) }); }

  // ---- users ----
  function usersPage() {
    UI.page({
      title: 'Users', render: (pg) => {
        let q = '';
        pg.body.innerHTML = '<input class="input" data-q placeholder="Search naam / mobile…" style="margin-bottom:12px"><div class="list" data-l></div>';
        const L = pg.body.querySelector('[data-l]');
        let us = [];
        const draw = () => {
          const arr = us.filter(u => !q || (u.name + ' ' + u.id).toLowerCase().includes(q)).sort((a, b) => (b.lastSeen || 0) - (a.lastSeen || 0));
          L.innerHTML = '<div class="muted small" style="margin:0 4px 4px">' + arr.length + ' users</div>' + (arr.map(u => '<div class="item" data-u="' + esc(u.id) + '">' + avatar(u.name, 'sm') + '<div class="grow"><b class="ellipsis" style="display:block">' + esc(u.name) + (u.blocked ? ' 🚫' : '') + '</b><div class="muted small">+' + esc(u.id) + ' · ' + (Date.now() - (u.lastSeen || 0) < 3 * 60e3 ? '🟢 online' : 'seen ' + fmtWhen(u.lastSeen)) + '</div></div><div style="text-align:right"><b>' + money(u.wallet) + '</b><div class="small" style="color:var(--accent3)">💸 ' + money(u.money) + '</div></div></div>').join('') || '<div class="empty">Abhi koi user nahi</div>');
          L.querySelectorAll('[data-u]').forEach(i => i.onclick = () => userPage(i.dataset.u));
        };
        pg.body.querySelector('[data-q]').oninput = (e) => { q = e.target.value.toLowerCase(); draw(); };
        pg.scope.watch('users', v => { us = objList(v); draw(); }, 8000);
      }
    });
  }

  function userPage(uid) {
    UI.page({
      title: 'User', render: (pg) => {
        const draw = async () => {
          const [u, tx, tk] = await Promise.all([DB.get('users/' + uid), DB.get('txns/' + uid, { last: 50 }), DB.get('tasks')]);
          const tasksCache = tk || {};
          if (!u) { pg.body.innerHTML = '<div class="empty">User nahi mila</div>'; return; }
          const txl = objList(tx).sort((a, b) => b.at - a.at);
          pg.body.innerHTML =
            '<div class="row" style="margin-bottom:14px">' + avatar(u.name) + '<div class="grow"><b style="font-size:18px">' + esc(u.name) + (u.blocked ? ' 🚫' : '') + '</b><div class="muted small">+' + esc(uid) + ' · joined ' + fmtDate(u.joinedAt) + '</div></div><a class="iconbtn" href="tel:' + esc(uid) + '" style="color:inherit;text-decoration:none">📞</a></div>' +
            '<div class="card hero" data-script="₹"><div class="label">Wallet</div><div class="big">' + money(u.wallet) + '</div><div class="small">Earning ' + money(u.earned) + ' · Tasks ' + (u.tasksDone || 0) + '</div></div>' +
            '<div class="card hero money" data-script="₹"><div class="label">💸 Money Wallet</div><div class="big">' + money(u.money) + '</div><div class="small">Transfer kiye: ' + money(u.sent) + '</div></div>' +
            '<div class="grid2">' + stat('Jama', money(u.deposited), 'var(--ok)') + stat('Nikasi', money(u.withdrawn), 'var(--danger)') + '</div>' +
            '<div class="grid2" style="margin-top:12px"><button class="btn" data-a="bonus">＋ Bonus / Add</button><button class="btn ghost" data-a="debit">－ Deduct</button>' +
            '<button class="btn" data-a="task" style="grid-column:span 2">📝 Is user ko alag task do</button>' +
            '<button class="btn ghost" data-a="chat">💬 Message</button><button class="btn ' + (u.blocked ? 'ok' : 'bad') + '" data-a="block">' + (u.blocked ? 'Unblock' : 'Block') + '</button>' +
            '<button class="btn ghost" data-a="edit">✏️ Edit naam / wallet</button><button class="btn ghost" data-a="del" style="color:var(--danger)">🗑 Delete user</button></div>' +
            '<div class="sec-title">Is user ke personal tasks</div><div class="list">' + (objList(tasksCache).filter(t => isPersonal(t) && (t.users || {})[uid]).map(t => '<div class="item" data-tk="' + esc(t.id) + '"><div class="grow"><b class="ellipsis" style="display:block">' + esc(t.title) + '</b><div class="muted small">' + (assignedCount(t) > 1 ? assignedCount(t) + ' users ko diya' : 'Sirf is user ka') + (t.active === false ? ' · Hidden' : '') + '</div></div><b class="task-price" style="font-size:16px">' + money(t.price) + '</b></div>').join('') || '<div class="muted small" style="padding:0 4px">Koi personal task nahi (sab users wale tasks isko bhi dikhte hain)</div>') + '</div>' +
            '<div class="sec-title">Is user ke chats</div><div class="list">' + (objList(threads).filter(x => x.uid === uid).sort((a, b) => (b.at || 0) - (a.at || 0)).map(x => '<div class="item" data-th="' + esc(x.pid) + '">' + avatar(x.pname, 'sm', (personas[x.pid] || {}).color) + '<div class="grow"><b class="ellipsis">' + esc(x.pname) + '</b><div class="muted small ellipsis">' + esc(x.last || '') + '</div></div><span class="muted small">' + fmtWhen(x.at) + '</span></div>').join('') || '<div class="muted small" style="padding:0 4px">Koi chat nahi</div>') + '</div>' +
            '<div class="sec-title">Transactions</div><div class="list">' + (txl.map(x => '<div class="item" style="cursor:default"><div class="grow"><div class="ellipsis">' + esc(x.note || x.type) + '</div><div class="muted small">' + fmtWhen(x.at) + '</div></div><b class="' + (x.amount >= 0 ? 'pos' : 'neg') + '">' + (x.amount >= 0 ? '+' : '') + money(x.amount) + '</b></div>').join('') || '<div class="empty">—</div>') + '</div>';
          pg.body.querySelectorAll('[data-th]').forEach(b => b.onclick = () => openThread(b.dataset.th, uid));
          pg.body.querySelectorAll('[data-tk]').forEach(b => b.onclick = () => taskMenu(Object.assign({ id: b.dataset.tk }, tasksCache[b.dataset.tk])));
          pg.body.querySelectorAll('[data-a]').forEach(b => b.onclick = async () => {
            const a = b.dataset.a;
            if (a === 'chat') return newChat(uid);
            if (a === 'task') { await editTask(null, uid); return draw(); }
            if (a === 'block') { await DB.update('users/' + uid, { blocked: !u.blocked }); toast(u.blocked ? 'Unblocked' : 'Blocked'); return draw(); }
            if (a === 'edit') {
              const r = await UI.form('Edit user', [{ k: 'name', label: 'Naam', value: u.name }, { k: 'wallet', label: 'Wallet balance (exact set karo)', type: 'number', value: u.wallet || 0 }, { k: 'money', label: 'Money Wallet balance (exact set karo)', type: 'number', value: u.money || 0 }, { k: 'earned', label: 'Total earning', type: 'number', value: u.earned || 0 }], 'Save');
              if (!r) return;
              const nw = Number(r.wallet) || 0, diff = Math.round((nw - (Number(u.wallet) || 0)) * 100) / 100;
              const up = { ['users/' + uid + '/name']: r.name || u.name, ['users/' + uid + '/wallet']: nw, ['users/' + uid + '/earned']: Number(r.earned) || 0 };
              if (diff) up['txns/' + uid + '/' + DB.key()] = { type: diff > 0 ? 'bonus' : 'debit', amount: diff, note: 'Balance adjusted by admin', at: Date.now() };
              const nm = Number(r.money) || 0, dm = Math.round((nm - (Number(u.money) || 0)) * 100) / 100;
              up['users/' + uid + '/money'] = nm;
              if (dm) up['txns/' + uid + '/' + DB.key() + 'm'] = { type: dm > 0 ? 'bonus' : 'debit', amount: dm, wallet: 'money', note: 'Money Wallet adjusted by admin', at: Date.now() };
              await DB.update('', up); toast('✓ Saved'); return draw();
            }
            if (a === 'del') {
              if (!await UI.confirm('"' + u.name + '" ko poori tarah delete karein? Wallet, history aur chats sab hat jayenge.', 'Delete')) return;
              const up = { ['users/' + uid]: null, ['txns/' + uid]: null, ['userReqs/' + uid]: null, ['userSubs/' + uid]: null, ['userThreads/' + uid]: null };
              objList(threads).filter(x => x.uid === uid).forEach(x => { up['threads/' + x.id] = null; up['msgs/' + x.id] = null; });
              await DB.update('', up); toast('User deleted'); return pg.close();
            }
            const r = await UI.form(a === 'bonus' ? 'Balance add karo' : 'Balance deduct karo', [{ k: 'w', label: 'Kaunsa wallet', type: 'select', value: 'wallet', options: [{ v: 'wallet', t: 'Wallet · ' + money(u.wallet) }, { v: 'money', t: 'Money Wallet · ' + money(u.money) }] }, { k: 'amt', label: 'Amount', type: 'number' }, { k: 'note', label: 'Reason', value: a === 'bonus' ? 'Bonus' : 'Adjustment' }], 'Done');
            if (!r || !(Number(r.amt) > 0)) return;
            const wk = r.w === 'money' ? 'money' : 'wallet';
            const amt = Number(r.amt) * (a === 'bonus' ? 1 : -1), at = Date.now();
            const up = { ['users/' + uid + '/' + wk]: DB.inc(amt), ['txns/' + uid + '/' + DB.key()]: { type: a === 'bonus' ? 'bonus' : 'debit', amount: amt, wallet: wk, note: r.note || '', at } };
            if (a === 'bonus' && wk === 'wallet') up['users/' + uid + '/earned'] = DB.inc(amt);
            await DB.update('', up); toast('✓ Done'); draw();
          });
        };
        draw();
      }
    });
  }

  // ---- names (personas) ----
  function namesPage() {
    UI.page({
      title: 'Chat names', render: (pg) => {
        pg.actions.innerHTML = '<button class="iconbtn" data-add>' + icon('plus') + '</button>';
        const draw = async () => {
          personas = (await DB.get('personas')) || {};
          const arr = objList(personas).sort((a, b) => a.name.localeCompare(b.name));
          pg.body.innerHTML = '<div class="grid2" style="margin-bottom:12px"><button class="btn" data-bulk>＋ Bahut saare naam</button><button class="btn ghost" data-seed>50 sample naam</button></div>' +
            '<div class="muted small" style="margin:0 4px 8px">' + arr.length + ' naam · har naam ka har user ke saath alag chat hota hai</div><div class="list">' +
            arr.map(p => '<div class="item" data-p="' + p.id + '">' + avatar(p.name, 'sm', p.color) + '<div class="grow"><b>' + esc(p.name) + '</b>' + (p.about ? '<div class="muted small ellipsis">' + esc(p.about) + '</div>' : '') + '</div><span class="muted">›</span></div>').join('') + '</div>';
          pg.body.querySelector('[data-bulk]').onclick = async () => {
            const r = await UI.form('Naam add karo', [{ k: 'names', label: 'Ek line me ek naam', type: 'textarea', placeholder: 'Rahul\nPriya\nAmit' }], 'Add');
            if (!r || !r.names) return;
            const up = {}; let i = 0;
            r.names.split('\n').map(s => s.trim()).filter(Boolean).forEach(n => { up[DB.key() + (i++)] = { name: n, color: UI.colorFor(n), at: Date.now() }; });
            await DB.update('personas', up); toast(i + ' naam add hue'); draw();
          };
          pg.body.querySelector('[data-seed]').onclick = async () => { await seedNames(); toast('50 naam add hue'); draw(); };
          pg.body.querySelectorAll('[data-p]').forEach(i => i.onclick = () => editName(personas[i.dataset.p], i.dataset.p, draw));
        };
        pg.actions.querySelector('[data-add]').onclick = () => editName(null, null, draw);
        draw();
      }
    });
  }
  async function editName(p, id, after) {
    const fields = [{ k: 'name', label: 'Naam', value: p && p.name }, { k: 'about', label: 'Status / about (optional)', value: p && p.about }];
    if (p) fields.push({ k: 'del', label: 'Delete this name?', type: 'select', value: 'no', options: [{ v: 'no', t: 'No, keep' }, { v: 'yes', t: 'Yes, delete' }] });
    const r = await UI.form(p ? 'Edit name' : 'New name', fields, 'Save');
    if (!r) return;
    if (r.del === 'yes') { await DB.remove('personas/' + id); toast('Deleted'); return after(); }
    if (!r.name) return;
    if (p) await DB.update('personas/' + id, { name: r.name, about: r.about });
    else await DB.push('personas', { name: r.name, about: r.about, color: UI.colorFor(r.name), at: Date.now() });
    toast('✓ Saved'); after();
  }

  // ---- earnings ----
  function earningsPage() {
    UI.page({
      title: 'Total earning', render: async (pg) => {
        const [u, dep, wd] = await Promise.all(['users', 'deposits', 'withdraws'].map(p => DB.get(p)));
        const us = objList(u), D = objList(dep).filter(x => x.status === 'approved'), W = objList(wd).filter(x => x.status === 'approved');
        const d0 = new Date(); d0.setHours(0, 0, 0, 0);
        const wk = d0.getTime() - 6 * 864e5, mo = new Date(d0.getFullYear(), d0.getMonth(), 1).getTime();
        const range = (arr, from) => sum(arr.filter(x => x.at >= from));
        const net = sum(D) - sum(W);
        pg.body.innerHTML =
          '<div class="card hero" data-script="₹"><div class="label">Net earning (Jama − Nikasi)</div><div class="big">' + money(net) + '</div><div class="small">Users ke wallet me abhi: ' + money(sum(us, x => x.wallet)) + '</div></div>' +
          '<div class="sec-title">Jama (deposits)</div><div class="grid3">' + stat('Aaj', money(range(D, d0.getTime())), 'var(--ok)') + stat('7 din', money(range(D, wk)), 'var(--ok)') + stat('Is mahine', money(range(D, mo)), 'var(--ok)') + '</div>' +
          '<div class="sec-title">Nikasi (withdraw paid)</div><div class="grid3">' + stat('Aaj', money(range(W, d0.getTime())), 'var(--danger)') + stat('7 din', money(range(W, wk)), 'var(--danger)') + stat('Is mahine', money(range(W, mo)), 'var(--danger)') + '</div>' +
          '<div class="sec-title">Overall</div><div class="grid2">' + stat('Total jama', money(sum(D)), 'var(--ok)') + stat('Total nikasi', money(sum(W)), 'var(--danger)') + stat('Task payouts + bonus', money(sum(us, x => x.earned)), 'var(--accent)') + stat('Users', us.length, 'var(--accent2)') + '</div>' +
          '<div class="sec-title">Deposits · last 7 days</div><div class="card">' + UI.bars(UI.last7(D, x => x.at, x => x.amount)) + '</div>' +
          '<div class="sec-title">Recent deposits</div><div class="list">' + (D.sort((a, b) => b.at - a.at).slice(0, 30).map(x => '<div class="item" style="cursor:default">' + avatar(x.uname, 'sm') + '<div class="grow"><b class="ellipsis">' + esc(x.uname) + '</b><div class="muted small">' + fmtWhen(x.at) + '</div></div><b class="pos">+' + money(x.amount) + '</b></div>').join('') || '<div class="empty">—</div>') + '</div>';
      }
    });
  }

  // ---- app control ----
  function controlPage() {
    UI.page({
      title: 'App control', render: (pg) => {
        const c = config;
        const sw = (k, label, sub, def) => '<div class="item" style="cursor:default"><div class="grow"><b>' + label + '</b><div class="muted small">' + sub + '</div></div><label class="switch"><input type="checkbox" data-sw="' + k + '"' + ((c[k] === undefined ? def : c[k]) ? ' checked' : '') + '><span></span></label></div>';
        pg.body.innerHTML =
          '<div class="sec-title" style="margin-top:0">User app features</div><div class="list">' +
          sw('allowNewUsers', 'Naye users join kar sakein', 'Band karne par sirf purane users login kar payenge', true) +
          sw('allowTasks', 'Tasks dikhao', 'Band karne par Tasks section khali dikhega', true) +
          sw('allowDeposit', 'Add money chalu', 'Users add-money request bhej sakein', true) +
          sw('allowWithdraw', 'Withdraw chalu', 'Users withdraw request bhej sakein', true) +
          sw('allowGroupChat', 'Group chat me users likh sakein', 'Band = sirf admin likhega, users padhenge', true) +
          sw('allowUserChat', 'Users private chat me reply kar sakein', 'Band = users sirf padh sakenge', true) +
          sw('allowTransfer', 'Money transfer chalu', 'Users chat me naamo ko paise bhej sakein', true) +
          '</div><div class="sec-title">Maintenance</div><div class="list">' +
          sw('maintenance', 'Maintenance mode', 'User app band ho jayega, sirf neeche ka message dikhega', false) + '</div>' +
          '<div class="field" style="margin-top:10px"><label>Maintenance message</label><textarea class="input" data-mm>' + esc(c.maintenanceMsg || 'App abhi update ho raha hai, thodi der baad aayein 🙏') + '</textarea></div>' +
          '<button class="btn block" data-save>Save</button>' +
          '<div class="sec-title">Sessions</div><button class="btn ghost block" data-out style="color:var(--danger)">Sab users ko logout karo</button>' +
          '<p class="muted small">Sab users ko dobara naam, mobile aur password daal ke login karna padega (password badalne ke baad ye karo).</p>';
        pg.body.querySelector('[data-save]').onclick = async () => {
          const up = { maintenanceMsg: pg.body.querySelector('[data-mm]').value.trim() };
          pg.body.querySelectorAll('[data-sw]').forEach(i => up[i.dataset.sw] = i.checked);
          await DB.update('config', up); Object.assign(config, up); toast('✓ Saved — users ke app me 30 sec me lagega');
        };
        pg.body.querySelector('[data-out]').onclick = async () => {
          if (!await UI.confirm('Sab users ko logout karein?', 'Logout all')) return;
          await DB.update('config', { sessionVersion: DB.inc(1) }); config = (await DB.get('config')) || config; toast('✓ Sab users logout ho jayenge');
        };
      }
    });
  }

  // ---- broadcast ----
  function broadcastPage() {
    UI.page({
      title: 'Broadcast', render: async (pg) => {
        const ps = objList(personas).sort((a, b) => a.name.localeCompare(b.name));
        const us = objList(await DB.get('users')).filter(u => !u.blocked);
        pg.body.innerHTML =
          '<div class="card small muted">Ek hi message, chuna hua naam, sab users ke private chat me alag-alag jayega.</div>' +
          '<div class="field"><label>Kis naam se</label><select class="input" data-p>' + ps.map(p => '<option value="' + p.id + '">' + esc(p.name) + '</option>').join('') + '</select></div>' +
          '<div class="field"><label>Kisko</label><select class="input" data-to><option value="all">Sab users (' + us.length + ')</option><option value="online">Sirf online users</option><option value="group">Sirf group chat me</option></select></div>' +
          '<div class="field"><label>Message</label><textarea class="input" data-m placeholder="Namaste! Aaj naya task aaya hai…"></textarea></div>' +
          '<button class="btn block" data-go>📢 Bhejo</button>';
        pg.body.querySelector('[data-go]').onclick = async (ev) => {
          const pid = pg.body.querySelector('[data-p]').value, to = pg.body.querySelector('[data-to]').value, text = pg.body.querySelector('[data-m]').value.trim();
          const p = personas[pid]; if (!text || (!p && to !== 'group')) return toast('Message likho');
          ev.target.disabled = true;
          try {
            const at = Date.now(), last = text.slice(0, 80);
            if (to === 'group') {
              const name = p ? p.name : 'Admin';
              await DB.push('group', { by: 'a', pid, name, text, img: '', at });
              await DB.set('groupMeta', { last, name, by: 'admin', at });
              toast('✓ Group me bhej diya'); return pg.close();
            }
            const list = to === 'online' ? us.filter(u => Date.now() - (u.lastSeen || 0) < 3 * 60e3) : us;
            const up = {};
            list.forEach((u, i) => {
              const cid = pid + '__' + u.id;
              up['msgs/' + cid + '/' + DB.key() + i] = { by: 'a', text, img: '', at };
              Object.assign(up, {
                ['threads/' + cid + '/pid']: pid, ['threads/' + cid + '/uid']: u.id, ['threads/' + cid + '/uname']: u.name, ['threads/' + cid + '/pname']: p.name,
                ['threads/' + cid + '/last']: last, ['threads/' + cid + '/at']: at, ['threads/' + cid + '/by']: 'a', ['threads/' + cid + '/uu']: DB.inc(1),
                ['userThreads/' + u.id + '/' + pid + '/last']: last, ['userThreads/' + u.id + '/' + pid + '/at']: at, ['userThreads/' + u.id + '/' + pid + '/uu']: DB.inc(1)
              });
            });
            if (!list.length) return toast('Koi user nahi mila');
            await DB.update('', up); toast('✓ ' + list.length + ' users ko bheja'); pg.close();
          } catch (e) { toast(e.message); } finally { ev.target.disabled = false; }
        };
      }
    });
  }

  // ---- data tools ----
  function dataPage() {
    UI.page({
      title: 'Data tools', render: (pg) => {
        const acts = [
          ['group', 'Group chat clear karo', 'Group ke sab messages'],
          ['chats', 'Sab private chats delete karo', 'Har naam ↔ user ke saare chats'],
          ['oldreq', 'Purani requests saaf karo', 'Approved / rejected requests list se hatao (wallet par asar nahi)'],
          ['reset', 'POORA DATA RESET', 'Users, wallet, tasks, chats sab kuch. Settings aur naam bache rahenge']
        ];
        pg.body.innerHTML = '<div class="list">' + acts.map(a => '<div class="item" data-a="' + a[0] + '"' + (a[0] === 'reset' ? ' style="border-color:var(--danger);color:var(--danger)"' : '') + '>' + icon('trash') + '<div class="grow"><b>' + a[1] + '</b><div class="muted small">' + a[2] + '</div></div></div>').join('') + '</div>';
        pg.body.querySelectorAll('[data-a]').forEach(b => b.onclick = async () => {
          const a = b.dataset.a;
          if (a === 'reset') {
            const r = await UI.form('Confirm reset', [{ k: 'x', label: 'Confirm karne ke liye RESET likho' }], 'Reset everything');
            if (!r || r.x !== 'RESET') return toast('Cancel');
            await DB.update('', { users: null, txns: null, userReqs: null, userSubs: null, userThreads: null, threads: null, msgs: null, group: null, groupMeta: null, deposits: null, withdraws: null, subs: null, proofImgs: null, tasks: null, transfers: null });
            return toast('✓ Sab reset ho gaya');
          }
          if (!await UI.confirm(acts.find(x => x[0] === a)[1] + '?', 'Haan')) return;
          if (a === 'group') await DB.update('', { group: null, groupMeta: null });
          if (a === 'chats') await DB.update('', { msgs: null, threads: null, userThreads: null });
          if (a === 'oldreq') {
            const up = {};
            for (const path of ['subs', 'deposits', 'withdraws']) {
              objList(await DB.get(path)).filter(x => x.status !== 'pending').forEach(x => { up[path + '/' + x.id] = null; up['proofImgs/' + x.id] = null; });
            }
            if (Object.keys(up).length) await DB.update('', up);
          }
          toast('✓ Done');
        });
      }
    });
  }

  // ---- settings ----
  function settingsPage() {
    UI.page({
      title: 'Settings', render: (pg) => {
        const c = config;
        const f = (k, label, val, type, ph) => '<div class="field"><label>' + label + '</label>' + (type === 'textarea' ? '<textarea class="input" data-k="' + k + '">' + esc(val || '') + '</textarea>' : '<input class="input" data-k="' + k + '" type="' + (type || 'text') + '" value="' + esc(val == null ? '' : val) + '" placeholder="' + esc(ph || '') + '">') + '</div>';
        pg.body.innerHTML =
          '<div class="card"><h3>Group</h3>' + f('groupName', 'Group ka naam', c.groupName) + f('notice', 'Notice (users ke home pe dikhega)', c.notice, 'textarea') + '</div>' +
          '<div class="card"><h3>Payment (Add money)</h3>' + f('upiId', 'Aapki UPI id', c.upiId, 'text', 'name@upi') + f('upiName', 'UPI naam', c.upiName) + f('minWithdraw', 'Minimum withdraw (' + CFG.currency + ')', c.minWithdraw || 0, 'number') +
          '<button class="btn ghost block" data-qr>' + icon('image') + ' QR code image ' + (c.qr ? '(change)' : '(upload)') + '</button>' + (c.qr ? '<img class="thumb" src="' + esc(c.qr) + '" style="max-width:200px">' : '') + '</div>' +
          '<div class="card"><h3>Passwords</h3>' + f('userPassword', 'User app password', c.userPassword || CFG.defaultUserPassword) + f('adminPassword', 'Admin password', c.adminPassword || CFG.defaultAdminPassword) + '</div>' +
          '<button class="btn block" data-save>Save settings</button>' +
          '<div class="card" style="margin-top:14px"><h3>Server</h3><div class="muted small" style="margin-bottom:10px">' + (DB.cloud ? '🟢 ' + esc(DB.url) : '🟡 Demo mode: data sirf is phone me hai. Admin aur User app ko jodne ke liye Firebase Realtime Database URL daalo (README dekho).') + '</div><button class="btn ghost block" data-srv>Change server URL</button></div>';
        let qr = null;
        pg.body.querySelector('[data-qr]').onclick = async () => { qr = await UI.pickImage(600); if (qr) toast('QR selected — ab Save dabao'); };
        pg.body.querySelector('[data-srv]').onclick = serverSettings;
        pg.body.querySelector('[data-save]').onclick = async () => {
          const up = {};
          pg.body.querySelectorAll('[data-k]').forEach(i => up[i.dataset.k] = i.value.trim());
          up.minWithdraw = Number(up.minWithdraw) || 0;
          if (!up.userPassword || !up.adminPassword) return toast('Password khali nahi ho sakta');
          if (qr) up.qr = qr;
          try { await DB.update('config', up); config = Object.assign(config, up); toast('✓ Saved'); pg.close(); }
          catch (e) { toast(e.message); }
        };
      }
    });
  }

  // ---------------- boot ----------------
  (async () => {
    try { config = (await DB.get('config')) || {}; } catch (e) { }
    if (localStorage.getItem('bg_admin_ok') === '1') start(); else showLogin();
  })();
})();
