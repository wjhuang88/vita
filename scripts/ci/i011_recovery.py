"""Boot disposable fault fixtures and interact only through QEMU's keyboard."""
import json
import socket
import subprocess
import tempfile
import time
from pathlib import Path


def exercise(fault, tmp):
    out = Path("evidence", "recovery-" + fault).resolve()
    out.mkdir()
    serial = out / "serial.log"
    endpoint = str(Path(tmp) / "qmp")
    cmdline = ("console=tty0 console=ttyS0 rdinit=/init panic=1 vita_kmscon=1 "
               "vita_backend=seatd vita_fault=" + fault)
    if fault == "gpu":
        cmdline += " module_blacklist=virtio_gpu"
    display = ["-vga", "std"] if fault == "gpu" else ["-vga", "none", "-device", "virtio-vga"]
    args = ["qemu-system-x86_64", "-machine", "q35", "-accel", "tcg",
            "-m", "1024", "-display", "none", *display, "-nic", "none", "-no-reboot",
            "-serial", "file:" + str(serial), "-kernel", "transfer/kernel",
            "-initrd", "transfer/root.cpio.gz", "-append", cmdline,
            "-qmp", "unix:" + endpoint + ",server=on,wait=off"]
    (out / "command.json").write_text(json.dumps(args))
    start = time.monotonic()
    proc = subprocess.Popen(args)

    def wait_for(marker):
        while time.monotonic() - start < 75:
            if serial.exists():
                lines = serial.read_text(errors="replace").splitlines()
                if marker in lines:
                    return lines
            if proc.poll() is not None:
                break
            time.sleep(.15)
        raise RuntimeError(f"{fault}: missing {marker}")

    try:
        lines = wait_for("I011_MENU=ready")
        if fault.endswith("-exit"):
            required = ["VITA_I011_KMSCON_SESSION_READY", "I011_RESTORED",
                        "I011_KILLED=" + fault.split("-")[0], "I011_FAILURE=" + fault,
                        "I011_GRAPHICS_STOPPED", "I011_MENU=ready"]
            positions = [lines.index(item) for item in required]
            if positions != sorted(positions):
                raise RuntimeError("unexpected crash recovery order")
        elif "I011_FAILURE=" + fault not in lines or "VITA_I011_KMSCON_SESSION_READY" in lines:
            raise RuntimeError(f"{fault}: unexpected fallback reason")
        print(f"{fault}: tty2 ready after {time.monotonic()-start:.2f}s", flush=True)
        with socket.socket(socket.AF_UNIX) as sock:
            sock.settimeout(5)
            sock.connect(endpoint)
            with sock.makefile("rwb") as stream:
                if "QMP" not in json.loads(stream.readline()):
                    raise RuntimeError("missing QMP greeting")

                def request(name, **kwargs):
                    command = dict(execute=name, arguments=kwargs, id=name)
                    stream.write(json.dumps(command).encode() + b"\n")
                    stream.flush()
                    while True:
                        reply = json.loads(stream.readline())
                        if reply.get("id") == name:
                            if "return" not in reply:
                                raise RuntimeError(reply)
                            return

                request("qmp_capabilities")
                for stage, key in [("ready", "s"), ("status", "q")]:
                    wait_for("I011_MENU=" + stage)
                    frame = out / (stage + ".ppm")
                    request("screendump", filename=str(frame))
                    magic, size, depth, pixels = frame.read_bytes().split(b"\n", 3)
                    width, height = map(int, size.split())
                    if magic != b"P6" or depth != b"255" or len(pixels) != width*height*3:
                        raise RuntimeError("invalid recovery screenshot")
                    # VGA text and fbcon use different fonts. The two menu
                    # lines must stay visible and status must add a third.
                    def ink(y):
                        return sum(pixels[y*width*3+48:(y+1)*width*3]) > 0
                    bands = sum(ink(y) and (y == 0 or not ink(y-1)) for y in range(height))
                    if bands != (2 if stage == "ready" else 3):
                        raise RuntimeError(f"{fault} {stage}: unexpected text bands {bands}")
                    for code in [key, "ret"]:
                        request("send-key", keys=[dict(type="qcode", data=code)])
                        time.sleep(.18)
                wait_for("I011_MENU=quit")
        if proc.wait(timeout=10):
            raise RuntimeError("unclean exit")
    except Exception:
        if serial.exists():
            print(serial.read_text(errors="replace")[-1800:])
        raise
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()


if __name__ == "__main__":
    for case in ("gpu", "font", "kmscon", "ime", "seatd", "ime-exit", "kmscon-exit"):
        with tempfile.TemporaryDirectory() as directory:
            exercise(case, directory)
