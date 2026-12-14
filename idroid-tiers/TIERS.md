# Performance tiers (RAM ke hisaab se)

This fork of iDroid picks a performance mode from the phone's memory, so iPadOS / iOS gets
everything on 8 GB phones and gives up extras on smaller ones to stay smooth.

| | **Full** (8 GB+) | **Balanced** (6 GB) | **Lite** (4 GB) |
| --- | --- | --- | --- |
| Refresh rate | screen's maximum (120 Hz) | up to 90 Hz | up to 60 Hz |
| iPhone screen sharpness | as set (3x) | as set (3x) | 2x (fewer pixels) |
| iOS camera | on | on | **off** |
| Motion sensors (rotation, gyro) | 200 Hz | 100 Hz | 50 Hz |
| Background widgets closed when free RAM is below | 12 % | 15 % | 20 % |
| Non-core background services closed below | 6 % | 8 % | 10 % |

Core parts of iOS (SpringBoard, the app you are using, the installer and so on) are never closed.

## Using it

- **Automatic:** the setup guide's *Memory* line shows the mode chosen for this phone.
- **By hand:** *Settings → Performance* offers Automatic, Full, Balanced, or Lite. The change
  applies at the next boot of iOS.
- **iPadOS:** on the guide's first screen (or in Settings), choose **iPad**. The modes apply
  to iPad, iPhone and Mac alike; on 4 GB, iPad or iPhone works better than Mac.

## What changed in the code

- `app/src/dev/idroid/panel/PerformanceTier.java`: the tiers and the automatic choice.
- `Kernel.java`: passes `--shed` to ikernel and lowers the phone's display scale in Lite.
- `Gpu.java`: caps `--refresh` for both GPU and CPU drawing.
- `MainActivity.java`: no camera link in Lite.
- `MotionSensors.java`: the tier's minimum sample interval.
- `SettingsActivity.java`, `SetupActivity.java`, `res/values/strings.xml`: the UI.
- `kernel/main.cpp`, `kernel/proc.{h,cpp}`: new `--shed PCT:SEVERE` option (default `12:6`,
  as before), the thresholds of `shed_under_pressure`.

## Limits

- RAM tiers make low-memory phones steadier; they cannot add memory. On 4 GB, turn on the
  phone's *Memory expansion / Virtual RAM* and close other Android apps.
- The processor still needs **arm64 with LSE atomics** (not Cortex-A53/A73-only chips such as
  Snapdragon 685). No setting can work around that.
- Building the APK needs macOS with Xcode (for the iOS-side parts), as upstream's
  `.github/workflows/apk.yml` does; see `docs/building.md`.
