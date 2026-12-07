# NeoTube 📺

YouTube Data API v3 pe bana Android app. Isme apna premium video player hai, background play hai,
aur video download karke seedha Gallery mein save hota hai. UI sketch ke hisaab se bana hai:

```
 (◯) Home
 (◯) Shorts         ← left side ke 4 circles
 (◯) Subs
 (◯) Library             ┌─────── mini player card ───────┐
                         │ ▢ title ─────●──────── 3:12   │
                         │        ◁   ▶   ▷              │
┌──────┬──────┬─────────────────────────┬──────────┬──────┐
│  ↑   │  🔍  │       mini player       │  Theme   │  ↓   │
└──────┴──────┴─────────────────────────┴──────────┴──────┘
  link  search                            theme+    downloads
                                          settings
```

## Features
- **Feed**: Trending / Music / Gaming (YouTube Data API v3 `videos?chart=mostPopular`), channel avatars, infinite scroll, pull to refresh
- **Search**: Data API v3 `search`, recent searches
- **Premium player** (Media3 ExoPlayer, YouTube ka player nahi):
  - Glass controls, glowing seek bar, ambient blurred background
  - Double tap ±10s, left side swipe = brightness, right side swipe = volume
  - Quality (144p–4K), speed 0.25x–2x, sleep timer, loop, screen lock, Fit/Zoom/Stretch
  - Fullscreen landscape, Picture-in-Picture (pop-up window)
  - **Audio-only mode** (data bachata hai, spinning artwork)
- **Background play**: screen off ya dusra app kholne par bhi chalta hai. Notification aur lock screen pe prev / play / next
- **Mini player**: bottom bar ke upar floating card (seek bar, ◁ ▶ ▷)
- **Download → Gallery**: 360p se 4K tak MP4 (HD video+audio phone pe hi merge hota hai, re-encode nahi hota) ya sirf audio (M4A).
  Files `Movies/NeoTube` (Gallery) aur `Music/NeoTube` mein save hoti hain
- **Theme**: 6 accent colours + AMOLED / Midnight / Graphite background
- **↑ Link**: kisi bhi YouTube link ko paste karke play ya download karo. YouTube app se "Share → NeoTube" bhi kaam karta hai
- Library: history, saved videos, offline downloads

## v3.1 (naya)

- **Ek hi menu button**: side wale gole aur neeche ka bar ab chhupe rehte hain. Neeche right mein chamakta button dabao to dono slide hokar aate hain. Bahar tap karo ya Back dabao to band
- **Video slider**: Trending ke top videos ek 3D slider mein, jo apne aap slide hota hai
- **Snow effect ❄**: menu mein ya Theme mein on/off
- **Fast video load**: stream links cache hote hain, agla video pehle se ready hota hai, aur player jaldi start hota hai
- **Fast download**: 4 connections ek saath, video aur audio parallel

## v3.0 – Music 🎵 (naya)

- **Music tab** (left rail): aurora header, gaana search, mood chips (Bollywood, Romantic, Punjabi, Lo-fi, Workout…), Quick picks, Recently played, Mix for you, Top artists, Trending songs
- **Now Playing screen**: blurred artwork background, artwork ke rang se colour theme, artwork ko left/right slide karke next/previous, double-tap se play/pause, neeche swipe karke band
- **Synced lyrics** (lrclib.net): chalti line highlight hoti hai, line par tap karke wahan seek
- **Queue**: play next, add to queue, remove, upar/neeche move, shuffle, repeat (off / all / one), queue khatam hone par auto **Radio**
- **Liked songs** aur **apni playlists** (phone par save, login ki zaroorat nahi): create, rename, delete
- **Equalizer**: presets, 5-band EQ, bass boost, virtualizer
- Music audio-only chalta hai (data bachata hai). 🎥 button se video par switch karo
- Mini player music mode mein Now Playing kholta hai. Sleep timer, download, share
- Subscriptions ab Library ke andar hain

## v2.0 mein naya
- **Slide gestures**
  - **Shorts**: full-screen, upar/neeche swipe karke agla/pichla short
  - **Home**: categories (All, Music, Gaming, News…) ke beech left/right swipe
  - **Player**: video ko neeche kheencho → minimize, upar → fullscreen
  - **Mini player card**: upar swipe → full player, left → next, right → previous
  - **Long press** video pe → 2x speed (chhodo to normal)
- **Google account login**: Subscriptions feed, liked videos, apni playlists, Like / Dislike / Subscribe, "Playlist mein add karo"
- **Channel page**: banner, subscribers, saari videos, subscribe button
- **Comments** (Top / Newest)
- **SponsorBlock**: sponsor ads, intro, outro apne aap skip (seek bar pe hare nishaan)
- **Dislike count** (Return YouTube Dislike)
- **Chapters**: description ke timestamps se chapters, seek bar pe marks
- **Screenshot**: video ka frame full quality mein Gallery (Pictures/NeoTube) mein
- **A-B repeat**, **Volume boost** 200% tak, **Incognito mode**

## Google login setup (ek baar)
App mein login button (upar right) dabao. Wahan package name aur SHA-1 copy button ke saath dikhenge. Phir:
1. Google Cloud Console → wahi project jisme API key hai
2. OAuth consent screen → External → Test users mein apna Gmail add karo
3. Credentials → Create credentials → OAuth client ID → **Android** → package `com.neotube.app` aur app mein dikha SHA-1
4. Kuch minute baad app mein login karo

**SHA-1 har build mein same rakhne ke liye** (warna har naye APK ka SHA-1 alag hoga aur Google Cloud mein naya
Android client add karna padega): apni ek signing key banao aur repo ke Settings → Secrets → Actions mein
`SIGNING_KEY_B64` (keystore ka base64, alias `neotube`) aur `SIGNING_PASSWORD` daalo. Key kabhi repo mein commit mat karna.

## API key
1. https://console.cloud.google.com → naya project → **YouTube Data API v3** enable karo
2. Credentials → **Create API key**
3. App mein **Theme → Settings → API key** mein paste karo (ya build se pehle `local.properties` mein `YT_API_KEY=...` likho)

Free quota 10,000 units/din hai. Ek search ≈ 100 units, trending page ≈ 1 unit.

## Build
- **GitHub Actions**: har push pe `NeoTube APK` workflow APK banata hai → Actions → latest run → Artifacts → `NeoTube-apk`
- Local (Android SDK + JDK 17):
  ```bash
  cd youtube-app
  ./gradlew assembleRelease   # app/build/outputs/apk/release/app-release.apk
  ```

## Tech
Kotlin · Jetpack Compose (Material 3) · Media3 ExoPlayer + MediaSessionService · OkHttp · Coil ·
[NewPipeExtractor](https://github.com/TeamNewPipe/NewPipeExtractor) (stream links, related videos) · MediaMuxer (HD merge) · MediaStore (Gallery)

## Dhyan dein
- Video stream links aur downloads YouTube ki official API se nahi aate (wo ye deti hi nahi). Ye NewPipeExtractor se aate hain,
  jaise NewPipe app karta hai. Ye YouTube ki Terms of Service ke khilaf hai, isliye app ko Play Store pe mat daalo. Sirf apne use ke liye
  rakho, aur sirf wahi download karo jiska aapke paas haq hai.
- Agar YouTube kuch badalta hai aur videos chalna band ho jaate hain, to `app/build.gradle.kts` mein NewPipeExtractor ka version update karo.
