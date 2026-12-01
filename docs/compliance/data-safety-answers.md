# Convertly Data Safety & App Privacy Answers (v1.0.0)

> **Status:** Drafted strictly from verified code and backend behavior. Confirm every answer in Google Play Console and App Store Connect before submitting.

---

## 1. Google Play Data Safety Form

### Overview Questions
| Question | Suggested Answer | Notes |
|---|---|---|
| Does your app collect or share any of the required user data types? | **Yes** | Server-only conversions upload user-selected files and file metadata to Convertly's backend. |
| Is all of the user data collected by your app encrypted in transit? | **Yes** | Release builds enforce HTTPS-only (`network_security_config.xml` + `AppConfig`). |
| Do you provide a way for users to request that their data is deleted? | **Optional / Email contact** | No accounts exist; uploaded files and results are auto-deleted ~24 hours after upload, and users can email `[SUPPORT EMAIL]` for earlier deletion. |
| Account deletion requirement | **Not applicable** | Convertly does not support account creation. |

### Data Types Collected
| Category | Data Type | Collected? | Shared? | Ephemeral? | Required / Optional | Purpose |
|---|---|---|---|---|---|---|
| **Files and docs** | Files and docs (user-selected files for server-only conversion) | **Yes** | **No** (processed by Convertly backend & Supabase private storage only as service providers) | **Yes** (auto-deleted ~24 hours after upload) | Optional (only when using server-only conversions; local conversions & Document Scanner stay on device) | App functionality |
| **Photos and videos** | Photos / images (if user selects an image for a server-only conversion) | **Yes** | **No** | **Yes** (auto-deleted ~24 hours after upload) | Optional (local image conversions & Document Scanner stay on device) | App functionality |
| **Device or other IDs / Diagnostics** | IP address (rate limiting) | **Confirm** | **No** | **Yes** (salted one-way hash only in backend; hosting provider may keep standard HTTP logs) | Required for abuse prevention | Security, fraud prevention, and compliance |

* **Not collected:** Name, Email address, Phone number, User IDs, Precise/Approximate location, Contacts, Financial info, Messages, App activity/analytics, Crash logs, Advertising IDs.

---

## 2. Apple App Store — App Privacy (Nutrition Labels)

### Tracking
* **Do you or your third-party partners use data from this app to track users?** **No** (no advertising SDKs, no IDFA, no cross-app tracking).

### Data Linked to the User
* **None.** Convertly has no user accounts, login, or persistent user identifiers.

### Data Not Linked to the User
| Data Type | Collected? | Purpose | Notes |
|---|---|---|---|
| **Other User Content** (user-selected files/photos uploaded for server-only conversion) | **Yes** | App Functionality | Uploaded only for server-only conversions; auto-deleted ~24 hours after upload. On-device conversions and Document Scanner never upload files. |

* **Needs Developer Confirmation:** Confirm whether Render/Supabase server access logs require declaring **Device ID** or **Other Diagnostic Data** under "Data Not Linked to the User" for Security/Fraud Prevention, or whether standard transient infrastructure logs qualify for Apple's server-log exemption.
