# Device Notifications

KopraGrade now raises a **device notification** when a grading finishes and when an account is
created. This is a local notification created by the installed app; it does not require a Firebase
project, a server key, or a Google account.

## 1. Why local notifications instead of Firebase Cloud Messaging (FCM)

FCM is the usual choice for *remote push* (a server wakes a phone that is not running the app). It
requires:

- a Firebase project;
- `google-services.json` / `GoogleService-Info.plist`;
- a server key stored on the backend;
- an FCM token per device stored in the database;
- a paid/configured push pipeline.

None of those credentials were available for this project, so the delivered feature is the
practical, working alternative: **local device notifications**. They appear in the phone's
notification shade (Android/iOS) or the browser's notification area (web) even if the user switches
away from KopraGrade after pressing the button. They are not remote push to a closed app.

This is stated honestly in the README and defense guide. The app architecture does not pretend to
have FCM.

## 2. What triggers a notification

| Event | Where | Message |
|---|---|---|
| Account created | `register_screen.dart` | "Welcome to KopraGrade — Your account is ready..." |
| Grading finished (upload) | `upload_screen.dart` | "Grading complete — Well-Dried at 93.4% confidence..." |
| Grading finished (scan) | `scan_screen.dart` | Same message from the scanner |
| Test button | Profile → Notifications → **Enable** | "KopraGrade notifications are on" |

The grading notification includes a **needs review** sentence when confidence is below the
threshold, and the grade/confidence come from the real API response, not a fixed string.

## 3. Files

| File | Role |
|---|---|
| `frontend/lib/core/device_notifications.dart` | Cross-platform wrapper around `flutter_local_notifications`; permission handling; best-effort error handling |
| `frontend/lib/main.dart` | Initialises the plugin on app start (asks on mobile; web waits for a button) |
| `frontend/lib/screens/upload_screen.dart` | Shows the notification after an upload grading |
| `frontend/lib/screens/scan_screen.dart` | Shows the notification after a live scan grading |
| `frontend/lib/screens/register_screen.dart` | Shows the welcome notification after registration |
| `frontend/lib/screens/profile_screen.dart` | "Enable" button and a visible test notification |
| `frontend/android/app/src/main/AndroidManifest.xml` | `POST_NOTIFICATIONS` and `VIBRATE` permissions |
| `frontend/android/app/build.gradle.kts` | Core-library desugaring required by the plugin, multidex |

Dependency: `flutter_local_notifications: ^23.0.4` (supports Android, iOS, macOS, Linux, Windows
and web). The web build uses the browser Notifications API.

## 4. Platform behavior

### Android

- The app asks for notification permission on first start (Android 13+). If the user denies it,
  grading still works; only the system notification is skipped.
- The notification channel is `grading_results` ("Grading results") with high importance.
- The launcher icon is used as the notification icon.
- No scheduled notifications are used, so no boot receiver or exact-alarm permission is needed.
- `isCoreLibraryDesugaringEnabled = true` and `desugar_jdk_libs` are required by the plugin.

### iOS

- The app requests alert, badge and sound permission at first start.
- No additional `Info.plist` key is required for local notifications (unlike camera/photo access).
- If the user denies permission, the in-app message still appears.

### Web

- The browser only allows a permission prompt after a user action. The app therefore does **not**
  prompt at page load; the user presses **Profile → Notifications → Enable**.
- After permission is granted, grading-complete notifications can appear in the browser's
  notification area.
- The web implementation registers a service worker. If a browser blocks it (private mode, old
  browser, insecure origin), the app catches the error and continues without notifications.
- HTTPS (or `localhost`) is required for notifications on the web.

## 5. How to test

### Phone / emulator

1. Install the APK or run `flutter run` on Android.
2. Allow the notification permission prompt.
3. Sign in, grade a photo (Upload or Scan), then switch to the home screen before/after the
   result. A "Grading complete" notification appears in the shade.
4. Open **Profile → Notifications → Enable** to see an immediate test notification.
5. On Android 13+, verify the permission under **Settings → Apps → KopraGrade → Notifications**.

### Web

1. Open the deployed web app in Chrome/Edge over HTTPS.
2. Sign in and open **Profile → Notifications → Enable**; allow the browser prompt.
3. Grade a photo. A browser notification appears; the in-app result screen is unchanged.
4. If the prompt never appears, check the site's notification permission in the browser's address
   bar / site settings.

### Automated tests

`flutter analyze` and `flutter test` must stay green. The notification calls are best-effort and
guarded, so widget tests do not need a real notification plugin. The Profile test button is the
manual verification for a demo.

## 6. Privacy and behavior guarantees

- Notifications contain only the grade and confidence, never the photo, email, password or reset
  code.
- The feature is **best-effort**: a denied permission, unsupported browser, or missing plugin
  never blocks registration, login or grading.
- The app does not request notification permission on the web at startup; it waits for the
  explicit button so the browser does not silently reject the prompt.
- No device token is sent to the server, so there is no new personal data stored.

## 7. If remote push is required later

The clean upgrade path is:

1. Create a Firebase project and add `google-services.json` (Android) /
   `GoogleService-Info.plist` (iOS).
2. Add `firebase_core` and `firebase_messaging` to `pubspec.yaml`.
3. Store each device's FCM token in a new `device_tokens(user_id, token, platform, updated_at)`
   table with a foreign key to `users`.
4. Add a backend endpoint to register/unregister a token, protected by JWT.
5. Send a message from the backend when a grading or access decision happens.
6. Keep the local notification as a fallback for users who deny remote push.

That change needs the Firebase credentials and a server key; it is intentionally out of scope for
the current deliverable.
