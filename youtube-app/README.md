# NeoTube 📺

YouTube Data API v3 pe bana Android app. Isme apna premium video player hai, background play hai,
aur video download karke seedha Gallery mein save hota hai. UI sketch ke hisaab se bana hai:

```
 (◯) Trending
 (◯) Music          ← left side ke 4 circles = categories
 (◯) Gaming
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
