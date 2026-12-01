# Convertly Code Review Log

## Scope & Commands
- **In-scope files:** `mobile/lib/**/*.dart` (101 files), `mobile/test/**/*.dart` (41 files), `mobile/integration_test/**/*.dart` (8 files)
- **Excluded:** `*.g.dart`, `*.freezed.dart`, `*.gr.dart`, `*.mocks.dart`, `generated_plugin_registrant.dart`, `build/`, `.dart_tool/`, `.pub-cache/`, platform folders (`android/`, `ios/`, `windows/`, `linux/`, `macos/`, `web/`), lockfiles, `backend/`
- **Branches:**
  - `code-review-fixes` (working branch from `main` + pre-review commit `5e60060`)
  - `review-baseline` (temporary orphan empty-tree root commit `1728da7`, deleted on completion)
- **Config:** `.coderabbit.yaml` at repository root with `reviews.path_filters` (note: CodeRabbit CLI `0.8.2` did not filter locally via `.coderabbit.yaml` during `--base` comparison, so `--dir` was used to scope by folder)
- **Commands used:**
  - `coderabbit review --base review-baseline --fresh -c .coderabbit.yaml`
  - `coderabbit review --dir mobile/lib --base review-baseline --fresh`
  - `coderabbit review --dir mobile/test --base review-baseline --fresh`

## Baseline (Before Any Fix)
- `flutter pub get`: Passed (`Got dependencies!`)
- `dart format --output=none --set-exit-if-changed lib test integration_test`: Exit code `1` (150 files checked, 25 files would change formatting)
- `flutter analyze`: `0` issues (`No issues found!`)
- `flutter test`: `171` passed, `0` failed

## Rounds

### Round 1 — Full Repo (`docs/code-review/round-1.txt`)
- **Command:** `coderabbit review --base review-baseline --fresh -c .coderabbit.yaml`
- **Files reviewed:** 463 files across the repository
- **Findings:** `0` (`No findings ✔`)

### Round 2 — `mobile/lib` (`docs/code-review/round-2.txt`)
- **Command:** `coderabbit review --dir mobile/lib --base review-baseline --fresh`
- **Files reviewed:** 101 files (100% of `mobile/lib/**/*.dart`)

| ID | File | Line | Severity / Category | Description | Decision | Commit / Reason |
|---|---|---|---|---|---|---|
| R2-1 | `mobile/lib/core/services/local_engine.dart` | 644 | critical / Functional Correctness | Question whether `ConversionEngine.resumePersistedJobIfAny` declares optional `onState` parameter omitted by `LocalEngine` | WON'T FIX | False positive: `ConversionEngine.resumePersistedJobIfAny()` (`conversion_engine.dart:93`) declares no parameters; `LocalEngine` matches the interface and compiles cleanly. |

### Round 3 — `mobile/test` (`docs/code-review/round-3.txt`)
- **Command:** `coderabbit review --dir mobile/test --base review-baseline --fresh`
- **Files reviewed:** 41 files (100% of `mobile/test/**/*.dart`)

| ID | File | Line | Severity / Category | Description | Decision | Commit / Reason |
|---|---|---|---|---|---|---|
| R3-1 | `mobile/test/core/services/local_converters_test.dart` | 353–354 | minor / Functional Correctness | `pdfToTxt` test accepts `outputSizeBytes >= 0` (passes on empty file) | FIX | `a5d53a5`: Asserts `outputSizeBytes > 0` and output contains `'ConvertlyOffline'`. |
| R3-2 | `mobile/test/features/home/home_screen_test.dart` | 34–36 | major / Functional Correctness | Question whether `HomeScreen` calls `pickMultipleFiles()` on `Select Files` tap | WON'T FIX | False positive: `HomeScreen` calls `pickAnyFile()`, verified by passing `File content mismatch` assertion. |
| R3-3 | `mobile/test/features/processing/local_app_behavior_test.dart` | 73 | minor / Functional Correctness | `find.text('Uploading file')` does not match `'Uploading file...'` | FIX | `a5d53a5`: Updated to `find.textContaining('Uploading file')`. |
| R3-4 | `mobile/test/features/scanner/scanner_crop_test.dart` | 553–555 | minor / Functional Correctness | Direct `controller.updatePageEdit` bypassed `Save Changes` button | FIX | `a5d53a5`: Wrapped in `GoRouter`, tapped `Warm` and `Save Changes`, and polled controller state. |
| R3-5 | `mobile/test/features/tools/step9_hardening_test.dart` | 189 | minor / Functional Correctness | `MediaQueryData(size: Size(360, 720))` does not constrain root layout surface | FIX | `a5d53a5`: Added `tester.binding.setSurfaceSize(const Size(360, 720))` with teardown reset. |
| R3-6 | `mobile/test/features/tools/step9_hardening_test.dart` | 443 | major / Functional Correctness | Question whether `resumePersistedJobIfAny()` rejects past `expiresAt` | WON'T FIX | False positive: `resumePersistedJobIfAny()` does not check `expiresAt` against wall-clock time; test passes on 2026-12-01. |
| R3-7 | `mobile/test/features/splash/splash_screen_test.dart` | 48 | major / Stability & Availability | Question whether 60s `onCheck` future leaves pending timer on teardown | WON'T FIX | False positive: Test passes teardown cleanly with no pending-timer failure. |
| R3-8 | `mobile/test/goldens/screens_golden_test.dart` | 177 | major / Stability & Availability | Question whether `SplashScreen` leaves navigation timer pending after 100ms pump | WON'T FIX | False positive: `SplashScreen` cancels its timer on dispose; both splash goldens pass teardown cleanly. |
| R3-9 | `mobile/test/goldens/screens_golden_test.dart` | 65 | major / Stability & Availability | Question whether `GoogleFonts` variants load offline in goldens | WON'T FIX | Golden tests pass locally as-is and font asset bundling is outside Dart source review scope. |

### Round 4 — `mobile/integration_test`
- Cancelled per user instruction (*"no need to run for test files.."*).

## Summary Counts
- **Total findings:** 10 (Round 1: 0, Round 2: 1, Round 3: 9)
- **Fixed:** 4 (`R3-1`, `R3-3`, `R3-4`, `R3-5`)
- **Won't Fix:** 6 (`R2-1`, `R3-2`, `R3-6`, `R3-7`, `R3-8`, `R3-9`)
- **Needs My Input:** 0

## Before & After Verification (Including Follow-up Crop Drag & Reticle Work)
- `flutter analyze`: `0` issues before -> `0` issues after (`No issues found!`)
- `flutter test`: `171` passed / `0` failed before -> `176` passed / `0` failed after (5 new crop drag/reticle tests added)
- `flutter build apk --release --no-tree-shake-icons --dart-define=API_BASE_URL=https://convertly-api-27k7.onrender.com`: Built `mobile/build/app/outputs/flutter-apk/app-release.apk` (`128.8 MB`)
- **Not covered by tests:** `mobile/integration_test/**/*.dart` (8 files) was not reviewed in a dedicated CodeRabbit `--dir` pass per user instruction, and `mobile/test/**/*.dart` was not re-reviewed after `a5d53a5` per user instruction.
