**Early beta 0.4.1: faster on low-end devices, and easier to move through PDFs.** Writing, moving and zooming a full board, and saving it, no longer lag (saving a full board used to freeze the app for about a fifth of a second); PDFs use a fraction of the memory. In PDF mode, the **‹ Page 3 / 12 ›** button turns pages (tap the number to go to any page), a scroll bar moves through the whole PDF, and the PDF picker has a search box and a scroll bar. *Show speed* in the 3-dot menu shows frame times. Android updates install over 0.4.0 and keep your boards.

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

**Updating on Android:** from 0.4.0 the APKs carry Boarded's own signature, so new versions install over old ones. If you have 0.3.x or older, uninstall it once first.
