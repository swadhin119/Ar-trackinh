/* Bhasha Group — User app */
(function () {
  const { icon, esc, money, fmtWhen, fmtDate, avatar, objList, toast } = UI;
  const CFG = window.APP_CONFIG;

  // ---------------- language ----------------
  const L = {
    en: {
      home: 'Home', tasks: 'Tasks', chats: 'Chats', wallet: 'Wallet', calc: 'Calculator',
      welcome: 'Welcome', login: 'Join the group', name: 'Your name', mobile: 'Mobile number', password: 'Group password',
      enter: 'Enter', wrongPass: 'Wrong password', fill: 'Please fill all fields', blocked: 'Your account is blocked. Contact admin.',
      balance: 'Wallet balance', totalEarning: 'Total earning', tasksDone: 'Tasks done', pending: 'Pending', deposited: 'Added money',
      withdrawn: 'Withdrawn', addMoney: 'Add money', withdraw: 'Withdraw', groupChat: 'Group chat', notice: 'Notice',
      last7: 'Earnings · last 7 days', recent: 'Recent activity', noActivity: 'No activity yet', seeAll: 'See all',
      all: 'All', available: 'Available', submitted: 'Submitted', noTasks: 'No tasks right now', reward: 'Reward',
      openLink: 'Open task link', submitProof: 'Submit proof', proof: 'Proof / note (what you did)', screenshot: 'Add screenshot',
      submit: 'Submit', submittedOk: 'Submitted! Admin will check it.', approved: 'Approved', rejected: 'Rejected', pendingS: 'Pending',
      resubmit: 'Submit again', search: 'Search names…', groupSub: 'Everyone in the group', noChats: 'No contacts yet',
      amount: 'Amount', utr: 'UPI transaction / UTR id', payUpi: 'Pay with UPI app', payTo: 'Pay to', sendReq: 'Send request',
      reqSent: 'Request sent. Admin will approve it.', yourUpi: 'Your UPI id', lowBal: 'Not enough balance', minW: 'Minimum withdraw',
      history: 'History', clear: 'Clear', requests: 'My requests', txns: 'Transactions', profile: 'Profile', theme: 'Light / Dark theme',
      language: 'Language', logout: 'Logout', server: 'Server settings', earnings: 'Earnings', taskEarning: 'From tasks',
      bonus: 'Bonus', today: 'Today', thisWeek: 'This week', thisMonth: 'This month', localMode: 'Demo mode (no server set)',
      noUpi: 'Admin has not set a UPI id yet. Send money as told by admin and enter the transaction id.', member: 'Member since',
      msgPh: 'Type a message…', online: 'tap to chat', save: 'Save', invalidAmt: 'Enter a valid amount',
      closedNew: 'New joining is closed right now. Contact admin.', off: 'This is turned off by admin right now',
      readOnly: 'Only admin can send messages here', tasksOff: 'Tasks are paused by admin', maint: 'Under maintenance', loggedOut: 'Please login again',
      moneyWallet: 'Money Wallet', mainWallet: 'Wallet', transfer: 'Money transfer', sendMoney: 'Send money', sendTo: 'Send to',
      fromWallet: 'Pay from', noteOpt: 'Message (optional)', sentOk: 'Money sent ✓', pay: 'Pay', sent: 'Sent', transfers: 'Transfers'
    },
    hi: {
      home: 'होम', tasks: 'टास्क', chats: 'चैट', wallet: 'वॉलेट', calc: 'कैलकुलेटर',
      welcome: 'स्वागत है', login: 'ग्रुप में जुड़ें', name: 'आपका नाम', mobile: 'मोबाइल नंबर', password: 'ग्रुप पासवर्ड',
      enter: 'प्रवेश करें', wrongPass: 'गलत पासवर्ड', fill: 'सभी जानकारी भरें', blocked: 'आपका अकाउंट ब्लॉक है। एडमिन से संपर्क करें।',
      balance: 'वॉलेट बैलेंस', totalEarning: 'कुल कमाई', tasksDone: 'पूरे टास्क', pending: 'बाकी', deposited: 'जोड़े गए पैसे',
      withdrawn: 'निकाले गए', addMoney: 'पैसे जोड़ें', withdraw: 'पैसे निकालें', groupChat: 'ग्रुप चैट', notice: 'सूचना',
      last7: 'कमाई · पिछले 7 दिन', recent: 'हाल की गतिविधि', noActivity: 'अभी कोई गतिविधि नहीं', seeAll: 'सब देखें',
      all: 'सभी', available: 'उपलब्ध', submitted: 'जमा किए', noTasks: 'अभी कोई टास्क नहीं', reward: 'इनाम',
      openLink: 'टास्क लिंक खोलें', submitProof: 'प्रूफ जमा करें', proof: 'प्रूफ / नोट (आपने क्या किया)', screenshot: 'स्क्रीनशॉट जोड़ें',
      submit: 'जमा करें', submittedOk: 'जमा हो गया! एडमिन जाँच करेगा।', approved: 'स्वीकृत', rejected: 'अस्वीकृत', pendingS: 'जाँच में',
      resubmit: 'फिर से जमा करें', search: 'नाम खोजें…', groupSub: 'ग्रुप के सभी सदस्य', noChats: 'अभी कोई संपर्क नहीं',
      amount: 'राशि', utr: 'UPI ट्रांज़ैक्शन / UTR नंबर', payUpi: 'UPI ऐप से भुगतान करें', payTo: 'भुगतान करें', sendReq: 'रिक्वेस्ट भेजें',
      reqSent: 'रिक्वेस्ट भेज दी। एडमिन स्वीकृत करेगा।', yourUpi: 'आपकी UPI id', lowBal: 'बैलेंस कम है', minW: 'न्यूनतम निकासी',
      history: 'इतिहास', clear: 'साफ़ करें', requests: 'मेरी रिक्वेस्ट', txns: 'लेन-देन', profile: 'प्रोफ़ाइल', theme: 'लाइट / डार्क थीम',
      language: 'भाषा', logout: 'लॉगआउट', server: 'सर्वर सेटिंग', earnings: 'कमाई', taskEarning: 'टास्क से',
      bonus: 'बोनस', today: 'आज', thisWeek: 'इस हफ़्ते', thisMonth: 'इस महीने', localMode: 'डेमो मोड (सर्वर सेट नहीं)',
      noUpi: 'एडमिन ने अभी UPI id सेट नहीं की है। एडमिन के बताए अनुसार पैसे भेजें और ट्रांज़ैक्शन id डालें।', member: 'सदस्य कब से',
      msgPh: 'संदेश लिखें…', online: 'चैट करने के लिए टैप करें', save: 'सेव करें', invalidAmt: 'सही राशि डालें',
      closedNew: 'अभी नए सदस्य नहीं जुड़ सकते। एडमिन से संपर्क करें।', off: 'एडमिन ने अभी यह बंद किया है',
      readOnly: 'यहाँ सिर्फ एडमिन संदेश भेज सकता है', tasksOff: 'एडमिन ने टास्क अभी रोके हैं', maint: 'मेंटेनेंस चल रहा है', loggedOut: 'कृपया फिर से लॉगिन करें',
      moneyWallet: 'मनी वॉलेट', mainWallet: 'वॉलेट', transfer: 'पैसे ट्रांसफ़र', sendMoney: 'पैसे भेजें', sendTo: 'किसे भेजें',
      fromWallet: 'किस वॉलेट से', noteOpt: 'संदेश (वैकल्पिक)', sentOk: 'पैसे भेज दिए ✓', pay: 'भेजें', sent: 'भेजे गए', transfers: 'ट्रांसफ़र'
    }
  };
  let lang = localStorage.getItem('bg_lang') || 'en';
  const t = k => (L[lang] && L[lang][k]) || L.en[k] || k;

  // ---------------- state ----------------
  let me = JSON.parse(localStorage.getItem('bg_user') || 'null'); // {uid,name,phone}
  let config = {};
  let user = null;      // live users/{uid}
  let threads = {};     // userThreads/{uid}
  let groupMeta = null;
  let tabsCtl;
  const app = document.getElementById('app');
  const view = document.getElementById('view');

  UI.applyTheme();
  UI.scriptBackground();
  DB.onError = () => { };

  // ---------------- login ----------------
  function showLogin() {
    app.style.display = 'none';
    const box = document.createElement('div'); box.className = 'login';
    const hellos = ['Namaste 🙏', 'Hello 👋', 'Vanakkam 🙏', 'Sat Sri Akal 🙏', 'Salaam 👋', 'Nomoskar 🙏', 'Namaskara 🙏', 'Kem Cho 👋'];
    box.innerHTML =
      '<div class="logo-big">भा</div><h1>' + esc(config.groupName || CFG.appName) + '</h1><p class="sub" data-sub>' + t('login') + '</p>' +
      '<div class="hello" data-hello>' + hellos[0] + '</div>' +
      '<div class="chips" style="justify-content:center"><button class="chip" data-l="en">English</button><button class="chip" data-l="hi">हिंदी</button></div>' +
      '<div class="field"><label data-lb="name">' + t('name') + '</label><input class="input" data-k="name" autocomplete="name"></div>' +
      '<div class="field"><label data-lb="mobile">' + t('mobile') + '</label><input class="input" data-k="phone" type="tel" inputmode="numeric" maxlength="13"></div>' +
      '<div class="field"><label data-lb="password">' + t('password') + '</label><input class="input" data-k="pass" type="password"></div>' +
      '<button class="btn block" data-go>' + t('enter') + ' →</button>' +
      '<p class="small muted" style="text-align:center;margin-top:18px"><a data-srv style="color:var(--accent)">⚙ ' + t('server') + '</a>' + (DB.cloud ? '' : ' · ' + t('localMode')) + '</p>';
    document.body.appendChild(box);
    let hi = 0;
    const hEl = box.querySelector('[data-hello]');
    const hiv = setInterval(() => { hEl.style.opacity = 0; setTimeout(() => { hi = (hi + 1) % hellos.length; hEl.textContent = hellos[hi]; hEl.style.opacity = 1; }, 400); }, 2200);
    const paintLang = () => {
      box.querySelectorAll('[data-l]').forEach(c => c.classList.toggle('on', c.dataset.l === lang));
      box.querySelectorAll('[data-lb]').forEach(l => l.textContent = t(l.dataset.lb));
      box.querySelector('[data-sub]').textContent = t('login');
      box.querySelector('[data-go]').textContent = t('enter') + ' →';
    };
    paintLang();
    box.querySelectorAll('[data-l]').forEach(c => c.onclick = () => { lang = c.dataset.l; localStorage.setItem('bg_lang', lang); paintLang(); });
    box.querySelector('[data-srv]').onclick = serverSettings;
    box.querySelector('[data-go]').onclick = async (ev) => {
      const v = k => box.querySelector('[data-k="' + k + '"]').value.trim();
      const name = v('name'), phone = v('phone').replace(/\D/g, ''), pass = v('pass');
      if (!name || phone.length < 6 || !pass) return toast(t('fill'));
      ev.target.disabled = true;
      try {
        const cfg = (await DB.get('config')) || {};
        const realPass = cfg.userPassword || CFG.defaultUserPassword;
        if (pass !== realPass) { toast(t('wrongPass')); return; }
        let u = await DB.get('users/' + phone);
        if (u && u.blocked) { toast(t('blocked')); return; }
        if (cfg.maintenance) { toast(cfg.maintenanceMsg || t('maint')); return; }
        if (!u && cfg.allowNewUsers === false) { toast(t('closedNew')); return; }
        if (!u) {
          u = { name, phone, wallet: 0, money: 0, sent: 0, earned: 0, deposited: 0, withdrawn: 0, tasksDone: 0, joinedAt: Date.now(), lastSeen: Date.now() };
          await DB.set('users/' + phone, u);
        } else if (u.name !== name) {
          await DB.update('users/' + phone, { name });
        }
        me = { uid: phone, name, phone };
        localStorage.setItem('bg_user', JSON.stringify(me));
        localStorage.setItem('bg_sv', String(cfg.sessionVersion || 0));
        clearInterval(hiv);
        box.style.transition = 'opacity .35s'; box.style.opacity = 0;
        setTimeout(() => { box.remove(); start(); }, 350);
      } catch (e) { toast(e.message); }
      finally { ev.target.disabled = false; }
    };
  }

  function serverSettings() {
    UI.form(t('server'), [{ k: 'url', label: 'Firebase Realtime Database URL', value: DB.url, placeholder: 'https://xxxx-default-rtdb.firebaseio.com' }], t('save')).then(async r => {
      if (!r) return;
      const old = DB.url;
      DB.setUrl(r.url);
      try { await DB.test(); toast('✔ ' + (DB.cloud ? 'Connected' : t('localMode'))); setTimeout(() => location.reload(), 600); }
      catch (e) { DB.setUrl(old); toast('✖ ' + e.message); }
    });
  }

  // ---------------- main ----------------
  async function start() {
    app.style.display = '';
    try { config = (await DB.get('config')) || {}; } catch (e) { }
    document.getElementById('gname').textContent = config.groupName || CFG.appName;
    document.getElementById('langBtn').innerHTML = '<b style="font-size:14px">' + (lang === 'en' ? 'अ' : 'A') + '</b>';
    document.getElementById('langBtn').onclick = switchLang;
    document.getElementById('profBtn').innerHTML = icon('more');
    document.getElementById('profBtn').onclick = profileSheet;

    tabsCtl = UI.tabs([
      { id: 'home', icon: 'home', label: () => t('home'), render: renderHome },
      { id: 'tasks', icon: 'tasks', label: () => t('tasks'), render: renderTasks },
      { id: 'chats', icon: 'chat', label: () => t('chats'), render: renderChats },
      { id: 'wallet', icon: 'wallet', label: () => t('wallet'), render: renderWallet },
      { id: 'calc', icon: 'calc', label: () => t('calc'), render: (el) => { el.innerHTML = '<div class="sec-title" style="margin-top:0">' + t('calc') + '</div><div data-c></div>'; UI.calculator(el.querySelector('[data-c]'), { history: t('history'), clear: t('clear') }); } }
    ], document.getElementById('tabs'), view);

    // global live data
    DB.watch('users/' + me.uid, v => {
      if (!v) return;
      user = v;
      if (v.blocked) { toast(t('blocked')); logout(); return; }
      if (tabsCtl.current === 'home' || tabsCtl.current === 'wallet') softRefresh();
    }, 5000);
    DB.watch('userThreads/' + me.uid, v => { threads = v || {}; updateBadges(); if (tabsCtl.current === 'chats') softRefresh(); }, 4000);
    DB.watch('groupMeta', v => { groupMeta = v; updateBadges(); if (tabsCtl.current === 'chats') softRefresh(); }, 5000);
    DB.watch('config', v => { config = v || {}; document.getElementById('gname').textContent = config.groupName || CFG.appName; applyControls(); }, 20000);
    setInterval(() => DB.update('users/' + me.uid, { lastSeen: Date.now() }).catch(() => { }), 60000);
    DB.update('users/' + me.uid, { lastSeen: Date.now() }).catch(() => { });

    UI.onRootBack = () => { if (tabsCtl.current !== 'home') { tabsCtl.go('home'); return true; } return false; };
    user = await DB.get('users/' + me.uid);
    if (!user) { logout(); return; }
    applyControls();
    tabsCtl.go('home');
  }

  // Admin "App control": maintenance screen and forced logout
  function applyControls() {
    if ((Number(config.sessionVersion) || 0) > (Number(localStorage.getItem('bg_sv')) || 0)) { toast(t('loggedOut')); setTimeout(logout, 800); return; }
    let m = document.getElementById('maint');
    if (config.maintenance) {
      if (!m) { m = document.createElement('div'); m.id = 'maint'; m.className = 'login'; m.style.zIndex = 90; m.style.background = 'var(--bg)'; document.body.appendChild(m); }
      m.innerHTML = '<div class="logo-big">🛠</div><h1>' + t('maint') + '</h1><p class="sub" style="white-space:pre-wrap">' + esc(config.maintenanceMsg || '') + '</p>';
    } else if (m) m.remove();
  }
  const isOff = k => config[k] === false;

  let refreshT;
  function softRefresh() {
    clearTimeout(refreshT);
    refreshT = setTimeout(() => {
      const st = view.scrollTop;
      const cur = tabsCtl.current;
      const defs = { home: renderHome, wallet: renderWallet, chats: renderChats };
      if (defs[cur] && !document.querySelector('.sheet')) { defs[cur](view, UI.scope(), true); view.scrollTop = st; }
    }, 150);
  }

  function updateBadges() {
    let n = 0;
    Object.values(threads).forEach(x => n += Number(x.uu) || 0);
    const gSeen = Number(localStorage.getItem('bg_group_seen') || 0);
    if (groupMeta && groupMeta.at > gSeen && groupMeta.by !== me.uid) n += 1;
    tabsCtl.badge('chats', n);
  }

  function switchLang() {
    lang = lang === 'en' ? 'hi' : 'en';
    localStorage.setItem('bg_lang', lang);
    document.getElementById('langBtn').innerHTML = '<b style="font-size:14px">' + (lang === 'en' ? 'अ' : 'A') + '</b>';
    tabsCtl.refreshLabels();
    tabsCtl.go(tabsCtl.current);
    toast(lang === 'en' ? 'English' : 'हिंदी');
  }

  function profileSheet() {
    const u = user || {};
    UI.sheet('', '<div class="row" style="margin-bottom:16px">' + avatar(me.name) + '<div class="grow"><b style="font-size:17px">' + esc(me.name) + '</b><div class="muted small">+' + esc(me.phone) + ' · ' + t('member') + ' ' + fmtDate(u.joinedAt || Date.now()) + '</div></div></div>' +
      '<div class="list">' +
      '<div class="item" data-a="lang">' + icon('globe') + '<span class="grow">' + t('language') + '</span><span class="muted">' + (lang === 'en' ? 'English' : 'हिंदी') + '</span></div>' +
      '<div class="item" data-a="theme">' + icon('moon') + '<span class="grow">' + t('theme') + '</span></div>' +
      '<div class="item" data-a="earn">' + icon('chart') + '<span class="grow">' + t('earnings') + '</span></div>' +
      '<div class="item" data-a="srv">' + icon('gear') + '<span class="grow">' + t('server') + '</span><span class="muted small">' + (DB.cloud ? 'Online' : 'Demo') + '</span></div>' +
      '<div class="item" data-a="out" style="color:var(--danger)">' + icon('logout') + '<span class="grow">' + t('logout') + '</span></div></div>',
      (sh, close) => sh.querySelectorAll('[data-a]').forEach(b => b.onclick = () => {
        const a = b.dataset.a; close();
        if (a === 'lang') switchLang();
        if (a === 'theme') UI.toggleTheme();
        if (a === 'earn') earningsPage();
        if (a === 'srv') serverSettings();
        if (a === 'out') logout();
      }));
  }

  function logout() {
    localStorage.removeItem('bg_user');
    location.reload();
  }

  // ---------------- HOME / DASHBOARD ----------------
  async function renderHome(el, scope, soft) {
    const u = user || {};
    const hr = new Date().getHours();
    const greet = lang === 'hi' ? (hr < 12 ? 'सुप्रभात' : hr < 17 ? 'नमस्ते' : 'शुभ संध्या') : (hr < 12 ? 'Good morning' : hr < 17 ? 'Good afternoon' : 'Good evening');
    let html =
      '<div class="row" style="margin-bottom:14px">' + avatar(me.name) + '<div class="grow"><div class="muted small">' + greet + ',</div><b style="font-size:19px" class="ellipsis">' + esc(me.name) + '</b></div></div>' +
      '<div class="card hero" data-script="₹"><div class="label">' + t('balance') + '</div><div class="big">' + money(u.wallet) + '</div>' +
      '<div class="small" style="opacity:.9">' + t('totalEarning') + ': <b>' + money(u.earned) + '</b></div>' +
      '<div class="grid2" style="margin-top:14px"><button class="btn ghost sm" style="background:rgba(255,255,255,.2);color:#fff;border:0" data-a="add">＋ ' + t('addMoney') + '</button><button class="btn ghost sm" style="background:rgba(255,255,255,.2);color:#fff;border:0" data-a="wd">↗ ' + t('withdraw') + '</button></div></div>';
    html += moneyCard(u, 'sm');
    if (config.notice) html += '<div class="card" style="border-color:var(--accent)"><b>📢 ' + t('notice') + '</b><div style="margin-top:6px;white-space:pre-wrap">' + esc(config.notice) + '</div></div>';
    html += '<div class="grid2">' +
      stat(t('totalEarning'), money(u.earned), 'var(--ok)', 'earn') +
      stat(t('tasksDone'), u.tasksDone || 0, 'var(--accent2)', 'tasks') +
      stat(t('deposited'), money(u.deposited), 'var(--accent)', 'wallet') +
      stat(t('withdrawn'), money(u.withdrawn), 'var(--danger)', 'wallet') + '</div>';
    html += '<div class="item" data-a="group" style="margin-top:14px">' + '<div class="avatar" style="background:var(--grad)">' + icon('group').replace('<svg', '<svg style="width:24px;height:24px"') + '</div><div class="grow"><b>' + t('groupChat') + '</b><div class="muted small ellipsis">' + esc(groupMeta ? (groupMeta.name + ': ' + groupMeta.last) : t('groupSub')) + '</div></div><span style="color:var(--accent)">›</span></div>';
    html += '<div class="sec-title">' + t('last7') + '</div><div class="card" data-chart><div class="muted small">…</div></div>';
    html += '<div class="sec-title row between"><span>' + t('recent') + '</span></div><div class="list" data-recent></div>';
    el.innerHTML = html;
    el.querySelectorAll('[data-a]').forEach(b => b.onclick = () => {
      const a = b.dataset.a;
      if (a === 'add') addMoney(); else if (a === 'wd') withdraw();
      else if (a === 'send') sendMoney();
      else if (a === 'group') openGroup();
      else if (a === 'earn') earningsPage();
      else tabsCtl.go(a);
    });
    const tx = objList(await DB.get('txns/' + me.uid, { last: 60 })).sort((a, b) => b.at - a.at);
    const ch = el.querySelector('[data-chart]');
    if (ch) ch.innerHTML = UI.bars(UI.last7(tx.filter(x => x.type === 'task' || x.type === 'bonus'), x => x.at, x => x.amount));
    const rc = el.querySelector('[data-recent]');
    if (rc) rc.innerHTML = tx.length ? tx.slice(0, 8).map(txRow).join('') : '<div class="empty"><div class="e">🌱</div>' + t('noActivity') + '</div>';
  }
  function stat(k, v, color, go) {
    return '<div class="stat" data-a="' + go + '"><div class="k"><span class="dot" style="background:' + color + '"></span>' + esc(k) + '</div><div class="v">' + esc(v) + '</div></div>';
  }
  function txRow(x) {
    const icons = { deposit: '⬇️', task: '✅', withdraw: '⬆️', bonus: '🎁', refund: '↩️', debit: '➖', transfer: '💸', received: '💰' };
    return '<div class="item" style="cursor:default"><div class="avatar sm" style="background:var(--card);font-size:18px">' + (icons[x.type] || '•') + '</div><div class="grow"><div class="ellipsis">' + esc(x.note || x.type) + (x.wallet === 'money' ? '<span class="wtag">' + t('moneyWallet') + '</span>' : '') + '</div><div class="muted small">' + fmtWhen(x.at) + '</div></div><b class="' + (x.amount >= 0 ? 'pos' : 'neg') + '">' + (x.amount >= 0 ? '+' : '') + money(x.amount) + '</b></div>';
  }

  // ---------------- EARNINGS ----------------
  function earningsPage() {
    UI.page({
      title: t('earnings'), render: async (pg) => {
        const u = user || {};
        const tx = objList(await DB.get('txns/' + me.uid)).sort((a, b) => b.at - a.at);
        const earn = tx.filter(x => x.type === 'task' || x.type === 'bonus');
        const now = new Date(); const d0 = new Date(now); d0.setHours(0, 0, 0, 0);
        const wk = d0.getTime() - 6 * 864e5; const mo = new Date(now.getFullYear(), now.getMonth(), 1).getTime();
        const sum = (arr) => arr.reduce((s, x) => s + (Number(x.amount) || 0), 0);
        pg.body.innerHTML =
          '<div class="card hero" data-script="क"><div class="label">' + t('totalEarning') + '</div><div class="big">' + money(u.earned) + '</div><div class="small">' + t('tasksDone') + ': ' + (u.tasksDone || 0) + '</div></div>' +
          '<div class="grid3">' + stat(t('today'), money(sum(earn.filter(x => x.at >= d0.getTime()))), 'var(--ok)', '') + stat(t('thisWeek'), money(sum(earn.filter(x => x.at >= wk))), 'var(--accent)', '') + stat(t('thisMonth'), money(sum(earn.filter(x => x.at >= mo))), 'var(--accent2)', '') + '</div>' +
          '<div class="grid2" style="margin-top:12px">' + stat(t('taskEarning'), money(sum(earn.filter(x => x.type === 'task'))), 'var(--ok)', '') + stat(t('bonus'), money(sum(earn.filter(x => x.type === 'bonus'))), 'var(--accent)', '') + '</div>' +
          '<div class="sec-title">' + t('last7') + '</div><div class="card">' + UI.bars(UI.last7(earn, x => x.at, x => x.amount)) + '</div>' +
          '<div class="sec-title">' + t('txns') + '</div><div class="list">' + (tx.length ? tx.map(txRow).join('') : '<div class="empty">' + t('noActivity') + '</div>') + '</div>';
      }
    });
  }

  // ---------------- TASKS ----------------
  let taskFilter = 'all';
  async function renderTasks(el, scope) {
    if (isOff('allowTasks')) { el.innerHTML = '<div class="empty"><div class="e">⏸</div>' + t('tasksOff') + '</div>'; return; }
    el.innerHTML = '<div class="chips">' + ['all', 'available', 'submitted'].map(f => '<button class="chip' + (f === taskFilter ? ' on' : '') + '" data-f="' + f + '">' + t(f) + '</button>').join('') + '</div><div class="list" data-l><div class="empty">…</div></div>';
    el.querySelectorAll('[data-f]').forEach(c => c.onclick = () => { taskFilter = c.dataset.f; renderTasks(el, scope); });
    const listEl = el.querySelector('[data-l]');
    let tasks = [], subs = {}, shown = [];
    const draw = () => {
      // a task is visible if it is for everyone, or the admin assigned it to this user
      let arr = tasks.filter(x => x.active !== false && (x.assign !== 'some' || (x.users && x.users[me.uid])));
      // auto tasks (one every few seconds) + older auto tasks this user already submitted
      const auto = AutoTask.latest(config, me.uid);
      const have = {}; auto.forEach(x => have[x.id] = 1);
      Object.keys(subs).filter(id => id.indexOf('auto_') === 0 && !have[id]).forEach(id => {
        const sb = subs[id]; auto.push({ id, slot: +id.slice(5), title: sb.title || 'Task', desc: sb.desc || '', price: sb.price || 0, auto: true, createdAt: sb.at || 0 });
      });
      arr = arr.concat(auto).sort((a, b) => (b.createdAt || 0) - (a.createdAt || 0));
      shown = arr;
      if (taskFilter === 'available') arr = arr.filter(x => !subs[x.id] || subs[x.id].status === 'rejected');
      if (taskFilter === 'submitted') arr = arr.filter(x => subs[x.id]);
      listEl.innerHTML = arr.length ? arr.map(x => {
        const s = subs[x.id];
        return '<div class="item" data-id="' + x.id + '"><div class="avatar" style="background:linear-gradient(135deg,' + UI.colorFor(x.title) + ',#7b6cff)">' + icon('tasks').replace('<svg', '<svg style="width:22px;height:22px"') + '</div>' +
          '<div class="grow"><b class="ellipsis" style="display:block">' + (x.assign === 'some' ? '⭐ ' : '') + (x.auto ? '⚡ ' : '') + esc(x.title) + '</b><div class="muted small ellipsis">' + esc(x.desc || '') + '</div>' +
          (s ? '<span class="pill ' + s.status + '" style="display:inline-block;margin-top:5px">' + statusText(s.status) + '</span>' : '') + '</div>' +
          '<div class="task-price">' + money(x.price) + '</div></div>';
      }).join('') : '<div class="empty"><div class="e">📝</div>' + t('noTasks') + '</div>';
      listEl.querySelectorAll('[data-id]').forEach(i => i.onclick = () => openTask(shown.find(x => x.id === i.dataset.id), subs[i.dataset.id]));
    };
    // a new auto task arrives every few seconds: redraw when the time slot changes
    let lastSlot = AutoTask.slotNow(AutoTask.cfgOf(config));
    scope.every(() => {
      const c = AutoTask.cfgOf(config); if (!c.on) return;
      const sl = AutoTask.slotNow(c);
      if (sl !== lastSlot && !document.querySelector('.sheet')) { lastSlot = sl; const st = el.scrollTop; draw(); el.scrollTop = st; }
    }, 1000);
    scope.watch('tasks', v => { tasks = objList(v); draw(); }, 6000);
    scope.watch('userSubs/' + me.uid, v => { subs = {}; Object.values(v || {}).forEach(s => { if (!subs[s.tid] || subs[s.tid].at < s.at) subs[s.tid] = s; }); draw(); }, 6000);
  }
  function statusText(s) { return s === 'approved' ? '✓ ' + t('approved') : s === 'rejected' ? '✕ ' + t('rejected') : '⏳ ' + t('pendingS'); }

  function openTask(task, sub) {
    if (!task) return;
    UI.page({
      title: t('tasks'), render: (pg) => {
        const canSubmit = !sub || sub.status === 'rejected';
        pg.body.innerHTML =
          '<div class="card hero" data-script="✓"><div class="label">' + t('reward') + '</div><div class="big">' + money(task.price) + '</div><div style="font-weight:700;font-size:17px">' + esc(task.title) + '</div></div>' +
          '<div class="card"><div style="white-space:pre-wrap;line-height:1.55">' + esc(task.desc || '') + '</div>' +
          (task.link ? '<a class="btn ghost block" style="margin-top:14px;text-decoration:none" href="' + esc(task.link) + '" target="_blank">🔗 ' + t('openLink') + '</a>' : '') + '</div>' +
          (sub ? '<div class="card"><div class="row between"><b>' + t('submitted') + '</b><span class="pill ' + sub.status + '">' + statusText(sub.status) + '</span></div><div class="muted small" style="margin-top:6px">' + fmtWhen(sub.at) + '</div>' + (sub.proof ? '<div style="margin-top:8px">' + esc(sub.proof) + '</div>' : '') + (sub.note ? '<div class="muted small" style="margin-top:6px">Admin: ' + esc(sub.note) + '</div>' : '') + '</div>' : '') +
          (canSubmit ? '<button class="btn block" data-s>' + (sub ? t('resubmit') : t('submitProof')) + '</button>' : '');
        const b = pg.body.querySelector('[data-s]');
        if (b) b.onclick = async () => {
          const r = await UI.form(t('submitProof'), [{ k: 'proof', label: t('proof'), type: 'textarea' }, { k: 'img', label: t('screenshot'), type: 'image', placeholder: t('screenshot') }], t('submit'));
          if (!r || (!r.proof && !r.img)) return;
          const k = DB.key();
          const s = { tid: task.id, title: task.title, price: Number(task.price) || 0, uid: me.uid, uname: me.name, proof: r.proof || '', hasImg: !!r.img, status: 'pending', at: Date.now() };
          if (task.auto) Object.assign(s, { auto: true, desc: task.desc || '', answer: task.answer || '', total: task.total || 0 });
          const up = { ['subs/' + k]: s, ['userSubs/' + me.uid + '/' + k]: { tid: task.id, status: 'pending', at: s.at, proof: s.proof, title: task.title, price: s.price, desc: task.auto ? task.desc : '' } };
          if (r.img) up['proofImgs/' + k] = r.img;
          try {
            await DB.update('', up);
            toast(t('submittedOk')); pg.close(); tabsCtl.go('tasks');
          } catch (e) { toast(e.message); }
        };
      }
    });
  }

  // ---------------- WALLET ----------------
  async function renderWallet(el, scope, soft) {
    const u = user || {};
    el.innerHTML =
      '<div class="card hero" data-script="₹"><div class="label">' + t('balance') + '</div><div class="big">' + money(u.wallet) + '</div>' +
      '<div class="grid2" style="margin-top:14px"><button class="btn ghost" style="background:rgba(255,255,255,.22);color:#fff;border:0" data-a="add">＋ ' + t('addMoney') + '</button><button class="btn ghost" style="background:rgba(255,255,255,.22);color:#fff;border:0" data-a="wd">↗ ' + t('withdraw') + '</button></div></div>' +
      moneyCard(u, '') +
      '<div class="grid2">' + stat(t('deposited'), money(u.deposited), 'var(--accent)', '') + stat(t('totalEarning'), money(u.earned), 'var(--ok)', '') + stat(t('withdrawn'), money(u.withdrawn), 'var(--danger)', '') + stat(t('sent'), money(u.sent), 'var(--accent3)', '') + '</div>' +
      '<div class="sec-title">' + t('requests') + '</div><div class="list" data-req><div class="muted small">…</div></div>' +
      '<div class="sec-title">' + t('txns') + '</div><div class="list" data-tx></div>';
    el.querySelector('[data-a="add"]').onclick = addMoney;
    el.querySelector('[data-a="wd"]').onclick = withdraw;
    el.querySelector('[data-a="send"]').onclick = () => sendMoney();
    const [reqs, tx] = await Promise.all([DB.get('userReqs/' + me.uid, { last: 20 }), DB.get('txns/' + me.uid, { last: 40 })]);
    const rq = objList(reqs).sort((a, b) => b.at - a.at);
    const re = el.querySelector('[data-req]');
    if (re) re.innerHTML = rq.length ? rq.map(r => '<div class="item" style="cursor:default"><div class="avatar sm" style="background:var(--card);font-size:18px">' + (r.kind === 'deposit' ? '⬇️' : '⬆️') + '</div><div class="grow"><div>' + (r.kind === 'deposit' ? t('addMoney') : t('withdraw')) + ' · <b>' + money(r.amount) + '</b></div><div class="muted small">' + fmtWhen(r.at) + (r.note ? ' · ' + esc(r.note) : '') + '</div></div><span class="pill ' + r.status + '">' + statusText(r.status) + '</span></div>').join('') : '<div class="muted small" style="padding:0 4px">—</div>';
    const txl = objList(tx).sort((a, b) => b.at - a.at);
    const te = el.querySelector('[data-tx]');
    if (te) te.innerHTML = txl.length ? txl.map(txRow).join('') : '<div class="empty"><div class="e">👛</div>' + t('noActivity') + '</div>';
  }

  function addMoney() {
    if (isOff('allowDeposit')) return toast(t('off'));
    const upi = config.upiId || '';
    const html =
      (upi ? '<div class="card" style="text-align:center"><div class="muted small">' + t('payTo') + '</div><b style="font-size:18px">' + esc(config.upiName || '') + '</b><div style="font-size:16px;margin:4px 0;color:var(--accent)">' + esc(upi) + '</div>' + (config.qr ? '<img src="' + esc(config.qr) + '" style="max-width:200px;border-radius:12px;margin-top:8px">' : '') + '</div>' : '<div class="card small muted">' + t('noUpi') + '</div>') +
      '<div class="field"><label>' + t('amount') + '</label><input class="input" data-amt type="number" inputmode="decimal" placeholder="500"></div>' +
      '<div class="chips">' + [100, 200, 500, 1000, 2000].map(a => '<button class="chip" data-q="' + a + '">' + money(a) + '</button>').join('') + '</div>' +
      (upi && UI.isMobileDevice ? '<button class="btn ghost block" data-pay style="margin-bottom:12px">📲 ' + t('payUpi') + '</button>' : '') +
      '<div class="field"><label>' + t('utr') + '</label><input class="input" data-utr placeholder="123456789012"></div>' +
      '<button class="btn ghost block" data-img style="margin-bottom:6px">' + icon('image') + ' ' + t('screenshot') + '</button><img class="thumb" data-prev style="display:none">' +
      '<button class="btn block" data-go style="margin-top:10px">' + t('sendReq') + '</button>';
    UI.sheet(t('addMoney'), html, (sh, close) => {
      const amt = sh.querySelector('[data-amt]');
      let img = '';
      sh.querySelectorAll('[data-q]').forEach(c => c.onclick = () => { amt.value = c.dataset.q; });
      const pay = sh.querySelector('[data-pay]');
      if (pay) pay.onclick = () => {
        const a = Number(amt.value); if (!(a > 0)) return toast(t('invalidAmt'));
        location.href = 'upi://pay?pa=' + encodeURIComponent(upi) + '&pn=' + encodeURIComponent(config.upiName || 'Group') + '&am=' + a + '&cu=INR&tn=' + encodeURIComponent('Wallet ' + me.phone);
      };
      sh.querySelector('[data-img]').onclick = async () => { const d = await UI.pickImage(); if (d) { img = d; const p = sh.querySelector('[data-prev]'); p.src = d; p.style.display = 'block'; } };
      sh.querySelector('[data-go]').onclick = async () => {
        const a = Math.round(Number(amt.value) * 100) / 100, utr = sh.querySelector('[data-utr]').value.trim();
        if (!(a > 0)) return toast(t('invalidAmt'));
        if (!utr && !img) return toast(t('utr'));
        const k = DB.key(), at = Date.now();
        try {
          await DB.update('', {
            ['deposits/' + k]: { uid: me.uid, uname: me.name, amount: a, utr, hasImg: !!img, status: 'pending', at },
            ['userReqs/' + me.uid + '/' + k]: { kind: 'deposit', amount: a, status: 'pending', at },
            ...(img ? { ['proofImgs/' + k]: img } : {})
          });
          close(); toast(t('reqSent')); if (tabsCtl.current === 'wallet') tabsCtl.go('wallet');
        } catch (e) { toast(e.message); }
      };
    });
  }

  function withdraw() {
    if (isOff('allowWithdraw')) return toast(t('off'));
    const u = user || {};
    const min = Number(config.minWithdraw) || 0;
    UI.form(t('withdraw') + ' · ' + money(u.wallet), [
      { k: 'amount', label: t('amount') + (min ? ' (' + t('minW') + ' ' + money(min) + ')' : ''), type: 'number' },
      { k: 'upi', label: t('yourUpi'), value: localStorage.getItem('bg_my_upi') || '', placeholder: 'name@upi' }
    ], t('sendReq')).then(async r => {
      if (!r) return;
      const a = Math.round(Number(r.amount) * 100) / 100;
      if (!(a > 0) || !r.upi) return toast(t('fill'));
      if (a < min) return toast(t('minW') + ' ' + money(min));
      const fresh = await DB.get('users/' + me.uid);
      if (!fresh || (Number(fresh.wallet) || 0) < a) return toast(t('lowBal'));
      localStorage.setItem('bg_my_upi', r.upi);
      const k = DB.key(), at = Date.now();
      try {
        await DB.update('', {
          ['withdraws/' + k]: { uid: me.uid, uname: me.name, amount: a, upi: r.upi, status: 'pending', at },
          ['userReqs/' + me.uid + '/' + k]: { kind: 'withdraw', amount: a, status: 'pending', at },
          ['users/' + me.uid + '/wallet']: DB.inc(-a),
          ['txns/' + me.uid + '/' + k]: { type: 'withdraw', amount: -a, note: 'Withdraw → ' + r.upi, at }
        });
        toast(t('reqSent')); tabsCtl.go('wallet');
      } catch (e) { toast(e.message); }
    });
  }

  // ---------------- MONEY WALLET / TRANSFER ----------------
  function moneyCard(u, size) {
    return '<div class="card hero money" data-script="₹"><div class="row between"><div><div class="label">💸 ' + t('moneyWallet') + '</div><div class="big"' + (size ? ' style="font-size:28px"' : '') + '>' + money(u.money) + '</div></div></div>' +
      '<button class="btn ghost block' + (size ? ' sm' : '') + '" style="background:rgba(255,255,255,.22);color:#fff;border:0;margin-top:10px" data-a="send">' + icon('send') + ' ' + t('transfer') + '</button></div>';
  }

  /** Send money from the user's Wallet or Money Wallet to one of the chat names. */
  async function sendMoney(p, after) {
    if (isOff('allowTransfer')) return toast(t('off'));
    const u = (await DB.get('users/' + me.uid)) || user || {};
    const ps = objList(await DB.get('personas')).sort((a, b) => String(a.name).localeCompare(b.name));
    const fields = [];
    if (!p) fields.push({ k: 'pid', label: t('sendTo'), type: 'select', options: ps.map(x => ({ v: x.id, t: x.name })) });
    fields.push({ k: 'src', label: t('fromWallet'), type: 'select', value: 'money', options: [{ v: 'money', t: t('moneyWallet') + ' · ' + money(u.money) }, { v: 'wallet', t: t('mainWallet') + ' · ' + money(u.wallet) }] });
    fields.push({ k: 'amount', label: t('amount'), type: 'number', placeholder: '100' });
    fields.push({ k: 'note', label: t('noteOpt') });
    const r = await UI.form(t('sendMoney') + (p ? ' → ' + p.name : ''), fields, t('pay') + ' ✓');
    if (!r) return;
    const to = p || ps.find(x => x.id === r.pid);
    const a = Math.round(Number(r.amount) * 100) / 100, src = r.src === 'wallet' ? 'wallet' : 'money';
    if (!to) return toast(t('fill'));
    if (!(a > 0)) return toast(t('invalidAmt'));
    const fresh = (await DB.get('users/' + me.uid)) || {};
    if ((Number(fresh[src]) || 0) < a) return toast(t('lowBal'));
    const k = DB.key(), at = Date.now(), cid = to.id + '__' + me.uid, last = '💸 ' + money(a) + (r.note ? ' · ' + r.note : '');
    try {
      await DB.update('', {
        ['users/' + me.uid + '/' + src]: DB.inc(-a),
        ['users/' + me.uid + '/sent']: DB.inc(a),
        ['txns/' + me.uid + '/' + k]: { type: 'transfer', amount: -a, wallet: src, note: 'Sent to ' + to.name, at },
        ['transfers/' + k]: { uid: me.uid, uname: me.name, pid: to.id, pname: to.name, amount: a, src, dir: 'out', note: r.note || '', at },
        ['msgs/' + cid + '/' + k]: { by: 'u', pay: true, amount: a, src, text: r.note || '', at },
        ['threads/' + cid + '/pid']: to.id, ['threads/' + cid + '/uid']: me.uid, ['threads/' + cid + '/uname']: me.name, ['threads/' + cid + '/pname']: to.name,
        ['threads/' + cid + '/last']: last, ['threads/' + cid + '/at']: at, ['threads/' + cid + '/by']: 'u', ['threads/' + cid + '/ua']: DB.inc(1),
        ['userThreads/' + me.uid + '/' + to.id + '/last']: last, ['userThreads/' + me.uid + '/' + to.id + '/at']: at
      });
      toast(t('sentOk'));
      user = (await DB.get('users/' + me.uid)) || user;
      if (after) after(); else if (tabsCtl.current === 'wallet' || tabsCtl.current === 'home') tabsCtl.go(tabsCtl.current);
    } catch (e) { toast(e.message); }
  }

  // ---------------- CHATS ----------------
  let chatSearch = '';
  async function renderChats(el, scope, soft) {
    const personas = objList(await DB.get('personas'));
    const gSeen = Number(localStorage.getItem('bg_group_seen') || 0);
    const gUnread = groupMeta && groupMeta.at > gSeen && groupMeta.by !== me.uid;
    const list = personas.map(p => Object.assign(p, { th: threads[p.id] || {} }))
      .sort((a, b) => ((b.th.at || 0) - (a.th.at || 0)) || String(a.name).localeCompare(b.name));
    el.innerHTML =
      '<div class="field" style="position:relative"><input class="input" data-q placeholder="' + t('search') + '" value="' + esc(chatSearch) + '" style="padding-left:42px"><span style="position:absolute;left:14px;top:13px;width:18px;color:var(--muted)">' + icon('search') + '</span></div>' +
      '<div class="item" data-g style="margin-bottom:10px;border-color:var(--accent)"><div class="avatar" style="background:var(--grad)">' + icon('group').replace('<svg', '<svg style="width:24px;height:24px"') + '</div><div class="grow"><b>' + t('groupChat') + ' · ' + esc(config.groupName || CFG.appName) + '</b><div class="muted small ellipsis">' + esc(groupMeta ? groupMeta.name + ': ' + groupMeta.last : t('groupSub')) + '</div></div>' + (gUnread ? '<span class="unread">•</span>' : '') + '</div>' +
      '<div class="list" data-l></div>';
    const L2 = el.querySelector('[data-l]');
    const draw = () => {
      const q = chatSearch.toLowerCase();
      const arr = list.filter(p => !q || String(p.name).toLowerCase().includes(q));
      L2.innerHTML = arr.length ? arr.map(p => '<div class="item" data-p="' + p.id + '">' + avatar(p.name, '', p.color) + '<div class="grow"><div class="row between"><b class="ellipsis">' + esc(p.name) + '</b><span class="muted small">' + fmtWhen(p.th.at) + '</span></div><div class="row between"><span class="muted small ellipsis">' + esc(p.th.last || p.about || t('online')) + '</span>' + (p.th.uu ? '<span class="unread">' + p.th.uu + '</span>' : '') + '</div></div></div>').join('') : '<div class="empty"><div class="e">💬</div>' + t('noChats') + '</div>';
      L2.querySelectorAll('[data-p]').forEach(i => i.onclick = () => openChat(personas.find(p => p.id === i.dataset.p)));
    };
    draw();
    const q = el.querySelector('[data-q]');
    q.oninput = () => { chatSearch = q.value; draw(); };
    el.querySelector('[data-g]').onclick = openGroup;
  }

  function openChat(p) {
    if (!p) return;
    const cid = p.id + '__' + me.uid;
    UI.page({
      titleHtml: '<span class="row" style="gap:10px">' + avatar(p.name, 'sm', p.color) + '<span class="ellipsis">' + esc(p.name) + '</span></span>',
      render: (pg) => {
        const c = UI.chatPage(pg, async (text, img) => {
          const at = Date.now();
          const last = img ? '📷 Photo' : text.slice(0, 80);
          await DB.push('msgs/' + cid, { by: 'u', text, img: img || '', at });
          await DB.update('', {
            ['threads/' + cid + '/pid']: p.id, ['threads/' + cid + '/uid']: me.uid, ['threads/' + cid + '/uname']: me.name,
            ['threads/' + cid + '/pname']: p.name, ['threads/' + cid + '/last']: last, ['threads/' + cid + '/at']: at,
            ['threads/' + cid + '/ua']: DB.inc(1), ['threads/' + cid + '/by']: 'u',
            ['userThreads/' + me.uid + '/' + p.id + '/last']: last, ['userThreads/' + me.uid + '/' + p.id + '/at']: at, ['userThreads/' + me.uid + '/' + p.id + '/uu']: 0
          });
          w.now();
        }, true);
        c.setPlaceholder(t('msgPh'));
        if (isOff('allowUserChat')) c.readOnly(t('readOnly'));
        if (!isOff('allowTransfer')) {
          pg.actions.innerHTML = '<button class="btn sm" data-pay style="padding:9px 12px">₹ ' + t('pay') + '</button>';
          pg.actions.querySelector('[data-pay]').onclick = () => sendMoney(p, () => w.now());
        }
        const markRead = () => DB.update('', { ['userThreads/' + me.uid + '/' + p.id + '/uu']: 0, ['threads/' + cid + '/uu']: 0 }).catch(() => { });
        const w = pg.scope.list('msgs/' + cid, list => { c.draw(UI.renderMessages(list, m => m.by === 'u')); markRead(); }, 2500);
        markRead();
      }
    });
  }

  function openGroup() {
    localStorage.setItem('bg_group_seen', Date.now());
    updateBadges();
    UI.page({
      titleHtml: '<span class="row" style="gap:10px"><span class="avatar sm" style="background:var(--grad)">' + icon('group').replace('<svg', '<svg style="width:18px;height:18px"') + '</span><span class="ellipsis">' + esc(config.groupName || CFG.appName) + '</span></span>',
      onClose: () => { localStorage.setItem('bg_group_seen', Date.now()); updateBadges(); },
      render: (pg) => {
        const c = UI.chatPage(pg, async (text, img) => {
          const at = Date.now();
          await DB.push('group', { by: 'u', uid: me.uid, name: me.name, text, img: img || '', at });
          await DB.set('groupMeta', { last: img ? '📷 Photo' : text.slice(0, 80), name: me.name, by: me.uid, at });
          localStorage.setItem('bg_group_seen', at);
          w.now();
        }, true);
        c.setPlaceholder(t('msgPh'));
        if (isOff('allowGroupChat')) c.readOnly(t('readOnly'));
        const w = pg.scope.list('group', list => {
          c.draw(UI.renderMessages(list, m => m.by === 'u' && m.uid === me.uid, m => (m.by === 'u' && m.uid === me.uid) ? '' : m.name));
          localStorage.setItem('bg_group_seen', Date.now());
        }, 2500);
      }
    });
  }

  // ---------------- boot ----------------
  (async () => {
    try { config = (await DB.get('config')) || {}; } catch (e) { }
    if (me) start(); else showLogin();
  })();
})();
