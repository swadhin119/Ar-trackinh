# TruckPad 🚚 – Phone ko Bluetooth Steering Wheel banao

Euro Truck Simulator 2 / American Truck Simulator (aur koi bhi PC game jo gamepad/joystick support karta hai)
ke liye **Android app** jo aapke phone ko ek asli **Bluetooth game controller** bana deta hai.

- 📱 **Tilt steering** – phone ko steering wheel ki tarah ghumao (ya on-screen wheel ko ungli se ghumao)
- 🦶 **Analog pedals** – Gas, Brake, Clutch (ungli upar slide karo = zyada press)
- 🔘 **32 buttons**, D-pad (hat) aur extra slider axes
- ✎ **Apna layout khud banao** – har control ko drag karke move, ⇲ se resize, naam/rang/button number badlo
- 💾 **3 layout profiles** (P1/P2/P3) + clipboard se layout copy/paste (dost ko bhejo)
- 🔗 **Bluetooth HID** – PC pe **koi software/driver nahi chahiye**, Windows ise normal "Game controller" ki tarah dekhta hai

> Android **9.0 ya upar** chahiye. Kuch phones (company ne Bluetooth HID band kiya ho to) support nahi karte –
> app status bar mein bata dega.

## 1. Install
`TruckPad.apk` phone pe install karo ("Unknown apps / is source se install" allow karna padega).
App kholo → Bluetooth permission **Allow** karo.

## 2. PC se pair karo (sirf pehli baar)
1. App mein **🔗 Connect → ➕ Naya PC pair karo** → phone 2 minute ke liye visible ho jayega
2. PC pe: **Settings → Bluetooth & devices → Add device → Bluetooth** → apna phone select karo → code confirm karo
3. Status dot **green** = connected ✅
4. Check karne ke liye: Windows mein `Win+R` → `joy.cpl` → "TruckPad Wheel" → Properties – phone ghumao, X axis hilega

Agli baar app kholte hi ye last PC se auto-connect karega (nahi hua to 🔗 Connect → apna 💻 PC).

## 3. ETS2 / ATS mein setup
1. Game → **Options → Controls** → naya profile banao
2. Input mein **Keyboard + Joystick** (ya "Wheel") choose karo, device mein TruckPad select karo
3. **Steering** = Joy X axis · **Throttle** = Y axis · **Brake** = Z axis · **Clutch** = Rx axis
   - Pedals chhode hue -100% pe rehte hain (full range). Agar game mein pedal ulta chale to us axis pe "Invert" lagao
4. Baaki actions pe click karke app ka button dabao – game khud number pakad lega

Default layout ke buttons:

| Button | Kaam | Button | Kaam |
|---|---|---|---|
| B1 | ◀ Left indicator | B9 | Gear + (shift up) |
| B2 | Hazard lights | B10 | Gear − (shift down) |
| B3 | Right indicator ▶ | B11 | Parking brake |
| B4 | Lights | B12 | Retarder |
| B5 | High beam | B13 | Engine start/stop |
| B6 | Horn | B14 | Cruise control |
| B7 | Air horn | B15 | Camera change |
| B8 | Wipers | B16 | Trailer attach/detach |

## 4. Layout apne hisab se banao
**✎ Layout** dabao:
- Kisi bhi control ko **drag** karke kahin bhi rakho
- Select karke neeche-right ke **⇲** kone se **resize** karo
- **Tap** karo → naam, button number (1–32), toggle mode, axis, rang badlo, ya delete karo
- **＋ Add** → Button / Pedal / Steering wheel / D-pad / Slider jodo
- **⋯** → default layout wapas, khali layout, ya layout copy/paste
- **✓ Done** → save ho jata hai

**P1/P2/P3** dabake alag-alag layouts ke beech switch karo (jaise ek truck ke liye, ek car game ke liye).

## 5. Steering settings (⚙)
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
Phone Android ke `BluetoothHidDevice` API se ek standard HID gamepad ban jata hai:
32 buttons, 1 hat switch, 6 axes (16-bit) – X steering, Y throttle, Z brake, Rx clutch, Ry/Rz aux.
Report ~125 Hz tak bheji jaati hai (sirf jab kuch badle).
