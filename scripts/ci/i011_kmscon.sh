#!/bin/sh
set -eu
cd /tmp
cp /etc/apk/repositories /evidence/repositories
# Resolved on Alpine 3.24 x86_64 in CI 48995707771.
# sqlite-libs revision refreshed after repository drift in CI 52915290764.
apk add --no-cache \
    binutils=2.45.1-r1 \
    brotli-libs=1.2.1-r0 \
    build-base=0.5-r4 \
    c-ares=1.34.9-r0 \
    curl=8.23.0-r0 \
    elogind-dev=255.24-r0 \
    eudev-dev=3.2.14-r6 \
    eudev-libs=3.2.14-r6 \
    file=5.47-r2 \
    fortify-headers=3.0.1-r2 \
    g++=15.2.0-r5 \
    gcc=15.2.0-r5 \
    gdbm=1.26-r0 \
    gmp=6.3.0-r4 \
    hwdata-pci=0.408-r0 \
    isl26=0.26-r2 \
    jansson=2.15.0-r0 \
    libatomic=15.2.0-r5 \
    libbsd=0.12.2-r0 \
    libbz2=1.0.8-r6 \
    libcap2=2.78-r0 \
    libcurl=8.23.0-r0 \
    libdrm-dev=2.4.134-r0 \
    libdrm=2.4.134-r0 \
    libelogind=255.24-r0 \
    libexpat=2.11.0-r0 \
    libffi=3.8.3-r0 \
    libgcc-static=15.2.0-r5 \
    libgcc=15.2.0-r5 \
    libgomp=15.2.0-r5 \
    libidn2=2.3.8-r0 \
    libmagic=5.47-r2 \
    libmd=1.2.0-r0 \
    libncursesw=6.6_p20260516-r0 \
    libpanelw=6.6_p20260516-r0 \
    libpciaccess-dev=0.19-r0 \
    libpciaccess=0.19-r0 \
    libpsl=0.21.5-r3 \
    libseat-dev=0.9.3-r0 \
    libseat=0.9.3-r0 \
    libstdc++-dev=15.2.0-r5 \
    libstdc++=15.2.0-r5 \
    libunistring=1.4.2-r0 \
    libxau-dev=1.0.12-r0 \
    libxau=1.0.12-r0 \
    libxcb-dev=1.17.0-r2 \
    libxcb=1.17.0-r2 \
    libxdmcp-dev=1.1.5-r1 \
    libxdmcp=1.1.5-r1 \
    libxkbcommon-dev=1.13.1-r0 \
    libxkbcommon-x11=1.13.1-r0 \
    libxkbcommon=1.13.1-r0 \
    libxml2-dev=2.13.9-r5 \
    libxml2-utils=2.13.9-r5 \
    libxml2=2.13.9-r5 \
    linux-headers=7.0.0-r1 \
    make=4.4.1-r4 \
    meson-pyc=1.11.1-r0 \
    meson=1.11.1-r0 \
    mpc1=1.3.1-r1 \
    mpdecimal=4.0.1-r0 \
    mpfr4=4.2.2-r0 \
    musl=1.2.6-r5 \
    musl-dev=1.2.6-r5 \
    ncurses-terminfo-base=6.6_p20260516-r0 \
    ncurses=6.6_p20260516-r0 \
    nghttp2-libs=1.70.0-r0 \
    patch=2.8.1-r0 \
    pkgconf=2.5.1-r0 \
    pyc=3.14.11-r0 \
    python3-ndbm=3.14.11-r0 \
    python3-pyc=3.14.11-r0 \
    python3-pycache-pyc0=3.14.11-r0 \
    python3=3.14.11-r0 \
    readline=8.3.3-r1 \
    samurai=1.2-r8 \
    sqlite-libs=3.54.1-r2 \
    xcb-proto-pyc=1.17.0-r1 \
    xcb-proto=1.17.0-r1 \
    xkeyboard-config=2.47-r0 \
    xorgproto=2025.1-r0 \
    xz-dev=5.8.5-r0 \
    xz-libs=5.8.5-r0 \
    xz=5.8.5-r0 \
    zlib-dev=1.4-r0 \
    zlib=1.4-r0 \
    zstd-libs=1.6.0-r1
apk info -v | sort > /evidence/packages
cp /lib/apk/db/installed /evidence/apk-installed
curl -fsSL --retry 3 https://github.com/kmscon/libtsm/archive/refs/tags/v4.5.0.tar.gz -o libtsm.tar.gz
echo '7138e1a25b2e062937dd8221e1adef4433ce597bb3f1c8b616a606c7e46b505e99c2b04ba403d80730f181c5c0fc2b275a5fecb6a46c096d079a783c17fc9523  libtsm.tar.gz' | sha512sum -c -
sha512sum libtsm.tar.gz > /evidence/libtsm.sha512
tar xzf libtsm.tar.gz
cp libtsm-4.5.0/COPYING /evidence/libtsm-COPYING
meson setup tsm-build libtsm-4.5.0 --prefix=/usr --libdir=lib --wrap-mode=nofallback -Dtests=false
meson compile -C tsm-build
meson install -C tsm-build
meson install -C tsm-build --destdir /tmp/stage
curl -fsSL --retry 3 https://github.com/kmscon/kmscon/archive/refs/tags/v10.0.0.tar.gz -o kmscon.tar.gz
sha512sum kmscon.tar.gz > /evidence/source.sha512
echo 'da3b7f2d8aaa624561369939928dbc479da4abd9600f623d3eb49a4674674b84f200c72618fa57996bb739b5b0600eabd9ff27b46c3808e0c52bc80416e096b5  kmscon.tar.gz' | sha512sum -c -
tar xzf kmscon.tar.gz
cd kmscon-10.0.0
# I011 diagnostic build only. libseat can queue enable during open or
# device enumeration. Dispatch once after the VT callbacks are installed,
# before epoll blocks. Leave activation exclusively to the seat listener.
src=src/uterm_vt_libseat.c
awk '
/^static void vt_libseat_destroy\(/ {
    print "static void dispatch_initial_seat(struct ev_eloop *loop, void *unused, void *data)"
    print "{"
    print "    struct uterm_vt_libseat *vt = data;"
    print "    (void)unused;"
    print "    ev_eloop_unregister_pre_cb(loop, dispatch_initial_seat, vt);"
    print "    if (libseat_dispatch(vt->libseat, 0) < 0)"
    print "        log_warning(\"initial libseat dispatch failed: %m\");"
    print "}"
    destroy++
}
/^[[:space:]]*close_tty\(vt\);/ && !registered {
    print "    ev_eloop_unregister_pre_cb(vt->base.eloop, dispatch_initial_seat, vt);"
    cleanup++
}
/^[[:space:]]*ret = input_register_key_cb\(/ {
    print "    ret = ev_eloop_register_pre_cb(vt->base.eloop, dispatch_initial_seat, vt);"
    print "    if (ret) goto err_libseat_fd;"
    registered++
}
/^err_libseat_fd:/ {
    print
    print "    ev_eloop_unregister_pre_cb(vt->base.eloop, dispatch_initial_seat, vt);"
    rollback++
    next
}
{ print }
END { if (destroy != 1 || registered != 1 || cleanup != 1 || rollback != 1) exit 1 }
' "$src" > "$src.new"
mv "$src.new" "$src"
cp "$src" /evidence/uterm_vt_libseat.c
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
find . -type f > /tmp/staged-files
: > /evidence/executables
while IFS= read -r binary; do
    if readelf -h "$binary" >/dev/null 2>&1; then
        echo "$binary" >> /evidence/executables
        printf '\n[%s]\n' "$binary" >> /evidence/dynamic
        readelf -d "$binary" >> /evidence/dynamic
    fi
done < /tmp/staged-files
for required in ./usr/libexec/kmscon/kmscon ./usr/lib/libtsm.so.4.5.0 ./usr/lib/kmscon/mod-unifont.so; do
    grep -Fxq "$required" /evidence/executables
    echo "Verified ELF: $required"
done
test -s /evidence/dynamic
find usr/share/terminfo -type f > /evidence/terminfo
test -s /evidence/terminfo

# Only hand off the ELF, its private libraries and terminfo to the clean image.
tar cf /transfer/runtime.tar usr/libexec/kmscon/kmscon usr/lib/libtsm.so.4 \
    usr/lib/libtsm.so.4.5.0 usr/lib/kmscon/mod-unifont.so usr/share/terminfo/k/kmscon
cd /tmp/kmscon-10.0.0
cp COPYING /evidence/kmscon-COPYING
font=src/font/font_unifont_data.hex
sha256sum "$font" > /evidence/unifont.sha256
for codepoint in 4E2D 56FD; do
    grep -Ei "^$codepoint:[0-9a-f]{64}$" "$font" >> /evidence/cjk-glyphs
done
