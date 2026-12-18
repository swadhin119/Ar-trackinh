# Bhasha Group — Admin app + User app 🗣️💰

Do Android apps jo ek hi database se jude hain:

| APK | Kiske liye | Login |
|-----|-----------|-------|
| `BhashaGroup.apk` | Group ke users | Naam + mobile + password `23476891029127937490018377273999183764683001837466582920288` |
| `BhashaAdmin.apk` | Aap (admin) | Password `admin@123` (pehli baar login karke **More → Settings** me badal dena) |

Dono passwords admin app ke **Settings** se badle ja sakte hain.

## 💻 Laptop / PC pe User app

User app laptop pe bhi chalta hai (admin mobile pe hi rahega). Laptop pe layout alag hai: left me menu, chat list ke
bagal me chat khulta hai, **Enter** se message jata hai (Shift+Enter = nayi line), **Esc** se band, calculator keyboard se chalta hai.

Do tareeke (`group-app/desktop/build-windows.sh` dono banata hai, output `desktop/dist/` me):
1. **Windows app — `BhashaGroup-Windows.zip`:** unzip karo → folder me **`Bhasha Group.exe`** double-click.
   Pehli baar Windows "protected your PC" bole to *More info → Run anyway* (app signed nahi hai).
   Desktop shortcut: exe pe right-click → *Send to → Desktop*.
2. **Browser version — `BhashaGroup-Browser.zip` (30 KB, Windows/Mac/Linux):** unzip karo →
   **`Bhasha Group.html`** ko Chrome ya Edge me kholo.

Dono same Firebase database se jude hain, to laptop wala user aur mobile admin aapas me chat/transfer kar sakte hain.

## Features

**User app** (Hindi / English, light/dark theme, multi-language "भाषा" theme):
- **Dashboard (Home):** wallet balance, total earning, tasks done, jama/nikasi, admin ka notice, last 7 din ki earning
- **Tasks:** admin ke daale hue tasks, har task ke saath uska **price**. Task karke proof (text + screenshot) bhejo; admin approve kare to paisa wallet me
- **Wallet:** "Add money" (UPI app se pay + UTR/screenshot, admin approve kare to wallet me), Withdraw request, poori history
- **Chats:** group chat + admin ke banaye har naam (50+) ka **alag chat**
- **Do alag wallet:** *Wallet* (add money, task earning, withdraw) aur *💸 Money Wallet* (transfer ke liye)
- **Money transfer:** kisi bhi chat me **₹ Pay** dabao (ya Wallet/Home pe *Money transfer*) → kis wallet se bhejna hai chuno → amount → paisa us naam ko chala jata hai aur chat me payment card dikhta hai. Balance se zyada nahi bhej sakte
- **Calculator:** history ke saath (`200 + 10%` = 220 jaisa % bhi chalta hai)
- **Total earning** page (aaj / hafta / mahina)

**Admin app:**
- **Dashboard:** total earning (jama − nikasi), users, online users, deposits, payouts, pending requests, top earners
- **Requests:** task proofs, add-money aur withdraw requests ko Approve / Reject (approve karte waqt reward amount badal sakte ho)
- **Chats:** 50 naam pehle se bane hain (More → Chat names me aur add/edit/delete karo, ek saath bahut saare bhi). Kisi bhi naam se kisi bhi user ko message karo. Har naam + user ka alag chat, sab ek inbox me, naam ke filter ke saath. Group chat me "As: <naam>" chun kar kisi bhi naam se likho
- **Tasks:** add / edit / hide / delete, price set karo
- **⚡ Auto tasks:** Tasks tab → *Auto tasks*. Chalu karte hi har 10 sec me naya calculation task aata hai, jaise
  `Rishi kandi-10000*12,30000*15,5000*5`. Amounts sirf aapki list se (default 10000, 5000, 30000, 21000), naam / order /
  quantity har baar alag, price ₹100–₹120 ke beech. Har user ko alag task (ya sabko ek jaisa), sab users ya chune hue users.
  Seconds, price range, naam, title, "{to}" naam, quantity sab badal sakte ho, live preview ke saath.
  Admin app band ho tab bhi tasks aate rehte hain. User proof bheje to Requests me **sahi jawab** (har naam ka total + TOTAL) dikhta hai
- **Har user ko alag task:** task banate waqt *"Ye task kisko dikhe"* → *Sab users* ya *Sirf chune hue users* (search + checkbox se chuno).
  Ya Users → kisi user pe tap → **📝 Is user ko alag task do**. Task pe tap → *Kisko dikhe* se baad me bhi badal sakte ho.
  User ko apna personal task ⭐ ke saath dikhta hai, doosre users ko wo task nahi dikhta
- **More:** Users (wallet me bonus add / deduct, exact balance set, naam edit, block, delete, us user ke saare chats), Total earning, Calculator, Settings (group naam, notice, UPI id + QR, minimum withdraw, passwords, server)
- **App control:** naye users join on/off, Tasks on/off, Add money on/off, Withdraw on/off, group chat me users likh sakein ya nahi, private chat me users reply kar sakein ya nahi, **Maintenance mode** (user app band + aapka message), **sab users ko logout**
- **Dono wallet ka control:** User page pe *Edit* se Wallet aur Money Wallet ka balance exact set karo, ya *Bonus/Deduct* me wallet chun ke add/kaato
- **Money transfers:** dashboard + More me poori list (kisne kis naam ko kitna bheja). Chat me **₹** dabake kisi bhi naam se user ko paise bhejo. App control me transfer on/off
- **Broadcast:** ek naam se ek message sab users (ya sirf online users) ko, ya group me
- **Message control:** kisi bhi chat ya group me message pe tap → *Delete for everyone*; poora chat delete; group chat clear
- **Data tools:** group / sare chats / purani requests saaf karo, ya poora data RESET

## ✅ Firebase already connected

Dono APK me ye database pehle se juda hai: `https://ritikajejene-default-rtdb.asia-southeast1.firebasedatabase.app`
Bas Firebase console → Realtime Database → **Rules** me `database.rules.json` wala content daal ke **Publish** karna zaroori hai,
warna app "Permission denied" dikhayega.

## Server (Firebase) jodna — naya database use karna ho to

Admin aur User app ek doosre se **online database** ke through baat karte hain. Iske liye free Firebase
Realtime Database chahiye (5 minute ka kaam). Iske bina app "Demo mode" me chalta hai, jisme data sirf usi phone me rehta hai.

1. https://console.firebase.google.com pe jaao → **Add project** → koi bhi naam → Create
2. Left menu: **Build → Realtime Database → Create Database** → location chuno → **Start in test mode** → Enable
3. Upar dikh raha URL copy karo, jaise `https://my-group-default-rtdb.firebaseio.com`
4. **Rules** tab me `database.rules.json` wala content daal ke Publish karo (test mode 30 din baad band ho jata hai, isliye ye zaroori hai)
5. Ab URL app me daalo — do tareeke:
   - **Aasaan:** Admin app → login screen ya More → Settings → *Change server URL*. User app → login screen pe *⚙ Server settings*. Har phone pe ek baar daalna hoga.
   - **Behtar (users ko kuch nahi karna padega):** URL ke saath APK dobara build karo, URL app ke andar hi aa jayega:
     ```bash
     cd group-app/android
     FIREBASE_URL=https://my-group-default-rtdb.firebaseio.com ./gradlew assembleRelease
     # APKs: app/build/outputs/apk/{admin,user}/release/
     ```

> **Security note:** ye simple setup hai — database ke rules sabke liye khule hain, aur password check app ke andar hota hai.
> Jo bhi aapka database URL jaanta hai wo data padh/badal sakta hai. URL public jagah share mat karna.
> Bade group ya asli paison ke liye Firebase Authentication + strict rules lagwana chahiye.
> "Add money" asli payment gateway nahi hai: user aapki UPI id pe pay karta hai aur aap UTR dekh ke approve karte ho.

## Build (khud APK banane ke liye)

Android SDK (platform 34) + JDK 17+ chahiye:
```bash
cd group-app/android
echo "sdk.dir=/path/to/android-sdk" > local.properties
./gradlew assembleRelease
```
Ek hi project se dono APK bante hain (product flavors `admin` aur `user`).

## Code

```
group-app/
  web/common/   config.js (URL, default passwords), db.js (Firebase REST + demo mode), ui.js, style.css
  web/user/     User app (user.js)
  web/admin/    Admin app (admin.js)
  android/      WebView wrapper, flavors admin/user
  database.rules.json
```
Browser me test: `cd group-app/web && python3 -m http.server 8000` → `http://localhost:8000/user/index.html`
aur `http://localhost:8000/admin/index.html` (same browser me dono demo mode me ek hi data share karte hain).
