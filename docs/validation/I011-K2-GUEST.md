# I011 K2 — graphical IME engineering validation

[Issue #42](https://github.com/wjhuang88/vita/issues/42) · [PR #50](https://github.com/wjhuang88/vita/pull/50)

## Decision

Retain Kmscon plus the offline Rust editor for the next VM experiment.
Keep the separate local ASCII menu. Do not switch the product console,
change VITA_SYSTEM/P3, ship these binaries or infer physical USB support.
The shell and strace are test instrumentation. The root display process
is a privilege boundary that still requires review.

## Reproducible evidence

Measured code revision `907a77f6e1f8ce225cab2b61fc51bbdf94ea2b81`.
[Graphical run](https://github.com/wjhuang88/vita/actions/runs/52334266448) ·
[Alpine build](https://github.com/wjhuang88/vita/actions/runs/52334266426) ·
[PTY tests](https://github.com/wjhuang88/vita/actions/runs/52334266512).
These measurements belong to that revision only. Recheck CI and reviewer
identity against the current PR head after any change.

| Backend | Firmware | Start to TUI, s | Key p95, ms | IME RSS, KiB | Kmscon RSS, KiB | Available, KiB |
|---|---|---:|---:|---:|---:|---:|
| [Native](https://github.com/wjhuang88/vita/actions/runs/52334266448/artifacts/18064499963) | SeaBIOS | 10.29 | 59.52 | 1692 | 7832 | 704048 |
| Native | OVMF | 10.53 | 56.54 | 1724 | 7832 | 698032 |
| [Seatd](https://github.com/wjhuang88/vita/actions/runs/52334266448/artifacts/18066267878) | SeaBIOS | 13.54 | 76.58 | 1724 | 7832 | 704436 |
| Seatd | OVMF | 14.04 | 75.76 | 1776 | 7880 | 698152 |

QEMU 10.2.1, q35, TCG, 1024 MiB, virtio-vga, no guest NIC. Each backend
boots its own unchanged read-only GRUB ISO twice, with private OVMF
variable storage. Native ISO 108066816 bytes, Seatd 108068864 bytes.
Compare boot.sha256 within a backend. The two builds are not identical.
Inspect boot-packages, grub.cfg, guest-sha256 and each firmware directory's
session-command.json and session-serial.log. Firmware-only probes and
direct kernel boots do not count toward this matrix.

Start includes the fixed keyboard/glyph probe before TUI readiness.
For each timing.json sort the 20 preedit_ms values and take the 19th.
The interval runs from QMP key injection until the first sampled preedit
pixel, including screendump, polling and tracing overhead. This is neither
candidate conversion time nor a hardware benchmark. RSS and MemAvailable
are snapshots. Do not sum RSS as private memory or rank backends from one run.

## What the tests establish

- The editor has UID 65534, a controlling PTY, a positive SID and the
  foreground process group. TERM=kmscon and LANG=C.UTF-8. A guest stty
  change from 160×50 to 80×24 and back produces two SIGWINCH events and
  two visible layouts. Host window resizing is outside this test.
- Compare ime-ready, ime-candidate and ime-committed PPMs. After keyboard
  input zhongguo and Space, 中国 moves to the editor with S=0 and E=2.
  Check the whole candidate row for stale wide glyphs. Full redraw on
  dirty Kmscon frames avoids cursor-position requests during raw input.
- The virtual keyboard spells bracketed paste markers around letters,
  Enter and Ctrl+D. The test checks unchanged content and submission count,
  then normal input and backspace. No clipboard integration or protection
  against arbitrary unframed keystrokes is claimed.
- The Seatd job uses separate direct-kernel VMs for disabled virtio_gpu,
  missing font, non-executable Kmscon, IME and seatd, then live SIGKILL
  of the IME and Kmscon separately after resize. Inspect recovery-*/serial.log,
  ready.ppm and status.ppm. The tty2 nobody menu accepts status and shutdown
  without a model or interactive root shell. The 75 s deadline starts at
  VM launch. Runtime checks cover a bounded observation window, not hangs,
  every startup error, authenticated recovery or general PID 1 reaping.

## Alternatives and dependency footprint

| Option | Integration and cost | Disposition |
|---|---|---|
| Kmscon + Rust | Measured IME 25124952 bytes, Kmscon 327928 bytes, mod-unifont 1288424 bytes. Requires DRM, input, VT and PTY. | Retain as experimental baseline. |
| [FbTerm](https://packages.debian.org/forky/fbterm) | Framebuffer terminal with Fontconfig and FreeType. Requires a working framebuffer and its own input integration. | No compatible Alpine guest build or measured CJK/VT recovery here. Do not count it as the independent rescue path. |
| [Fcitx5](https://fcitx-im.org/wiki/Using_Fcitx_5_on_Wayland) + [Rime](https://github.com/rime/librime) | Needs a client frontend, engine, schemas and dictionaries. An ordinary Kmscon PTY has no demonstrated bridge to that frontend. | Evaluate separately if richer conversion is needed. No compositor added by this PR. |

Alpine v3.24 x86_64 metadata lists [Fcitx5](https://pkgs.alpinelinux.org/package/v3.24/community/x86_64/fcitx5)
at 16.1 MiB, [fcitx5-rime](https://pkgs.alpinelinux.org/package/v3.24/community/x86_64/fcitx5-rime)
at 183.7 KiB and [librime-nolog](https://pkgs.alpinelinux.org/package/v3.24/community/x86_64/librime-nolog)
at 1.4 MiB. These are installed package sizes, excluding additional
dependencies and data. They cannot establish comparative latency, RSS
or compressed image cost. No alternative was benchmarked in this VM.

## Source and redistribution review

- [Kmscon v10.0.0](https://github.com/kmscon/kmscon/tree/b54cf7512abcb7c8f015c762cd6361cca51b7b77)
  and [libtsm v4.5.0](https://github.com/kmscon/libtsm/tree/556373437d1c5f57f4dfc7c6cc1330e5088a4174)
  are fetched as SHA-512 checked tag archives. Compare source.sha512 and
  libtsm.sha512 with scripts/ci/i011_kmscon.sh. Retain the modified
  uterm_vt_libseat.c and build instructions alongside corresponding source.
  The local change dispatches pending seat notifications before blocking.
- [Kmscon COPYING](https://github.com/kmscon/kmscon/blob/b54cf7512abcb7c8f015c762cd6361cca51b7b77/COPYING)
  specifies GNU GPL for a build enabling Unifont. Preserve the Unifoundry
  attribution, all file-specific notices and the GPL terms. Do not label
  this build MIT-only. The bundled src/font/font_unifont_data.hex SHA-256
  is `90a5d4dd44a5ef8d3fd02a3f397926b2f9d98640f0b86a3f050faef7bb2683b2`.
  Check the historical font revision, applicable terms and source delivery
  with a human reviewer before distribution. Review [libtsm notices](https://github.com/kmscon/libtsm/blob/556373437d1c5f57f4dfc7c6cc1330e5088a4174/COPYING)
  separately.
- The follow-up evidence collection adds libtsm-COPYING, rustc-version,
  rust-packages.json and guest-apk-installed to the existing Cargo.lock,
  binaries.sha256, ime.sha256, dynamic and APK inventories. Package
  declarations are inputs to review, not a complete release SBOM.
  Verify dictionary provenance, transitive licenses, kernel, bootloader and
  firmware boundaries, source availability and notices before release.
  Archive CI evidence before expiry if required for long-term retention.

Independent exact-head review remains required. Check privilege transitions,
guest-controlled markers, reaping and timeouts, the libseat patch, input
framing and false-positive pixel matches. Human hardware, security,
license and release decisions remain separate.
