# MVP Status

What a tester can do on a phone today, and what is still needed before the app is a usable first version. Updated with every feature.

Last updated: 2026-12-03.

## Built and tested

| Area | What works |
|---|---|
| Sign-in | Phone number, SMS code with resend wait, name on first sign-in, staying signed in, sign out |
| Explore | Search locations through the API, select a place, and find facilities around it; configured city centre is the initial/reset location; nearest first with distance, starting price, approval and pay-at-facility flags; vehicle filter, paging and pull to refresh |
| Facility | Address, booking mode, payment modes, rates per vehicle type, opening hours, amenities |
| Choose time | Vehicle type, arrival and departure on the facility's clock, live price and availability, reasons a time cannot be booked |
| Review and book | Everything being committed to on one screen; pay at the facility or online; instant booking or a request to the owner; safe to retry without double-booking |
| Booking | Status, what to do next, reference for the gate, price, amount due at the facility; cancel after confirming, with the refund outcome shown |
| My bookings | Newest first, with status, time, total and reference; paging; pull to refresh |
| Activity | Notifications newest first, unread badge on the tab, mark one or all read, open the booking a notification is about |
| Owner area | Apply and see the application's status; bookings at your facilities filtered by status, opening on requests waiting, or found by reference; approve, reject, check in, record payment taken at the facility, check out; earnings summary and entries; withdraw the balance to the verified bank account or a usable UPI ID, with the time the API promises; payout history with status, amount, date and UTR; a payout's page with "Not received?" while the API allows it, and its resolution |
| Owner identity cards | The PAN is required and may be given by its number alone (a photo is optional); an Aadhaar card is optional, with its number checked as typed and a photo or PDF of a masked Aadhaar. The Aadhaar is then verified with DigiLocker: consent, DigiLocker in the phone's browser, and the result asked for every 3 seconds for up to 2 minutes while the sheet is open, when the app returns to the foreground, and on "I've finished in DigiLocker". It replaces the Aadhaar OTP, which the identity provider switched off |
| Owner bank account | From the application page and owner Profile: holder's name, account number typed twice and IFSC, checked on the phone for form, then saved and checked with the bank by the API; the result is shown as verified (with the name at the bank), not found or not checked yet (`GET`, `PUT /owner/bank-account`) |
| Owner UPI ID | From owner Profile, next to the bank account: add or replace a UPI ID (format checked on the phone; checked live by the API, which sends ₹1), see its masked ID, status and registered name, and whether it can be used for withdrawals; check again or remove it (`GET`, `PUT`, `DELETE /owner/upi-id`, `POST /owner/upi-id/verify`) |
| Vehicles | My vehicles in Profile: add by registration number (checked with the RTO by the API), choose a size when the RC does not give one, rename, make default, remove; each refusal has its own text. Review and book lists the vehicles with the default chosen and sends `vehicle_id`; without a vehicle it asks to add one (and still books if the API allows). Bookings show the vehicle's number, make, model and colour, to the customer and the owner |
| Gate by vehicle number | The attendant's gate and the owner's check-in screen take a vehicle number instead of a code, for check-in and check-out; when a number matches several bookings, the person chooses one from a list (reference, facility, times) and the number is sent again with it |
| Car pool size | A car pool's largest vehicle (compact, sedan, SUV, large) in the facility editor |
| Facility editor | Create a facility (details; address with the PIN code filling the state from a list and the city from its places, or typed when the PIN code is unknown; a required pin on a Google map, moved under a fixed centre pin or set from the phone's location, "Map unavailable" without a Maps key; booking mode, payments, amenities); add spaces and rates per vehicle type; set opening hours; submit for review; see why it was not approved and submit again. A facility in review is locked |
| Pay online | A "Pay ₹…" button on a booking waiting for payment; Razorpay or Cashfree checkout, whichever provider the order our API creates names,; the booking is confirmed only when our API confirms the payment; clear outcomes for paid, failed, window closed, still confirming, and paid after the hold ran out (space released, refund on its way). On a test server the payment is simulated |
| Profile | Name, phone, email, sign out, delete account (`DELETE /me`; needs the API endpoint, built in parallel) |
| Under everything | Loading, empty and error states; no-network handling; a refused token signs out; text scales to 200% |

Verified by automated tests only (logic and screens against a faked network). **Not yet run on a device by the team.**

## Still to build

Nothing in the agreed first-version scope. Every screen in [screens.md](../design/screens.md) that the API supports is built.

**Both sides work end to end against the API.** Customer: sign in → find → choose a time → book → pay online or at the facility → see the booking → cancel. Owner: apply → (approved by an admin) → create a facility → (approved by an admin) → answer requests → check in → record payment → check out → see earnings.

## Check-in at the gate: what exists and what does not

| | Today |
|---|---|
| How a vehicle is checked in | The owner, signed in, finds the booking in their list or by typing the reference the customer shows, and presses **Check in**; later **Check out** |
| Check-in by scanning a QR code | **Not built**, in the app or the API |
| Check-in by a one-time code (OTP) the customer reads out | **Not built**, in the app or the API |
| A separate login for a gate attendant or manager | **Not built**. Only the owner's own account can check vehicles in |

What QR and OTP check-in need, in order:

1. **API:** a gate-staff role tied to a facility; a per-booking check-in code and QR token that the API issues and verifies; endpoints to check in and out by code or token. The token must be verified by the server, not trusted because the app scanned it.
2. **App, customer:** the QR and the code on the booking screen.
3. **App, gate:** a scan screen (a camera package and camera permission, which must be tried on real devices) and a code-entry screen.
4. **Decisions:** whether check-out also needs a code; what happens without a network at the gate; whether the owner or an admin creates gate staff.

## Needed from outside the code

| Item | Blocks | Owner |
|---|---|---|
| A device run of the current build | Confirming the native settings (network permission, local HTTP in debug) | Technical lead |
| Staging API server | Anyone testing without running the API on their own machine | Technical lead |
| SMS provider on the API | Signing in with a real code; today only the fixed development code works, and only against a local API | Technical lead |
| Cashfree sandbox on the API (`PARKEASY_PAYMENT_DRIVER=cashfree`) | Real checkout. **The Cashfree window itself has never been opened**: the SDK is integrated and its logic is tested with a stand-in, but only a device run with test keys proves the native side | Technical lead |
| Cashfree sandbox on the API | Real Cashfree checkout. **The Cashfree window has never been opened**: the SDK is integrated and its outcome mapping is tested with a stand-in; which error code Cashfree's web checkout sends when the payer closes the window is unconfirmed (a closed window is treated as failed or not completed, and both check the API) | Technical lead |
| DigiLocker on the API, and a device run of it | Verifying an Aadhaar: the API's DigiLocker endpoints are built in parallel, and only a device run proves the hand-over to the browser and back | Technical lead |
| Logo and app icon artwork | Replacing the placeholders; launcher icon | Design |
| Google Places API (New) key and billing | Google-backed place search outside local/testing | Technical lead |
| Tester distribution (MD-06); the Android upload keystore, `android/key.properties` and Play App Signing enrolment (MD-09 decided; steps in [release.md](../process/release.md)); iOS signing | Giving a build to people outside the team | Technical lead |

## Known limits of what is built

| Limit | Reason |
|---|---|
| Explore starts at the configured city centre and supports typed place search, not phone location | Device location needs a location package and permission texts, which must be tried on real devices |
| Explore has no map view | The provider choice covers server-side place search; map SDK and map view remain deferred |
| Search results do not show amenities | The API's search result carries amenity codes without names |
| Facility time zones other than India are shown in UTC | No time-zone database is bundled; the pilot is India only |
| The cancel confirmation cannot say in advance whether a refund is due; the booking shows it after cancelling | The API reports refund eligibility only in the cancellation result |
| The review screen describes the cancellation rule in general terms | The API does not expose the free-cancellation period to customers |
| Bookings are one list, newest first, not split into upcoming and past | The split needs a filter the API does not offer yet |
| A notification about a booking opens it as the customer's booking, except a new request, which opens the owner's view. An owner tapping "booking confirmed" or "cancelled" for their facility sees "couldn't find that booking" | Notifications do not say whether they are for the customer or the owner |
| The owner area has no dashboard; it opens on all bookings | Owners can see automatically approved bookings as well as legacy requests |
| A rate cannot be removed once set, only changed | The API has no call to remove a rate |
| No facility photos | The API has no image upload |
| Owner earnings entries show times in India's zone | An entry carries no facility |
| "Scan number plate" is checked by hand only | `CameraPlateReader` opens a live viewfinder that reads frames with ML Kit on the device. The plate-number rules, the three-reads-in-a-row rule and the scanner's states are tested with a fake camera; the camera and text recognition themselves cannot run in tests, so they are checked on a phone |
| The bookings a vehicle number matches are listed in India's time zone | The list the API sends carries no time zone |

## Later versions

Named by the technical lead for a later, advanced version. **Not designed, not scheduled, and nothing in the current build prepares for them.** Each needs its own product and API design first.

RFID access · FASTag payment · vehicle insurance and PUC (pollution certificate) records · EV charging stations at facilities.
