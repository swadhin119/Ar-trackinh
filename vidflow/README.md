# VidFlow 🎬

Ek fast aur smooth video app (web + installable PWA). Bina kisi framework ke, plain JavaScript mein bana hai, isliye bahut halka aur tez hai.

## Chalana

```bash
cd vidflow
python3 -m http.server 8000      # phir kholo: http://localhost:8000
```
Phone pe: GitHub Pages pe deploy karo aur `https://<username>.github.io/<repo>/vidflow/` kholo → browser menu → **Install app / Add to Home screen**.

## Features

**Player**
- Custom player: play/pause, seek bar (buffer + hover time), volume, mute
- Speed 0.25x–3x, loop, sleep timer, frame screenshot, stats
- Full screen (mobile pe landscape lock), picture-in-picture, theater mode
- **Mini player**: dusre page pe jao to video chalti rehti hai (mobile pe swipe down)
- Double-tap left/right = ±10s, double-tap beech mein = full screen
- Resume: jahan chhoda tha wahin se shuru hoti hai
- Autoplay next, 5-second countdown ke saath
- Lock screen / headphone controls (Media Session)
- Keyboard shortcuts: K/Space, J/L, ←/→, ↑/↓, M, F, T, I, P, Shift+N, < >, 0–9, /

**App**
- Home feed with category chips, "Continue watching", Shorts shelf, hover preview
- **Shorts**: vertical swipe feed, double-tap like, comments sheet, sound toggle
- Search with suggestions, search history, voice search, filters (type, sort, duration)
- Like/dislike, subscribe, comments (edit/delete/like, emojis, clickable timestamps)
- Watch later, Liked videos, custom playlists (shuffle, loop, drag to reorder)
- Watch history (search, pause, clear), channel pages, trending
- **Upload** apni videos: thumbnail choose karo, sab kuch phone mein hi save hota hai (IndexedDB)
- Share: WhatsApp, X, Facebook, Telegram, Email, "Start at time" link
- Dark / light / system theme, data saver, offline support
- Mobile pe bottom navigation, desktop pe sidebar

## Videos

- `media/` mein 7 chhote demo videos hain jo isi app ke liye bane hain. Yeh offline bhi chalte hain.
- Baaki videos public sample hosts se stream hoti hain (Blender open movies, CC BY). Agar koi host down ho to player agla source try karta hai.
- Apni video add karni ho to `js/data.js` mein entry daalo, ya app mein **Upload** use karo.
