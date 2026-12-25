// Relay for the Open World Game. One Durable Object per room.
//
// GET /host        opens a room; GET /join/CODE enters it. Both are WebSockets.
// Text messages (JSON) are about the room:
//   to players:  {t:"welcome", id, code, peers:[ids]}  {t:"came", id}  {t:"left", id}  {t:"error", text}
//   from the host: {t:"kick", id}        from anybody: ping (answered with pong)
// Binary messages hold any number of packets:
//   from players: count u8, that many receivers u8 (count 0: all others), mode u8, length u32 LE, data
//   to players:   sender u8, mode u8, length u32 LE, data
// The host is number 1. When he leaves, the room closes.

import { DurableObject } from "cloudflare:workers";

const MAX_PLAYERS = 6;
const MAX_MESSAGE = 256 * 1024;
const MAX_PER_SECOND = 80;
const SILENCE = 35_000;
const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // without 0, O, 1 and I

function newCode() {
  return [...crypto.getRandomValues(new Uint8Array(6))].map((n) => LETTERS[n % LETTERS.length]).join("");
}

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === "/") return new Response("Open World Game relay is running.");
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return new Response("Not found", { status: 404 });
    let code, role;
    if (path === "/host") {
      code = newCode();
      role = "host";
    } else {
      const match = /^\/join\/([A-Z2-9]{6})$/.exec(path);
      if (!match) return new Response("Not found", { status: 404 });
      code = match[1];
      role = "guest";
    }
    const inside = new Request(`https://room/${role}/${code}`, request);
    return env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(inside);
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.lastId = 1;
    this.rates = new Map();
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  // Everything is kept with the sockets, so that a sleeping room wakes up knowing who is in it.
  players() {
    return this.ctx.getWebSockets().map((socket) => ({ socket, ...socket.deserializeAttachment() })).filter((p) => p.id);
  }

  async fetch(request) {
    const [, role, code] = new URL(request.url).pathname.split("/");
    const [client, socket] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(socket);
    const others = this.players();
    const refuse = (text) => {
      this.send(socket, { t: "error", text });
      socket.close(1000, "refused");
      return new Response(null, { status: 101, webSocket: client });
    };
    if (role === "host" && others.length) return refuse("Please try again.");
    if (role === "guest" && !others.some((p) => p.id === 1)) return refuse("There is no game with this code.");
    if (others.length >= MAX_PLAYERS) return refuse("This game is full.");

    let id = 1;
    if (role === "guest") {
      const used = new Set(others.map((p) => p.id));
      id = Math.max(this.lastId, ...used);
      do id = id >= 250 ? 2 : id + 1; while (used.has(id));
      this.lastId = id;
    }
    socket.serializeAttachment({ id, since: Date.now() });
    this.send(socket, { t: "welcome", id, code, peers: others.map((p) => p.id).sort((a, b) => a - b) });
    for (const other of others) this.send(other.socket, { t: "came", id });
    if (role === "host") await this.ctx.storage.setAlarm(Date.now() + SILENCE);
    return new Response(null, { status: 101, webSocket: client });
  }

  send(socket, message) {
    try {
      socket.send(message instanceof Uint8Array ? message : JSON.stringify(message));
    } catch {
      // It is closing; webSocketClose follows.
    }
  }

  webSocketMessage(socket, message) {
    const me = socket.deserializeAttachment()?.id;
    if (!me) return;
    const now = Math.floor(Date.now() / 1000);
    const rate = this.rates.get(me);
    if (rate?.second === now) {
      if (++rate.count > MAX_PER_SECOND) return this.leave(socket, "Too many messages.");
    } else this.rates.set(me, { second: now, count: 1 });

    if (typeof message === "string") {
      let order;
      try {
        order = JSON.parse(message);
      } catch {
        return;
      }
      if (me === 1 && order?.t === "kick" && order.id !== 1) {
        const target = this.players().find((p) => p.id === order.id);
        if (target) this.leave(target.socket, "The host has removed you.");
      }
      return;
    }
    if (message.byteLength > MAX_MESSAGE) return this.leave(socket, "Message too large.");
    this.pass(me, new Uint8Array(message));
  }

  pass(me, data) {
    const view = new DataView(data.buffer, data.byteOffset, data.byteLength);
    const others = this.players().filter((p) => p.id !== me);
    const parts = new Map(others.map((p) => [p.id, []]));
    let at = 0;
    while (at < data.length) {
      const count = data[at];
      const start = at + 1 + count + 5;
      if (start > data.length) return;
      const receivers = data.subarray(at + 1, at + 1 + count);
      const mode = data[start - 5];
      const end = start + view.getUint32(start - 4, true);
      if (end > data.length) return;
      const head = new Uint8Array(6);
      head[0] = me;
      head[1] = mode;
      new DataView(head.buffer).setUint32(2, end - start, true);
      for (const id of count ? new Set(receivers) : parts.keys()) parts.get(id)?.push(head, data.subarray(start, end));
      at = end;
    }
    for (const { id, socket } of others) {
      const list = parts.get(id);
      if (!list.length) continue;
      const all = new Uint8Array(list.reduce((sum, part) => sum + part.length, 0));
      let to = 0;
      for (const part of list) {
        all.set(part, to);
        to += part.length;
      }
      this.send(socket, all);
    }
  }

  leave(socket, text) {
    const id = socket.deserializeAttachment()?.id;
    if (!id) return;
    socket.serializeAttachment({ id: 0 });
    this.rates.delete(id);
    if (text) this.send(socket, { t: "error", text });
    try {
      socket.close(1000, "bye");
    } catch {
      // Already closed.
    }
    for (const other of this.players()) {
      if (id === 1) this.leave(other.socket, "The host has ended the game.");
      else this.send(other.socket, { t: "left", id });
    }
  }

  webSocketClose(socket) {
    this.leave(socket);
  }

  webSocketError(socket) {
    this.leave(socket);
  }

  // Phones that lost their connection do not say goodbye.
  async alarm() {
    const now = Date.now();
    for (const player of this.players()) {
      const heard = this.ctx.getWebSocketAutoResponseTimestamp(player.socket)?.getTime() ?? player.since;
      if (now - heard > SILENCE) this.leave(player.socket, "The connection was lost.");
    }
    if (this.players().length) await this.ctx.storage.setAlarm(now + SILENCE / 2);
    else await this.ctx.storage.deleteAll();
  }
}
