# Open Decisions

A decision that is not made yet. **Never decide one in code.** If a ticket depends on one, stop and ask the technical lead. When one is decided, record it here, and in an ADR if it is expensive to reverse.

| ID | Decision | Needed for | Status |
|---|---|---|---|
| MD-01 | Final logo and app icon artwork | Launch screen, store listing | Open; placeholders are in `assets/brand/`. Save the real images under the names in [brand-assets.md](../design/brand-assets.md) |
| MD-03 | Languages after English (Kannada, Hindi) | Text, layout | Open; all text goes through localisation from day one |
| MD-04 | Minimum Android and iOS versions | Build settings, packages | Open; working assumption Android 7 (API 24), iOS 15 |
| MD-05 | Crash and error reporting (Firebase Crashlytics or Sentry) | Supporting testers and the pilot | Open |
| MD-06 | How test builds reach testers (Firebase App Distribution, TestFlight, Play internal testing) | QA | Open |
| MD-09 (iOS) | App Store account, iOS signing certificates and who holds them | iOS release | Open; the Android part of MD-09 is decided (below) |
| MD-08 | Push notifications (FCM) | Notifications | Open; blocked until the API has device-token registration |
| MD-10 | Behaviour without a network (cached bookings to show at the gate) | Bookings | Open |
| MD-11 | Analytics: whether, which tool, and what consent is needed | Privacy policy | Open |

## Decided

| ID | Decision | Where |
|---|---|---|
| MD-09 | Android signing: Google Play App Signing holds the app signing key; the technical lead keeps the upload key. The keystore and `android/key.properties` are never committed. Decided by the technical lead on 3 December 2026. App Store accounts and iOS signing are not covered by this decision | [release.md](../process/release.md) |
| MD-07 | One application ID for now: no separate staging app, so staging and production builds cannot be installed side by side. Staging or production is chosen by the environment file passed at build time. Decided by the technical lead on 3 December 2026 | [configuration.md](../conventions/configuration.md), [ADR-0004](../adr/0004-environments.md) |
| — | Payments use **Razorpay** checkout for now (interim, in its test mode on staging: the real checkout window, test payments, no real money). The Cashfree checkout is kept in the app for later: the app opens whichever provider the API's order names (`checkout.provider`), so the switch to Cashfree is made on the API. Bank account and UPI ID checks are made by the API (APITXT). Payouts are made by hand by our finance team, to a verified bank account or a usable UPI ID. Payment simulation is for local development only; release builds refuse it. Decided by the technical lead on 3 December 2026; Razorpay as the interim provider and manual payouts decided on 15 December 2026 | [configuration.md](../conventions/configuration.md) |
| MD-02 | Google Places API (New) Text Search behind the API; the API team owns its server key and usage cost. Map SDK and map view remain deferred. | [ADR-0015](../../../parkeasy-api/docs/adr/0015-google-places-search.md) |
| — | Application ID `com.swanlabstechnologies.viramo` (Android applicationId and iOS bundle ID; chosen 3 December 2026, before the first store upload, and fixed from then on) | `app_identity.json` |
| — | One app for both roles | [ADR-0001](../adr/0001-one-app-two-roles.md) |
| — | Technology stack | [ADR-0002](../adr/0002-technology-stack.md) |
| — | Folder structure | [ADR-0003](../adr/0003-feature-first-structure.md) |
| — | Colours, typography, spacing, components, UX conventions | [design/](../design/README.md) |
| — | Light theme only in the first version | [design/principles.md](../design/principles.md) |
| — | The app's display name has one source, `app_identity.json` | [design/README.md](../design/README.md) |
