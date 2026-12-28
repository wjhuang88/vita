#!/bin/sh
# Disposable QEMU fixture only; never installed into the Vita image.
set -eu
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
uname -a
if test -d /sys/firmware/efi; then
    echo VITA_I011_BOOT_UEFI
else
    echo VITA_I011_BOOT_BIOS
fi
cat /proc/cmdline
# Fail closed on startup faults. Only the fixed nobody menu reads tty2.
recover() {
    set +x
    echo "I011_FAILURE=$1"
    if test -n "${kms_pid:-}"; then
        # Stop the graphical owner and any respawned session before switching VT.
        killall -KILL kmscon 2>/dev/null || :
        killall -KILL i011-ime 2>/dev/null || :
        sleep 1
        if pidof kmscon || pidof i011-ime; then
            poweroff -f
            exit 1
        fi
        echo I011_GRAPHICS_STOPPED
    fi
    mkdir -p /tmp
    chmod 1777 /tmp
    cat > /i011-recover <<'MENU'
#!/bin/sh
set -eu
test "$(id -u)" = 65534
test "$(tty)" = /dev/tty2
stty sane -echo
printf '\033[2J\033[HVITA ASCII RECOVERY\ns status   q shutdown\n'
echo ready > /tmp/menu-ready
while read -r action; do
    case "$action" in
        s) echo "Offline. No agent. Local UID 65534."
           echo status > /tmp/menu-status ;;
        q) echo quit > /tmp/menu-quit
           exit 0 ;;
        *) echo "S or Q (lowercase)" ;;
    esac
done
MENU
    chmod 755 /i011-recover
    openvt -c 2 -s -w -- /bin/su -s /bin/sh -c /i011-recover nobody &
    menu=$!
    for phase in ready status quit; do
        n=0
        while ! test -s "/tmp/menu-$phase"; do
            n=$((n+1))
            if test "$n" -ge 15; then
                echo I011_MENU_TIMEOUT
                poweroff -f
                exit 1
            fi
            sleep 1
        done
        test "$phase" = quit || grep -Fxq tty2 /sys/class/tty/tty0/active
        echo "I011_MENU=$phase"
    done
    wait "$menu"
    poweroff -f
    exit 0
}
# Fault injection changes only the disposable initramfs.
for option in $(cat /proc/cmdline); do
    case "$option" in
        vita_fault=font) rm /usr/lib/kmscon/mod-unifont.so ;;
        vita_fault=kmscon) chmod -x /usr/libexec/kmscon/kmscon ;;
        vita_fault=ime) chmod -x /i011-ime ;;
        vita_fault=seatd) chmod -x "$(command -v seatd)" ;;
    esac
done
modprobe virtio_gpu || recover gpu
i=0
while ! test -c /dev/dri/card0; do
    i=$((i+1))
    test "$i" -lt 20 || recover gpu
    sleep 1
done
ls -l /dev/dri
test -d /sys/class/drm/card0/device
echo VITA_I011_GUEST_DRM_OK
test -s /usr/lib/kmscon/mod-unifont.so || recover font
/usr/libexec/kmscon/kmscon --help >/dev/null 2>&1 || recover kmscon
/bin/su -s /bin/sh -c "test -x /i011-ime" nobody || recover ime
echo VITA_I011_GUEST_RUNTIME_OK
if ! grep -qw vita_kmscon=1 /proc/cmdline; then
    poweroff -f
    exit 0
fi
set -x
mkdir -p /dev/pts /run /tmp
mount -t devpts devpts /dev/pts -o mode=620,ptmxmode=0666
chmod 1777 /tmp
modprobe evdev
chvt 1
cat /sys/class/tty/tty0/active
udevd --daemon
udevadm trigger --action=add
udevadm settle --timeout=15
udevadm info --query=all --name=/dev/dri/card0
ls -l /dev/input /dev/pts
cat /sys/class/tty/tty0/active
backend=seatd
if grep -qw vita_backend=native /proc/cmdline; then
    backend=native
fi
printf 'VITA_I011_BACKEND=%s\n' "$backend"
if test "$backend" = seatd; then
seatd -l debug &
seat_pid=$!
trap 'kill "$seat_pid" 2>/dev/null || :' EXIT
i=0
while ! test -S /run/seatd.sock; do
    kill -0 "$seat_pid" || recover seatd
    i=$((i+1))
    test "$i" -lt 10 || recover seatd
    sleep 1
done
export LIBSEAT_BACKEND=seatd SEATD_SOCK=/run/seatd.sock
seat_option=--libseat
else
    seat_option=--no-libseat
fi
export XKB_DEFAULT_LAYOUT=us LANG=C.UTF-8
# Only the diagnostic display process has root device access.
# The fixed noninteractive terminal payload drops to nobody.
openvt -c 1 -s -w -- /bin/sh -c 'exec strace -f -tt -s 100 -o /tmp/i011-strace "$@" 2>/dev/ttyS0' kmscon /usr/libexec/kmscon/kmscon --debug "$seat_option" --vt 1 --drm --no-hwaccel --font-engine unifont --font-size 16 --xkb-layout us --no-issue --login -- /bin/sh /i011-launch-session &
kms_pid=$!
i=0
while ! test -s /tmp/i011-session-ready; do
    i=$((i+1))
    if ! kill -0 "$kms_pid" || test "$i" -ge 30; then
        echo VITA_I011_SESSION_FAILED
        cat /sys/class/tty/tty0/active
        ps
        if test -f /tmp/i011-strace; then
            echo VITA_I011_TRACE_BEGIN
            tail -n 180 /tmp/i011-strace
            echo VITA_I011_TRACE_END
        fi
        recover session
    fi
    sleep 1
done
cat /tmp/i011-session-ready
grep -Fxq 'uid=65534' /tmp/i011-session-ready
echo VITA_I011_KMSCON_SESSION_READY
# Inspect the running editor, not its launcher. Only read selected fields.
set +x
n=0
until ime=$(pidof i011-ime); do
    n=$((n+1))
    test "$n" -lt 30
    sleep 1
done
sleep 2
awk '{print "I011_TTY pid=" $1, "pgid=" $5, "sid=" $6, "tty_nr=" $7, "foreground=" $8
      if ($5 <= 0 || $6 <= 0 || $7 == 0 || $5 != $8) exit 1}' "/proc/$ime/stat"
awk '/^Uid:/ {print; if ($2 == 65534 && $3 == 65534 && $4 == 65534 && $5 == 65534) ok=1}
     END {exit !ok}' "/proc/$ime/status"
tr '\000' '\n' < "/proc/$ime/environ" | grep -E '^(TERM|LANG)='
for p in "$ime" $(pidof kmscon); do
    grep -E '^(Name|VmRSS|VmHWM):' "/proc/$p/status"
done
grep -E '^(MemTotal|MemAvailable):' /proc/meminfo
wc -c /i011-ime /usr/libexec/kmscon/kmscon /usr/lib/kmscon/mod-unifont.so
# Only one PTY exists in this disposable fixture. Verify its device number.
test "$(awk '{print $7}' "/proc/$ime/stat")" = 34816
original=$(stty size < /dev/pts/0)
echo "I011_ORIGINAL=$original"
set -- $original
test "$1" -gt 24
test "$2" -gt 80
stty rows 24 cols 80 < /dev/pts/0
test "$(stty size < /dev/pts/0)" = "24 80"
echo I011_RESIZED
sleep 4
stty rows "$1" cols "$2" < /dev/pts/0
test "$(stty size < /dev/pts/0)" = "$original"
sleep 1
grep -E "^$ime +.*--- SIGWINCH " /tmp/i011-strace | tail -n 2
kill -0 "$ime"
echo I011_RESTORED
display=$(pidof kmscon)
if grep -qw vita_fault=kmscon-exit /proc/cmdline; then
    kill -KILL "$display"
    echo I011_KILLED=kmscon
elif grep -qw vita_fault=ime-exit /proc/cmdline; then
    kill -KILL "$ime"
    echo I011_KILLED=ime
fi
# Watch the original PIDs so automatic login respawn cannot hide a crash.
n=0
while test "$n" -lt 60; do
    sleep 1
    kill -0 "$display" 2>/dev/null || recover kmscon-exit
    kill -0 "$ime" 2>/dev/null || recover ime-exit
    n=$((n+1))
done
kill "$kms_pid" 2>/dev/null || :
poweroff -f
