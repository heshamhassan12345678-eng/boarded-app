**Early beta 0.4.3: fixes.** Straight lines drawn with a mouse keep their corners: a square no longer turns into a blob when you let go, and erasing or lasso-cutting part of a line leaves the rest where it was. While the PDF chooser is open, Ctrl+Z, redo and Delete no longer change the board hidden behind it. A PDF is no longer drawn once more after you stop scrolling. Boards from 0.4.2 open unchanged, and 0.4.2 opens boards saved by 0.4.3. Android updates install over 0.4.0 and newer and keep your boards.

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
