#!/bin/sh
# Disposable QEMU fixture only; never installed into the Vita image.
set -eu
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
uname -a
modprobe virtio_gpu
i=0
while ! test -c /dev/dri/card0; do
    i=$((i+1))
    test "$i" -lt 20
    sleep 1
done
ls -l /dev/dri
test -d /sys/class/drm/card0/device
echo VITA_I011_GUEST_DRM_OK
test -s /usr/lib/kmscon/mod-unifont.so
/usr/libexec/kmscon/kmscon --help >/dev/null 2>&1
echo VITA_I011_GUEST_RUNTIME_OK
if ! grep -qw vita_kmscon=1 /proc/cmdline; then
    poweroff -f
    exit 0
fi
set -x
mkdir -p /dev/pts /run /tmp
mount -t devpts devpts /dev/pts -o mode=620,ptmxmode=0666
chmod 1777 /tmp
udevd --daemon
udevadm trigger --action=add
udevadm settle --timeout=15
seatd &
seat_pid=$!
trap 'kill "$seat_pid" 2>/dev/null || :' EXIT
i=0
while ! test -S /run/seatd.sock; do
    kill -0 "$seat_pid"
    i=$((i+1))
    test "$i" -lt 10
    sleep 1
done
export LIBSEAT_BACKEND=seatd SEATD_SOCK=/run/seatd.sock
export XKB_DEFAULT_LAYOUT=us LANG=C.UTF-8
# Only the diagnostic display process has root device access.
# The fixed noninteractive terminal payload drops to nobody.
openvt -c 1 -s -- /bin/sh -c 'exec "$@" 2>/dev/ttyS0' kmscon /usr/libexec/kmscon/kmscon --debug --vt 1 --drm --no-hwaccel --font-engine unifont --font-size 16 --xkb-layout us --no-issue --login -- /bin/su nobody -s /bin/sh -c /i011-session &
kms_pid=$!
i=0
while ! test -s /tmp/i011-session-ready; do
    i=$((i+1))
    test "$i" -lt 30
    sleep 1
done
cat /tmp/i011-session-ready
grep -Fxq 'uid=65534' /tmp/i011-session-ready
echo VITA_I011_KMSCON_SESSION_READY
# Host captures the graphical screen before terminating the disposable VM.
sleep 45
kill "$kms_pid" 2>/dev/null || :
poweroff -f
