# Release

> **Status: Planned.** No build has been released. **In place:** Android release signing configuration (MD-09, decided 3 December 2026) and the R8 rules. **Not done yet:** the upload keystore itself, enrolment in Play App Signing, and a tested release build. How test builds reach testers is open decision MD-06; iOS signing is not decided. This page records what is fixed and will be completed with the first tester build.

## Version numbers

`pubspec.yaml` holds `version: MAJOR.MINOR.PATCH+BUILD`.

| Part | Changes when |
|---|---|
| `MAJOR` | A redesign or a change users must relearn |
| `MINOR` | New capability |
| `PATCH` | Fixes only |
| `BUILD` | Every build sent to a store or to testers; always increases |

The git tag is `vMAJOR.MINOR.PATCH`.

## The app version and the API

The app sends `X-App-Version` on every request. The API can refuse versions below a minimum with `APP_UPDATE_REQUIRED`, and the app then shows a force-update screen. A release that needs a new API endpoint is not published until that API is in production.

## Outline of a release

1. PR from `staging` into `main`, with the changelog section renamed to the version.
2. Manual test pass on Android and iOS.
3. Build with the production environment file, obfuscated.
4. Upload; staged roll-out on Android.
5. Tag `main`.

## Android signing

Decided (MD-09, 3 December 2026): **Google Play App Signing**. Google holds the key that signs what users install; we sign uploads with an **upload key**, which the technical lead keeps. If the upload key is lost or leaked, Google can reset it; the app signing key is never on our machines.

`android/app/build.gradle.kts` signs release builds with the upload key described in `android/key.properties`. That file is git-ignored (`android/.gitignore` and the root `.gitignore`), and `tool/secret_scan.dart` fails the check if it or any keystore is tracked. **When `key.properties` is missing or incomplete, a release build fails** with a message saying how to create it; it never falls back to the debug key. Debug builds do not need it.

### Create the upload key (once, by the technical lead)

1. Create the keystore outside the repository:

   ```bash
   keytool -genkeypair -v \
     -keystore ~/keys/upload-keystore.jks \
     -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 \
     -alias upload
   ```

   `keytool` asks for the keystore password, the key password and the certificate's name fields. Keep the keystore and both passwords in the technical lead's password manager. Never send them by message.
2. Copy `android/key.properties.example` to `android/key.properties` and fill in `storeFile` (the keystore's absolute path), `keyAlias` (`upload`), `storePassword` and `keyPassword`.
3. Check the upload certificate's SHA-1 and SHA-256, which Firebase and other client-key restrictions need for release builds:

   ```bash
   keytool -list -v -keystore ~/keys/upload-keystore.jks -alias upload
   ```

### Enrol in Play App Signing (once)

1. In Play Console, create the app with the application ID `com.swanlabstechnologies.viramo`.
2. Build the first bundle with the upload key (below) and upload it to the closed testing track. On the first upload Play Console offers Play App Signing with a key Google generates; accept it. From then on Google signs every install, and Play only accepts bundles signed with this upload key.
3. On Play Console's **App signing** page, copy the **app signing key** certificate's SHA-1 and SHA-256 as well. Builds installed from Play are signed with that key, not the upload key, so Firebase and any restricted Google key need both fingerprints.

### Build for Play

```bash
flutter build appbundle --release \
  --dart-define-from-file=env/staging.json \
  --obfuscate --split-debug-info=build/symbols
```

Use `env/staging.json` for testers and `env/production.json` for the store. There is one application ID for both (MD-07, decided 3 December 2026), so the environment file alone decides the server. A release build refuses the local environment, plain HTTP and payment simulation ([configuration.md](../conventions/configuration.md)). Keep `build/symbols` for the version: it turns obfuscated crash stacks back into names.

## Code shrinking (R8)

Release builds are shrunk and obfuscated by R8 with `proguard-android-optimize.txt` and `android/app/proguard-rules.pro`. That file has Razorpay's documented keep rules (its checkout calls back into the app through JavaScript interfaces and `onPayment…` methods) and tells R8 to ignore the Play Core classes the Flutter embedding refers to for deferred components, which the app does not use. Firebase and the other plugins ship their own rules.

## Before the first release build

- Create the upload key and `key.properties` (above). This needs the technical lead.
- Build a release bundle and try its checkout with Razorpay test keys on Android; R8 problems show only in a release build. Staging payments use the test keys, with the real checkout window (decided 3 December 2026).
- Confirm the checkout window on iOS with test keys.

## Never

Commit a keystore, `key.properties`, a signing certificate or a store credential, or put a signing password anywhere in the repository.
