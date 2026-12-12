#!/bin/sh
set -eu
cd /tmp
cp /etc/apk/repositories /evidence/repositories
apk add --no-cache build-base ncurses meson ninja pkgconf curl eudev-dev libdrm-dev libseat-dev libxkbcommon-dev zlib-dev
apk info -v | sort > /evidence/packages
cp /lib/apk/db/installed /evidence/apk-installed
curl -fsSL --retry 3 https://github.com/kmscon/libtsm/archive/refs/tags/v4.5.0.tar.gz -o libtsm.tar.gz
echo '7138e1a25b2e062937dd8221e1adef4433ce597bb3f1c8b616a606c7e46b505e99c2b04ba403d80730f181c5c0fc2b275a5fecb6a46c096d079a783c17fc9523  libtsm.tar.gz' | sha512sum -c -
sha512sum libtsm.tar.gz > /evidence/libtsm.sha512
tar xzf libtsm.tar.gz
meson setup tsm-build libtsm-4.5.0 --prefix=/usr --libdir=lib --wrap-mode=nofallback -Dtests=false
meson compile -C tsm-build
meson install -C tsm-build
meson install -C tsm-build --destdir /tmp/stage
curl -fsSL --retry 3 https://github.com/kmscon/kmscon/archive/refs/tags/v10.0.0.tar.gz -o kmscon.tar.gz
sha512sum kmscon.tar.gz > /evidence/source.sha512
echo 'da3b7f2d8aaa624561369939928dbc479da4abd9600f623d3eb49a4674674b84f200c72618fa57996bb739b5b0600eabd9ff27b46c3808e0c52bc80416e096b5  kmscon.tar.gz' | sha512sum -c -
tar xzf kmscon.tar.gz
cd kmscon-10.0.0
find . -iname '*license*' -o -iname '*copying*' -o -iname '*unifont*' > /evidence/source-inventory
meson setup build --prefix=/usr --buildtype=release --wrap-mode=nofallback \
    -Dtests=false -Ddocs=disabled -Dvideo_drm2d=enabled -Dvideo_drm3d=disabled \
    -Drenderer_gltex=disabled -Dfont_unifont=enabled -Dfont_pango=disabled \
    -Dfont_freetype=disabled -Dlibseat=enabled -Dsession_terminal=enabled
meson compile -C build
meson install -C build --destdir /tmp/stage
cd /tmp/stage
test -x usr/bin/kmscon
find . -type f -exec sha256sum {} + > /evidence/binaries.sha256
du -ak . > /evidence/size-kib
cp usr/bin/kmscon /evidence/launcher.txt
find usr/libexec/kmscon -type f > /evidence/executables
while IFS= read -r binary; do
    if readelf -h "$binary" >/dev/null 2>&1; then
        readelf -d "$binary" >> /evidence/dynamic
    fi
done < /evidence/executables
test -s /evidence/dynamic
find usr/share/terminfo -type f > /evidence/terminfo
test -s /evidence/terminfo
