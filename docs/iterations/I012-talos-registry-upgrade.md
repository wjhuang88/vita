# I012 — Talos crates.io 0.11.2 migration

Status: Active; no CI or review approval claimed at intake.
Owner: [Issue #43](https://github.com/wjhuang88/vita/issues/43), VITA-001-D/E.
Baseline: `966f40df8d9cb34094b6063ea2ceecf66aefe905`.

## Objective / immutable acceptance baseline

Maintainer requested following the new upstream Talos version using crates.io. [v0.11.2](https://github.com/wjhuang88/talos/releases/tag/v0.11.2) was published 2026-12-01; upstream [publication record](https://github.com/wjhuang88/talos/blob/main/docs/tasks/2026-12-01-v0112-publication.md) confirms all 21 registry-enabled crates published. Verify downstream registry resolution, not just the tag.

- Hard: direct runtime/provider/config all exact `=0.11.2` crates.io; no Git fallback or local path substitutions for Talos. No Talos CLI/TUI or automatic shared tools. Existing opt-in model-test only.
- Hard: Rust 1.99, existing minimal read-only tool, deterministic offline fixture, console error/cancel, model-test config and musl build; existing triggered BIOS/UEFI rootfs and benchmark workflows pass on exact final HEAD. No credentials or online model calls in CI.
- Preserve resolved Cargo.lock and metadata from actual registry resolution; commit the generated lock before final acceptance where feasible. No manual fabricated lockfile.
- Do not alter boot/layout, Chinese IME, temperature defaults, transport security gates, or hardware/release approval.
- Risks: pre-1.0 SDK and provider API changes, new resolved transitive dependency/MSRV/native library footprint. Diagnose actual CI errors rather than assume tag compatibility. I010 UEFI real-model/redirect policy residuals remain OPEN.

## Deliverable

Manifest migration and any necessary SDK compatibility fixes; verify registry source/version for all Talos packages in model-test resolved graph; test default/model-test and musl; run all affected existing guest CI. Record exact-head results, lock/provenance, independent Copilot report and thread disposition before merge. Stage is active until evidence; no product release/physical device work.

Historical I011 #40/#41 and #42 are independent; no modification of their branch.

## Registry lock and initial full verification (2026-12-02)

Initial implementation HEAD `26324b2c29107e0e832d3b87d04cea1cd197a545` passed all 21 checks, including nine CI workflows and separate Copilot execution. [I001 run 46653082975](https://github.com/wjhuang88/vita/actions/runs/46653082975): registry metadata `VITA_TALOS_REGISTRY_OK version=0.11.2 crates=12`, 4 system-facts tests, 2 default SDK tests, 4 model-test tests, 2 Python projection tests, musl static PIE model-test build, deterministic SDK tool call, multi-turn/error/cancel recovery. Existing BIOS/UEFI and 12-boot benchmark jobs succeeded. Independent review on this initial head had no inline issues but requested complete lock and regression evidence; not treated as final approval.

The generated Cargo.lock was recovered byte-for-byte from [artifact 15491796880](https://github.com/wjhuang88/vita/actions/runs/46653082975/artifacts/15491796880), containing 394 packages and 12 Talos 0.11.2 registry crates. Artifact SHA256 `840aaf0596e089c47d9aa5c226a85a821c850500ff7802f95a1f5fe5949d473f`; lock SHA256 `2f6732edd28f15a40ad750803e9558a261185faf4a08871ce100dfc9e365620d`, Git blob `96f378cdf123b0aa3354588954386fe4fbd283ff`. The read-only temporary artifact transfer workflow verified the same hash and was removed in the lock commit. All direct interaction-runtime Cargo build/run/test/metadata commands in affected CI now use `--locked`; unrelated standalone prototypes keep their existing dependency policies. Final exact-head CI and fresh independent review are required. No online real-model tests, UEFI model connectivity, production transport/security or physical-media approval claimed.
