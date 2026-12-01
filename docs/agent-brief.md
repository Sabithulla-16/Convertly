Read docs/agent-brief.md completely. It is the full brief for this work: operating mode, design preservation rules, the three fixes, and the Document Scanner tasks. Follow it exactly, including "do not wait for my approval between tasks".

ONE ADDITION that overrides the order in that file: add a new Task 0 and do it BEFORE Task 1. The brief's "three fixes" are now four. Also, wherever the brief's Task 9 (Save and Export) and Task 10 (Export Success) describe saving files, they must use the shared FileSaver from Task 0.

## Task 0: Downloads do not work; save everything into a "Convertly" folder
Symptom: downloading a converted file does not work reliably (the file is not saved, or the user cannot find it).

1. Investigate and report the ACTUAL cause on a real or emulated device: expired or redirected signed URL, missing permission, files written to an app-private folder the user cannot see, wrong file name or extension, open_filex or FileProvider configuration, Android 10+ and Android 13+ storage behavior. Say clearly if you could not reproduce it.

2. Build ONE shared FileSaver service and use it everywhere a file is saved: the Result screen (single files and ZIPs), local-engine outputs, and the scanner export. It takes a temp file path (stream from disk, never load whole files into memory), a display name, a MIME type, and returns SavedFile(displayLocation, uri, name, sizeBytes). Remove the old broken download code path.

3. Android: save into a public folder named "Convertly" inside the device's Downloads folder (Download/Convertly), creating it automatically when missing.
   - Android 10 and newer: use MediaStore (RELATIVE_PATH "Download/Convertly"), which needs no storage permission.
   - Android 9 and older: declare WRITE_EXTERNAL_STORAGE with maxSdkVersion 28 and request it at runtime, with a clear explanation and a graceful denied state.
   - Do NOT use MANAGE_EXTERNAL_STORAGE or any broad-access permission.
   - Pick a maintained package or a small platform channel, state the licence and size cost, and justify the choice in docs/decision-log.md.
   - Name collisions: "name (1).pdf", "name (2).pdf". Sanitize file names and keep the correct extension. Multi-file outputs (images from the scanner or PDF to images) go into the same folder with numbered names.

4. iOS: there is no shared public folder. Save into the app's Documents/Convertly folder and enable UIFileSharingEnabled and LSSupportsOpeningDocumentsInPlace in Info.plist so the folder appears in the Files app under On My iPhone > Convertly. Keep the share sheet as an extra option. Mark iOS as "unverified" if no iOS device or simulator is available.

5. User feedback after saving: show where the file went, using the existing text style and the existing Result layout (no new UI): "Saved to Downloads/Convertly" on Android, "Saved in Files > Convertly" on iOS. Open and Share must use the saved file (correct FileProvider setup, correct URI permissions).

6. Errors with friendly messages and a next action, and no developer text: storage full, permission denied, storage unavailable, download interrupted, link expired. A partially written file must be deleted.

7. Tests: unit tests for name sanitizing and collision handling, FileSaver with a fake platform layer, and an integration test on an emulator: convert a file, download it, then confirm it exists in Download/Convertly (for example with adb shell ls /sdcard/Download/Convertly) and opens. Report results for Android 10 and for 13 or newer if available.

8. Update docs/convertly-release-checklist.md (storage permissions), docs/convertly-ui-spec.md (save location), and the in-app Privacy, Terms and About wording plus docs/convertly-legal-content.md (files are saved in the Convertly folder on the device). Add the decision about folder name casing ("Convertly") to docs/decision-log.md.

Then continue with Task 1 and onward in the order of the brief, without waiting for me. Start with Task 0 now.