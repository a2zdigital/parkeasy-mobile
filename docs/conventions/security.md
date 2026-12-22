# Security

## Tokens and sessions

- The access token is stored only with `flutter_secure_storage`. Never in shared preferences, a file, a log or a crash report.
- Only `core/auth` reads or writes it.
- On `UNAUTHENTICATED`, or on sign-out, delete the token and every cached piece of user data, including the copies of chosen files the file picker keeps in the app's cache.
- Sign-out clears the local token without waiting for server revocation; the server request is best-effort.
- Before the token is cleared, sign-out asks the API to forget this device's current push token (`DELETE /me/push-token` with the token Firebase reports now, not one remembered from registration) and deletes the token from Firebase. Each step is best-effort, limited to a few seconds, and never stops sign-out.
- Deleting the account (`DELETE /me`) ends the session on this device exactly as sign-out does, except that the server is not asked to log out or to forget the push token: the account's sessions have already ended. Firebase's token is still deleted.
- There is no refresh token; the user signs in again when the token ends.

## What must never be logged or reported

Tokens · OTP codes · phone numbers and emails · payment details · full request or response bodies. Log the request ID, the path, the status and the error code.

## Keys and secrets

**Anything shipped inside the app can be extracted from it.** Obfuscation slows a reader down; it does not hide a string. So the rule has two halves: real secrets never enter the app, and the keys that must be in the app are restricted so that a copy is useless.

| Kind | Examples | Where it lives | In git | In the app |
|---|---|---|---|---|
| **Secret** | Cashfree and Razorpay secrets and webhook secrets · SMS provider credentials · Firebase service-account file or server key · any Google key that is not locked to the app (Places, Geocoding, Directions web services) · database and API credentials | The server's environment only | Never | **Never** |
| **Signing material** | Android keystore and its passwords · iOS certificates, `.p8`, `.p12`, provisioning profiles · store upload credentials | CI secret store and the technical lead's password manager | Never | Never |
| **Restricted client key** | Google Maps SDK key · `google-services.json` and `GoogleService-Info.plist` | CI secret store; each developer's untracked local files | Never | Yes, unavoidably, and therefore restricted (below) |
| **Public configuration** | API base URL · environment name · feature switches | `env/*.json` (only the example is tracked) | Example only | Yes |

### Rules

1. **A feature that needs a secret key is built on our API, not in the app.** Place search, geocoding, sending notifications, creating payment orders and refunds are API calls to our server, which holds the key. The app never calls a third party with a secret.
2. **Every client key is restricted at the provider before it is used:** Android keys to the package name and the signing certificate's SHA-1, iOS keys to the bundle ID, and each key to the one API it needs. An unrestricted key is treated as leaked. Debug and release use different keys.
3. **No key is typed in source code, a manifest, a plist, a Gradle file or a document.** Native files read a build variable (`${MAPS_API_KEY}` in the manifest, `$(MAPS_API_KEY)` in the plist) that comes from an untracked file locally and from the CI secret store in the pipeline.
4. **The files that hold them are git-ignored** (`.gitignore`, "Keys, credentials and signing material"), and `dart run tool/secret_scan.dart` fails the check and CI if a key-shaped string or one of those files is tracked.
5. **Firebase:** client configuration files are restricted client keys (rule 2) and stay out of git. Security comes from Firebase security rules and App Check, never from hiding the file. The service account stays on the server.
6. **A key that was ever committed or pasted into a chat, ticket or screenshot is revoked and replaced**, not just deleted. History keeps it.
7. **Keys are never logged, shown on a screen, sent to analytics or included in an error report.**
8. **Nobody shares a key by message or email.** New keys go into the secret store; developers get access to the store.

### What exists today

No key is in the project. The Cashfree SDK is installed, and it needs no key from us: our API sends a short-lived, single-order payment session ID with each order, passed straight to the checkout window (`lib/core/payment`); the client secret and the webhook secret exist only on the API server. The Razorpay SDK is installed too; its **public** key ID arrives from our API with each order and is never stored in the app; the key secret is only on the server, which checks the payment signature. The Firebase SDK is installed for push; its configuration files are not in the repository, and without them push stays off. The Google Maps SDK is installed for the facility pin; its client key is not in the repository: `android/secrets.properties` (`MAPS_API_KEY`, into the manifest through `manifestPlaceholders`) and `ios/Flutter/Secrets.xcconfig` (into `Info.plist` as `GMSApiKey`, read in `AppDelegate`), both git-ignored, with tracked `.example` files. Without them the map step says the map is unavailable. Setup and restrictions: [google-maps-setup.md](../sop/google-maps-setup.md).

| When this is added | The key goes |
|---|---|
| Google Places API (New) place search | A server-side key on our API; the app calls `GET /places/search`, never the provider directly. See the API repository's ADR-0015 for billing and restrictions |
| Firebase (push, crash reports) | `google-services.json` and `GoogleService-Info.plist` written by CI from its secrets; App Check enabled |
| Razorpay checkout (**in place**) | Public key ID and order ID arrive from our API per order; nothing stored in the app. ProGuard keeps `com.razorpay.**` for release builds |
| Cashfree checkout (**in place**) | Payment session ID and environment arrive from our API per order; nothing stored in the app. Switching from sandbox to production is a server change only; the app is not rebuilt |
| Release signing (**in place** for Android) | Google Play App Signing holds the app signing key (MD-09). The upload keystore and its passwords are kept by the technical lead; `android/key.properties` (untracked, from `android/key.properties.example`) points Gradle at them. A release build without it fails; it never falls back to the debug key. See [release.md](../process/release.md) |

## Trust

- The app is a convenience, not a guard. Hiding a button is not a permission check; the API refuses, and the app handles the refusal.
- Never send a price, a role or a user ID for the server to trust.
- A payment is successful only when the API says so.

## Network

- HTTPS only outside local development: the configuration refuses a non-HTTPS URL for staging or production, Android allows plain HTTP in debug builds only, and iOS only to the local network.
- Android backups are disabled so the sign-in token is never copied off the device: `allowBackup` and `fullBackupContent` are off, and on Android 12 and later `data_extraction_rules.xml` excludes everything from cloud backup and device-to-device transfer.
- Certificate pinning is **Planned**, to be decided before production.

## Device

- Request a permission (location) at the moment it is needed, after explaining why. The app must work when it is refused: search by a typed place.
- Screens showing payment are not captured in logs or analytics.
- Identity documents: while the owner's Aadhaar and PAN cards, or a sheet for adding or verifying one, are on screen, Android's `FLAG_SECURE` is set (`SecureArea` and `lib/core/platform/secure_screen.dart`, through a channel in `MainActivity`): no screenshots, no screen recording, and a blank recent-apps preview. iOS has no equivalent, so there it does nothing. Production builds always keep it on. `ALLOW_SCREENSHOTS` (default `false`, set `true` only in the local and staging example files) turns it off everywhere so testers can capture screens; it exists only for internal testing, and a production environment refuses it at start-up.
- Aadhaar is verified with DigiLocker in the phone's own browser (`ExternalLinkOpener`, `lib/core/platform/external_link_opener.dart`), never in a web view inside the app, so the app never sees the owner's DigiLocker sign-in. Only an `https` page sent by our API is opened. Nothing is sent before the owner ticks the consent, and the app keeps nothing from DigiLocker: the result and the last 4 digits come from our API.
- The file picker copies a chosen file into the app's cache. After an owner document upload finishes, saved or not, and when the session ends, those copies are deleted.
- Release builds are shrunk and obfuscated by R8 (`android/app/proguard-rules.pro`) and built with `--obfuscate --split-debug-info`. Diagnostic `debugPrint` calls run only in debug builds (`kDebugMode`).

## Dependencies

A package runs with the app's full rights. See [dependencies.md](dependencies.md).

## Reporting

A suspected vulnerability goes straight to the technical lead, not into a public issue.
