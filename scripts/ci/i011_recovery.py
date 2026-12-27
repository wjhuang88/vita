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
    args = ["qemu-system-x86_64", "-machine", "q35", "-accel", "tcg",
            "-m", "1024", "-display", "none", "-vga", "std",
            "-device", "virtio-gpu-pci", "-nic", "none", "-no-reboot",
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
        if "I011_FAILURE=" + fault not in lines or "VITA_I011_KMSCON_SESSION_READY" in lines:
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
                    if not frame.read_bytes().startswith(b"P6\n"):
                        raise RuntimeError("invalid recovery screenshot")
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
    for case in ("gpu", "font", "kmscon", "ime", "seatd"):
        with tempfile.TemporaryDirectory() as directory:
            exercise(case, directory)
