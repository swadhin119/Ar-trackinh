# Online server

A small relay for playing over the internet. Phones on mobile data cannot reach each other, but all of them can reach
this. It only passes messages on within a room of up to 6 players; the phone of the host runs the game. Nothing is stored.

It runs on Cloudflare Workers with Durable Objects, for which a free account is enough. To put it online:

    npm install
    npx wrangler login
    npx wrangler deploy

This prints an address like `open-world-relay.NAME.workers.dev`. Put it into `DEFAULT_SERVER` in `net/relay_peer.gd`
before building the game, or type it once under FRIENDS > Server.

`npx wrangler dev` runs it on this computer; the address is then `ws://127.0.0.1:8787`.

Messages are described at the top of `src/index.js` and must match `net/relay_peer.gd`.
