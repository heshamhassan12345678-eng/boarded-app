**Very early beta.** The board layout, tools bar and page switching are in; drawing comes next.

### Which file do I download?

| Your device | Download | How to install |
|---|---|---|
| **Windows** (most PCs) | `BoardedApp-windows-x64-setup.exe` | Run it. If SmartScreen warns, click **More info → Run anyway** (the app is not code-signed yet). Uninstall from Settings → Apps. |
| **Windows on ARM** (Snapdragon laptops) | `BoardedApp-windows-arm64-setup.exe` | Same as above. |
| Windows, no install | `BoardedApp-windows-x64.zip` / `BoardedApp-windows-arm64.zip` | Unzip anywhere and run `boarded.exe`. |
| **macOS** (Intel and Apple silicon) | `BoardedApp-macos.dmg` | Open it, drag **Boarded App** to **Applications**. First launch: open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway** (the app is not notarized yet). |
| **Ubuntu, Debian, Mint, Raspberry Pi OS** (64-bit PC) | `boarded-app_amd64.deb` | Double-click it, or `sudo apt install ./boarded-app_amd64.deb`. Start it from the app menu or with `boarded-app`. Remove with `sudo apt remove boarded-app`. |
| Same, on **ARM** (Raspberry Pi 4/5 64-bit, ARM laptops) | `boarded-app_arm64.deb` | Same as above. |
| Other Linux | `BoardedApp-linux-x64.tar.gz` / `BoardedApp-linux-arm64.tar.gz` | Unpack, run `BoardedApp/boarded` (needs GTK 3). |
| **Android** (almost every phone and tablet) | `BoardedApp-android-arm64-v8a.apk` | Open it and allow installing from this source. |
| Older 32-bit Android | `BoardedApp-android-armeabi-v7a.apk` | Same. |
| Android emulator, Chromebook | `BoardedApp-android-x86_64.apk` | Same. |
| **iPhone / iPad** | `BoardedApp-ios-unsigned.ipa` | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io) using your Apple ID. |

**Updating on Android:** uninstall the previous version first. The APKs are not yet signed with a permanent key, so Android refuses to install one over another.
