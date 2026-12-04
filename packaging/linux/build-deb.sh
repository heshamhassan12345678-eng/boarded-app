#!/usr/bin/env bash
# Build a .deb from a Flutter Linux bundle.
#   packaging/linux/build-deb.sh <bundle dir> <version> <amd64|arm64> <output.deb>
# Installs to /opt/boarded-app, puts `boarded-app` on PATH and adds a menu entry.
set -euo pipefail
bundle=$1 version=$2 arch=$3 out=$4
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
pkg=$(mktemp -d)
trap 'rm -rf "$pkg"' EXIT

mkdir -p "$pkg/DEBIAN" "$pkg/opt/boarded-app" "$pkg/usr/bin" "$pkg/usr/share/applications"
cp -R "$bundle"/. "$pkg/opt/boarded-app/"
ln -s /opt/boarded-app/boarded "$pkg/usr/bin/boarded-app"
cp "$here/com.boardedapp.boarded.desktop" "$pkg/usr/share/applications/"
for size in 64 128 256 512; do
  dir="$pkg/usr/share/icons/hicolor/${size}x${size}/apps"
  mkdir -p "$dir"
  cp "$root/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png" "$dir/com.boardedapp.boarded.png"
done

installed_kb=$(du -sk "$pkg" | cut -f1)
cat > "$pkg/DEBIAN/control" <<CONTROL
Package: boarded-app
Version: $version
Architecture: $arch
Maintainer: Boarded App <heshamhassan12345678-eng@users.noreply.github.com>
Installed-Size: $installed_kb
Depends: libgtk-3-0t64 | libgtk-3-0, libstdc++6, libc6
Section: education
Priority: optional
Homepage: https://github.com/heshamhassan12345678-eng/boarded-app
Description: Light school whiteboard with a PDF viewer
 Boarded App is an easy whiteboard for teaching: pens, highlighter,
 erasers, shapes and a PDF mode to write on documents.
CONTROL

# chmod 755 keeps a setgid bit inherited from the temp folder; dpkg-deb rejects that.
find "$pkg" -type d -exec chmod u=rwx,go=rx,g-s {} +
# Readable by everyone whatever the build machine's umask; only the app itself is executable.
find "$pkg" -type f -exec chmod u=rw,go=r {} +
chmod 755 "$pkg/opt/boarded-app/boarded"
dpkg-deb --root-owner-group --build "$pkg" "$out" >/dev/null
echo "built $out"
