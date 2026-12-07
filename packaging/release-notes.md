**Early beta 0.5.0: geometry tools that work like real ones.** The ruler button now lays a ruler, a protractor, two set squares (45° and 30°/60°) or a compass on the page. Slide a tool with one finger and turn it with two (it clicks into 30°, 45°, 60° and 90°); it zooms with the page, and 1 cm on it is one square of the squares paper (on a PDF, a centimetre of the printed page). With the pen or highlighter, start just outside an edge: the line comes out perfectly straight against it and its length shows, and the protractor's curve draws arcs. Hold the tool with one finger while the pen draws. Open the compass by dragging its pencil leg, then turn its handle to draw arcs and circles. What you draw is ordinary ink; the tools are not saved. Boards from 0.4.x open unchanged, and 0.4.x opens boards saved by 0.5.0. Android updates install over 0.4.0 and newer and keep your boards.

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
