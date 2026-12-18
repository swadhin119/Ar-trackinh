/*
 * Auto task generator (shared by Admin and User apps).
 *
 * A new task appears every `every` seconds. Tasks are NOT written to the database one by one:
 * each task is computed from its time slot (and the user id, when "har user ko alag" is on) with a
 * seeded random generator, so every phone shows exactly the same task for the same slot, it keeps
 * running even when the admin app is closed, and the database does not fill up.
 *
 * Task text looks like:
 *   Rishi kandi-10000*12,30000*15,5000*5
 *   Rohan sharma-5000*12
 * Amounts only come from the admin's list (default 10000, 5000, 30000, 21000); names, order and
 * quantities change every time. Price is random between min and max (default ₹100–₹120).
 */
(function () {
  const FIRST = ['Rishi', 'Rohan', 'Sandeep', 'Lalat', 'Ramam', 'Ritika', 'Rakesh', 'Swadhin', 'Sreyam', 'Anyesha', 'Arnab', 'Ruchika',
    'Amit', 'Sunita', 'Pradeep', 'Manoj', 'Deepak', 'Priyanka', 'Subhash', 'Bikash', 'Sasmita', 'Jyoti', 'Pooja', 'Rajesh', 'Suresh', 'Anil',
    'Kavita', 'Neha', 'Sanjay', 'Ajay', 'Vikas', 'Monalisa', 'Chinmay', 'Debashish', 'Soumya', 'Abhinav', 'Tanmay', 'Ipsita', 'Lipika', 'Bijay',
    'Santosh', 'Pratima', 'Manas', 'Ashok', 'Gita', 'Smruti', 'Tapas', 'Sagar', 'Nirmal', 'Puja', 'Ankit', 'Rina', 'Hemant', 'Sweta'];
  const LAST = ['kandi', 'sharma', 'rout', 'pradhan', 'mehta', 'das', 'khatua', 'mohanty', 'dar', 'tripathi', 'sahoo', 'nayak', 'behera',
    'mishra', 'panda', 'patra', 'swain', 'jena', 'biswal', 'sethi', 'barik', 'mallick', 'parida', 'samal', 'dash', 'singh', 'kumar',
    'verma', 'gupta', 'patel', 'rath', 'senapati', 'lenka', 'sahu', 'bhoi', 'hota'];

  const DEFAULTS = {
    on: false,
    every: 10,                 // seconds between tasks
    min: 100, max: 120,        // price range
    decimals: true,            // price like 111.92 (false = whole rupees)
    amounts: '10000,5000,30000,21000',
    sym: '*',                  // 10000*12 or 10000x12
    people: '2-4',             // names per task
    items: '1-3',              // amounts per name
    qty: '1-24',               // quantity range
    show: 20,                  // how many latest tasks a user sees
    perUser: true,             // every user gets a different task in the same slot
    titles: 'Calculate and Send to {to}\nCalculate and wait\nCalculate and wait for sending task\nCalculate this and send to {to}\nReceive money ({money}) from {to} and send the calculation of given\nSend the calculation to {to}',
    to: 'Arjun patel\nGaurav Sethi',
    names: '',                 // extra customer names, one per line (optional)
    seed: 1
  };

  function cfgOf(config) { return Object.assign({}, DEFAULTS, (config && config.autoTask) || {}); }
  function range(s, a, b) { const m = String(s || '').match(/(\d+)\s*-\s*(\d+)/); return m ? [Math.min(+m[1], +m[2]), Math.max(+m[1], +m[2])] : [a, b]; }
  function hash(str) { let h = 2166136261 >>> 0; for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }
  function rng(seed) { let a = seed >>> 0; return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
  const lines = s => String(s || '').split('\n').map(x => x.trim()).filter(Boolean);

  function slotNow(c) { return Math.floor(Date.now() / 1000 / Math.max(5, Number(c.every) || 10)); }

  /** Build the task for one time slot (and user). Returns {id, title, desc, price, answer, createdAt, auto:true}. */
  function make(c, slot, uid) {
    const R = rng(hash(c.seed + '|' + slot + '|' + (c.perUser ? uid : '')));
    const ri = (a, b) => a + Math.floor(R() * (b - a + 1));
    const pick = arr => arr[Math.floor(R() * arr.length)];
    const amounts = String(c.amounts).split(/[,\s]+/).map(Number).filter(n => n > 0);
    if (!amounts.length) amounts.push(10000, 5000, 30000, 21000);
    const [pA, pB] = range(c.people, 2, 4), [iA, iB] = range(c.items, 1, 3), [qA, qB] = range(c.qty, 1, 24);
    const extra = lines(c.names);
    const used = {};
    const rows = [], answer = [];
    let total = 0;
    const n = ri(pA, pB);
    for (let p = 0; p < n; p++) {
      let name, tries = 0;
      do { name = extra.length && R() < .5 ? pick(extra) : pick(FIRST) + ' ' + pick(LAST); } while (used[name] && tries++ < 20);
      used[name] = 1;
      // random order of a random subset of the allowed amounts
      const pool = amounts.slice();
      for (let i = pool.length - 1; i > 0; i--) { const j = Math.floor(R() * (i + 1)); [pool[i], pool[j]] = [pool[j], pool[i]]; }
      const k = Math.min(pool.length, ri(iA, iB));
      let sub = 0;
      const parts = pool.slice(0, k).map(a => { const q = ri(qA, qB); sub += a * q; return a + c.sym + q; });
      total += sub;
      rows.push(name + '-' + parts.join(','));
      answer.push(name + ' = ' + sub.toLocaleString('en-IN'));
    }
    const toList = lines(c.to); const to = toList.length ? pick(toList) : 'Admin';
    const titles = lines(c.titles);
    const money = ri(50, 2000) * 100;   // e.g. 12300, 123400
    const title = (titles.length ? pick(titles) : 'Calculate and Send to {to}').replace(/\{to\}/g, to).replace(/\{money\}/g, money);
    const lo = Number(c.min) || 100, hi = Math.max(lo, Number(c.max) || 120);
    const price = c.decimals ? Math.round((lo + R() * (hi - lo)) * 100) / 100 : ri(Math.ceil(lo), Math.floor(hi));
    answer.push('TOTAL = ' + total.toLocaleString('en-IN'));
    return { id: 'auto_' + slot, slot, title, desc: rows.join('\n'), price, answer: answer.join('\n'), total, auto: true, createdAt: slot * Math.max(5, Number(c.every) || 10) * 1000 };
  }

  /** Latest `count` tasks for a user (newest first), never before the moment auto mode was turned on. */
  function latest(config, uid, count) {
    const c = cfgOf(config);
    if (!c.on) return [];
    if (c.assign === 'some' && !(c.users && c.users[uid])) return [];
    const now = slotNow(c), every = Math.max(5, Number(c.every) || 10);
    const first = c.startAt ? Math.floor(c.startAt / 1000 / every) : now;
    const out = [];
    for (let s = now; s >= first && out.length < (count || c.show || 20); s--) out.push(make(c, s, uid));
    return out;
  }

  window.AutoTask = { DEFAULTS, cfgOf, make, latest, slotNow };
})();
