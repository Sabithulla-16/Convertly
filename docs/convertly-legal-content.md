# Convertly: In-App Legal and About Content (v1.0.0)

This is a draft written to match how Convertly v1.0.0 works. It is not legal advice. Have it reviewed by a qualified person before publishing, especially the Terms.

## Fill in before publishing

| Placeholder | What to put |
|---|---|
| `[DEVELOPER NAME]` | Your name or company name |
| `[SUPPORT EMAIL]` | A monitored email address |
| `[EFFECTIVE DATE]` | The release date, for example 1 January 2027 |
| `[GOVERNING LAW]` | For example "the laws of India" with courts in your city |
| `[WEBSITE URL]` | Optional; remove the line if you have none |

## Verify against the code before publishing

1. Job records: confirm what happens to the job row (file name, formats, status) after 24 hours. If rows are deleted, say "deleted". If they are only marked expired, keep the wording below.
2. No analytics, advertising or crash-reporting SDK is in the app. If you add one (for example Sentry), update the Privacy Policy and the Play Data safety form.
3. The backend does not store raw IP addresses (only a salted hash) and does not log file contents or passwords.
4. Deletion timing: the cleanup job runs on a schedule, so the text says "about 24 hours".
5. The limits quoted in the Terms (50 MB, 15 MB for Office files) match the backend configuration.

## App version

- Version name: `1.0.0`
- Build number: `1`
- `pubspec.yaml`: `version: 1.0.0+1`
- Display in the app: "Version 1.0.0" (read from `package_info_plus`)

---

# PAGE 1: About Convertly

**Convertly**
Universal File Converter

Version 1.0.0

Convertly converts files from one format to another. Pick a file, choose the output format, and download the result. It supports documents, spreadsheets, presentations, PDFs, images, text formats and data files.

**How it works**
1. You choose a file on your device.
2. The file is uploaded securely to our conversion service.
3. The service converts it and prepares a download link.
4. You download the result. Converted files are saved in the `Convertly` folder on your device (`Downloads/Convertly` on Android, `Files > Convertly` on iOS). Your original file is never changed.
5. Document Scanner: scans are processed entirely on your device using your camera or selected photos, are never uploaded, and are saved only where you save them.

**Good to know**
- Files and results are deleted automatically about 24 hours after upload.
- No account or sign-in is needed.
- Some conversions, such as PDF to Word or PowerPoint to Word, are approximate. Complex layouts may look different.
- The service runs on shared infrastructure, so it may take up to a minute to wake up after a period of inactivity.

**Contact**
[SUPPORT EMAIL]
[WEBSITE URL]

Made by [DEVELOPER NAME].

---

# PAGE 2: Privacy Policy

**Convertly Privacy Policy**
Effective date: [EFFECTIVE DATE]

This policy explains what information Convertly handles and why. In short: we convert your files, we keep them only briefly, and we do not require an account, sell your data, or show ads.

**1. Who we are**
Convertly is provided by [DEVELOPER NAME]. You can contact us at [SUPPORT EMAIL].

**2. What we handle**

*Your files.* When you convert a file, the file is uploaded to our storage so it can be converted. This includes the contents of the file and its name, size and format. The converted result is also stored so you can download it.

*Job information.* For each conversion we keep a short record with the file name, source and target format, size, status and timestamps.

*Passwords.* If you use Protect PDF or Unlock PDF, the password you enter is sent to our server only to perform that operation. It is kept in memory for the duration of the job and is not saved to storage, databases or logs.

*Technical data for abuse prevention.* To limit abuse, we apply rate limits using a one-way hashed form of your IP address. We do not store your raw IP address in our job records. Our hosting provider may keep standard server logs, which can include IP addresses, for security and operations.

*Data kept on your device.* The app stores your preferences (theme, haptic feedback), a cached list of supported formats, the identifier of a conversion in progress so it can resume after the app closes, and your recent scans list (file names, page counts, sizes, timestamps, and first-page thumbnails) stored on your device only, never uploaded, and deleted when you remove items or uninstall the app. Converted files you save are stored in the `Convertly` folder on your device (`Downloads/Convertly` on Android, `Files > Convertly` on iOS).

**3. What we do not do**
- We do not require an account or collect your name, email or phone number to convert files.
- We do not sell your data.
- We do not use your files for advertising, profiling or training models.
- The app does not contain advertising or analytics tools.

**4. How long we keep your files**
Uploaded files and converted results are deleted automatically about 24 hours after upload. Because deletion runs on a schedule, it may take slightly longer in rare cases. The job record is marked expired at the same time. Download your result before it expires, as we cannot recover deleted files.

**5. How we protect your data**
Files travel over encrypted connections (HTTPS). They are kept in private storage that is not publicly listed, and download links are temporary and signed. Conversions run in isolated processes with time and memory limits. No method of transmission or storage is completely secure, so avoid uploading files you cannot risk sharing with a third-party service.

**6. Service providers**
We use third-party services to run Convertly:
- A cloud hosting provider to run the conversion service.
- A database and file storage provider to hold files and job records temporarily.
These providers process data on our behalf only to operate the service.

**7. Permissions**
- *Camera:* used only when you open the Document Scanner. Scanned pages are processed on your device, are not uploaded, and are saved only where you save them.
- *Files and photos:* used only to let you choose the files or photos you want to convert or scan. The app reads only what you select.
- *Network:* needed to upload files and download results for server-side conversions.

**8. Your choices**
You can stop using the app at any time. You can delete the app to remove local data. If you want a file removed before the 24-hour period ends, contact us at [SUPPORT EMAIL] with the file name and the approximate time of upload.

**9. Children**
Convertly is a general-purpose utility and is not directed at children. We do not knowingly collect personal information from children.

**10. Changes to this policy**
We may update this policy. The effective date above shows the latest version. Significant changes will be shown in the app.

**11. Contact**
Questions about this policy: [SUPPORT EMAIL]

---

# PAGE 3: Terms of Use

**Convertly Terms of Use**
Effective date: [EFFECTIVE DATE]

By using Convertly you agree to these terms. If you do not agree, please do not use the app.

**1. The service**
Convertly converts files between formats. We may change, limit or stop features at any time.

**2. Your files and your rights**
You keep all rights to your files. You confirm that you own the files you upload or have permission to convert them, and that doing so does not break any law or anyone else's rights. We only use your files to perform the conversion you request.

**3. Acceptable use**
You agree not to:
- Upload content that is illegal, or that you do not have the right to process.
- Upload malware or files designed to harm the service or other people.
- Try to bypass file limits, rate limits or security measures.
- Overload or interfere with the service, or attempt to access it in unauthorised ways.
- Use the service to harm, harass or deceive others.

We may block or limit access, or remove files, when we believe these terms are being broken.

**4. Limits**
Files must stay within the size and type limits shown in the app (currently up to 50 MB per file, and up to 15 MB for Office documents). Limits may change. We may reject files that are too large, too complex, damaged or password-protected.

**5. Temporary storage, no backup**
Uploaded files and results are deleted automatically about 24 hours after upload. Convertly is a conversion tool, not a storage service. Keep your own copies of important files and download results promptly (saved files remain in the `Convertly` folder on your device). We cannot restore deleted server files.

**6. Conversion quality**
We try to produce accurate results, but we do not guarantee that a converted file will be identical to the original. Layouts, fonts, formatting and special features may change, especially for conversions marked as approximate, such as PDF to Word or PowerPoint to Word. Please check the result before you rely on it.

**7. Availability**
The service is provided free and may be slow, unavailable or interrupted from time to time, including a short start-up delay after inactivity. We do not promise any particular uptime or processing time.

**8. No warranty**
Convertly is provided "as is" and "as available", without warranties of any kind, to the extent allowed by law.

**9. Limitation of liability**
To the extent allowed by law, [DEVELOPER NAME] is not liable for any indirect or consequential loss, or for loss of data, files, profits or business arising from your use of Convertly. Nothing in these terms limits liability that cannot be limited by law.

**10. Privacy**
How we handle your information is described in the Privacy Policy.

**11. Changes**
We may update these terms. Continuing to use the app after an update means you accept the new terms. The effective date above shows the latest version.

**12. Governing law**
These terms are governed by [GOVERNING LAW].

**13. Contact**
[SUPPORT EMAIL]
