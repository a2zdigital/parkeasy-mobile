
# Changelog

What changed for the people who use or test the app. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Rules: [docs/process/changelog.md](docs/process/changelog.md).

## [Unreleased]

### Added
- **owner:** One owner-details screen replaces the application, checklist and separate PAN, bank and GST steps of signing up: full name, business name (optional for an individual), PAN (with optional name on PAN and date of birth), bank account, and optional UPI ID and GSTIN, sent with one "Send details". Each check shows on its field: a tick when verified, the reason under the field when it failed (fix it and send again), "Checking" when it is still running. Refused fields are explained where they are. Aadhaar can be verified with DigiLocker from the same screen once the details are sent. Screenshots are blocked on it. Coming back fills in what is on file. Needs the API's `POST /owner/onboarding`.
- **owner:** After the details are accepted, "We're confirming your details" shows what was checked and waits for approval (checked every 5 seconds); once approved, Add facility opens by itself. The bank account, UPI ID, documents and GST screens stay in Profile for later changes.
- **owner:** Adding a facility is a guided set-up: details and address (the pin comes from the PIN code if not set), location on the map, photos, amenities with up to 3 photos each, gates, spaces and rates, and opening hours, each marked done as the API counts it, required steps marked, any step one tap away, saved as you go, then a review with "Submit for approval" once the facility can be submitted. Needs the API's `setup_progress`.
- **owner:** Gates: add, edit and remove where vehicles come in and go out (name, entry, exit or both, a pin on the map, an optional photo). Facility pages, for owners and customers, show the gates and amenity photos. Needs the API's `/owner/parking-lots/{id}/gates` and `/amenities/{code}/photos` endpoints and the facility's `gates` and amenity `photos`.
- **owner:** UPI ID, in owner Profile next to the bank account: add or replace it (checked live, which sends ₹1 to it), and see the masked ID, its status, the registered name, and when that name doesn't match the owner's, that it can't be used for withdrawals. Check again, or remove it. The daily check limit, shared with bank account checks, is explained. Payouts to a UPI ID show it and the registered name. Needs the API's `/owner/upi-id` endpoints.
- **payment:** Razorpay checkout, for now, with the Cashfree checkout kept for later: the app opens the window of the provider the API's order names (`checkout.provider`). After a Razorpay payment the app sends `razorpay_order_id`, `razorpay_payment_id` and `razorpay_signature` to `/payment/verify`; a signature the API refuses shows "could not verify". Closing the window, a failed payment and an external wallet are handled as before Razorpay was removed, and the window closes itself when the hold ends. Uses `razorpay_flutter` 1.4.7 and its R8 rules. Payouts to owners are made by hand by our finance team.
- **owner:** Withdraw, on Earnings: enter an amount up to the balance, choose the verified bank account or a UPI ID that can be paid to, confirm where it goes (account holder, masked account number and IFSC, or the masked UPI ID and its registered name), and see when the API promises to pay it. Without either it links to the bank account and UPI ID screens, and a destination the API refuses links to the one to fix; a request over the eligible balance, or while another is open, is explained. Payouts list their UTR once paid and open a payout's page, with "Not received?" (an optional note) while the API allows it, and the outcome of the check. Payout notifications open that payout. Needs the API's `POST /owner/payouts`, `GET /owner/payouts/{id}`, `POST /owner/payouts/{id}/not-received` and the new payout fields.

### Added
- **owner:** Creating a facility asks "Who controls this place?" (I own it; I rent it; a society, company or association authorises me), with which property document to upload for each (rent: the landlord's NOC or rent agreement; authorised: the authorisation letter) and how approval works. It can be changed until the facility is approved. Photos ask for at least 3 and show the count. A facility's page and the list show a 30-day probation (until when, and that earnings are paid 7 days after each booking ends), a pause by our team with its reason, and when a large facility or a failed check means a review by our team. Needs the API's `control_type`, `approval_tier`, `probation_until`, `paused_at` and `pause_reason`.
- **payment:** Paying online opens Cashfree's checkout. As before, the booking is confirmed only when the API confirms the payment. Needs the API's Cashfree `checkout` and `provider_order_id` on `/payment/verify`. Android now lists the UPI apps it may open; iOS declares their URL schemes.
- **owner:** A facility's address: the PIN code fills the state (chosen from a list of India's states and union territories) and lists its places for the city, with "Other" to type one; an unknown PIN code, or a lookup that is down, lets the owner choose the state and type the city. Needs the API's `GET /places/states` and `GET /places/pincodes/{pincode}`.
- **owner:** The facility's location is one required step, "Pin your facility's entrance": a Google map opens on the PIN code's area with a pin in the middle; move the map under it, or use your current location, and confirm. Without a Google Maps key on the build the step says the map is unavailable and the phone's location can still be used.
- **owner:** GST is simpler and plainly optional: one GSTIN field and "Check GSTIN" (no legal name; the API matches the business name with the GST records), with the result shown right there: verified with the legal name from the records, rejected with the reason (correct it and check again), or not checked yet ("We'll check it again; you can carry on"). The same form is in the application's optional section, open to applicants, and in Profile > GST. The optional section is titled "Optional — you can skip these" and never holds back the steps or approval.
- **owner:** The PAN step asks for the name as printed on the PAN (filled in with the account's name) and the date of birth, when the API asks for them, and sends them with "Check PAN". A field the API refuses is explained under that field. Needs the API's `name_on_pan` and `meta.identity.pan_asks_name_on_pan`.
- **owner:** After the business details are sent, the application is a guided checklist with one action at a time: 1. PAN (type the number and "Check PAN"; a photo is optional) with the check's result shown right there (verified; not verified with the reason, to correct and send again; or not checked yet, retried automatically), and 2. Bank account. Aadhaar and GST are folded under "Optional". The bottom button says what is next: finish the steps, correct the step that failed, "Waiting for approval…" (checked every 5 seconds), then "Add your first facility".
- **owner:** The bank account screen shows the result after a save (masked number, IFSC, the name at the bank) with "Continue" back to the checklist and "Change account"; an account the bank does not have keeps the form open.
- **app:** `ALLOW_SCREENSHOTS` in the environment file lets internal test builds take screenshots of identity and bank screens. Off by default and refused in production.
- **vehicles:** My vehicles, in Profile: add a vehicle by its registration number, which is checked with the RTO; when the RC does not say the car's size, choose it. Rename a vehicle, make one the default, or remove it. Each refusal (number not recognised, not found at the RTO, registration inactive or expired, a vehicle type no facility takes, already added, too many vehicles, too many checks today, RTO check unavailable) has its own message. Needs the API's `/vehicles` endpoints.
- **booking:** Review and book shows your vehicles with the default chosen, and the booking is made for the one chosen; with no vehicle it asks you to add one, from right there. The booking shows the vehicle's number, make, model and colour, to the customer and to the owner.
- **gate:** The attendant's gate and the owner's check-in screen can find a booking by the vehicle's number instead of the code, to check in or out. When a number matches several bookings, a list (reference, facility, times) asks which one.
- **gate:** Scan number plate: the attendant or owner takes one photo of the plate and the app reads the number on the phone (ML Kit), then finds the booking as if it were typed. The photo is deleted once read. iOS now needs iOS 15.5 or later.
- **owner:** Bank account, from the application page and owner Profile: holder's name, account number twice and IFSC; the bank's answer is shown as verified (with the name the bank has), not found, or not checked yet. Needs the API's `/owner/bank-account`.
- **owner:** A car pool's largest vehicle (compact, sedan, SUV or large) in the facility editor.
- **owner:** Verify your Aadhaar with DigiLocker, a Government of India service. After saving the masked Aadhaar card (or with "Verify with DigiLocker" on the card), the owner agrees to share their Aadhaar details with the verification partner, signs in to DigiLocker in the phone's browser, and comes back to the app, which shows the result by itself (or after "I've finished in DigiLocker"): verified with the last 4 digits, a name that did not match (staff review it), a session that ran out or sharing that was refused (try again), or DigiLocker unavailable (staff check the card by hand). Then on to the PAN card. Needs the API's `POST /owner/application/aadhaar-digilocker` and `GET /owner/application/aadhaar-digilocker/{verification_id}` (adds `url_launcher`).
- **support:** Privacy policy and Terms and conditions screens, readable before signing in (links on Welcome) and after (Profile and Help and support). They show the published text, its effective date, a retry when loading fails, and "not published yet" with the web address to copy when there is one. Needs the API's `GET /legal/{kind}` and `GET /app/info`.
- **support:** Help and support shows the support email and phone when the server has them, with a copy button for each; the delete-account sheet shows them too.
- **profile:** Delete account, in Profile. A sheet says plainly what happens first: the account is closed and signed out everywhere, name and email are erased, bookings, payments and invoices are kept as the law requires, the same phone number cannot sign up again without contacting support, and an account with an open booking can be closed only after it ends. When the account cannot be closed, the reason is shown and the person stays signed in. Needs the API's `DELETE /me`.
- **owner:** On Android, screenshots and screen recordings are blocked, and the recent-apps preview is blank, while Aadhaar and PAN cards are on screen.
- **brand:** The final VIRAMO logo: a V whose arm becomes a road into a map pin. It is the launcher icon on Android (including round, squircle and themed icons) and iOS, the launch screen is navy with the logo, and the logo shows on the Welcome, start-up and sign-in screens. Buttons, links and the navy surfaces use the brand blue and navy.
- **app:** The app is now called VIRAMO: on the home screen, on every page and in the permission messages. The app ID changed as well (see Changed), so it installs as a new app rather than updating an old test build.
- **booking:** While parked, the booking page counts down calmly: the time left with the free minutes after it, then the free time left, then what happens next.
- **auth:** Redesigned Welcome, after the brand board: a pin mark, the app name and one line over a city at night, with log in and create account below. "Browse parking first" is removed; direct links to public parking pages still open without signing in. The pin mark also replaces the placeholder on the start-up screen.
- **auth:** The phone, code, account type and name steps share the Welcome look: a night skyline header with a centred title, and the form on a white sheet. Every step that can go back shows a back button, and the header gets smaller when the keyboard opens.
- **app:** Customer and owner pages show the city of the sign-in steps by day. Explore greets the person and has its search box over the city, the booking tabs sit over it too, and Profile has a centred title with the person's initials in a circle over a card with their name. Parking details has the facility's name over the city, and other inner pages have plain sky. On short screens, and with the keyboard open, the header is only the title bar. On wide screens the pages are centred.
- **app:** Selected tabs and filters are filled in bright blue, and the main earnings card is blue, not navy.
- **explore:** The parking list now reaches the tab bar; it used to stop early and leave empty space below.
- **parking:** Opening hours and spaces, for customers and owners, and ratings wrap with large text instead of running off the card.
- **profile:** My details, opened from the icon on Profile: personal details and, for owners and applicants, the business, documents and GST registrations.
- **owner:** Add a property document to a facility before sending it for review; it is also a step in the new "Get your parking live" checklist.
- **owner:** A pending application shows what happens next, and the owner area opens by itself once it is approved. A rejected one says what to fix and can be sent again.
- **explore:** Place suggestions appear in a dropdown while typing, "Use my location" is an icon in the search box, results have a heading, and an empty search offers a wider area or all vehicles.
- **booking:** Book the same parking again after a visit.
- **booking:** Bookings loads two statuses at a time, so Past no longer times out on a slow server.
- **profile:** "List your parking" is removed from Profile.
- **activity:** Add horizontally scrollable activity categories, category-specific empty states, event icons, and role/type-based filtering of admin and system notifications while keeping the API-provided read state and navigation.
- **app:** Premium redesign pass: a tighter type scale, soft card shadows, a cleaner bottom bar, grouped list rows, a sliding segmented control and an initials avatar. Welcome shows three value points with Log in and Create account; Profile has an avatar header and grouped menu; Bookings and owner Bookings use a segmented switch; booking cards and details show the status beside the title, once; Earnings leads with a navy balance card; facility details groups booking and payment facts. Layouts are tested at 150% text.
- **app:** Motion that explains what changed: pages fade and rise in (Android; iOS keeps its swipe-back), the first items of a list rise in, buttons and cards respond to a press, the check-in code and payment results are revealed, booking status changes cross-fade, earnings totals count up, opening sections grow smoothly, and a map pin drops into place. All of it turns off when the phone asks for reduced motion.
- **app:** Empty and error states show their icon in a soft tinted circle, the same on every screen.
- **owner:** Set a facility's exact location on an OpenStreetMap map: drag the pin or tap the map, confirm, and the latitude and longitude follow. The map opens at the address found for it (adds `flutter_map`, `latlong2`).
- **owner:** New facility: Google Maps is searched (through the API's place search) as the owner types the name and address, after a short pause. One place with the facility's own name fills the address, PIN and coordinates for the owner to check, and can be changed; several places are listed to choose from. The manual options (set on map, find from address, use my current location, adjust coordinates) open only when nothing matches, the search fails, or the owner asks. The location is never filled in or guessed on save, and the map's general-area pin must be moved before it can be confirmed. All fields show in one scrolling form with section headings.
- **owner:** Profile > Documents: add verification documents any time; none is required to apply or to list a facility.
- **owner:** Link a parking licence to one of your facilities when uploading it, and see the linked facility beside the document.
- **explore:** "Use my location" searches for parking around the phone (adds `geolocator`; location is asked for only when tapped).
- **booking:** The check-in code is also shown as a QR code (adds `qr_flutter`).
- **owner:** Scan the customer's QR code to check them in (adds `mobile_scanner`).
- **notifications:** Push notifications through Firebase: the device registers with the API after sign-in and is removed at sign-out; tapping a notification opens its screen. Off until the Firebase files are added (adds `firebase_core`, `firebase_messaging`).
- **booking:** A confirmed booking shows its gate check-in code (as text; a scannable QR code waits on the QR package approval) and, at facilities with numbered bays, the bay.
- **owner:** Check a customer in by typing their code (on a confirmed booking: Check in with a code).
- **owner:** Numbered bays: switch a vehicle type to numbered bays from a range or a list of labels, add bays, and take bays out of use or delete them. Capacity follows the bays in use.
- **support:** Help and support in Profile: open a ticket, follow the conversation and reply.
- **booking:** Rate a completed booking (1 to 5 stars, optional comment); facilities show their score.
- **owner:** Upload identity, business and property documents with the owner application, and add, reorder and remove facility photos (adds the `file_picker` package).
- **activity:** Notifications about refunds, failed payments, facility decisions and payouts open the right screen: the booking, the facility, or Earnings.
- **owner:** Delete a draft facility, or pause and resume bookings at a live one.
- **owner:** Clearing a rate in the spaces form now stops offering it.
- **owner:** The earnings screen lists your payouts.
- **explore:** Facility photos on the facility screen, and amenity names on each search result.
- **booking:** The review screen states the exact free-cancellation time, and the cancel dialog says whether you will be refunded.
- **auth:** Separate existing-account login from registration, add pre-OTP customer/owner selection, and complete registration through supported profile and owner-application APIs.
- **explore:** Search by a selected place and view nearby parking; the configured location remains available as the default.
- **profile:** Edit the profile name through the existing profile-update endpoint.
- **profile:** Edit and validate the email address through the existing profile-update endpoint.
- **booking:** Separate customer bookings into Upcoming and Past tabs using the API's status filters.

### Fixed
- **payment:** A payment that arrives after the booking's hold has run out no longer shows "Payment received". The screen says the space was released and the payment is being refunded in full, with a button back to Bookings. Success is shown only when the booking is confirmed.
- **payment:** The Razorpay window closes itself when the booking's hold ends (given at least a minute), so nobody pays for a space that has been released.
- **payment:** When the payment service is not responding, the payment screen offers "Try again" instead of a dead end.
- **notifications:** Signing out always stops push notifications to the phone, even when registering the phone had failed or the app had been restarted since.
- **owner:** Copies of identity documents chosen for upload are deleted from the phone after the upload, and when signing out.
- **booking:** Refresh customer bookings when the app returns to the foreground, so server-side status changes no longer leave the active list stale.
- **owner:** Adding a photo no longer fails silently or locks the screen: photos come from the gallery, a file the picker cannot open, a non-JPG/PNG/WebP photo or one over 5 MB is explained, a large photo is never read into memory, and an unexpected answer from the server clears the busy state.
- **activity:** A notification meant for the owner opens in the owner area, decided by the server's `audience`.
- **tooling:** `tool/check.dart` no longer fails the app-name check on Windows line endings.

### Changed
- **owner:** Google Maps replaces the OpenStreetMap map (`flutter_map` and `latlong2` removed, `google_maps_flutter` added). The facility form no longer searches Google Maps by name or offers "Set on map", "Find from address" and "Adjust coordinates".
- **owner:** A PAN that was sent now always shows as sent. The app did not recognise the masked PAN the API sends back (`XXXXXX234F`), so the card stayed "Not added yet" with no message. The API's own words about a number (for example an Aadhaar that fails its check) now show under the field.
- **owner:** Only the PAN card is required now, and it can be given by its number alone (a photo is optional). The Aadhaar card is marked optional.
- **brand:** The launch screen shows the full logo, the mark above the wordmark, on navy (Android 11 and below, and iOS). Android 12 and above, which allows only an icon in the centre, show the wordmark at the bottom. The welcome screen then plays the logo in: the mark grows in, the wordmark is uncovered, the tagline and buttons rise, in 1.2 seconds, once; with reduced motion it all shows at once. The welcome screen no longer sets the name in a font: it uses the drawn wordmark.
- **owner:** Owners are asked to upload a masked Aadhaar (downloaded from the UIDAI website or app, showing only the last 4 digits) instead of the full card.
- **owner:** The Aadhaar OTP step is gone, because the identity provider switched off its Aadhaar OTP service: Aadhaar is verified with DigiLocker instead, and the owner never types an OTP for it.
- **app:** Release builds, which testers install, start only against an https server and never offer the simulated payment buttons: on staging, payment goes through Razorpay's real checkout window with test cards. Simulated payment stays in local development builds.
- **app:** On Android 12 and later, the app's data is not copied to a cloud backup or to a new phone; sign in again after moving to a new phone.
- **app:** The app ID is now `com.swanlabstechnologies.viramo`. Installed test builds with the old ID stay as a separate app: uninstall them before installing the new build.
- **booking:** Booking review and facility setup explain automatic approval and always create a booking instead of an owner request; the owner booking list opens on all statuses so online bookings awaiting payment are visible.
- **ios:** Minimum iOS version is now 15.0 (needed by Firebase). iOS 15 runs on every iPhone that runs iOS 13.
- **explore:** Keep the configured default as the active area while starting the editable location search field empty.
- **explore:** Distinguish empty parking results from filtered no-match results and show a specific no-place-match message.
- **api:** Report offline only for actual connection failures; unknown transport errors remain unexpected errors.

- **auth:** Show a retryable error instead of leaving startup loading when secure token storage fails.
- **auth:** Sign out locally without waiting for the server to revoke the session.
- **auth:** Refined the sign-in entry and phone screens, and show the verified mobile number while a new user completes their profile.
- **project:** Flutter project for Android and iOS (`com.swanlabstechnologies.parkeasy`).
- **docs:** Project overview, open decisions, architecture decision records, engineering conventions, process guides and onboarding.
- **ci:** GitHub Actions workflow: PR title, format, analysis and tests.
- **design:** Design system: principles, tokens with checked contrast, components, UX conventions, screen list and review notes.
- **owner:** Facility editor: create a facility, add spaces and rates, set opening hours, submit for review. Find a booking by its reference at the gate.
- **owner:** Owner area: apply to become an owner; see bookings at your facilities; approve or reject requests; check customers in and out; record payment taken at the facility; see facilities and earnings.
- **activity:** Notifications with an unread badge; mark read; open the booking a notification is about.
- **payment:** Pay for a booking online with Razorpay. The booking is confirmed only when the server confirms the payment. Test servers offer a simulated payment instead.
- **booking:** Review and book a space (pay at the facility or online), see the booking with its status and reference, cancel it, and list your bookings.
- **explore:** Find facilities near the city centre, filter by vehicle type, open a facility, and see the price and availability for a chosen time.
- **design:** Inter is bundled as the app's typeface.
- **auth:** Sign in with a phone number and an SMS code, give a name on first sign-in, stay signed in, sign out.
- **core:** Theme tokens, shared components, configuration per environment, API client, secure token storage, routing with an access policy.
- **security:** No keys in the repository: ignore rules for key and signing files, a secret scanner in the check, Android backups off, plain HTTP only in debug builds.
- **core:** Data model: money, timestamps, error codes and every API model, tolerant of unknown fields and values.
- **design:** Placeholder brand images under fixed names in `assets/brand/`.
- **project:** The app's display name has a single source (`app_identity.json`); the check fails if the name is typed anywhere in code.

### Changed
- **owner:** Google Maps replaces the OpenStreetMap map (`flutter_map` and `latlong2` removed, `google_maps_flutter` added). The facility form no longer searches Google Maps by name or offers "Set on map", "Find from address" and "Adjust coordinates".
- **owner:** Removed the Profile shortcut that duplicated the Bookings tab.
- **auth:** Route users into separate customer and owner navigation shells using backend-confirmed roles; hide Owner Area from customer Profile and keep pending applicants in the application flow.
- **profile:** Distinguish invalid email syntax from email addresses rejected by the API, such as an address already in use.
- **activity:** Open owner approval-request notifications in the owner booking screen while preserving customer booking links.
- **explore:** Keep the configured default as the active area while starting the editable location search field empty.
- **explore:** Distinguish empty parking results from filtered no-match results and show a specific no-place-match message.
- **api:** Report offline only for actual connection failures; unknown transport errors remain unexpected errors.
- **auth:** Show a retryable error instead of leaving startup loading when secure token storage fails.
- **auth:** Sign out locally without waiting for the server to revoke the session.