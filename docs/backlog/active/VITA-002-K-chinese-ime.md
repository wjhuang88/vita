# VITA-002-K — 无桌面中文输入：纯 Rust 拼音 + CJK 控制终端

Type: Spike / staged engineering feasibility. Priority: P0.
Status: **Stage 1 complete; Stage 2 active, Stage 3 pending**.
Owner: [#40](https://github.com/wjhuang88/vita/issues/40);
parent: [VITA-002](VITA-002-os-interaction-settings.md);
related general terminal capability [VITA-002-A #30](VITA-002-A-terminal-spike.md).
Iteration: [I011](../../iterations/I011-chinese-ime-tui-spike.md).

## Approved design direction, not a shipping selection (2026-11-21)

Owner approved advancing a **no X11/Wayland, no desktop** approach:
Vita's non-root Rust TUI owns IME composition and passes *committed*
Unicode text to the local editor; Kmscon (DRM/KMS) is the primary
candidate for physical console CJK rendering; FbTerm + Fcitx5/Rime
is a reference control, not the mandatory product stack. Do not claim
Kmscon/Alpine/musl/real GPU verification before measured guest evidence.
The existing Rust/Talos SDK OS interaction boundary still applies;
never launch Talos CLI inside bash as the primary product.

### Delivery and dependency gates

1. **Stage 1, executable PTY proof (complete).** Small independent
   Rust inputx-pinyin 1.4.0/rust 1.99 implementation; mode/preedit/
   candidates/selection/paging/backspace, direct host-IME Unicode not
   double-converted, bounded buffers, **Ctrl+D/F4 submit only** (Enter
   cannot submit, even on auto-repeat), and no model/privileged actions.
   **Crossterm's default event parser is bypassed completely** because
   unsolicited paste can enter its unbounded buffer even when the UI
   never requests paste mode. A bounded raw PTY stream decoder discards
   all bracketed-paste contents, preserves Ctrl+C, caps the channel and
   escape state, and rejects unknown CSI suffixes. Normal committed
   Unicode key input remains supported; arbitrary pasted text remains
   a product feature gap. Real PTY unsolicited incomplete paste/abort,
   resize and terminal restoration require exact-head CI proof.
   This stage does not close #30; it supplies IME-specific evidence.
2. **Stage 2, Linux native console proof (not started).** Disposable
   QEMU BIOS + OVMF UEFI run actual DRM/KMS Kmscon+fonts+the same TUI
   with direct guest keyboard event. Measure Alpine v3.24
   packaging/musl, seat/device access, PTY/SID/foreground group and
   fallback ASCII console, compare FbTerm/Fcitx5, quantify
   image bytes/RSS/idle CPU/input p95. **A host PTY or serial screenshot
   is insufficient.** No host disks/USB write.
3. **Stage 3, choice/integration (not started).** Publish ADR decision
   based on VM pass/fail, dependency, maintenance, license and
   operator experience; only then integrate IME into VITA-002-B's
   native Talos SDK UI. If inputx quality is insufficient, evaluate
   librime; preserve no-X/Wayland target unless evidence forces a
   separately reviewed design change. Product physical-media/security/
   license/release approval remains human pending.

## Acceptance checklist

- [x] Stage 1 code + exact-head unit/PTY/musl checks pass.
- [x] Independent AI review of the exact code head and all actionable
  feedback resolved; no author self-review approval.
- [ ] Stage 2 both firmware guests display actual Unicode CJK locally
  without desktop and safely recover on terminal/IME failure.
- [ ] File license/SBOM/ABI/footprint and source dependency tradeoffs.
- [ ] Stage 3 ADR, owner acceptance and native Vita OS interaction path.
- [ ] Real physical console/hardware security/human release gates.

## Explicit exclusions

No keyboard/input interception for other applications, root shell,
secret input, model execution, unsigned ISO changes, third-party
driver installation on a user's device, automatic learned dictionary
persistence or privileged UI. Do not update status to Complete merely
because a standalone host PTY demo works.

Progress and resumed-task checkpoint: [#40](https://github.com/wjhuang88/vita/issues/40)
and [I011](../../iterations/I011-chinese-ime-tui-spike.md).

Third review checkpoint (2026-11-30): eight new findings on `22a095fc` require the revised persistent-framing decoder and delayed PTY regressions in PR #41. Stage 1 remains Active until exact-head checks and independent re-review close. No timeout-based release of control payloads, and no claim of general-purpose VT or authenticated user input.

## Stage 1 disposition (2026-12-03)

Stage 1 accepted at `5f93ee945644e4fa21147f25add933699810697f` in [CI 47027491053](https://github.com/wjhuang88/vita/actions/runs/47027491053). Independent Copilot review recommended approval with zero open findings. [PR #41](https://github.com/wjhuang88/vita/pull/41) merged as `25da9f68a3c4522ce59f2b5f8e661c25c25b971c`. Stage 2 graphical guest validation is tracked in [#42](https://github.com/wjhuang88/vita/issues/42).

## Stage 2 engineering checkpoint (2026-12-13)

[#47](https://github.com/wjhuang88/vita/pull/47) verified a pinned Alpine 3.24 build.
[#48](https://github.com/wjhuang88/vita/pull/48) verified clean musl runtime linkage and two source glyphs.
The bundled Unifont backend carries a GNU GPL notice applying to Kmscon
in this configuration. Retain the [license review gate](https://github.com/wjhuang88/vita/issues/42#issuecomment-7655433552).
The candidate remains experimental pending graphical Guest keyboard, display,
recovery, measurements, comparison and ADR. No production selection.
