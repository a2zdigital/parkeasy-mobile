# Screens

Every screen in the first version, and the API call behind it. A screen is in scope only if the API supports it today.

> **Status:** Confirmed scope. **Implemented:** C1 to C4 (welcome with login or registration, role selection, phone, code, customer details, and owner application), C5 (Explore, list only, starts around the configured city centre with an initially empty place-search field), C6 (facility), C7 (choose time, with price and availability), C8 (review and book), C10 and C12 (the booking screen is also the result screen; cancel), C11 (Upcoming and Past booking lists), C14 (profile: view, edit name and email, and sign out), and the four-tab shell. C13 (Activity). Owner: O1 (one owner-details screen) and O1a (waiting for approval), O3 and O4 (bookings and every booking action), O5 (facilities), O6 (facility editor: details, spaces and rates, opening hours, submit), O6a (guided set-up), O6b (gates), O7 (earnings). O2 (dashboard) is replaced by the bookings list opening on requests. C9 (paying online) is built for Razorpay and Cashfree; neither window has been tried on a device in this version. Progress: [mvp-status.md](../overview/mvp-status.md).

## Customer

| # | Screen | Main content | API |
|---|---|---|---|
| C1 | Welcome | Centred mark, name and one line over a drawn city at night (`WelcomeScene`); log in or create an account; small Privacy policy and Terms and conditions links | — |
| C2 | Account choice and phone | Existing-account login, or role selection followed by phone entry for registration; SMS verification and account-creation explanation | `POST /auth/otp/request` |
| C3 | Verification code | `OtpField`, resend countdown | `POST /auth/otp/verify` |
| C4 | Customer details (new users) | Verified mobile number, required name, optional email; owner applicants continue to the owner-details screen (O1) | `PATCH /me`, `POST /owner/onboarding` |
| C5 | Explore | Initially empty place-search field, filter chips (vehicle type, amenities), results as `FacilityCard`s nearest first; friendly empty and no-match states; map view remains deferred | `GET /places/search`, `GET /parking-lots` |
| C6 | Facility details | Name, address, distance, hours, amenities, rates per vehicle type, booking mode and payment modes; `ActionBar` "Choose time" | `GET /parking-lots/{id}` |
| C7 | Choose time | Vehicle type, start and end (`DateTimeField`), live availability and price | `GET …/availability`, `POST /bookings/quote` |
| C8 | Review and book | The vehicle to book for (the default chosen; "Add a vehicle" when there is none), `PriceBreakdown`, payment mode, instant or approval notice, cancellation rule; "Book parking" / "Send request" | `POST /bookings` |
| C9 | Payment | Opens checkout, then "Confirming payment" until the API answers | `POST …/payment-orders`, `GET …/payment` |
| C10 | Booking result | Confirmed, request sent, or payment failed, each with its next step | `GET /bookings/{id}` |
| C11 | Bookings | Upcoming active statuses and past terminal statuses, `BookingCard`s | `GET /bookings?filter[status]=…` |
| C12 | Booking details | Status, reference, times, facility, the vehicle booked for, price, payment; cancel | `GET /bookings/{id}`, `POST …/cancel` |
| C13 | Activity | All, Bookings, Facilities, Payments and Account filters; unread indicators, mark-read actions and notification destinations | `GET /notifications`, read endpoints |
| C14 | Profile | Name, phone, email, edit name and email (phone remains read-only), sign out, delete account (a sheet that says what happens and how to contact support, then back to Welcome); small Privacy policy and Terms and conditions links at the foot | `GET /me`, `PATCH /me`, `POST /auth/logout`, `DELETE /me`, `GET /app/info` |
| C15 | Help and support (customer and owner Profile) | The support email and phone when the server has them (selectable, with a copy button; the app opens no mail or phone app), the person's tickets, links to the privacy policy and terms | `GET /app/info`, `GET /support/tickets` |
| C16 | Privacy policy, Terms and conditions | Title, effective date and the text as plain paragraphs (never HTML or markdown); loading, error with retry, and "not published yet" with the web address to copy when the server has one. Open signed in or not | `GET /legal/{kind}`, `GET /app/info` |
| C17 | My vehicles (Profile) | Each vehicle's number, nickname, make and model, colour, seats and size, the default marked; rename, make default, remove after confirming; empty, loading and error states | `GET /vehicles`, `PATCH`, `DELETE /vehicles/{id}` |
| C18 | Add a vehicle | Number (and an optional nickname) → checking with the RTO → the size to choose when the RC does not give one → the vehicle as the RC describes it; each refusal in its own words | `POST /vehicles` |

The journey designed first: **Explore → Facility → Choose time → Review → Pay or pay at facility → Result → Booking details.**

Activity categories use the API notification `type` and `payload.audience`; unknown user-facing types remain available under All. The API contract is open-ended, so this mobile project cannot confirm whether every requested profile, security, commission or facility-availability event is currently emitted. Staff-audience and technical monitoring notifications are excluded from the mobile Activity list; the Flutter app has no admin dashboard.

The mobile API does not accept a requested role during OTP registration: new accounts receive the `customer` role. Owner onboarding uses `POST /owner/onboarding` with every detail on one screen; the backend grants the `owner` role only after approval. The selected owner option is onboarding intent only and never grants access.

The customer and owner experiences use separate navigation shells. Customers keep the four customer tabs and do not see an Owner Area link in Profile. Users with the backend-confirmed owner role open the owner bookings shell; applicants without that role can see only their owner application/status flow. Owner routes remain protected by the backend as well as by client-side routing.

## Owner

| # | Screen | Main content | API |
|---|---|---|---|
| O1 | Owner details (one screen, one Submit; no screenshots) | Full name; business name (optional, "leave empty if you're an individual"); PAN (format checked) with optional name on PAN and date of birth; bank account (holder's name optional, defaults to the full name; account number twice; IFSC); optional UPI ID (checking sends ₹1); optional GSTIN; "Verify Aadhaar with DigiLocker" once an application exists. Refused fields (`422`) are shown on their fields; after Submit each check shows on its field: a tick when verified, the API's message as the field's error when failed, "Checking" when pending. `needs_attention` stays here to fix and send again; `pending` or `approved` goes to O1a. Re-entering fills in the name, business name, holder's name, IFSC and GSTIN, and shows masked numbers on file | `POST /owner/onboarding` (with `Idempotency-Key`), `GET /owner/application`, `GET /owner/bank-account`, `GET /owner/upi-id`, `GET /owner/gst-registrations`, `GET /owner/application/documents` |
| O1a | "We're confirming your details" | Shown while approval runs in the background: what each check found, "Waiting for approval…" (the application is read every 5 seconds), "Change my details". Once approved the owner role is fetched and Add facility (O6, guided) opens by itself, so a pending owner never meets a facility screen that would refuse them; a rejection shows the reason and "Fix my details" | `GET /owner/application`, `GET /me` |
| O2 | Dashboard | Requests waiting, today's bookings, payable balance and commission owed (`MetricTile`s) | `GET /owner/bookings`, `GET /owner/earnings` |
| O3 | Bookings | Filter by status and facility; find by reference | `GET /owner/bookings` |
| O4 | Booking (owner) | Approve or reject; check in; record payment at facility; check out | The owner booking endpoints |
| O5 | Facilities | List with review status, a probation and its end date, or a pause by our team with its reason; the facility page explains probation (earnings paid 7 days after each booking ends), a pause by our team (support will review), and a review by our team for over 50 spaces or a failed check | `GET /owner/parking-lots` |
| O6 | Facility editor | Details; "Who controls this place?" (own, rent, authorised; required to create, fixed once approved), with the property document each needs and how approval works; at least 3 photos, with the count; address: street, PIN code (looked up), state from a list, city from the PIN code's places or "Other"; a required "Pin your facility's entrance" on a Google map (fixed centre pin, "Use my current location", "Confirm location"; "Map unavailable" without a key); spaces per vehicle type (a car pool's largest vehicle), rates, opening hours, submit for review | The owner facility endpoints |
| O6a | Guided facility set-up | After "Create facility" (whose pin, if the owner has not set one, is the PIN code's place), the steps with the API's `setup_progress`: 1. details and address, 2. location (the map, `PATCH`), 3. photos, 4. amenities (each offered one with up to 3 photos), 5. gates, 6. spaces and rates, 7. opening hours; required ones marked, the others "Optional · helps approval"; "X of Y required steps done"; any step opens with a tap; each saves on its own. A review card; the bottom button continues to the next step, or reads "Submit for approval" once `can_submit`, then shows the facility's standing (live, probation or staff review) and "Open facility". Also from "Continue guided set-up" on a draft's page | `GET`, `PATCH /owner/parking-lots/{id}`, `GET`, `POST`, `DELETE …/amenities/{code}/photos`, `POST …/submit` |
| O6b | Gates | List (name, type, photo) with Remove (asks first; the last gate of a live facility is refused with its reason); "Add a gate": name (up to 60), Entry, Exit or Entry and exit, a pin on the map opened on the facility, an optional photo; the API's refusals (over 1 km away, over 20 gates) shown as sent. The facility pages (owner and customer) list the gates and amenity photos | `GET`, `POST /owner/parking-lots/{id}/gates`, `PATCH`, `DELETE …/gates/{gate}`, `POST`, `DELETE …/gates/{gate}/photo` |
| O8 | Bank account (application page and owner Profile) | A verified account, or one not checked yet, opens on its result (masked number, IFSC, name at the bank) with "Continue" and "Change account"; with none, or one the bank does not have, the form: holder's name, account number twice and IFSC | `GET`, `PUT /owner/bank-account` |
| O9 | UPI ID (owner Profile, next to the bank account) | One on file opens on its result: masked UPI ID, status (verified, name doesn't match, not found, not checked yet), the registered name, and "can't be used for withdrawals" when the name doesn't match; "Check again", "Change UPI ID" and "Remove UPI ID" (asks first). With none, or one not found, the form: one UPI ID field checked against the API's format, and a note that checking sends ₹1 to it | `GET`, `PUT`, `DELETE /owner/upi-id`, `POST /owner/upi-id/verify` |
| O9 | Gate check-in and check-out (owner and attendant) | By code or QR pass, or by vehicle number; a list to choose from when a number matches several bookings | `POST /owner/check-in`, `/owner/check-out(/verify)`, `/gate/…` |
| O7 | Earnings | Summary, Withdraw (up to the balance, to the verified bank account or a UPI ID the API marks usable for payouts, chosen when both are; confirmation with the masked account and IFSC, or the masked UPI ID and the registered name; a refused destination links to O8 or O9; then the API's `expected_paid_by`), payouts (status, amount, date, UTR) and entries; a payout's page with "Not received?" and its resolution | `GET /owner/earnings`, `/entries`, `GET/POST /owner/payouts`, `GET /owner/payouts/{id}`, `POST /owner/payouts/{id}/not-received` |

The owner sees a booking's reference, never the customer's name or phone.

## Shown in the concept boards, not in the first version

| In the boards | Why not now | What the app does instead |
|---|---|---|
| Wallet, "Add money", cashback | No wallet in the API; a stored-value wallet is also a regulated product in India | Pay online per booking, or at the facility |
| Ratings and reviews | No reviews in the API | Nothing shown. No placeholder stars |
| Facility photos | No image upload or URLs in the API | Cards and details designed without images, with a slot reserved |
| Saved spots, favourites tab | No API | Tab removed; four tabs |
| "Scan and park", QR entry, the centre scan button | No QR or gate integration; check-in is done by the owner | The booking reference, large, for the attendant |
| Saved vehicles, payment methods | No API; cards are held by the payment provider (Cashfree), not by us | Vehicle type is chosen per booking |
| Apple, Google sign-in | The API signs in by phone and code only | Phone and code |
| Fixed time-slot grid, "2 hours save 8%" | The API prices any start and end, by started hour or day, and has no multi-hour discount | Start and end pickers; the quote shows the real price |
| Owner charts: occupancy, revenue by hour | The API offers an earnings summary and entries, not time series | `MetricTile`s and the entries list |
| Support chat, invite and earn | Not in scope | Support tickets and the support contact in Help and support |
| Map with price pins | Map UI and a client Maps SDK remain deferred; MD-02 selected only the server-side place-search provider | Search and choose a place, then see the list |

Each of these can be added when the API and the product decision exist. None may be mocked in the meantime.
