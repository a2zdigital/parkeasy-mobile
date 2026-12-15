# Screens

Every screen in the first version, and the API call behind it. A screen is in scope only if the API supports it today.

> **Status:** Confirmed scope. **Implemented:** C1 to C4 (welcome with login or registration, role selection, phone, code, customer details, and owner application), C5 (Explore, list only, starts around the configured city centre with an initially empty place-search field), C6 (facility), C7 (choose time, with price and availability), C8 (review and book), C10 and C12 (the booking screen is also the result screen; cancel), C11 (Upcoming and Past booking lists), C14 (profile: view, edit name and email, and sign out), and the four-tab shell. C13 (Activity). Owner: O1 (apply and status), O3 and O4 (bookings and every booking action), O5 (facilities), O6 (facility editor: details, spaces and rates, opening hours, submit), O7 (earnings). O2 (dashboard) is replaced by the bookings list opening on requests. C9 (paying online) is built for Razorpay and Cashfree; neither window has been tried on a device in this version. Progress: [mvp-status.md](../overview/mvp-status.md).

## Customer

| # | Screen | Main content | API |
|---|---|---|---|
| C1 | Welcome | Centred mark, name and one line over a drawn city at night (`WelcomeScene`); log in or create an account; small Privacy policy and Terms and conditions links | — |
| C2 | Account choice and phone | Existing-account login, or role selection followed by phone entry for registration; SMS verification and account-creation explanation | `POST /auth/otp/request` |
| C3 | Verification code | `OtpField`, resend countdown | `POST /auth/otp/verify` |
| C4 | Customer details (new users) | Verified mobile number, required name, optional email; owner applicants continue to the owner application | `PATCH /me`, `POST /owner/application` |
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

The mobile API does not accept a requested role during OTP registration: new accounts receive the `customer` role. Owner onboarding uses `POST /owner/application` with the business name and the already verified phone number; the backend grants the `owner` role only after approval. The selected owner option is onboarding intent only and never grants access.

The customer and owner experiences use separate navigation shells. Customers keep the four customer tabs and do not see an Owner Area link in Profile. Users with the backend-confirmed owner role open the owner bookings shell; applicants without that role can see only their owner application/status flow. Owner routes remain protected by the backend as well as by client-side routing.

## Owner

| # | Screen | Main content | API |
|---|---|---|---|
| O1 | Become an owner | Application form; then a checklist: 1. PAN (number, the name as printed on the PAN and the date of birth when `meta.identity` asks for them, and "Check PAN"; optional photo; the identity check's result: verified, not verified with the reason and a way to send it again, or not checked yet and retried automatically), 2. Bank account (opens O8); Aadhaar and GST folded under "Optional — you can skip these" (GST: one GSTIN field and "Check GSTIN", its result inline: verified with the legal name from the GST records, rejected with the reason, or not checked yet; `GET`, `POST /owner/gst-registrations`). One bottom button: finish the steps, correct the failed step, "Waiting for approval…" (checked every 5 seconds), then "Add your first facility" | `POST`, `GET /owner/application`, `/owner/application/documents`, `GET /owner/bank-account` |
| O2 | Dashboard | Requests waiting, today's bookings, payable balance and commission owed (`MetricTile`s) | `GET /owner/bookings`, `GET /owner/earnings` |
| O3 | Bookings | Filter by status and facility; find by reference | `GET /owner/bookings` |
| O4 | Booking (owner) | Approve or reject; check in; record payment at facility; check out | The owner booking endpoints |
| O5 | Facilities | List with review status, a probation and its end date, or a pause by our team with its reason; the facility page explains probation (earnings paid 7 days after each booking ends), a pause by our team (support will review), and a review by our team for over 50 spaces or a failed check | `GET /owner/parking-lots` |
| O6 | Facility editor | Details; "Who controls this place?" (own, rent, authorised; required to create, fixed once approved), with the property document each needs and how approval works; at least 3 photos, with the count; address: street, PIN code (looked up), state from a list, city from the PIN code's places or "Other"; a required "Pin your facility's entrance" on a Google map (fixed centre pin, "Use my current location", "Confirm location"; "Map unavailable" without a key); spaces per vehicle type (a car pool's largest vehicle), rates, opening hours, submit for review | The owner facility endpoints |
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
