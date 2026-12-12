#!/bin/sh
set -eu
# Runtime closure from #47 artifact 16626450103. No compiler or desktop packages.
apk add --no-cache \
    eudev-libs=3.2.14-r6 \
    hwdata-pci=0.408-r0 \
    libcap2=2.78-r0 \
    libdrm=2.4.134-r0 \
    libelogind=255.24-r0 \
    libpciaccess=0.19-r0 \
    libseat=0.9.3-r0 \
    libxkbcommon=1.13.1-r0 \
    libxml2=2.13.9-r5 \
    musl=1.2.6-r3 \
    xkeyboard-config=2.47-r0 \
    xz-libs=5.8.5-r0 \
    zlib=1.4-r0
cp /lib/apk/db/installed /evidence/runtime-apk-installed
cd /
tar xf /transfer/runtime.tar
test -s usr/share/terminfo/k/kmscon
test -s usr/share/X11/xkb/symbols/us
export XKB_DEFAULT_LAYOUT=us
elf=/usr/libexec/kmscon/kmscon
module=/usr/lib/kmscon/mod-unifont.so
test -s "$module"
# Resolve module relocations in the executable's namespace without opening a seat.
LD_PRELOAD="$module" /lib/ld-musl-x86_64.so.1 --list "$elf" > /evidence/runtime-loader
grep -F "$module" /evidence/runtime-loader
LD_BIND_NOW=1 LD_PRELOAD="$module" "$elf" --help > /evidence/runtime-help 2>&1
grep -qi kmscon /evidence/runtime-help
echo "Kmscon and Unifont loaded in clean Alpine runtime"
