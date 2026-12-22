# ADR-0002: Technology stack

- **Status:** Accepted
- **Date:** 2026-10-10
- **Deciders:** Technical Lead

## Decision

| Concern | Choice | Why |
|---|---|---|
| Framework | Flutter, stable channel, version pinned in CI | One codebase for Android and iOS |
| State and dependency injection | Riverpod (`flutter_riverpod`), providers written by hand | Compile-time safety, testable without a widget tree, no `BuildContext` needed for logic |
| Navigation | `go_router` | Declarative routes, redirects for sign-in, deep links later |
| HTTP | `dio` | Interceptors for the token, request ID and error mapping |
| Models | `freezed` + `json_serializable` | Immutable models and unions without hand-written boilerplate |
| Token storage | `flutter_secure_storage` | Keychain and Keystore |
| Decimal arithmetic | `decimal` | Money is never a `double` |
| Localisation | `flutter_localizations` + `intl` (ARB files) | Built into Flutter |
| Payments | `flutter_cashfree_pg_sdk` and `razorpay_flutter`, each used only behind `CheckoutLauncher` in `lib/core/payment` | The API's payment providers. Razorpay was removed on 5 December 2026 and re-added in December 2026 as the interim provider, with Cashfree to follow (technical lead's decisions); the order's `checkout.provider` picks the window |
| Files | `file_picker`, behind `FilePickerService` in `lib/core/files` | Owner documents and facility photos |
| Device location | `geolocator`, behind `LocationService` in `lib/core/location` | "Use my location" in Explore; foreground only |
| Maps | `google_maps_flutter` (Google Maps SDK for Android and iOS), behind `MapView` and `pickLocationOnMap` in `lib/core/maps` | Owners pin their facility's entrance (a fixed centre pin the map moves under). Replaced `flutter_map`, `latlong2` and OpenStreetMap tiles on 5 December 2026 (approved by the technical lead). The SDK's client key is injected at build time from untracked files and restricted to the app ([google-maps-setup.md](../sop/google-maps-setup.md)); without it the app builds and the map step says the map is unavailable. |
| QR codes | `qr_flutter` (show), `mobile_scanner` (scan, behind `QrScanner` in `lib/core/scanning`) | Gate check-in |
| Push | `firebase_core`, `firebase_messaging`, behind `PushMessaging` in `lib/core/push` | The API sends through FCM; off when the Firebase files are absent ([firebase-setup.md](../sop/firebase-setup.md)) |
| External links | `url_launcher`, behind `ExternalLinkOpener` in `lib/core/platform`; https pages only, opened in the phone's browser (`LaunchMode.externalApplication`), never a web view inside the app | Aadhaar verification with DigiLocker. Approved by the technical lead on 3 December 2026, after the identity provider switched off its Aadhaar OTP service. Android declares an https `VIEW` intent in `<queries>`; iOS needs no `LSApplicationQueriesSchemes` entry, because the app opens https links without asking `canLaunchUrl` |
| Number-plate reading | `camera` 0.12.0+1 (the live viewfinder and its frames) and `google_mlkit_text_recognition` 0.16.0 (text read on the device, nothing sent anywhere), behind `CameraPlateReader` and `PlateFrameSource` in `lib/core/scanning` | Gate check-in and check-out by vehicle number. Approved by the technical lead on 4 December 2026, after comparing ML Kit with plate-specific SDKs, cloud plate readers and gate cameras. ML Kit needs iOS 15.5, so the iOS minimum is 15.5. The camera package replaced the single photo taken with `image_picker` (approved by the technical lead on 16 December 2026; 0.12.0+1 is its newest release for Flutter 3.35); no picture is saved, and its audio and storage permissions are removed from the Android manifest. Typing the number always works |
| Tests | `flutter_test`, `mocktail` | No code generation for mocks |

Packages are added when the first feature needs them, not in advance. Each addition follows [dependencies.md](../conventions/dependencies.md).

## Alternatives considered

| Option | Why not |
|---|---|
| Bloc | Sound, but more ceremony per feature for a small team |
| Provider, GetX | Provider is superseded by Riverpod; GetX mixes concerns and is hard to test |
| `http` package | No interceptors; they would be rewritten by hand |
| Generated API client from OpenAPI | Attractive, but generated code quality for Dart varies; revisit once the API contract is stable |

## Consequences

- Code generation (`build_runner`) is part of the workflow. Generated files are not committed: they are produced locally and in CI, and are git-ignored.
- Riverpod's code generator is not used: a hand-written `Notifier` is a few lines, and one generator (for models) is enough to keep in step with Flutter releases.
- Everyone learns Riverpod's rules in [state-management.md](../conventions/state-management.md).

## Review trigger

A chosen package is abandoned, or the OpenAPI contract is stable enough to generate the client.
