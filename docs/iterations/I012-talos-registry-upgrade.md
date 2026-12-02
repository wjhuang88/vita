# I012 — Talos crates.io 0.11.2 migration

Status: Complete (bounded SDK registry migration; implementation merged 2026-12-02). Product integration and human release gates remain open.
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

Manifest migration and any necessary SDK compatibility fixes; verify registry source/version for all Talos packages in model-test resolved graph; test default/model-test and musl; run all affected existing guest CI. Record exact-head results, lock/provenance, independent Copilot report and thread disposition before merge. Acceptance is evidenced below; no product release/physical device work.

Historical I011 #40/#41 and #42 are independent; no modification of their branch.

## Registry lock and initial full verification (2026-12-02)

Initial implementation HEAD `26324b2c29107e0e832d3b87d04cea1cd197a545` passed all 21 checks, including nine CI workflows and separate Copilot execution. [I001 run 46653082975](https://github.com/wjhuang88/vita/actions/runs/46653082975): registry metadata `VITA_TALOS_REGISTRY_OK version=0.11.2 crates=12`, 4 system-facts tests, 2 default SDK tests, 4 model-test tests, 2 Python projection tests, musl static PIE model-test build, deterministic SDK tool call, multi-turn/error/cancel recovery. Existing BIOS/UEFI and 12-boot benchmark jobs succeeded. Independent review on this initial head had no inline issues but requested complete lock and regression evidence; not treated as final approval.

The generated Cargo.lock was recovered byte-for-byte from [artifact 15491796880](https://github.com/wjhuang88/vita/actions/runs/46653082975/artifacts/15491796880), containing 394 packages and 12 Talos 0.11.2 registry crates. Artifact SHA256 `840aaf0596e089c47d9aa5c226a85a821c850500ff7802f95a1f5fe5949d473f`; lock SHA256 `2f6732edd28f15a40ad750803e9558a261185faf4a08871ce100dfc9e365620d`, Git blob `96f378cdf123b0aa3354588954386fe4fbd283ff`. The read-only temporary artifact transfer workflow verified the same hash and was removed in the lock commit. All direct interaction-runtime Cargo build/run/test/metadata commands in affected CI now use `--locked`; unrelated standalone prototypes keep their existing dependency policies. Final exact-head CI and fresh independent review are required. No online real-model tests, UEFI model connectivity, production transport/security or physical-media approval claimed.

## Final implementation acceptance and merge (2026-12-02)

- Implementation [PR #44](https://github.com/wjhuang88/vita/pull/44), exact final HEAD `300a8b67f4154e2f880c588f85316753eedc51cc`, integration base `966f40df8d9cb34094b6063ea2ceecf66aefe905`, squash merge `224bbe5f6b8afe9d4676a5dcded9cee4b134474b`.
- **20/20 exact-head checks passed** across nine workflows: [I001 foundation](https://github.com/wjhuang88/vita/actions/runs/46841164267), [I006 guest](https://github.com/wjhuang88/vita/actions/runs/46841164273), [I007 recovery](https://github.com/wjhuang88/vita/actions/runs/46841164243), [I008 Live ISO](https://github.com/wjhuang88/vita/actions/runs/46841164295), [I009a init](https://github.com/wjhuang88/vita/actions/runs/46841164218), [I009b0 immutable tree](https://github.com/wjhuang88/vita/actions/runs/46841164396), [I009b1 SquashFS](https://github.com/wjhuang88/vita/actions/runs/46841164620), [I009b2a media-backed root](https://github.com/wjhuang88/vita/actions/runs/46841164381), [I009b2b 12-boot benchmark](https://github.com/wjhuang88/vita/actions/runs/46841164361). Counts exclude the separately retrieved written review; no claim of a main-branch CI rerun.
- Final [registry provenance artifact 15584858682](https://github.com/wjhuang88/vita/actions/runs/46841164267/artifacts/15584858682) from exact final head, archive SHA256 `ccbecc209ae05e9eeba91f67d0922dba8d6d78edd01bad58f063c8ced383990c`. Committed lock blob remains `96f378cdf123b0aa3354588954386fe4fbd283ff`. Registry validation, host default/model-test, Python projection, musl static build, deterministic tool invocation, multi-turn/error/cancel recovery and existing BIOS/UEFI jobs passed. No SDK invocation changes were required.
- Independent Copilot written review on final HEAD: **Approval recommended**, no active issues, zero unresolved inline threads. The initial review's missing-evidence concern was addressed by the committed lock and full validation. Final head/base and mergeability rechecked, squash merge used expected-head lease.
- **Residuals:** VITA-001-D/E remain Active; product USB config, online UEFI model failure, transport redirect/confinement, real hardware, physical-media security, licensing/release gates remain open; IME #40/#41/#42 unaffected by this implementation. No live credentials, physical media writes, or product release. This completion covers only dependency migration #43.

Administrative closeout updates iteration and backlog owners, then derived Board; close #43 only after these documentation changes merge.
