#!/bin/sh
# Disposable QEMU fixture only; never installed into the Vita image.
set -eu
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /run/private /sys/fs/cgroup
chmod 700 /run/private
chmod 600 /dev/ttyS0
mount -t cgroup2 none /sys/fs/cgroup
cg=/sys/fs/cgroup/i011
mkdir "$cg"
# Reap only after termination. Escalate for wrappers ignoring TERM.
drain() {
    for sig in TERM KILL; do
        if test "$sig" = KILL; then
            echo I011_ESCALATE
            echo 1 > "$cg/cgroup.kill"
        else
            while read -r pid; do kill -TERM "$pid" 2>/dev/null || :; done < "$cg/cgroup.procs"
        fi
        n=0
        until grep -qx "populated 0" "$cg/cgroup.events"; do
            n=$((n+1))
            test "$n" -lt 3 || break
            sleep 1
        done
        grep -qx "populated 0" "$cg/cgroup.events" && return 0
    done
    return 1
}
check_reaped() {
    test ! -e "/proc/$1"
    grep -qx "populated 0" "$cg/cgroup.events"
    # BusyBox ash runs as PID 1. Fail closed on unreaped adopted tasks.
    for stat in /proc/[0-9]*/stat; do
        if grep -Eq '^[0-9]+ \(.*\) Z 1 ' "$stat" 2>/dev/null; then
            echo I011_UNREAPED
            return 1
        fi
    done
}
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
        drain
        wait "$kms_pid" || :
        check_reaped "$kms_pid"
        echo I011_GRAPHICS_STOPPED
    fi
    mkdir -p /tmp
    chmod 1777 /tmp
    # Old paths are deliberately poisoned to exercise stale-marker rejection.
    /bin/su -s /bin/sh -c "echo stale > /tmp/menu-quit" nobody
    mkdir -m 700 /run/recovery
    chown 65534 /run/recovery
    cat > /i011-recover <<'MENU'
#!/bin/sh
set -eu
test "$(id -u)" = 65534
test "$(tty)" = /dev/tty2
stty sane -echo
printf '\033[2J\033[HVITA ASCII RECOVERY\ns status   q shutdown\n'
echo ready > /run/recovery/ready
while read -r action; do
    case "$action" in
        s) echo "Offline. No agent. Local UID 65534."
           echo status > /run/recovery/status ;;
        q) test -f /run/recovery/status || continue
           if grep -qw vita_reset=1 /proc/cmdline; then
               trap '' TERM HUP
               echo quit > /run/recovery/quit
               exec sleep 90
           fi
           echo quit > /run/recovery/quit
           exit 0 ;;
        *) echo "S or Q (lowercase)" ;;
    esac
done
MENU
    chmod 755 /i011-recover
    /bin/sh -ec 'echo 0 > /sys/fs/cgroup/i011/cgroup.procs; exec openvt -c 2 -s -w -- /bin/su -s /bin/sh -c /i011-recover nobody' &
    menu=$!
    for phase in ready status quit; do
        n=0
        while ! test -s "/run/recovery/$phase"; do
            n=$((n+1))
            if test "$n" -ge 15; then
                echo I011_MENU_TIMEOUT
                poweroff -f
                exit 1
            fi
            sleep 1
        done
        test -f "/run/recovery/$phase"
        test ! -L "/run/recovery/$phase"
        printf '%s\n' "$phase" | cmp - "/run/recovery/$phase"
        test "$phase" = quit || grep -Fxq tty2 /sys/class/tty/tty0/active
        echo "I011_MENU=$phase"
    done
    sleep 1
    drain
    wait "$menu" || :
    check_reaped "$menu"
    echo I011_MENU_REAPED
    if grep -qw vita_reset=1 /proc/cmdline; then reboot -f; fi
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
/bin/sh -ec 'echo 0 > /sys/fs/cgroup/i011/cgroup.procs; exec openvt -c 1 -s -w -- /bin/sh -c "$@"' wrapper 'exec strace -ff -xx -e trace=read -s 100 -o /run/private/trace "$@" 2>/run/private/display.log' kmscon /usr/libexec/kmscon/kmscon --debug "$seat_option" --vt 1 --drm --no-hwaccel --font-engine unifont --font-size 16 --xkb-layout us --no-issue --login -- /bin/sh /i011-launch-session &
kms_pid=$!
i=0
session_pid() {
    while read -r pid; do
        if awk '/^Uid:/ {exit !($2==65534 && $3==65534 && $4==65534 && $5==65534)}' "/proc/$pid/status" 2>/dev/null &&
            test "$(readlink "/proc/$pid/fd/0")" = /dev/pts/0 &&
            test "$(readlink "/proc/$pid/fd/2")" = /dev/pts/0 &&
            tr '\000' '\n' < "/proc/$pid/cmdline" | grep -Exq '/i011-(session|ime)'; then
            return 0
        fi
    done < "$cg/cgroup.procs"
    return 1
}
while ! session_pid; do
    i=$((i+1))
    if ! kill -0 "$kms_pid" || test "$i" -ge 30; then
        echo VITA_I011_SESSION_FAILED
        cat /sys/class/tty/tty0/active
        ps
        recover session
    fi
    sleep 1
done
echo uid=65534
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
grep -h '^--- SIGWINCH ' /run/private/trace.* | tail -n 2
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
    if test ! -e /run/private/paste-ok; then
        for thread in /proc/"$ime"/task/*; do
            trace=/run/private/trace.$(basename "$thread")
            test -f "$trace" || continue
            if awk -F'"' '/^read\(0, "/ {printf "%s", $2}' "$trace" |
                grep -Fq '\x1b\x5b\x32\x30\x30\x7e\x7a\x68\x6f\x6e\x67\x67\x75\x6f\x0d\x04\x1b\x5b\x32\x30\x31\x7e'; then
                touch /run/private/paste-ok
                echo I011_PASTE_RECEIVED
            fi
        done
    fi
    kill -0 "$display" 2>/dev/null || recover kmscon-exit
    kill -0 "$ime" 2>/dev/null || recover ime-exit
    n=$((n+1))
done
drain
wait "$kms_pid" || :
poweroff -f
