# Convertly Final Release Audit — Round 2 (`audit-2`)

**Date:** 2026-12-01  
**Branch:** `final-release`

---

## Re-Audit Summary
* **Code-fixable Findings Remaining:** **0** (all `F-01`, `F-02`, `F-07` fixed and verified).
* **Won't Fix:** `F-05` (light-mode `onPrimary` contrast preserves design tokens; bold/semi-bold button text passes 3:1), `F-06` (locked dependencies are stable, permissive-licensed, and pass all tests).
* **Needs My Input:** `F-03` (`mobile/android/key.properties` upload keystore), `F-04` (iOS Xcode build & physical device test on macOS).

| ID | Area | Decision | Resolution |
|---|---|---|---|
| `F-01` | A. Build & Release / I. Docs | **FIXED** | Created root `README.md` and `docs/README.md`. |
| `F-02` | B. Tool Correctness | **FIXED** | Added `store-listing.md` format-matching test in `mobile/test/core/config/local_only_mode_test.dart`. |
| `F-03` | A. Build & Release | **NEEDS MY INPUT** | Developer must create upload `.jks` keystore and gitignored `mobile/android/key.properties`. |
| `F-04` | A. Build & Release | **NEEDS MY INPUT** | iOS Xcode archive & Privacy Report unverified on Windows. |
| `F-05` | F. UX & Accessibility | **WON'T FIX** | Preserving design tokens per brief; button labels are bold/semi-bold. |
| `F-06` | A. Build & Release | **WON'T FIX** | Current locked packages are permissive-licensed and pass all tests. |
| `F-07` | G. Operations | **FIXED** | Created `open-decisions.md`, `runbook.md`, and `smoke-test.md`. |
