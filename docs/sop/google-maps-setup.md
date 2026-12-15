# Google Maps SDK key

The facility pin map uses the Google Maps SDK for Android and iOS. Its key is a **restricted client key**: it ships inside the app, so it is never in the repository and is locked to this app at Google ([security.md](../conventions/security.md)). Without a key the app still builds, and the map step says the map is unavailable.

## Where the key goes

| Platform | File (git-ignored) | Copied from | How it reaches the SDK |
|---|---|---|---|
| Android | `android/secrets.properties` with `MAPS_API_KEY=…` | `android/secrets.properties.example` | `android/app/build.gradle.kts` puts it in `manifestPlaceholders["mapsApiKey"]`; the manifest's `com.google.android.geo.API_KEY` meta-data reads it |
| iOS | `ios/Flutter/Secrets.xcconfig` with `MAPS_API_KEY = …` | `ios/Flutter/Secrets.xcconfig.example` | `Debug.xcconfig` and `Release.xcconfig` include it; `Info.plist` has `GMSApiKey = $(MAPS_API_KEY)`; `AppDelegate.swift` passes it to `GMSServices.provideAPIKey` |

The app asks the platform (`app/maps` channel, `isConfigured`) whether a key is present before it shows a map. CI writes both files from its secret store.

## Restricting the keys (Google Cloud console)

1. Create one key per platform and build type (debug and release are separate keys).
2. **Android key:** Application restrictions → Android apps → the package name from `app_identity.json` and the SHA-1 of the signing certificate (debug: `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`; release: the Play Console's app signing certificate). API restrictions → Maps SDK for Android only.
3. **iOS key:** Application restrictions → iOS apps → the bundle ID from `app_identity.json`. API restrictions → Maps SDK for iOS only.
4. Never paste a key into a chat, ticket or document. `dart run tool/secret_scan.dart` fails the check if a key-shaped string (`AIza…`) is in a tracked file; a key that was ever committed is revoked and replaced.
