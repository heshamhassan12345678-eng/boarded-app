**Early beta 0.3.1.** The pixel eraser now rubs out shapes and arrows as well as pen and highlighter (text, sticky notes and pictures stay whole), the lasso cuts out exactly what you circle, and the pen, highlighter, eraser and ruler have their original coloured look again. Everything from 0.3.0 is still here: colours, select, shapes, arrows, text (English, Arabic and more), the 3-dot menu (calculator, timer, stopwatch, sticky notes, pictures, random names, dice), and on computers full screen, one copy at a time and a red Exit button.

### Which file do I download?

| Your device | Download | How to install |
|---|---|---|
| **Windows** (most PCs) | `Boarded-windows-x64-setup.exe` | Run it. If SmartScreen warns, click **More info → Run anyway** (the app is not code-signed yet). Uninstall from Settings → Apps. |
| **Windows on ARM** (Snapdragon laptops) | `Boarded-windows-arm64-setup.exe` | Same as above. |
| Windows, no install | `Boarded-windows-x64.zip` / `Boarded-windows-arm64.zip` | Unzip anywhere and run `boarded.exe`. |
| **macOS** (Intel and Apple silicon) | `Boarded-macos.dmg` | Open it, drag **Boarded** to **Applications**. First launch: open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway** (the app is not notarized yet). |
| **Ubuntu, Debian, Mint, Raspberry Pi OS** (64-bit PC) | `boarded_amd64.deb` | Double-click it, or `sudo apt install ./boarded_amd64.deb`. Start it from the app menu or with `boarded`. Remove with `sudo apt remove boarded`. |
| Same, on **ARM** (Raspberry Pi 4/5 64-bit, ARM laptops) | `boarded_arm64.deb` | Same as above. |
| Other Linux | `Boarded-linux-x64.tar.gz` / `Boarded-linux-arm64.tar.gz` | Unpack, run `Boarded/boarded` (needs GTK 3). |
| **Android** (almost every phone and tablet) | `Boarded-android-arm64-v8a.apk` | Open it and allow installing from this source. |
| Older 32-bit Android | `Boarded-android-armeabi-v7a.apk` | Same. |
| Android emulator, Chromebook | `Boarded-android-x86_64.apk` | Same. |
| **iPhone / iPad** | `Boarded-ios-unsigned.ipa` | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io) using your Apple ID. |

**Updating on Android:** uninstall the previous version first. The APKs are not yet signed with a permanent key, so Android refuses to install one over another.
