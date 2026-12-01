# Convertly Operations Runbook (v1.0.0 Offline / Local-Only)

## 1. Handling User-Reported Issues (`sabithullasharieff16@gmail.com`)
* **Bad conversion output:** Ask for the source/target formats, approximate file size/page count, and device model/OS version (never ask users to send confidential files unless necessary). Check `LocalCapabilitiesCatalog` limits and `LocalConvertersRegistry` handler for that pair.
* **Storage or permission issue:**
  * Android 10+: Files save via `MediaStore` to `Downloads/Convertly` (no storage permission needed).
  * Android 9 and older: Requires Storage permission; direct user to **Settings -> Apps -> Convertly -> Permissions**.
  * iOS: Files save to `Files > On My iPhone > Convertly`.
  * Camera denied: Direct user to App Settings, or use **Upload from Gallery** in the Scan tab.

## 2. Releases, Staged Rollout & Rollback
* **Release build:** Always build with `--obfuscate --split-debug-info=<outside-repo-symbols-dir>` and keep the symbol files backed up per `versionCode` (needed to deobfuscate stack traces).
* **Keystore backup:** Store the upload `.jks` keystore and `key.properties` passwords in at least two secure offline/password-manager locations. Losing the upload key blocks Google Play updates.
* **Staged rollout:** Start Google Play production rollouts at **10% -> 25% -> 50% -> 100%** while monitoring Play Console **Android vitals** (crash rate / ANR rate).
* **Rollback / Halt:** If a regression appears, click **Halt rollout** in Google Play Console immediately, fix on a new `versionCode`, and ship a patch release.

## 3. Re-enabling Server Tools Later
* Follow `docs/server-tools-reenable.md` (requires updating Privacy Policy, Data Safety, App Privacy, and `AndroidManifest.xml` permissions before shipping).
