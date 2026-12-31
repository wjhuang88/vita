"""Boot disposable fault fixtures and interact only through QEMU's keyboard."""
import hashlib
import json
import socket
import subprocess
import tempfile
import time
from pathlib import Path


def exercise(fault, tmp, reset=False):
    out = Path("evidence", "recovery-" + fault + ("-reset" if reset else "")).resolve()
    out.mkdir()
    serial = out / "serial.log"
    endpoint = str(Path(tmp) / "qmp")
    cmdline = ("console=tty0 console=ttyS0 rdinit=/init panic=1 vita_kmscon=1 "
               "vita_backend=seatd vita_fault=" + fault)
    if reset:
        cmdline += " vita_reset=1"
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
                    # Reviewed 42-column crops from artifact 18255378609.
                    hashes = {
                        720: ("f32d57eb6d91efe1300b5f2c5d6d7a482dea9328ab39faa1de03fa819ccce5b1",
                              "02e196ef6fba847d4030d2d46389402b28e5fdafa40a1452aa364a22ae36be23"),
                        1280: ("06adf743567fc7d3b06c32b4511bd58444e4f948c87f204a6a9ffd484e157d37",
                               "6a0df5149d29371dcd40f6300e599ca389ec1ac6f48fd6602060878f4b3708c7"),
                    }
                    rows = 32 if stage == "ready" else 48
                    crop = b"".join(pixels[y*width*3:(y*width+336)*3] for y in range(rows))
                    if hashlib.sha256(crop).hexdigest() != hashes[width][stage == "status"]:
                        raise RuntimeError(f"{fault}: unexpected {stage} text")
                    for code in [key, "ret"]:
                        request("send-key", keys=[dict(type="qcode", data=code)])
                        time.sleep(.18)
                wait_for("I011_MENU=quit")
                records = wait_for("I011_MENU_REAPED")
                if reset and "I011_ESCALATE" not in records:
                    raise RuntimeError("stuck menu did not exercise KILL escalation")
                for phase in ("ready", "status", "quit"):
                    if records.count("I011_MENU=" + phase) != 1:
                        raise RuntimeError("duplicate menu phase")
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline:
                    event = json.loads(stream.readline())
                    if event.get("event") in ("RESET", "GUEST_PANICKED"):
                        raise RuntimeError("unexpected reset or panic")
                    if event.get("event") == "SHUTDOWN":
                        (out / "shutdown.json").write_text(json.dumps(event))
                        data = event["data"]
                        reason = "guest-reset" if reset else "guest-shutdown"
                        if data.get("guest") is not True or data.get("reason") != reason:
                            raise RuntimeError(f"wrong shutdown reason: {event}")
                        break
                else:
                    raise RuntimeError("missing QMP shutdown")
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
    with tempfile.TemporaryDirectory() as directory:
        exercise("gpu", directory, reset=True)
