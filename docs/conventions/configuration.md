# Configuration

Decision record: [ADR-0004](../adr/0004-environments.md).

> **Status:** **Implemented**: `AppConfig`, `env/local.example.json`, `env/staging.example.json` and the release-build rules below. **Planned:** `env/production.example.json`, with the production server.

Copy `env/local.example.json` to `env/local.json` and set the API address for your device. The app refuses to start without it, and refuses a non-HTTPS address outside local.

## Environments

| Environment | File | API |
|---|---|---|
| Local | `env/local.json` | The developer's own API: `http://10.0.2.2:8000` from the Android emulator, `http://localhost:8000` from the iOS simulator, the machine's LAN address from a real phone |
| Staging | `env/staging.json`, copied from `env/staging.example.json` | The staging server over https; the example has a placeholder address. Payments use Razorpay's test mode on the server for now (Cashfree's sandbox later; the API's order names the provider), so `ENABLE_PAYMENT_SIMULATION` is `false` |
| Production | `env/production.json` | **Planned** |

```bash
flutter run --dart-define-from-file=env/local.json
```

## Names

The name shown to users and the application ID come only from `app_identity.json` (`dart run tool/app_identity.dart --check` fails when the name is typed in `lib/`, `test/`, `android/`, `ios/`, `tool/` or `pubspec.yaml`, when a former name in `formerNames` comes back, or when Gradle, `MainActivity.kt` or the Xcode project has a different application ID). "parkeasy" is the internal code name used in repository names, server variables and some identifiers; it is never shown to users.

## Application ID

There is one application ID for every environment (MD-07, decided 3 December 2026): a staging build and a production build are the same app on a phone, so only one can be installed at a time. Which server a build talks to is decided only by the environment file passed when it is built.

## Release builds

A release build (`--release`, which is what testers and the stores get) refuses to start when the environment file has:

| Value | Refused |
|---|---|
| `ENVIRONMENT` | `local` |
| `API_BASE_URL` | Anything that is not `https` |
| `ENABLE_PAYMENT_SIMULATION` | `true`, in any environment. Simulation is for local development only; staging uses the payment provider's test mode on the server (Razorpay for now, Cashfree later) |

Debug builds keep the general rules: https outside local, and no simulation in production. The rules are in `AppConfig.validated` and its tests.

## Rules

- Only `lib/core/config` reads environment values, into one typed `AppConfig`. Everything else depends on `AppConfig`.
- A missing or malformed value stops the app at start-up with a clear message.
- These files contain no secrets.
- `env/local.example.json` and `env/staging.example.json` are committed, kept complete and have the same keys (a test checks it). Real environment files are git-ignored.
- A new value is added to both example files and to the inventory below in the same PR.
- Behaviour never branches on the environment's name. Add a specific value (`enablePaymentSimulation`) instead.

## Inventory

| Key | Meaning |
|---|---|
| `API_BASE_URL` | Base URL without `/api/v1` |
| `ENVIRONMENT` | `local`, `staging` or `production`; for display and reporting only |
| `ALLOW_SCREENSHOTS` | Internal testing only: identity and bank screens are not protected from screenshots (no `FLAG_SECURE`). Default `false`; `true` in the local and staging examples. Production refuses it; production builds always keep the protection |
| `ENABLE_PAYMENT_SIMULATION` | Shows the simulated-payment controls; true only for local development against an API using its fake payment provider. Release builds refuse it |
| `DEFAULT_SEARCH_LAT`, `DEFAULT_SEARCH_LNG` | The point Explore searches around until the phone's location is used: the centre of the pilot city |
| `DEFAULT_SEARCH_LABEL` | The name of that place, shown as "Near …" |
| `DEFAULT_SEARCH_RADIUS_KM` | How far Explore looks; at most 50, the API's limit |

## Values that belong to the server

Booking timings, commission, search radius and prices come from the API. Do not copy them into the app.

### Known duplicates of server rules

These copies exist today so a screen can guide the person before the API answers. The API still decides; when a server value changes, change the copy in the same release, or better, have the API send it.

| App file | Value | Server rule it mirrors |
|---|---|---|
| `lib/features/owner/state/owner_booking_notifier.dart` (`checkInEarlyMinutes`) | Check-in opens 30 minutes before the start | `config/parkeasy.php` `booking.check_in_early_minutes` |
| `lib/core/files/picked_file.dart` (`maxUploadBytes`) | 5 MB per document or photo | `App\Support\Files\FileProfile::maxKilobytes()` (5 × 1024 KB) |
| `lib/features/booking/ui/choose_time_screen.dart` (`lastDate`) | Bookings at most 90 days ahead | `config/parkeasy.php` `booking.max_advance_days` |
| `lib/features/booking/state/choose_time_notifier.dart` (`defaultStay`, `minimumStay`) | A new choice starts at 2 hours; at least 1 hour | No server setting: the API prices an hourly rate per started hour and has no minimum. The app's own default |
| `lib/features/owner/ui/pool_spaces_screen.dart` and `baysRangeInvalid` in `app_en.arb` | At most 200 bays added at a time | `ParkingSpaceRequest` rule `labels` `max:200` |

### Must change before public launch

| What | Where | Why |
|---|---|---|
| Google Maps SDK key for release (Android: release SHA-1; iOS: bundle ID) | `android/secrets.properties`, `ios/Flutter/Secrets.xcconfig` (untracked) | Each build type needs its own restricted key ([google-maps-setup.md](../sop/google-maps-setup.md)) |

## Payment provider and payouts

The app has no payment-provider setting. Razorpay is the provider for now (interim, decided 15 December 2026) and the Cashfree checkout is kept for when Cashfree is live: the app opens the checkout window of the provider the API's order names (`checkout.provider`), so the switch is made on the API alone. No payment key is in the app or its environment files; the order carries what the window needs. Payouts are manual: the owner asks to withdraw, and our finance team pays it by hand to the verified bank account or usable UPI ID.
