#!/bin/sh
set -eu
cd /tmp
cp /etc/apk/repositories /evidence/repositories
apk add --no-cache build-base meson ninja pkgconf curl eudev-dev libdrm-dev libseat-dev libtsm-dev libxkbcommon-dev zlib-dev
apk info -v | sort > /evidence/packages
cp /lib/apk/db/installed /evidence/apk-installed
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
readelf -d usr/bin/kmscon > /evidence/dynamic
