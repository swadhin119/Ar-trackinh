// Checks the relay. Start it first (npx wrangler dev), then: node test/relay.test.mjs
const URL_ = process.env.RELAY ?? "ws://127.0.0.1:8787";
let failures = 0;
const check = (ok, what) => {
  console.log((ok ? "ok    " : "FAIL  ") + what);
  if (!ok) failures++;
};
const wait = (ms) => new Promise((done) => setTimeout(done, ms));

async function player(path) {
  const socket = new WebSocket(URL_ + path);
  socket.binaryType = "arraybuffer";
  const me = { socket, texts: [], packets: [], closed: false };
  socket.onmessage = ({ data }) => {
    if (typeof data === "string") return void (data === "pong" ? (me.pong = true) : me.texts.push(JSON.parse(data)));
    const bytes = Buffer.from(data);
    for (let at = 0; at < bytes.length; ) {
      const length = bytes.readUInt32LE(at + 2);
      me.packets.push([bytes[at], bytes[at + 1], bytes.subarray(at + 6, at + 6 + length).toString()]);
      at += 6 + length;
    }
  };
  socket.onclose = () => (me.closed = true);
  socket.onerror = () => {};
  for (let i = 0; i < 100 && !me.texts.length && !me.closed; i++) await wait(50);
  return me;
}
const packet = (to, mode, text) => {
  const head = Buffer.from([to.length, ...to, mode, 0, 0, 0, 0]);
  head.writeUInt32LE(text.length, head.length - 4);
  return Buffer.concat([head, Buffer.from(text)]);
};

const host = await player("/host");
const code = host.texts[0].code;
check(host.texts[0].t === "welcome" && host.texts[0].id === 1 && /^[A-Z2-9]{6}$/.test(code), "the host gets a room: " + code);
const a = await player("/join/" + code);
const b = await player("/join/" + code);
check(a.texts[0].id === 2 && b.texts[0].id === 3 && b.texts[0].peers.join() === "1,2", "guests get numbers and hear who is there");
await wait(200);
check(host.texts.filter((t) => t.t === "came").length === 2, "the host hears of them");

a.socket.send(Buffer.concat([packet([], 0, "to all"), packet([1], 6, "to the host"), packet([3, 99, 3], 2, "")]));
await wait(300);
check(JSON.stringify(host.packets) === '[[2,0,"to all"],[2,6,"to the host"]]', "packets reach the host");
check(JSON.stringify(b.packets) === '[[2,0,"to all"],[2,2,""]]' && !a.packets.length, "and only those they are for, once");
a.socket.send(Buffer.from([1, 1, 0, 255, 255, 255, 255, 1]));
a.socket.send(Buffer.from([200]));
a.socket.send("{nonsense");
a.socket.send(JSON.stringify({ t: "kick", id: 3 }));
a.socket.send("ping");
await wait(300);
check(!b.closed && a.pong && !a.closed && host.packets.length === 2, "nonsense is ignored, and guests cannot remove others");

const wrong = await player("/join/ZZZZZZ");
check(wrong.texts[0]?.t === "error", "a wrong code is refused: " + wrong.texts[0]?.text);
const more = [];
for (let i = 0; i < 4; i++) more.push(await player("/join/" + code));
check(more[2].texts[0].t === "welcome" && more[3].texts[0].t === "error", "the seventh player is refused: " + more[3].texts[0].text);

host.socket.send(JSON.stringify({ t: "kick", id: 3 }));
await wait(300);
check(b.texts.at(-1).t === "error" && a.texts.some((t) => t.t === "left" && t.id === 3), "the host can remove a guest");
for (let i = 0; i < 200; i++) more[0].socket.send(packet([], 0, "x"));
await wait(500);
check(more[0].closed && !a.closed, "who sends far too much is thrown out");
host.socket.close();
await wait(500);
check(a.closed && a.texts.at(-1).t === "error", "without the host the room closes: " + a.texts.at(-1).text);
check((await player("/join/" + code)).texts[0]?.t === "error", "and stays closed");
console.log(failures ? `${failures} failure(s)` : "all passed");
process.exit(failures ? 1 : 0);
