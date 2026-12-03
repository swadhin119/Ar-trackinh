# TruckPad 🚚 – Purane phone ko Bluetooth Steering Wheel banao

Ek phone pe game (**Truckers of Europe 3** ya koi bhi truck/car game), doosre phone pe **controller** –
Bluetooth se jude hue. Controller **Android 5.0+** pe chalta hai, game phone **Android 7.0+** (8+ best).

```
 [Controller phone – Android 5+]  ── Bluetooth ──▶  [Game phone – Android 7+]
  steering · pedals · buttons                        TruckPad receiver → game ki screen pe touch
```

- 📱 **Tilt steering** – controller phone ko wheel ki tarah ghumao (ya on-screen wheel ungli se)
- 🦶 **Gas, Brake, Clutch** pedals · 🔘 **32 buttons** · D-pad · slider
- ✎ **Controller layout apne hisab se** – drag karke move, ⇲ se resize, naam/rang/button number badlo, 3 profiles
- 🎯 **Game phone pe mapping editor** – game ke upar 🎮 bubble; markers drag karke game ke steering/pedal/buttons pe rakho
- Game mein gamepad support ki zarurat nahi – TruckPad game ki screen pe asli ungli jaisa touch karta hai

## 1. Install (dono phones pe same APK)
`TruckPad.apk` dono phones pe install karo ("Unknown apps / is source se install" allow karo).
Pehli baar app poochega **"Ye phone kya banega?"** (Android 5/6 wala phone apne aap controller banta hai):
- Purana phone → **🎮 Controller**
- Game wala phone → **📱 Game phone**

## 2. Pair + connect
1. Dono phones ko **normal Bluetooth settings** se ek baar pair karo
2. **Controller phone:** TruckPad khula rakho (status: "Game phone ka wait…")
3. **Game phone:** TruckPad → **Accessibility settings kholo** → *TruckPad Game Receiver* → **ON**
   (ye permission sirf touch karne ke liye hai, screen padhta nahi)
4. Game phone: **Controller phone select karo** → apna purana phone choose karo
5. Dono taraf green 🟢 = connected. Game phone pe "Live input" mein controller ka steering/buttons dikhega

## 3. Truckers of Europe 3 mein mapping (ek baar)
1. Game ki settings mein steering type **Steering wheel** rakho (ya Slider / Buttons)
2. Game kholo → screen pe **🎮 bubble** dabao → **Mapping edit karo**
3. Har marker ko drag karke game ke usi control ke upar rakho:
   - **Steering wheel** gola → game ke wheel ke upar; ◉ handle se size wheel jitna karo;
     tap karke "kitna ghumana hai" (180° default) chuno
   - **GAS**, **BRAKE** → game ke pedals pe · **B1…B16** → indicator, lights, horn, gear, etc.
   - **＋ Add** se aur buttons/pedal/D-pad jodo · marker pe tap → delete
4. **✓ Save** → ab controller se khelo! Bubble → ⏸ se pause kar sakte ho

Controller ke default buttons (game phone mapping mein yahi naam dikhenge):

| Button | Kaam | Button | Kaam |
|---|---|---|---|
| B1 | ◀ Left indicator | B9 | Gear + |
| B2 | Hazard | B10 | Gear − |
| B3 | Right indicator ▶ | B11 | Parking brake |
| B4 | Lights | B12 | Retarder |
| B5 | High beam | B13 | Engine |
| B6 | Horn | B14 | Cruise control |
| B7 | Air horn | B15 | Camera |
| B8 | Wipers | B16 | Trailer |

**Notes**
- Game phone **Android 8+** pe steering wheel smooth drag hota hai. **Android 7.x** pe sirf "Steering slider" ya
  "Steer ◀ / ▶" buttons theek chalte hain (Android 7 mein ungli ko hold karke ghumane ka system feature nahi hai)
- Controller 1 second tak chup rahe (Bluetooth toot jaye) to game phone saari ungliyan chhod deta hai – truck
  apne aap gas pe nahi bhagega
- Pedals on/off hain (10% se zyada dabaya = game ka pedal dabaa)

## PC (Euro Truck Simulator 2 / ATS) ke liye
Controller phone **Android 9+** ho to ⚙ Settings → **Direct Bluetooth gamepad** chuno – PC use normal
game controller ki tarah dekhta hai (koi software nahi). PC pe: Settings → Bluetooth → Add device → phone.
Check: `Win+R` → `joy.cpl`.

### ETS2 / ATS mein setup
1. Game → **Options → Controls** → naya profile banao
2. Input mein **Keyboard + Joystick** (ya "Wheel") choose karo, device mein TruckPad select karo
3. **Steering** = Joy X axis · **Throttle** = Y axis · **Brake** = Z axis · **Clutch** = Rx axis
   - Pedals chhode hue -100% pe rehte hain (full range). Agar game mein pedal ulta chale to us axis pe "Invert" lagao
4. Baaki actions pe click karke app ka button dabao – game khud number pakad lega

Button numbers upar wali table jaise hi hain.

## Controller layout apne hisab se banao
**✎ Layout** dabao:
- Kisi bhi control ko **drag** karke kahin bhi rakho
- Select karke neeche-right ke **⇲** kone se **resize** karo
- **Tap** karo → naam, button number (1–32), toggle mode, axis, rang badlo, ya delete karo
- **＋ Add** → Button / Pedal / Steering wheel / D-pad / Slider jodo
- **⋯** → default layout wapas, khali layout, ya layout copy/paste
- **✓ Done** → save ho jata hai

**P1/P2/P3** dabake alag-alag layouts ke beech switch karo (jaise ek truck ke liye, ek car game ke liye).

## Steering settings (⚙)
| Setting | Matlab |
|---|---|
| Tilt / Touch | Phone ghumake steer karo, ya screen ka wheel ungli se ghumao |
| Steering range | Kitna ghumane pe full lock (tilt ke liye 60–90° achha hai) |
| Deadzone | Center pe chhota hilna ignore karo |
| Sensitivity | 50 = linear; kam rakho to center pe smooth, highway pe stable |
| Smoothing | Haath ki kampan (jitter) kam karta hai |
| Invert | Steering ulta |
| 🎯 Center | Phone ko jis position mein pakde ho, wahi "seedha" maan lo |

**Tip:** Phone ko landscape mein dono haathon se pakdo, seedha pakadke **🎯 Center** dabao, phir drive karo.

## Khud build karna (Android SDK + JDK 17+)
```bash
cd truck-controller
echo "sdk.dir=/path/to/android-sdk" > local.properties
./gradlew assembleRelease   # APK: app/build/outputs/apk/release/app-release.apk
```

### Technical
- Controller → game phone: Bluetooth SPP/RFCOMM (UUID 00001101-…), 20-byte frame `A5 5A | 17-byte report | checksum`,
  ~125 Hz tak (sirf change pe) + 250 ms keep-alive
- Report: 32 buttons, 1 hat, 6 axes (16-bit) – X steering, Y throttle, Z brake, Rx clutch, Ry/Rz aux
- Game phone: `AccessibilityService.dispatchGesture` se multi-finger touch; Android 8+ pe `continueStroke`
  se ungli hold rehti hai aur wheel pe gol ghumti hai
- Android 9+ controller: `BluetoothHidDevice` se direct HID gamepad mode bhi hai (PC ke liye)
